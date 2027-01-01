--!strict
-- The Quests window (J): everything there is to do.
--
--   left    the story so far, the side quests you've taken or could take,
--           and today's jobs from the quest board: all of them, or one kind
--           (the tabs above the list)
--   right   the chosen one: what it's about, what's left, what it pays, and
--           TRACK, which points the marker at it

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local Activities = require(ReplicatedStorage.Shared.Progression.Activities)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local Device = require(script.Parent.Parent.Device)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local Popup = require(script.Parent.Parent.Popup)
local QuestState = require(script.Parent.Parent.QuestState)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

type Quest = QuestDefs.Quest
type Job = DailyJobs.Job

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

-- One row on the left.
type Item = {
	id: string,
	title: string,
	status: string, -- on the right of the row
	color: Color3, -- of the stud
	dim: boolean, -- finished
	quest: Quest?,
	job: Job?,
}

type Group = { title: string, items: { Item } }

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 980
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 640
local GAP = if PHONE then 8 else 14
local LIST_WIDTH = if PHONE then 320 else 340
local ROW = if PHONE then 44 else 42
-- The chosen quest, from the top: its title, its story, what to do.
local TITLE_TOP = 20
local SUMMARY_TOP = if PHONE then 50 else 66
local GOALS_TOP = if PHONE then 114 else 142
local GOAL_ROW = if PHONE then 30 else 32
local GOAL_GAP = if PHONE then 6 else 8
local TRACK = if PHONE then Vector2.new(120, 46) else Vector2.new(170, 42)

-- The tabs above the list and the group each one shows (nil = all of them).
local TABS: { { label: string, group: number? } } = {
	{ label = "All", group = nil },
	{ label = "Story", group = 1 },
	{ label = "Side", group = 2 },
	{ label = "Daily", group = 3 },
}

local player = Players.LocalPlayer

local Quests = {}

local function npcName(id: string): string
	local npc = NpcDefs.get(id)
	return if npc then npc.name else id
end

local function charLevel(): number
	local level = player:GetAttribute("CharLevel")
	return if typeof(level) == "number" then level else 0
end

local function questItem(quest: Quest): Item
	local quests = QuestState.data()
	local tracked = QuestLogic.tracked(quests) == quest
	local item: Item = {
		id = quest.id,
		title = quest.title,
		status = "",
		color = if tracked then Theme.ACCENT else Theme.MUTED,
		dim = false,
		quest = quest,
		job = nil,
	}
	if quests.done[quest.id] then
		item.status = "Done"
		item.dim = true
	elseif not QuestLogic.isActive(quests, quest) then
		item.status = npcName(quest.giver)
	elseif QuestLogic.isReady(quests, quest) then
		item.status = "Ready"
	else
		local done, all = 0, 0
		for _, line in QuestLogic.lines(quests, quest) do
			done += if line.done then 1 else 0
			all += 1
		end
		item.status = `{done} / {all}`
	end
	return item
end

local function jobItem(job: Job): Item
	local quests = QuestState.data()
	local have = quests.jobs[job.id]
	local feature: Types.Feature = "DailyQuests"
	local opens = Config.UNLOCK_LEVELS[feature]
	return {
		id = job.id,
		title = job.title,
		status = if quests.jobsDone[job.id]
			then "Done"
			elseif have then `{have} / {job.count}`
			elseif charLevel() < opens then `Lv {opens}`
			else "Quest board",
		color = if have then Theme.TITLE else Theme.MUTED,
		dim = quests.jobsDone[job.id] == true,
		quest = nil,
		job = job,
	}
end

-- In the order TABS counts them.
local function groups(): { Group }
	local quests = QuestState.data()
	local story: { Item }, side: { Item }, finished: { Item }, jobs: { Item } = {}, {}, {}, {}
	local current = QuestLogic.story(quests)
	for _, quest in QuestDefs.LIST do
		if quest.kind == "Story" then
			-- What comes next in the story stays a surprise.
			if quest == current or quests.done[quest.id] then
				table.insert(story, 1, questItem(quest))
			end
		elseif quests.done[quest.id] then
			table.insert(finished, questItem(quest))
		elseif QuestLogic.isActive(quests, quest) then
			table.insert(side, 1, questItem(quest))
		elseif QuestLogic.isOpen(quests, quest) then
			table.insert(side, questItem(quest))
		end
	end
	for _, item in finished do
		table.insert(side, item)
	end
	for _, job in QuestState.jobsToday() do
		table.insert(jobs, jobItem(job))
	end
	return {
		{ title = "Story", items = story },
		{ title = "Side quests", items = side },
		{ title = "Today's jobs", items = jobs },
	}
