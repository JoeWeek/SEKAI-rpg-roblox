--!strict
-- QuestController: quests and discoveries on screen. It connects
-- UI/QuestState and UI/Discoveries to the server, starts the list at the
-- top right (UI/QuestTracker), the marker to follow (UI/Waypoint), the signs
-- over NPCs (UI/NpcMarks) and the coins over places you've unlocked
-- (UI/PlaceMarkers), and announces the news: quests taken and
-- finished, jobs, places found and collection log entries (UI/Banner).
--
-- The windows are UI/Windows/Quests, Map and CollectionLog.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local CollectionLog = require(ReplicatedStorage.Shared.Progression.CollectionLog)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in
	{
		"Banner",
		"Discoveries",
		"HudEvents",
		"NpcMarks",
		"PlaceMarkers",
		"QuestState",
		"QuestTracker",
		"Theme",
		"UiSounds",
		"Waypoint",
		"Widgets",
	}
do
	uiFolder:WaitForChild(name)
end
local Banner = require(script.Parent.Parent.UI.Banner)
local Discoveries = require(script.Parent.Parent.UI.Discoveries)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local NpcMarks = require(script.Parent.Parent.UI.NpcMarks)
local PlaceMarkers = require(script.Parent.Parent.UI.PlaceMarkers)
local QuestState = require(script.Parent.Parent.UI.QuestState)
local QuestTracker = require(script.Parent.Parent.UI.QuestTracker)
local Theme = require(script.Parent.Parent.UI.Theme)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Waypoint = require(script.Parent.Parent.UI.Waypoint)
local Widgets = require(script.Parent.Parent.UI.Widgets)

type Reward = { xp: number, coins: number, item: string?, count: number? }

local QuestController = {}

local function itemName(id: string): string
	local def = ItemDefs.get(id)
	return if def then def.name else id
end

-- "+1,000 XP  ·  50 coins  ·  3 x Health Potion"
local function rewardText(reward: Reward): string
	local parts = {}
	if reward.xp > 0 then
		table.insert(parts, `+{Widgets.commas(reward.xp)} XP`)
	end
	if reward.coins > 0 then
		table.insert(parts, `{Widgets.commas(reward.coins)} coins`)
	end
	if reward.item then
		table.insert(parts, `{reward.count or 1} x {itemName(reward.item)}`)
	end
	return table.concat(parts, "  ·  ")
end

local function xpText(xp: number): string?
	return if xp > 0 then `+{Widgets.commas(xp)} XP` else nil
end

local function onQuestNews(kind: string, id: any, reward: any)
	if kind == "accepted" then
		local quest = QuestDefs.get(id)
		if quest then
			Banner.show({
				kicker = if quest.kind == "Story" then "New quest" else "New side quest",
				title = quest.title,
				color = if quest.kind == "Story" then Theme.ACCENT else Theme.SILVER,
				sound = "Notice",
			})
		end
	elseif kind == "ready" then
		local quest = QuestDefs.get(id)
		local npc = if quest then NpcDefs.get(quest.turnIn) else nil
		if npc then
			HudEvents.toast:fire(`Return to {npc.name}`)
			UiSounds.play("Confirm")
		end
	elseif kind == "completed" then
		local quest = QuestDefs.get(id)
		if quest then
			Banner.show({
				kicker = "Quest complete",
				title = quest.title,
				detail = rewardText(reward),
				color = if quest.kind == "Story" then Theme.ACCENT else Theme.SILVER,
				sound = "Reward",
			})
		end
	elseif kind == "jobTaken" then
		UiSounds.play("Confirm")
	elseif kind == "jobDone" then
		local job = DailyJobs.get(id)
		if job then
			Banner.show({
				kicker = "Job done",
				title = job.title,
				detail = rewardText(reward),
				color = Theme.SILVER,
				sound = "Reward",
			})
		end
	elseif kind == "jobsDone" then
		Banner.show({
			kicker = "Quest board",
			title = "All three jobs done",
			detail = rewardText(id),
			sound = "Reward",
		})
	end
end

local function onDiscovery(kind: string, what: any, xp: any)
	if kind == "place" then
		local landmark = Landmarks.get(what)
		if landmark then
			Banner.show({
				kicker = "Discovered",
				title = landmark.name,
				detail = xpText(xp),
				color = Theme.SILVER,
				sound = "Notice",
			})
		end
	elseif kind == "region" then
		Banner.show({
			kicker = "Region explored",
			title = "Every place found",
			detail = xpText(what),
			sound = "Reward",
		})
	elseif kind == "logged" then
		local name = if #what == 1 then itemName(what[1]) else `{#what} new entries`
		HudEvents.toast:fire(`Collection log: {name}`)
	elseif kind == "page" then
		for _, page in CollectionLog.PAGES do
			if page.id == what then
				Banner.show({
					kicker = "Collection complete",
					title = page.name,
					detail = xpText(xp),
					sound = "Reward",
				})
			end
		end
	end
end

function QuestController.start()
	QuestState.happened:connect(onQuestNews)
	Discoveries.happened:connect(onDiscovery)
	QuestTracker.start()
	Waypoint.start()
	PlaceMarkers.start()
	Discoveries.start()
	QuestState.start()
	NpcMarks.start()
end

return QuestController
