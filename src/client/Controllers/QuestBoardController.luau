--!strict
-- QuestBoardController: the quest board up close.
--
-- Reading the board (its "Read notices" prompt; the server sends
-- QuestBoardEvent "open") shows a corkboard window with the notes pinned on
-- it, a little crooked, like on the real board. Hover a note and it lifts;
-- click it and it opens as a sheet of parchment you can read, with a
-- "Back to the board" button. G, Backspace or walking away closes it.
--
-- No quests yet: the notes come from Shared/Quests/BoardNotes (placeholder
-- text).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoardNotes = require(ReplicatedStorage.Shared.Quests.BoardNotes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Popup", "Theme", "Widgets", "UiSounds" } do
	uiFolder:WaitForChild(name)
end
local Popup = require(script.Parent.Parent.UI.Popup)
local Theme = require(script.Parent.Parent.UI.Theme)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local make = Widgets.make

local WIDTH, HEIGHT = 780, 560
local COLUMNS = 4
local PAPER = Vector2.new(150, 128)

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

local QuestBoardController = {}

local popup: Popup.Popup
local boardView: Frame
local reader: Frame
local readerTitle: TextLabel
local readerText: TextLabel
local readerFrom: TextLabel
local sheet: Frame

local function parchment(parent: Instance, name: string, size: UDim2): Frame
	local frame = make("Frame", {
		Name = name,
		Size = size,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = parent,
	})
	Widgets.corner(frame, 2)
	Widgets.gradient(frame, PARCHMENT_TOP, PARCHMENT_BOTTOM)
	Widgets.stroke(frame, INK_SOFT, 1, 0.55)
	-- a soft shadow under the paper
	local shadow = make("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 4, 0.5, 6),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = frame,
	})
	Widgets.corner(shadow, 3)
	return frame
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

local function openNote(note: BoardNotes.Note)
	readerTitle.Text = note.title
	readerText.Text = note.text
	readerFrom.Text = "- " .. note.from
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
	reader.Visible = false
	boardView.Visible = true
	Sfx.play("PaperTurn")
end

local function buildPaper(parent: Instance, note: BoardNotes.Note, index: number, random: Random)
	local column = (index - 1) % COLUMNS
	local row = math.floor((index - 1) / COLUMNS)
	local holder = make("TextButton", {
		Name = note.id,
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- spread over the cork in rows, a little out of line
		Position = UDim2.new(
			(column + 0.5) / COLUMNS,
			random:NextInteger(-14, 14),
			0.27 + row * 0.44,
			random:NextInteger(-12, 12)
		),
		Size = UDim2.fromOffset(PAPER.X, PAPER.Y),
		Rotation = random:NextNumber(-6, 6),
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
	for line = 0, 2 do
		make("Frame", {
			Name = "Line",
			Position = UDim2.fromOffset(16, 72 + line * 12),
			Size = UDim2.new(1 - line * 0.18, -32, 0, 2),
			BackgroundColor3 = INK_SOFT,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = paper,
		})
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
	local cork = make("Frame", {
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
	local random = Random.new(7)
	for index, note in BoardNotes do
		buildPaper(cork, note, index, random)
	end
	local footer = Widgets.label(
		boardView,
		"No quests posted yet. Click a notice to read it.",
		13,
		Theme.MUTED,
		INK_ITALIC
	)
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
	sheet = parchment(reader, "Sheet", UDim2.fromOffset(440, 360))
	sheet.AnchorPoint = Vector2.new(0.5, 0)
	sheet.Position = UDim2.new(0.5, 0, 0, 22)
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
		Size = UDim2.new(1, -60, 1, -150),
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
		Position = UDim2.new(1, -30, 1, -24),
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
	local back = Popup.button(reader, "Back to the board")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -18)
	back.Size = UDim2.fromOffset(220, 40)
	back.Activated:Connect(backToBoard)

	popup.onClosed = backToBoard
end

local function onEvent(kind: string, ...: any)
	if kind == "open" then
		local board = ...
		if typeof(board) ~= "Instance" or not board:IsA("BasePart") then
			return
		end
		backToBoard()
		popup.open(board)
	end
end

function QuestBoardController.start()
	build()
	Remotes.get("QuestBoardEvent").OnClientEvent:Connect(onEvent)
end

return QuestBoardController
