--!strict
-- QuestBoardController: the quest board up close.
--
-- Reading the board (its "Read notices" prompt; the server sends
-- QuestBoardEvent "open") shows a corkboard window with notes pinned on it,
-- a little crooked, like on the real board: today's three jobs along the
-- top (they pay by themselves when they're done, and change at 00:00 UTC),
-- and villagers looking for help below. Hover a note and it lifts; click it
-- and it opens as a sheet of parchment, where you take the job or follow
-- the villager. G, Backspace or walking away closes it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local Activities = require(ReplicatedStorage.Shared.Progression.Activities)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Device", "Popup", "QuestState", "Theme", "Widgets", "UiSounds" } do
	uiFolder:WaitForChild(name)
end
local Device = require(script.Parent.Parent.UI.Device)
local Popup = require(script.Parent.Parent.UI.Popup)
local QuestState = require(script.Parent.Parent.UI.QuestState)
local Theme = require(script.Parent.Parent.UI.Theme)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local make = Widgets.make

local PHONE = Device.PHONE
local WIDTH, HEIGHT = 780, 560
local SHEET = if PHONE then Vector2.new(600, 316) else Vector2.new(440, 360)
local JOB_PAPER = Vector2.new(196, 150)
local PAPER = Vector2.new(150, 122)
local BUTTON_BOTTOM = if PHONE then -14 else -18
local MOST_NOTICES = 4 -- villagers' notes at a time
local FEATURE: Types.Feature = "DailyQuests"

local CORK_TOP = Color3.fromRGB(104, 80, 56)
local CORK_BOTTOM = Color3.fromRGB(78, 58, 40)
local FRAME_WOOD = Color3.fromRGB(58, 42, 30)
local PARCHMENT_TOP = Color3.fromRGB(226, 214, 186)
local PARCHMENT_BOTTOM = Color3.fromRGB(200, 184, 150)
local INK = Color3.fromRGB(52, 38, 28)
local INK_SOFT = Color3.fromRGB(98, 78, 60)
local PIN = Color3.fromRGB(150, 44, 40)

local INK_FONT = Font.fromEnum(Enum.Font.Merriweather)
local INK_BOLD = Font.new(INK_FONT.Family, Enum.FontWeight.Bold)
local INK_ITALIC = Font.new(INK_FONT.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

-- A note on the board.
type Note = {
	id: string,
	title: string,
	text: string,
	from: string,
	pay: string,
	-- What its button does, read again whenever something changes.
	action: () -> (string, (() -> ())?), -- the button's text; nil = greyed out
	stamp: () -> string?, -- "Taken", "Done"
}

local player = Players.LocalPlayer

local QuestBoardController = {}

local popup: Popup.Popup
local boardView: Frame
local reader: Frame
local readerTitle: TextLabel
local readerText: TextLabel
local readerFrom: TextLabel
local readerPay: TextLabel
local sheet: Frame
local cork: Frame
local footer: TextLabel
local takeButton: TextButton
local reading: Note? = nil
local onTake: (() -> ())? = nil

-- A sheet of paper with a soft shadow under it. The shadow has to lie beside the
-- paper, not in it: a frame's children always draw on top of the frame.
local function parchment(parent: Instance, name: string, size: UDim2): Frame
	local sheetFrame = make("Frame", {
		Name = name,
		Size = size,
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local shadow = make("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(4, 6),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = sheetFrame,
	})
	Widgets.corner(shadow, 3)
	local paper = make("Frame", {
		Name = "Paper",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = sheetFrame,
	})
	Widgets.corner(paper, 2)
	Widgets.gradient(paper, PARCHMENT_TOP, PARCHMENT_BOTTOM)
	Widgets.stroke(paper, INK_SOFT, 1, 0.55)
	return sheetFrame
end

local function pin(parent: Instance)
	local head = make("Frame", {
		Name = "Pin",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 9),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = PIN,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = parent,
	})
	Widgets.corner(head, 7)
	Widgets.stroke(head, Color3.new(0, 0, 0), 1, 0.5)
	local shine = make("Frame", {
		Name = "Shine",
		Position = UDim2.fromOffset(3, 2),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = head,
	})
	Widgets.corner(shine, 2)
end

local function charLevel(): number
	local level = player:GetAttribute("CharLevel")
	return if typeof(level) == "number" then level else 0
end

-- What a note pays: as the server works it out, so less for quests far below
-- the player's level.
local function payText(activity: Activities.ActivityName, level: number, coins: number): string
	local xp = CharLevel.rewardXp(Activities.baseFor(activity), level)
		* CharLevel.outlevelMultiplier(charLevel(), level)
	return `{Widgets.commas(xp)} XP, {Widgets.commas(coins)} coins`
end

-- Puts the open note's button in step with where things are now.
local function refreshReader()
	local note = reading
	if note == nil then
		return
	end
	local text, action = note.action()
	takeButton.Text = text:upper()
	takeButton.BackgroundColor3 = if action then Theme.ACCENT else Theme.ROW
	takeButton.TextColor3 = if action then Theme.TITLE else Theme.DIM
	onTake = action
end

local function openNote(note: Note)
	reading = note
	readerTitle.Text = note.title
	readerText.Text = note.text
	readerFrom.Text = "- " .. note.from
	readerPay.Text = note.pay
	refreshReader()
	boardView.Visible = false
	reader.Visible = true
	sheet.Rotation = -2
	local scale = sheet:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 0.9
		TweenService:Create(scale, Theme.POP, { Scale = 1 }):Play()
	end
	TweenService:Create(sheet, Theme.SMOOTH, { Rotation = -0.8 }):Play()
	Sfx.play("PaperUnroll")
end

local function backToBoard()
	reading = nil
	onTake = nil
	reader.Visible = false
	boardView.Visible = true
	Sfx.play("PaperTurn")
end

-- Pins a note at `at` (0..1 of the cork), a little out of line.
local function buildPaper(parent: Instance, note: Note, at: Vector2, size: Vector2, random: Random)
	local holder = make("TextButton", {
		Name = note.id,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(at.X, random:NextInteger(-10, 10), at.Y, random:NextInteger(-7, 7)),
		Size = UDim2.fromOffset(size.X, size.Y),
		Rotation = random:NextNumber(-5, 5),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = parent,
	})
	local scale = make("UIScale", { Parent = holder })
	local paper = parchment(holder, "Paper", UDim2.fromScale(1, 1))
	pin(paper)
	local title = make("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(10, 22),
		Size = UDim2.new(1, -20, 0, 44),
		BackgroundTransparency = 1,
		Text = note.title,
		TextColor3 = INK,
		TextSize = 16,
		TextWrapped = true,
		FontFace = INK_BOLD,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 3,
		Parent = paper,
	})
	title.TextXAlignment = Enum.TextXAlignment.Center
	-- a few ink lines standing in for the writing
	for line = 0, (if size.Y > 140 then 2 else 1) do
		make("Frame", {
			Name = "Line",
			Position = UDim2.fromOffset(16, 72 + line * 11),
			Size = UDim2.new(1 - line * 0.18, -32, 0, 2),
			BackgroundColor3 = INK_SOFT,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = paper,
		})
	end
	local pay = make("TextLabel", {
		Name = "Pay",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -8),
		Size = UDim2.new(1, -16, 0, 18),
		BackgroundTransparency = 1,
		Text = note.pay,
		TextColor3 = INK_SOFT,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		FontFace = INK_BOLD,
		ZIndex = 3,
		Parent = paper,
	})
	local stamp = note.stamp()
	if stamp then
		pay.Text = stamp:upper()
		pay.TextColor3 = PIN
		title.TextTransparency = 0.35
	end
	local rest = holder.Rotation
	holder.MouseEnter:Connect(function()
		UiSounds.play("Hover")
		TweenService:Create(scale, Theme.FAST, { Scale = 1.07 }):Play()
		TweenService:Create(holder, Theme.FAST, { Rotation = rest * 0.3 }):Play()
		holder.ZIndex = 5
	end)
	holder.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.FAST, { Scale = 1 }):Play()
		TweenService:Create(holder, Theme.FAST, { Rotation = rest }):Play()
		holder.ZIndex = 1
	end)
	holder.Activated:Connect(function()
		openNote(note)
	end)
