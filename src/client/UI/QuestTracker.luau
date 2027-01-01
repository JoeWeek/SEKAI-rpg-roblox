--!strict
-- QuestTracker: the short list at the top right of the screen: the quest
-- you're following, the others you're on, and today's jobs you took.
--
--   QuestTracker.start()   builds it and keeps it up to date (QuestState)
--   QuestTracker.area()    where it is on the screen, or nil if it's empty
--
-- Hidden while a window is open or you're talking to someone. The dungeon's
-- own place doesn't have it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local Device = require(script.Parent.Device)
local HudEvents = require(script.Parent.HudEvents)
local QuestState = require(script.Parent.QuestState)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

type Entry = {
	key: string,
	title: string,
	main: boolean, -- the one the marker follows
	lines: { QuestLogic.Line },
}

local WIDTH = if Device.PHONE then 250 else 280
local MOST_ENTRIES = if Device.PHONE then 2 else 4 -- (a phone's Run button is under it)
local BULLET = 5

local player = Players.LocalPlayer

local QuestTracker = {}

local gui: ScreenGui
local list: Frame
-- "quest/line" -> how far it was, to flash the ones that moved.
local shown: { [string]: number } = {}

local function npcName(id: string): string
	local npc = NpcDefs.get(id)
	return if npc then npc.name else id
end

local function questEntry(quest: QuestDefs.Quest, main: boolean): Entry
	local quests = QuestState.data()
	local lines: { QuestLogic.Line }
	if not QuestLogic.isActive(quests, quest) then
		lines = { { text = `Speak with {npcName(quest.giver)}`, have = 0, need = 1, done = false } }
	elseif QuestLogic.isReady(quests, quest) then
		lines = { { text = `Return to {npcName(quest.turnIn)}`, have = 0, need = 1, done = false } }
	else
		lines = QuestLogic.lines(quests, quest)
	end
	return { key = quest.id, title = quest.title, main = main, lines = lines }
end

local function entries(): { Entry }
	local quests = QuestState.data()
	local result: { Entry } = {}
	local followed = QuestLogic.tracked(quests)
	if followed then
		table.insert(result, questEntry(followed, true))
	end
	for _, quest in QuestDefs.LIST do
		if quest ~= followed and QuestLogic.isActive(quests, quest) then
			table.insert(result, questEntry(quest, false))
		end
	end
	for _, job in QuestState.jobsToday() do
		local have = quests.jobs[job.id]
		if have and not quests.jobsDone[job.id] and quests.jobDay == DailyJobs.today() then
			table.insert(result, {
				key = job.id,
				title = job.title,
				main = false,
				lines = { { text = job.line, have = have, need = job.count, done = false } },
			})
		end
	end
	while #result > MOST_ENTRIES do
		table.remove(result)
	end
	return result
end

local function buildLine(parent: Frame, entry: Entry, index: number)
	local line = entry.lines[index]
	local row = Widgets.make("Frame", {
		Name = `Line{index}`,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		LayoutOrder = index + 1,
		Parent = parent,
	})
	local bullet = Widgets.make("Frame", {
		Name = "Bullet",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(4, 9),
		Size = UDim2.fromOffset(BULLET, BULLET),
		BackgroundColor3 = if line.done then Theme.GOOD else Theme.MUTED,
		BorderSizePixel = 0,
		Parent = row,
	})
	Widgets.corner(bullet, 3)
	local color = if line.done then Theme.DIM else Theme.TEXT
	local count = line.need > 1
	local text = Widgets.label(row, line.text, 15, color)
	text.Position = UDim2.fromOffset(17, 0)
	text.Size = UDim2.new(1, if count then -75 else -17, 0, 18)
	text.AutomaticSize = Enum.AutomaticSize.Y
	text.TextWrapped = true
	text.TextStrokeTransparency = 0.65
	if count then
		local number = Widgets.label(row, `{line.have} / {line.need}`, 15, color, Theme.FONT_BOLD)
		number.AnchorPoint = Vector2.new(1, 0)
		number.Position = UDim2.fromScale(1, 0)
		number.Size = UDim2.fromOffset(56, 18)
		number.TextXAlignment = Enum.TextXAlignment.Right
		number.TextStrokeTransparency = 0.65
		local key = `{entry.key}/{index}`
		local before = shown[key]
		if before and line.have > before then
			-- It just moved: flash, then settle.
			number.TextColor3 = Theme.GOOD
			text.TextColor3 = Theme.TITLE
			local settle = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(number, settle, { TextColor3 = color }):Play()
			TweenService:Create(text, settle, { TextColor3 = color }):Play()
		end
		shown[key] = line.have
	end
end

local function buildEntry(entry: Entry, order: number)
	local box = Widgets.make("Frame", {
		Name = entry.key,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromOffset(WIDTH, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = list,
	})
	-- Dark behind the text, fading out towards the world.
	Widgets.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.62),
			NumberSequenceKeypoint.new(1, 0.5),
		}),
		Parent = box,
	})
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 9),
		Parent = box,
	})
	Widgets.list(box, Enum.FillDirection.Vertical, 4)
	local head = Widgets.make("Frame", {
		Name = "Head",
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = box,
	})
	local stud = Widgets.diamond(head, 7, if entry.main then Theme.ACCENT else Theme.DIM)
	stud.AnchorPoint = Vector2.new(0.5, 0.5)
	stud.Position = UDim2.new(0, 4, 0.5, 0)
	local title = Widgets.label(
		head,
		entry.title,
		if entry.main then 17 else 15,
		if entry.main then Theme.TITLE else Theme.MUTED,
		Theme.FONT_TITLE
	)
	title.Position = UDim2.fromOffset(17, 0)
	title.Size = UDim2.new(1, -17, 1, 0)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextStrokeTransparency = 0.6
	for index in entry.lines do
		buildLine(box, entry, index)
	end
end

local function refresh()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for order, entry in entries() do
		buildEntry(entry, order)
	end
end

local function showOrHide()
	gui.Enabled = player:GetAttribute("DataLoaded") == true and HudEvents.openWindow == nil
end

-- Its corner and size on the whole screen (the top bar included), so other
-- things can keep clear of it. Nil while there's nothing in it.
function QuestTracker.area(): (Vector2?, Vector2)
	local size = if gui and gui.Enabled then list.AbsoluteSize else Vector2.zero
	if size.Y < 1 then
		return nil, size
	end
	return list.AbsolutePosition + GuiService:GetGuiInset(), size
end

function QuestTracker.start()
	if Places.isDungeon() then
		return
	end
	gui = Widgets.make("ScreenGui", {
		Name = "SekaiQuestTracker",
		ResetOnSpawn = false,
		DisplayOrder = 2,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	list = Widgets.make("Frame", {
		Name = "Quests",
		AnchorPoint = Vector2.new(1, 0),
		Position = if Device.PHONE then UDim2.new(1, -4, 0, 4) else UDim2.new(1, -16, 0, 12),
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromOffset(WIDTH, 0),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(list, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	Widgets.list(list, Enum.FillDirection.Vertical, 8)
	gui.Parent = player:WaitForChild("PlayerGui")

	QuestState.changed:connect(refresh)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(showOrHide)
	HudEvents.windowChanged:connect(showOrHide)
	refresh()
	showOrHide()
end

return QuestTracker
