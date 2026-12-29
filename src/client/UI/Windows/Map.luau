--!strict
-- The Map window (M): the region from above, north up.
--
--   * Drag to move it; the wheel, two fingers or + and - to zoom. It opens
--     on you.
--   * You're the arrow. A ruby diamond is the quest you're following,
--     silver ones the others you're on, and "!" / "?" stand on the NPCs who
--     want a word (the same signs as over their heads).
--   * Places show by name once you've found them, as a "?" until then. The
--     list on the right counts them; click a found one to go to it.
--   * The village's buildings are named once you zoom in.
--
-- The picture is Shared/World/Landmarks.IMAGE, drawn from the real terrain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local QuestDefs = require(ReplicatedStorage.Shared.Quests.QuestDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local Device = require(script.Parent.Parent.Device)
local Discoveries = require(script.Parent.Parent.Discoveries)
local QuestState = require(script.Parent.Parent.QuestState)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

local PHONE = Device.PHONE
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 720
local SIDE_WIDTH = if PHONE then 220 else 270
local GAP = if PHONE then 8 else 14
local TOP = WindowParts.HEADER_HEIGHT + GAP
-- The map's box: square, or all the room there is on a phone.
local SHEET = Vector2.new(
	if PHONE then WindowParts.PHONE_SIZE.X - GAP - SIDE_WIDTH else HEIGHT - TOP,
	HEIGHT - TOP
)
local WIDTH = SHEET.X + GAP + SIDE_WIDTH
local FRAME = if PHONE then 6 else 8 -- the edge around the picture
local VIEW = SHEET - Vector2.new(FRAME, FRAME) * 2
local PICTURE = math.max(VIEW.X, VIEW.Y) -- the (square) picture at zoom 1
local ROW = if PHONE then 40 else 34
local ZOOM_BUTTON = if Device.TOUCH then 48 else 38

local ZOOM_MIN, ZOOM_MAX = 1, 5
local ZOOM_START = 2.2
local ZOOM_STEP = 1.3
local NAMES_FROM = 1.9 -- zoom from which the village's buildings show

local GROUND = Color3.fromHex("#23291c") -- behind the picture while it loads

local player = Players.LocalPlayer

local Map = {}

local function rootPosition(): (Vector3?, number)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local look = root.CFrame.LookVector
		return root.Position, math.deg(math.atan2(look.X, -look.Z))
	end
	return nil, 0
end

local function onSheet(spot: Vector2): boolean
	return spot.X >= 0 and spot.X <= 1 and spot.Y >= 0 and spot.Y <= 1
end

function Map.build(parent: Instance, close: () -> ()): View
	local root = Widgets.make("Frame", {
		Name = "Map",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})
	WindowParts.titleBar(root, WIDTH, "Map", "Map", close)

	-- The sheet -------------------------------------------------------------------
	local sheetBox, sheet = Widgets.panel(root, "Sheet")
	sheetBox.Position = UDim2.fromOffset(0, TOP)
	sheetBox.Size = UDim2.fromOffset(SHEET.X, SHEET.Y)
	local window = Widgets.make("Frame", {
		Name = "Window",
		Position = UDim2.fromOffset(FRAME, FRAME),
		Size = UDim2.fromOffset(VIEW.X, VIEW.Y),
		BackgroundColor3 = GROUND,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
		Parent = sheet,
	})
	Widgets.stroke(window, Color3.new(0, 0, 0), 1, 0.3)
	-- Grows with the zoom; everything on it sits at its place in 0..1, so
	-- signs and names keep their size.
	local canvas = Widgets.make("Frame", {
		Name = "Canvas",
		Size = UDim2.fromOffset(PICTURE, PICTURE),
		BackgroundTransparency = 1,
		Parent = window,
	})
	Widgets.make("ImageLabel", {
		Name = "Picture",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Landmarks.IMAGE,
		ScaleType = Enum.ScaleType.Stretch,
		Parent = canvas,
	})
	local signs = Widgets.make("Frame", {
		Name = "Signs",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = canvas,
	})

	local zoom = ZOOM_START
	local centre = Vector2.new(0.5, 0.5) -- the spot in the middle of the window
	local villageNames: { GuiObject } = {}
	local villageName: GuiObject? = nil

	local function place()
		-- Never past the picture's edges.
		local size = PICTURE * zoom
		local half = VIEW / size / 2
		centre = centre:Max(half):Min(Vector2.one - half)
		canvas.Size = UDim2.fromOffset(size, size)
		canvas.Position =
			UDim2.fromOffset(VIEW.X / 2 - centre.X * size, VIEW.Y / 2 - centre.Y * size)
		for _, name in villageNames do
			name.Visible = zoom >= NAMES_FROM
		end
		if villageName then
			villageName.Visible = zoom < NAMES_FROM
		end
	end

	-- Zooms by `factor`, keeping the spot under `at` (0..1 of the window) still.
	local function zoomBy(factor: number, at: Vector2)
		local off = (at - Vector2.new(0.5, 0.5)) * VIEW / PICTURE
		local before = centre + off / zoom
		zoom = math.clamp(zoom * factor, ZOOM_MIN, ZOOM_MAX)
		centre = before - off / zoom
		place()
	end

	-- Things on the map -------------------------------------------------------------
	local function text(at: Vector2, words: string, size: number, color: Color3, drop: number)
		local label = Widgets.label(signs, words, size, color, Theme.FONT_TITLE)
		label.Name = words
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.new(at.X, 0, at.Y, drop)
		label.Size = UDim2.fromOffset(180, size + 4)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextStrokeColor3 = Theme.PANEL_BOTTOM
		label.TextStrokeTransparency = 0.25
		return label
	end
	local function gem(at: Vector2, size: number, fill: Color3, edge: Color3, layer: number): Frame
		local d = Widgets.diamond(signs, size, fill, edge)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(at.X, at.Y)
		d.ZIndex = layer
		return d
	end
	local function sign(at: Vector2, words: string, size: number, color: Color3, layer: number)
		local label = Widgets.label(signs, words, size, color, Theme.FONT_TITLE)
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(at.X, at.Y)
		label.Size = UDim2.fromOffset(size + 6, size + 6)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.ZIndex = layer
		return label
	end

	-- You: a dark coin with an arrow, on top of everything.
	local you = Widgets.make("Frame", {
		Name = "You",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Theme.PANEL_BOTTOM,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		ZIndex = 9,
		Parent = canvas,
	})
	Widgets.corner(you, 13)
	Widgets.stroke(you, Theme.TITLE, 1.5, 0)
	local arrow, turnArrow = Widgets.arrow(you, 13, Theme.TITLE)
	arrow.ZIndex = 10

	local function drawSigns()
		signs:ClearAllChildren()
		table.clear(villageNames)
		local quests = QuestState.data()
		local found = Discoveries.places()

		for _, spot in Landmarks.VILLAGE do
			local at = Landmarks.toMap(spot.at)
			local dot = gem(at, 6, Theme.TITLE, Theme.PANEL_BOTTOM, 1)
			local name = text(at, spot.name, 13, Theme.TITLE, 13)
			table.insert(villageNames, dot)
			table.insert(villageNames, name)
		end
		villageName =
			text(Landmarks.toMap(Vector3.new(0, 0, 10)), "The Village", 17, Theme.TITLE, 0)

		for _, landmark in Landmarks.LIST do
			local at = Landmarks.toMap(landmark.at)
			if found[landmark.id] then
				gem(at, 8, Theme.SILVER, Theme.PANEL_BOTTOM, 2)
				text(at, landmark.name, 14, Theme.TITLE, 15)
			else
				local base = gem(at, 17, Theme.PANEL_BOTTOM, Theme.DIM, 2)
				base.BackgroundTransparency = 0.25
				sign(at, "?", 14, Theme.MUTED, 3)
			end
		end

		-- The NPCs who want a word.
		for id in NpcDefs.all() do
			local kind = QuestLogic.mark(quests, id)
			local where = QuestState.targetOf(id)
			if kind and where then
				local at = Landmarks.toMap(where)
				if kind == "Ready" then
					gem(at, 17, Theme.TITLE, Theme.PANEL_BOTTOM, 5)
					sign(at, "?", 15, Theme.PANEL_BOTTOM, 6)
				else
					local fill = if kind == "Story" then Theme.ACCENT else Theme.PANEL_TOP
					gem(at, 17, fill, Theme.TITLE, 5)
					sign(at, "!", 15, Color3.new(1, 1, 1), 6)
				end
			end
		end

		-- Where your quests and jobs send you.
		local followed = QuestLogic.tracked(quests)
		local taken: { [string]: boolean } = {}
		local function target(where: string, main: boolean)
			local position = QuestState.targetOf(where)
			if position == nil or taken[where] then
				return
			end
			taken[where] = true
			if NpcDefs.get(where) and QuestLogic.mark(quests, where) then
				return -- its own sign is already there
			end
			local at = Landmarks.toMap(position)
			if main then
				gem(at, 16, Theme.ACCENT, Theme.TITLE, 8)
			else
				gem(at, 11, Theme.SILVER, Theme.PANEL_BOTTOM, 7)
			end
		end
		if followed then
			target(QuestLogic.where(quests, followed), true)
		end
		for _, quest in QuestDefs.LIST do
			if quest ~= followed and QuestLogic.isActive(quests, quest) then
				target(QuestLogic.where(quests, quest), false)
			end
		end
		if quests.jobDay == DailyJobs.today() then
			for _, job in QuestState.jobsToday() do
				if quests.jobs[job.id] and not quests.jobsDone[job.id] then
					target(job.where, false)
				end
			end
		end
		place()
	end

	local function drawYou()
		local position, heading = rootPosition()
		local at = if position then Landmarks.toMap(position) else nil
		you.Visible = at ~= nil and onSheet(at)
		if at then
			you.Position = UDim2.fromScale(at.X, at.Y)
			turnArrow(heading)
		end
	end

	-- Moving it -----------------------------------------------------------------
	local dragFrom: Vector2? = nil
	local dragging: InputObject? = nil -- the finger that drags
	local pinchZoom: number? = nil -- the zoom two fingers started from
	local dragCentre = centre
	local moves: { RBXScriptConnection } = {}

	-- Screen pixels per window pixel (the window shrinks on small screens).
	local function shrink(): number
		return math.max(window.AbsoluteSize.X / VIEW.X, 0.01)
	end
	window.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragFrom = Vector2.new(input.Position.X, input.Position.Y)
			dragging = input
			dragCentre = centre
		end
	end)
	window.TouchPinch:Connect(
		function(fingers: { Vector2 }, scale: number, _speed: number, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				pinchZoom = zoom
			end
			dragFrom = nil
			local from = pinchZoom
			if from and #fingers >= 2 then
				local middle = (fingers[1] + fingers[2]) / 2
				local at = (middle - window.AbsolutePosition) / window.AbsoluteSize
				zoomBy(from * scale / zoom, at)
			end
		end
	)
	window.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			local corner = window.AbsolutePosition
			local mouse = Vector2.new(input.Position.X, input.Position.Y)
			zoomBy(ZOOM_STEP ^ input.Position.Z, (mouse - corner) / window.AbsoluteSize)
		end
	end)

	local buttons = Widgets.make("Frame", {
		Name = "Zoom",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.fromOffset(ZOOM_BUTTON, 2 * ZOOM_BUTTON + 6),
		BackgroundTransparency = 1,
		ZIndex = 12,
		Parent = sheet,
	})
	Widgets.list(buttons, Enum.FillDirection.Vertical, 6)
	local function zoomButton(words: string, factor: number, order: number)
		local button, edge = Widgets.slot(buttons, words, ZOOM_BUTTON)
		button.Text = words
		button.TextSize = 24
		button.FontFace = Theme.FONT_HEAVY
		button.TextColor3 = Theme.TITLE
		button.LayoutOrder = order
		button.MouseEnter:Connect(function()
			edge.Transparency = 0.1
			UiSounds.play("Hover")
		end)
		button.MouseLeave:Connect(function()
			edge.Transparency = 0.7
		end)
		button.Activated:Connect(function()
			zoomBy(factor, Vector2.new(0.5, 0.5))
		end)
	end
	zoomButton("+", ZOOM_STEP, 1)
	zoomButton("-", 1 / ZOOM_STEP, 2)

	-- The places --------------------------------------------------------------------
	local sideBox, side = Widgets.panel(root, "Places")
	sideBox.Position = UDim2.fromOffset(SHEET.X + GAP, TOP)
	sideBox.Size = UDim2.fromOffset(SIDE_WIDTH, SHEET.Y)
	local list = WindowParts.scroll(side)
	Widgets.list(list, Enum.FillDirection.Vertical, 5)
	local heading = Widgets.titleRule(list, "Places", 0)
	local tally = Widgets.label(heading, "", 14, Theme.MUTED, Theme.FONT_BOLD)
	tally.AutomaticSize = Enum.AutomaticSize.X
	tally.Size = UDim2.fromOffset(0, 18)
	tally.LayoutOrder = 4

	local rows: { [string]: { stud: Frame, name: TextLabel } } = {}
	for index, landmark in Landmarks.LIST do
		local row = Widgets.make("TextButton", {
			Name = landmark.id,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundColor3 = Theme.ROW,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
			Parent = list,
		})
		Widgets.corner(row, 4)
		local edge = Widgets.stroke(row, Theme.ROW_EDGE, 1, 0)
		local stud = Widgets.diamond(row, 7, Theme.DIM)
		stud.AnchorPoint = Vector2.new(0.5, 0.5)
		stud.Position = UDim2.new(0, 16, 0.5, 0)
		local name = Widgets.label(row, "", 14, Theme.TEXT, Theme.FONT_BOLD)
		name.Position = UDim2.fromOffset(32, 0)
		name.Size = UDim2.new(1, -40, 1, 0)
		rows[landmark.id] = { stud = stud, name = name }
		row.MouseEnter:Connect(function()
			edge.Color = Theme.SILVER
		end)
		row.MouseLeave:Connect(function()
			edge.Color = Theme.ROW_EDGE
		end)
		row.Activated:Connect(function()
			if Discoveries.places()[landmark.id] then
				zoom = math.max(zoom, ZOOM_START)
				centre = Landmarks.toMap(landmark.at)
				place()
			end
		end)
	end

	local function drawList()
		local found = Discoveries.places()
		local count = 0
		for _, landmark in Landmarks.LIST do
			local row = rows[landmark.id]
			local known = found[landmark.id] == true
			count += if known then 1 else 0
			row.name.Text = if known then landmark.name else "?"
			row.name.TextColor3 = if known then Theme.TEXT else Theme.DIM
			row.stud.BackgroundColor3 = if known then Theme.SILVER else Theme.ROW_EDGE
		end
		tally.Text = `{count} / {#Landmarks.LIST}`
	end

	-- Keeps it live while it's open.
	local function follow()
		if #moves > 0 then
			return
		end
		table.insert(moves, RunService.RenderStepped:Connect(drawYou))
		table.insert(
			moves,
			UserInputService.InputChanged:Connect(function(input: InputObject)
				local from = dragFrom
				if
					from
					and (
						input.UserInputType == Enum.UserInputType.MouseMovement
						or input == dragging
					)
				then
					local moved = Vector2.new(input.Position.X, input.Position.Y) - from
					centre = dragCentre - moved / shrink() / (PICTURE * zoom)
					place()
				end
			end)
		)
		table.insert(
			moves,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragging then
					dragFrom = nil
				end
			end)
		)
	end

	local function redraw()
		if root.Visible then
			drawSigns()
			drawList()
		end
	end
	QuestState.changed:connect(redraw)
	Discoveries.changed:connect(redraw)

	local opened = false
	return {
		root = root,
		refresh = function()
			if not opened then
				-- Just opened: centre on you.
				opened = true
				local position = rootPosition()
				local at = if position then Landmarks.toMap(position) else nil
				zoom = ZOOM_START
				centre = if at and onSheet(at) then at else Vector2.new(0.5, 0.5)
				drawSigns()
				drawList()
				drawYou()
				follow()
			end
		end,
		closed = function()
			opened = false
			dragFrom = nil
			for _, connection in moves do
				connection:Disconnect()
			end
			table.clear(moves)
		end,
	}
end

return Map