end

local function jobNotes(): { Note }
	local notes = {}
	for _, job in QuestState.jobsToday() do
		table.insert(
			notes,
			{
				id = job.id,
				title = job.title,
				text = job.text,
				from = job.from,
				pay = payText("DailyQuest", charLevel(), job.coins),
				action = function(): (string, (() -> ())?)
					local quests = QuestState.data()
					local opens = Config.UNLOCK_LEVELS[FEATURE]
					if quests.jobsDone[job.id] then
						return "Done", nil
					elseif quests.jobs[job.id] then
						return `{quests.jobs[job.id]} / {job.count}`, nil
					elseif charLevel() < opens then
						return `Level {opens}`, nil
					end
					return "Take the job", function()
						QuestState.takeJob(job.id)
					end
				end,
				stamp = function(): string?
					local quests = QuestState.data()
					return if quests.jobsDone[job.id]
						then "Done"
						elseif quests.jobs[job.id] then "Taken"
						else nil
				end,
			} :: Note
		)
	end
	return notes
end

-- Side quests nobody has taken yet: each leads to who posted it.
local function questNotes(): { Note }
	local notes = {}
	for _, quest in QuestDefs.LIST do
		local npc = NpcDefs.get(quest.giver)
		if
			quest.kind == "Side"
			and npc
			and #notes < MOST_NOTICES
			and QuestLogic.isOpen(QuestState.data(), quest)
		then
			table.insert(
				notes,
				{
					id = quest.id,
					title = quest.title,
					text = quest.summary,
					from = `{npc.name}, {npc.title}`,
					pay = payText("SideQuest", quest.level, quest.coins),
					action = function(): (string, (() -> ())?)
						if QuestState.data().tracked == quest.id then
							return "Tracked", nil
						end
						return `Find {npc.name}`,
							function()
								QuestState.track(quest.id)
								UiSounds.play("Confirm")
							end
					end,
					stamp = function(): string?
						return if QuestState.data().tracked == quest.id then "Tracked" else nil
					end,
				} :: Note
			)
		end
	end
	return notes