end

function Quests.build(parent: Instance, close: () -> ()): View
	local root = Widgets.make("Frame", {
		Name = "Quests",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})
	WindowParts.titleBar(root, WIDTH, "Quests", "Quests", close)

	local top = WindowParts.HEADER_HEIGHT + GAP
	local bodyHeight = HEIGHT - top

	-- The list ------------------------------------------------------------------
	local listBox, listContent = Widgets.panel(root, "List")
	listBox.Position = UDim2.fromOffset(0, top)
	listBox.Size = UDim2.fromOffset(LIST_WIDTH, bodyHeight)
	local list = WindowParts.scroll(listContent)
	list.Position += UDim2.fromOffset(0, WindowParts.CHIP_HEIGHT + 14)
	list.Size -= UDim2.fromOffset(0, WindowParts.CHIP_HEIGHT + 14)
	Widgets.list(list, Enum.FillDirection.Vertical, 6)

	-- The chosen one -------------------------------------------------------------
	local detailBox, detail = Widgets.panel(root, "Detail", true)
	detailBox.Position = UDim2.fromOffset(LIST_WIDTH + GAP, top)
	detailBox.Size = UDim2.fromOffset(WIDTH - LIST_WIDTH - GAP, bodyHeight)
	Widgets.padding(detail, if PHONE then 20 else 28, if PHONE then 14 else 24)

	local kicker = Widgets.label(detail, "", 14, Theme.MUTED, Theme.FONT_BOLD)
	local title = Widgets.label(detail, "", if PHONE then 22 else 28, Theme.TITLE, Theme.FONT_TITLE)
	title.Position = UDim2.fromOffset(0, TITLE_TOP)
	title.Size = UDim2.new(1, 0, 0, if PHONE then 26 else 36)
	local summary = Widgets.label(detail, "", 17, Theme.TEXT)
	summary.Position = UDim2.fromOffset(0, SUMMARY_TOP)
	summary.Size = UDim2.new(1, 0, 0, if PHONE then 58 else 66)
	summary.TextWrapped = true
	summary.TextYAlignment = Enum.TextYAlignment.Top

	local goals = Widgets.make("Frame", {
		Name = "Goals",
		Position = UDim2.fromOffset(0, GOALS_TOP),
		Size = UDim2.new(1, 0, 0, 210),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	Widgets.list(goals, Enum.FillDirection.Vertical, GOAL_GAP)
	Widgets.titleRule(goals, "Objectives", 0)

	local pay = Widgets.make("Frame", {
		Name = "Rewards",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -56),
		Size = UDim2.new(1, 0, 0, 100),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	if PHONE then
		-- Beside the Track button instead of over it.
		pay.Position = UDim2.fromScale(0, 1)
		pay.Size = UDim2.new(1, -(TRACK.X + 10), 0, 80)
	end
	Widgets.titleRule(pay, "Rewards")
	local payRow = Widgets.make("Frame", {
		Name = "Row",
		Position = UDim2.fromOffset(0, if PHONE then 30 else 34),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundTransparency = 1,
		Parent = pay,
	})
	Widgets.list(payRow, Enum.FillDirection.Horizontal, 10)

	local track = Popup.button(detail, "Track", true)
	track.AnchorPoint = Vector2.new(1, 1)
	track.Position = UDim2.fromScale(1, 1)
	track.Size = UDim2.fromOffset(TRACK.X, TRACK.Y)

	local chosen: string? = nil
	local only: number? = nil -- the group the tab picks
	local refresh: () -> ()

	local function addGoal(order: number, line: QuestLogic.Line)
		local row = WindowParts.row(goals, GOAL_ROW, order)
		local stud = Widgets.diamond(row, 7, if line.done then Theme.GOOD else Theme.MUTED)
		stud.AnchorPoint = Vector2.new(0.5, 0.5)
		stud.Position = UDim2.new(0, 16, 0.5, 0)
		local color = if line.done then Theme.DIM else Theme.TEXT
		local text = Widgets.label(row, line.text, 15, color, Theme.FONT_BOLD)
		text.Position = UDim2.fromOffset(32, 0)
		text.Size = UDim2.new(1, -120, 1, 0)
		local count = Widgets.label(row, `{line.have} / {line.need}`, 15, color, Theme.FONT_BOLD)
		count.AnchorPoint = Vector2.new(1, 0)
		count.Position = UDim2.new(1, -14, 0, 0)
		count.Size = UDim2.new(0, 80, 1, 0)
		count.TextXAlignment = Enum.TextXAlignment.Right
	end

	-- A reward tile: an amount beside a small picture (XP has a word).
	local function addPay(order: number, text: string, picture: ((Frame) -> ())?)
		local tile = Widgets.make("Frame", {
			Name = "Reward",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 50),
			BackgroundColor3 = Theme.ROW,
			LayoutOrder = order,
			Parent = payRow,
		})
		Widgets.corner(tile, 4)
		Widgets.stroke(tile, Theme.ROW_EDGE, 1, 0)
		Widgets.padding(tile, 14, 0)
		Widgets.list(tile, Enum.FillDirection.Horizontal, 9, nil, Enum.VerticalAlignment.Center)
		if picture then
			picture(tile)
		end
		local label = Widgets.label(tile, text, 17, Theme.TITLE, Theme.FONT_BOLD)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 24)
		label.LayoutOrder = 2
	end

	local function clear(frame: Frame, class: string)
		for _, child in frame:GetChildren() do
			if child:IsA(class) and child.Name ~= "Title" then
				child:Destroy()
			end
		end
	end

	local function showPay(xp: number, coins: number, item: { id: string, count: number }?)
		clear(payRow, "Frame")
		addPay(1, `{Widgets.commas(xp)} XP`)
		addPay(2, Widgets.commas(coins), function(tile)
			WindowParts.coin(tile, 18).LayoutOrder = 1
		end)
		local def = if item then ItemDefs.get(item.id) else nil
		if item and def then
			addPay(3, `{item.count} x {def.name}`, function(tile)
				local viewport = Widgets.make("ViewportFrame", {
					Name = "Icon",
					Size = UDim2.fromOffset(38, 38),
					BackgroundTransparency = 1,
					Ambient = Color3.fromRGB(170, 160, 150),
					LightColor = Color3.fromRGB(255, 244, 228),
					LayoutOrder = 1,
					Parent = tile,
				})
				ItemIcon.item(viewport, def)
			end)
		end
	end

	local function showDetail(item: Item)
		local quests = QuestState.data()
		title.Text = item.title
		clear(goals, "Frame")
		local quest, job = item.quest, item.job
		if quest then
			local done = quests.done[quest.id] == true
			kicker.Text = if done
				then "DONE"
				elseif
					QuestLogic.isReady(quests, quest)
				then `RETURN TO {npcName(quest.turnIn):upper()}`
				elseif QuestLogic.isActive(quests, quest) then (if quest.kind == "Story"
					then "STORY"
					else "SIDE QUEST")
				else `SPEAK WITH {npcName(quest.giver):upper()}`
			summary.Text = quest.summary
			for index, line in QuestLogic.lines(quests, quest) do
				if done then
					line.have, line.done = line.need, true
				end
				addGoal(index, line)
			end
			local activity: Activities.ActivityName = if quest.kind == "Side"
				then "SideQuest"
				elseif quest.finale then "StoryFinale"
				else "StoryQuest"
			local xp = CharLevel.rewardXp(Activities.baseFor(activity), quest.level)
				* CharLevel.outlevelMultiplier(charLevel(), quest.level)
			showPay(xp, quest.coins, quest.item)
			local following = QuestLogic.tracked(quests) == quest
			track.Visible = not done
			track.Text = if following then "TRACKED" else "TRACK"
			track.BackgroundColor3 = if following then Theme.ROW else Theme.ACCENT
			track.Active = not following
		elseif job then
			kicker.Text = `POSTED BY {job.from:upper()}`
			summary.Text = job.text
			local have = quests.jobs[job.id] or 0
			addGoal(1, {
				text = job.line,
				have = have,
				need = job.count,
				done = quests.jobsDone[job.id] == true,
			})
			showPay(
				CharLevel.rewardXp(Activities.baseFor("DailyQuest"), charLevel()),
				job.coins,
				nil
			)
			track.Visible = false
		end
	end

	local function addRow(item: Item, order: number)
		local on = item.id == chosen
		local row = Widgets.make("TextButton", {
			Name = item.id,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundColor3 = if on then Theme.SLOT_HOVER else Theme.ROW,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = order,
			Parent = list,
		})
		Widgets.corner(row, 4)
		local edge = Widgets.stroke(row, if on then Theme.SILVER else Theme.ROW_EDGE, 1, 0)
		local stud = Widgets.diamond(row, 7, if item.dim then Theme.DIM else item.color)
		stud.AnchorPoint = Vector2.new(0.5, 0.5)
		stud.Position = UDim2.new(0, 16, 0.5, 0)
		local name = Widgets.label(
			row,
			item.title,
			15,
			if item.dim then Theme.DIM else Theme.TEXT,
			Theme.FONT_BOLD
		)
		name.Position = UDim2.fromOffset(32, 0)
		name.Size = UDim2.new(1, -124, 1, 0)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local status = Widgets.label(
			row,
			item.status,
			13,
			if item.status == "Ready" then Theme.GOOD else Theme.DIM,
			Theme.FONT_BOLD
		)
		status.AnchorPoint = Vector2.new(1, 0)
		status.Position = UDim2.new(1, -12, 0, 0)
		status.Size = UDim2.new(0, 84, 1, 0)
		status.TextXAlignment = Enum.TextXAlignment.Right
		row.MouseEnter:Connect(function()
			edge.Color = Theme.SILVER
		end)
		row.MouseLeave:Connect(function()
			edge.Color = if on then Theme.SILVER else Theme.ROW_EDGE
		end)
		row.Activated:Connect(function()
			chosen = item.id
			refresh()
		end)
	end

	refresh = function()
		local shown = groups()
		if only then
			shown = { shown[only] }
		end
		local picked: Item? = nil
		local first: Item? = nil
		local tracked = QuestLogic.tracked(QuestState.data())
		for _, group in shown do
			for _, item in group.items do
				if item.id == chosen then
					picked = item
				end
				if first == nil or (tracked and item.id == tracked.id) then
					first = item
				end
			end
		end
		local item = picked or first
		chosen = if item then item.id else nil

		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local order = 0
		for index, group in shown do
			if #group.items > 0 then
				order += 1
				if index > 1 then
					Widgets.make("Frame", {
						Name = "Gap",
						Size = UDim2.new(1, 0, 0, 6),
						BackgroundTransparency = 1,
						LayoutOrder = order,
						Parent = list,
					})
					order += 1
				end
				if only == nil then
					Widgets.titleRule(list, group.title, order)
				end
				for _, entry in group.items do
					order += 1
					addRow(entry, order)
				end
			end
		end
		if item then
			showDetail(item)
		end
	end

	local labels = {}
	for index, tab in TABS do
		labels[index] = tab.label
	end
	local tabs = WindowParts.chips(listContent, labels, function(index)
		only = TABS[index].group
		list.CanvasPosition = Vector2.zero
		refresh()
	end, true)
	tabs.Position = UDim2.fromOffset(15, 14)
	tabs.Size = UDim2.new(1, -30, 0, WindowParts.CHIP_HEIGHT)

	track.Activated:Connect(function()
		local id = chosen
		if id and QuestDefs.get(id) then
			QuestState.track(id)
			UiSounds.play("Confirm")
		end
	end)
	QuestState.changed:connect(function()
		if root.Visible then
			refresh()
		end
	end)

	return {
		root = root,
		refresh = refresh,
		closed = function()
			chosen = nil
		end,
	}
end

return Quests
