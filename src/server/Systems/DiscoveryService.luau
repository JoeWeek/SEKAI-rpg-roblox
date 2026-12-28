--!strict
-- DiscoveryService: the places and items a character has found.
--
--   * Places: walking up to a landmark (Shared/World/Landmarks) for the first
--     time pays the Landmark activity and puts it on their map; the last one
--     pays RegionExplored too. Which ones they've found is simply which
--     Landmark activities they've been paid (CharacterData.activityDone).
--   * The collection log (Shared/Progression/CollectionLog): the first time
--     they have an item, however they got it, it goes in CharacterData.log.
--     From the level the log opens at, new entries pay LogEntry and full
--     pages LogPage. Anything found earlier is paid when it opens.
--
-- DiscoveryEvent (server -> owner):
--   ("sync", places, items, npcs)   everything found so far and every NPC
--                             met, as { [id]: true }
--   ("met", npcId)            an NPC they just met (for UI/PlaceMarkers)
--   ("place", id, xp)         a landmark just found
--   ("region", xp)            ... and it was the last one
--   ("logged", ids, xp)       new collection log entries (after it opened)
--   ("page", pageId, xp)      a page of the log is full

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local CollectionLog = require(ReplicatedStorage.Shared.Progression.CollectionLog)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local InventoryService = require(script.Parent.InventoryService)
local NpcService = require(script.Parent.NpcService)
local PlayerDataService = require(script.Parent.PlayerDataService)

type CharacterData = Types.CharacterData

local LOOK_EVERY = 0.5 -- seconds between looks at where everyone is

local DiscoveryService = {}

-- (player, landmarkId) A character found a place for the first time.
DiscoveryService.placeFound = Signal.new() :: Signal.Signal<Player, string>

local discoveryEvent: RemoteEvent
local scanQueued: { [Player]: boolean } = {}

local function characterOf(player: Player): CharacterData?
	if not PlayerDataService.isLoaded(player) then
		return nil
	end
	return PlayerDataService.getActiveCharacter(player)
end

local function placesOf(character: CharacterData): { [string]: boolean }
	local found = {}
	for _, landmark in Landmarks.LIST do
		if character.activityDone[`Landmark:{landmark.id}`] then
			found[landmark.id] = true
		end
	end
	return found
end

local function sync(player: Player, character: CharacterData)
	discoveryEvent:FireClient(player, "sync", placesOf(character), character.log, character.npcMet)
end

-- Whether `player`'s character has found a landmark.
function DiscoveryService.hasFound(player: Player, landmarkId: string): boolean
	local character = characterOf(player)
	return character ~= nil and character.activityDone[`Landmark:{landmarkId}`] == true
end

-- Finds a landmark for the player, if they hadn't yet.
function DiscoveryService.find(player: Player, landmark: Landmarks.Landmark)
	local character = characterOf(player)
	if character == nil or character.activityDone[`Landmark:{landmark.id}`] then
		return
	end
	local xp = CharacterLevelService.awardActivity(
		player,
		"Landmark",
		{ key = landmark.id, contentLevel = landmark.level }
	)
	discoveryEvent:FireClient(player, "place", landmark.id, xp)
	DiscoveryService.placeFound:fire(player, landmark.id)
	for _, other in Landmarks.LIST do
		if not character.activityDone[`Landmark:{other.id}`] then
			return
		end
	end
	local all = CharacterLevelService.awardActivity(
		player,
		"RegionExplored",
		{ key = Landmarks.REGION, contentLevel = 1 }
	)
	if all > 0 then
		discoveryEvent:FireClient(player, "region", all)
	end
end