end

-- Pins up what's there now.
local function pinNotes()
	for _, child in cork:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local random = Random.new(7)
	local jobs = jobNotes()
	for index, note in jobs do
		buildPaper(cork, note, Vector2.new((index - 0.5) / #jobs, 0.29), JOB_PAPER, random)
	end
	local notices = questNotes()
	for index, note in notices do
		buildPaper(cork, note, Vector2.new((index - 0.5) / #notices, 0.76), PAPER, random)
	end
	local left = 86400 - os.time() % 86400
	footer.Text = `New jobs in {left // 3600} h {left % 3600 // 60} min`
end

local function build()
	popup = Popup.new("QuestBoard", Vector2.new(WIDTH, HEIGHT), "Quest Board")
	local body = popup.body

	-- The board: a dark wooden frame around cork.
	boardView = make("Frame", {
		Name = "Board",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.new(1, -32, 1, -32),
		BackgroundColor3 = FRAME_WOOD,
		BorderSizePixel = 0,
		Parent = body,
	})
	Widgets.corner(boardView, 4)
	Widgets.stroke(boardView, Color3.new(0, 0, 0), 2, 0.4)
	cork = make("Frame", {
		Name = "Cork",
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.new(1, -28, 1, -50),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = false,
		Parent = boardView,
	})
	Widgets.gradient(cork, CORK_TOP, CORK_BOTTOM)
	Widgets.stroke(cork, Color3.new(0, 0, 0), 1, 0.5)
	footer = Widgets.label(boardView, "", 13, Theme.MUTED, INK_ITALIC)
	footer.Position = UDim2.new(0, 14, 1, -30)
	footer.Size = UDim2.new(1, -28, 0, 20)
	footer.TextXAlignment = Enum.TextXAlignment.Center

	-- The reading view: one note as a big sheet.
	reader = make("Frame", {
		Name = "Reader",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
	sheet = parchment(reader, "Sheet", UDim2.fromOffset(SHEET.X, SHEET.Y))
	sheet.AnchorPoint = Vector2.new(0.5, 0)
	sheet.Position = UDim2.new(0.5, 0, 0, if PHONE then 16 else 22)
	make("UIScale", { Parent = sheet })
	pin(sheet)
	readerTitle = make("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(30, 34),
		Size = UDim2.new(1, -60, 0, 34),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = INK,
		TextSize = 26,
		FontFace = INK_BOLD,
		ZIndex = 3,
		Parent = sheet,
	})
	make("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(30, 74),
		Size = UDim2.new(1, -60, 0, 1),
		BackgroundColor3 = INK_SOFT,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = sheet,
	})
	readerText = make("TextLabel", {
		Name = "Text",
		Position = UDim2.fromOffset(30, 88),
		Size = UDim2.new(1, -60, 1, -180),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = INK,
		TextSize = 18,
		TextWrapped = true,
		LineHeight = 1.2,
		FontFace = INK_FONT,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 3,
		Parent = sheet,
	})
	readerFrom = make("TextLabel", {
		Name = "From",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -52),
		Size = UDim2.new(1, -60, 0, 24),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = INK_SOFT,
		TextSize = 17,
		FontFace = INK_ITALIC,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 3,
		Parent = sheet,
	})
	readerPay = make("TextLabel", {
		Name = "Pay",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 30, 1, -22),
		Size = UDim2.new(1, -60, 0, 24),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = INK,
		TextSize = 18,
		FontFace = INK_BOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = sheet,
	})
	local back = Popup.button(reader, "Back")
	back.AnchorPoint = Vector2.new(1, 1)
	back.Position = UDim2.new(0.5, -8, 1, BUTTON_BOTTOM)
	back.Size = UDim2.fromOffset(150, 42)
	back.Activated:Connect(backToBoard)
	takeButton = Popup.button(reader, "Take the job", true)
	takeButton.AnchorPoint = Vector2.new(0, 1)
	takeButton.Position = UDim2.new(0.5, 8, 1, BUTTON_BOTTOM)
	takeButton.Size = UDim2.fromOffset(220, 42)
	takeButton.Activated:Connect(function()
		local action = onTake
		if action then
			action()
		else
			UiSounds.play("Error")
		end
	end)

	popup.onClosed = function()
		if reader.Visible then
			backToBoard()
		end
	end
	QuestState.changed:connect(function()
		if popup.isOpen() then
			pinNotes()
			refreshReader()
		end
	end)
end

local function onEvent(kind: string, ...: any)
	if kind == "open" then
		local board = ...
		if typeof(board) ~= "Instance" or not board:IsA("BasePart") then
			return
		end
		pinNotes()
		reading = nil
		onTake = nil
		reader.Visible = false
		boardView.Visible = true
		popup.open(board)
	end
end

function QuestBoardController.start()
	build()
	Remotes.get("QuestBoardEvent").OnClientEvent:Connect(onEvent)
end

return QuestBoardController
