--!strict
-- QuestService: quests and daily jobs, saved per character
-- (CharacterData.quests). What they are is in Shared/Quests (QuestDefs,
-- DailyJobs), the rules in Shared/Quests/QuestLogic.
--
--   * Quests are taken and handed in by talking to NPCs: NpcService asks what
--     each one has to say (questTalk) and passes on "accept:<quest>" and
--     "turnin:<quest>". Handing in takes the items it asked for and pays
--     character XP (an activity), coins and sometimes an item.
--   * Daily jobs (from character level 5) are taken at the quest board and pay
--     by themselves the moment they're done. They're gone at 00:00 UTC.
--   * Progress comes from the systems themselves: items given
--     (InventoryService.given), kills with a real share of the damage
--     (MobService.killed), NPCs met, places found, the dungeon cleared.
--
-- QuestEvent (server -> owner):
--   ("sync", quests)               all of CharacterData.quests, after any change
--   ("accepted", questId)
--   ("ready", questId)             everything it asked for is done
--   ("completed", questId, reward) reward = { xp, coins, item?, count? }
--   ("jobTaken", jobId)
--   ("jobDone", jobId, reward)
--   ("jobsDone", reward)           all three of today's
-- QuestRequest (client -> server):
--   ("sync")                send me my quests
--   ("track", questId)      point the marker at this one ("" = the story)
--   ("takeJob", jobId)      take a job, standing at the board

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local CoinService = require(script.Parent.CoinService)
local DiscoveryService = require(script.Parent.DiscoveryService)
local InventoryService = require(script.Parent.InventoryService)
local MobService = require(script.Parent.MobService)
local NpcService = require(script.Parent.NpcService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local QuestBoardService = require(script.Parent.QuestBoardService)

type CharacterData = Types.CharacterData
type Quest = QuestDefs.Quest
type Objective = QuestDefs.Objective
type Reward = { xp: number, coins: number, item: string?, count: number? }

-- How often everything is checked again anyway, for what has no signal (a
-- new day, a dungeon cleared in the other place).
local CHECK_EVERY = 5

local QuestService = {}

local questEvent: RemoteEvent
local noticeRemote: RemoteEvent
local syncQueued: { [Player]: boolean } = {}
-- Quests already announced as ready, so selling and regaining an item
-- doesn't announce it again and again.
local announced: { [Player]: { [string]: boolean } } = {}

local function characterOf(player: Player): CharacterData?
	if player.Parent ~= Players or not PlayerDataService.isLoaded(player) then
		return nil
	end
	return PlayerDataService.getActiveCharacter(player)
end

local function queueSync(player: Player)
	if syncQueued[player] then
		return
	end
	syncQueued[player] = true
	task.defer(function()
		syncQueued[player] = nil
		local character = characterOf(player)
		if character then
			questEvent:FireClient(player, "sync", character.quests)
		end
	end)
end

-- How far an objective is right now. Gain and Kill are counted as they
-- happen; the rest is read from the character.
local function measure(
	player: Player,
	character: CharacterData,
	objective: Objective,
	counted: number
): number
	local id = objective.ids[1]
	if objective.kind == "Talk" then
		return if character.npcMet[id] then 1 else 0
	elseif objective.kind == "Have" then
		local have = 0
		for _, item in objective.ids do
			have += InventoryService.count(player, item)
		end
		return math.min(have, objective.count)
	elseif objective.kind == "Visit" then
		return if DiscoveryService.hasFound(player, id) then 1 else 0
	elseif objective.kind == "Dungeon" then
		return if character.activityDone[`DungeonFirstClear:{id}`] then 1 else 0
	end
	return math.min(counted, objective.count)
end

-- Brings every quest's progress up to date.
local function refresh(player: Player)
	local character = characterOf(player)
	if character == nil then
		return
	end
	local quests = character.quests
	local changed = false
	for id, progress in quests.active do
		local quest = QuestDefs.get(id)
		if quest == nil then
			continue -- taken out of the game since
		end
		for index, objective in quest.objectives do
			local now = measure(player, character, objective, progress[index] or 0)
			if progress[index] ~= now then
				progress[index] = now
				changed = true
			end
		end
		local told = announced[player]
		if told and not told[id] and QuestLogic.isReady(quests, quest) then
			told[id] = true
			questEvent:FireClient(player, "ready", id)
		end
	end
	if quests.jobDay ~= DailyJobs.today() then
		quests.jobDay = DailyJobs.today()
		table.clear(quests.jobs)
		table.clear(quests.jobsDone)
		changed = true
	end
	if changed then
		queueSync(player)
	end
end

local function payJob(player: Player, character: CharacterData, job: DailyJobs.Job)
	local quests = character.quests
	quests.jobsDone[job.id] = true
	local xp = CharacterLevelService.awardActivity(player, "DailyQuest", { key = job.id })
	CoinService.add(player, job.coins)
	questEvent:FireClient(player, "jobDone", job.id, { xp = xp, coins = job.coins } :: Reward)
	for _, other in DailyJobs.forDay(quests.jobDay) do
		if not quests.jobsDone[other.id] then
			return
		end
	end
	local bonus = CharacterLevelService.awardActivity(player, "DailyAllBonus", {})
	CoinService.add(player, DailyJobs.ALL_COINS)
	questEvent:FireClient(player, "jobsDone", { xp = bonus, coins = DailyJobs.ALL_COINS } :: Reward)
end

-- Counts `amount` of `id` (an item gained, a mob beaten) for every quest and
-- job that asks for it.
local function count(player: Player, kind: "Gain" | "Kill", id: string, amount: number)
	local character = characterOf(player)
	if character == nil then
		return
	end
	refresh(player) -- a new day first, so it doesn't count for yesterday's job
	local quests = character.quests
	for questId, progress in quests.active do
		local quest = QuestDefs.get(questId)
		if quest then
			for index, objective in quest.objectives do
				if objective.kind == kind and table.find(objective.ids, id) then
					progress[index] = math.min((progress[index] or 0) + amount, objective.count)
					queueSync(player)
				end
			end
		end
	end
	for jobId, progress in table.clone(quests.jobs) do
		local job = DailyJobs.get(jobId)
		if job and not quests.jobsDone[jobId] and job.kind == kind and table.find(job.ids, id) then
			local now = math.min(progress + amount, job.count)
			quests.jobs[jobId] = now
			queueSync(player)
			if now >= job.count then
				payJob(player, character, job)
			end
		end
	end
	refresh(player)
end

local function accept(player: Player, character: CharacterData, quest: Quest)
	local quests = character.quests
	if not QuestLogic.isOpen(quests, quest) then
		return
	end
	local progress: { number } = {}
	for index, objective in quest.objectives do
		progress[index] = 0
		if objective.kind == "Gain" then
			-- What's already in the bag counts.
			for _, item in objective.ids do
				progress[index] += InventoryService.count(player, item)
			end
			progress[index] = math.min(progress[index], objective.count)
		end
	end
	quests.active[quest.id] = progress
	questEvent:FireClient(player, "accepted", quest.id)
	queueSync(player)
	refresh(player)
end

local function handIn(player: Player, character: CharacterData, quest: Quest)
	refresh(player)
	local quests = character.quests
	if not QuestLogic.isReady(quests, quest) then
		return
	end
	local item = quest.item
	if item and InventoryService.spaceFor(player, item.id) < item.count then
		noticeRemote:FireClient(player, "Your bag is full. Make room, then talk to them again.")
		return
	end
	for _, objective in quest.objectives do
		if
			objective.take
			and InventoryService.count(player, objective.ids[1]) < objective.count
		then
			return
		end
	end
	-- Finished before anything is taken or paid, so it can't happen twice.
	quests.done[quest.id] = true
	quests.active[quest.id] = nil
	if quests.tracked == quest.id then
		quests.tracked = ""
	end
	for _, objective in quest.objectives do
		if objective.take then
			InventoryService.take(player, objective.ids[1], objective.count)
		end
	end
	local xp = CharacterLevelService.awardActivity(
		player,
		if quest.kind == "Side"
			then "SideQuest"
			elseif quest.finale then "StoryFinale"
			else "StoryQuest",
		{ key = quest.id, contentLevel = quest.level }
	)
	if quest.coins > 0 then
		CoinService.add(player, quest.coins)
	end
	if item then
		InventoryService.give(player, item.id, item.count)
	end
	local reward: Reward = {
		xp = xp,
		coins = quest.coins,
		item = if item then item.id else nil,
		count = if item then item.count else nil,
	}
	questEvent:FireClient(player, "completed", quest.id, reward)
	queueSync(player)
	refresh(player)
end

local function onNpcAction(player: Player, npcId: string, action: string)
	local character = characterOf(player)
	local verb, questId = action:match("^(%a+):(.+)$")
	local quest = if questId then QuestDefs.get(questId) else nil
	if character == nil or quest == nil then
		return
	end
	if verb == "accept" and quest.giver == npcId then
		accept(player, character, quest)
	elseif verb == "turnin" and quest.turnIn == npcId then
		handIn(player, character, quest)
	end
end

local function takeJob(player: Player, character: CharacterData, jobId: string)
	local quests = character.quests
	refresh(player)
	if
		quests.jobs[jobId] ~= nil
		or not CharacterLevelService.isUnlocked(player, "DailyQuests")
		or not QuestBoardService.isNear(player)
	then
		return
	end
	for _, job in DailyJobs.forDay(quests.jobDay) do
		if job.id == jobId then
			quests.jobs[jobId] = 0
			questEvent:FireClient(player, "jobTaken", jobId)
			queueSync(player)
			return
		end
	end
end

local function onRequest(player: Player, kind: unknown, arg: unknown)
	if not RateLimiter.allow(player, "Quest", 4, 8) then
		return
	end
	local character = characterOf(player)
	if character == nil then
		return
	end
	if kind == "sync" then
		refresh(player)
		queueSync(player)
	elseif kind == "track" and typeof(arg) == "string" then
		local quest = QuestDefs.get(arg)
		local quests = character.quests
		if
			arg == ""
			or (quest and (QuestLogic.isActive(quests, quest) or QuestLogic.isOpen(quests, quest)))
		then
			quests.tracked = arg
			queueSync(player)
		end
	elseif kind == "takeJob" and typeof(arg) == "string" then
		takeJob(player, character, arg)
	end
end

-- Testing tools ----------------------------------------------------------------

-- Does everything the tracked quest still asks for (taking it first if
-- need be). Returns the quest's title.
function QuestService.finishTracked(player: Player): string?
	local character = characterOf(player)
	local quest = if character then QuestLogic.tracked(character.quests) else nil
	if character == nil or quest == nil then
		return nil
	end
	accept(player, character, quest)
	for index, objective in quest.objectives do
		local id = objective.ids[1]
		if objective.kind == "Talk" then
			character.npcMet[id] = true
			DiscoveryService.resync(player)
		elseif objective.kind == "Have" then
			local missing = objective.count - InventoryService.count(player, id)
			if missing > 0 then
				InventoryService.give(player, id, missing)
			end
		elseif objective.kind == "Dungeon" then
			character.activityDone[`DungeonFirstClear:{id}`] = true
		elseif objective.kind == "Visit" then
			character.activityDone[`Landmark:{id}`] = true
		else
			character.quests.active[quest.id][index] = objective.count
		end
	end
	refresh(player)
	queueSync(player)
	return quest.title
end

-- Hands in the tracked quest without walking back.
function QuestService.handInTracked(player: Player): string?
	local character = characterOf(player)
	local quest = if character then QuestLogic.tracked(character.quests) else nil
	if character == nil or quest == nil then
		return nil
	end
	handIn(player, character, quest)
	return quest.title
end

-- Forgets every quest and job, and that they were paid.
function QuestService.forget(player: Player)
	local character = characterOf(player)
	if character == nil then
		return
	end
	character.quests = QuestLogic.empty()
	announced[player] = {}
	for key in table.clone(character.activityDone) do
		local activity = key:match("^(%a+):")
		if activity == "StoryQuest" or activity == "StoryFinale" or activity == "SideQuest" then
			character.activityDone[key] = nil
		end
	end
	table.clear(character.activityCounts)
	refresh(player)
	queueSync(player)
end

function QuestService.init()
	questEvent = Remotes.get("QuestEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("QuestRequest").OnServerEvent:Connect(onRequest)

	NpcService.questTalk = function(player, npcId)
		refresh(player)
		local character = characterOf(player)
		return if character then QuestLogic.talk(character.quests, npcId) else {}
	end
	NpcService.action:connect(onNpcAction)
	NpcService.met:connect(refresh)
	DiscoveryService.placeFound:connect(refresh)
	InventoryService.changed:connect(refresh)
	InventoryService.given:connect(function(player, itemId, amount)
		count(player, "Gain", itemId, amount)
	end)
	MobService.killed:connect(function(player, typeName)
		count(player, "Kill", typeName, 1)
	end)
	PlayerDataService.activeCharacterChanged:connect(function(player, character)
		-- Ones that were already done last time don't need announcing.
		local told = {}
		for id in character.quests.active do
			local quest = QuestDefs.get(id)
			told[id] = quest ~= nil and QuestLogic.isReady(character.quests, quest)
		end
		announced[player] = told
		refresh(player)
		queueSync(player)
	end)
end

function QuestService.start()
	Players.PlayerRemoving:Connect(function(player)
		announced[player] = nil
		syncQueued[player] = nil
	end)
	while true do
		task.wait(CHECK_EVERY)
		for _, player in Players:GetPlayers() do
			refresh(player)
		end
	end
end

return QuestService