-- Pays for everything in the log that hasn't been paid for yet: each entry
-- and page only ever pays once (CharacterLevelService keeps track).
local function payLog(player: Player, character: CharacterData)
	if not CharacterLevelService.isUnlocked(player, "CollectionLog") then
		return
	end
	local paid: { string } = {}
	local xp = 0
	for _, page in CollectionLog.PAGES do
		for _, id in page.items do
			if character.log[id] and not character.activityDone[`LogEntry:{id}`] then
				local def = ItemDefs.get(id)
				xp += CharacterLevelService.awardActivity(player, "LogEntry", {
					key = id,
					contentLevel = page.level,
					rarity = if def then def.rarity :: any else "Common",
				})
				table.insert(paid, id)
			end
		end
	end
	if #paid > 0 then
		discoveryEvent:FireClient(player, "logged", paid, xp)
	end
	for _, page in CollectionLog.PAGES do
		if
			not character.activityDone[`LogPage:{page.id}`]
			and CollectionLog.count(page, character.log) == #page.items
		then
			local pageXp = CharacterLevelService.awardActivity(
				player,
				"LogPage",
				{ key = page.id, contentLevel = page.level }
			)
			discoveryEvent:FireClient(player, "page", page.id, pageXp)
		end
	end
end

-- Logs anything the player carries or wears that isn't in their log yet.
local function scan(player: Player)
	local character = characterOf(player)
	if character == nil then
		return
	end
	local new = false
	for _, stacks in { character.bag, character.equipped } do
		for _, stack in stacks do
			if CollectionLog.pageOf(stack.id) and not character.log[stack.id] then
				character.log[stack.id] = true
				new = true
			end
		end
	end
	if new then
		sync(player, character)
		payLog(player, character)
	end
end

local function queueScan(player: Player)
	if scanQueued[player] then
		return
	end
	scanQueued[player] = true
	task.defer(function()
		scanQueued[player] = nil
		if player.Parent == Players then
			scan(player)
		end
	end)
end

-- Testing tools ----------------------------------------------------------------

-- Sends the player everything again.
function DiscoveryService.resync(player: Player)
	local character = characterOf(player)
	if character then
		sync(player, character)
	end
end

-- Fills the whole log.
function DiscoveryService.logEverything(player: Player)
	local character = characterOf(player)
	if character then
		for _, page in CollectionLog.PAGES do
			for _, id in page.items do
				character.log[id] = true
			end
		end
		sync(player, character)
		payLog(player, character)
	end
end

-- Forgets every place and log entry, and that they were paid.
function DiscoveryService.forget(player: Player)
	local character = characterOf(player)
	if character then
		table.clear(character.log)
		for key in table.clone(character.activityDone) do
			local activity = key:match("^(%a+):")
			if
				activity == "Landmark"
				or activity == "RegionExplored"
				or activity == "LogEntry"
				or activity == "LogPage"
			then
				character.activityDone[key] = nil
			end
		end
		sync(player, character)
	end
end

function DiscoveryService.init()
	discoveryEvent = Remotes.get("DiscoveryEvent")
	PlayerDataService.activeCharacterChanged:connect(function(player, character)
		if player.Parent == Players then
			sync(player, character)
			queueScan(player)
		end
	end)
	InventoryService.changed:connect(queueScan)
	NpcService.met:connect(function(player, npcId)
		discoveryEvent:FireClient(player, "met", npcId)
	end)
	CharacterLevelService.levelChanged:connect(function(player)
		local character = characterOf(player)
		if character then
			payLog(player, character)
		end
	end)
end

function DiscoveryService.start()
	Players.PlayerRemoving:Connect(function(player)
		scanQueued[player] = nil
	end)
	if Places.isDungeon() then
		return -- nothing to find in there
	end
	while true do
		task.wait(LOOK_EVERY)
		for _, player in Players:GetPlayers() do
			local body = player.Character
			local root = if body then body:FindFirstChild("HumanoidRootPart") else nil
			local character = characterOf(player)
			if character and root and root:IsA("BasePart") then
				for _, landmark in Landmarks.LIST do
					if
						Landmarks.isAt(landmark, root.Position)
						and not character.activityDone[`Landmark:{landmark.id}`]
					then
						DiscoveryService.find(player, landmark)
					end
				end
			end
		end
	end
end

return DiscoveryService
