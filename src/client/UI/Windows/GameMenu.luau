--!strict
-- The Menu window (Tab): settings and other odds and ends.
--
--   Settings    UI, combat, world, ambience and music volumes, XP popups
--               and damage numbers (kept for this session; saving them
--               comes later)
--   Controls    every key; click one to change it (UI/Keybinds, kept for
--               this session like the settings)
--   Main menu   leaves the world, to switch characters (MainMenuController)
--   Map         the world map (coming)

local ContextActionService = game:GetService("ContextActionService")

local HudEvents = require(script.Parent.Parent.HudEvents)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Settings = require(script.Parent.Parent.Settings)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

local WIDTH = 780
local HEIGHT = 520
local NAV_WIDTH = 210

local SECTIONS = {
	{ id = "Settings", label = "Settings" },
	{ id = "Controls", label = "Controls" },
	{ id = "MainMenu", label = "Main menu" },
	{ id = "Map", label = "Map" },
}
local COMING_SOON = { Map = true }

-- The Controls page. `action` rows can be changed (Keybinds); `fixed` ones
-- can't. `format` wraps the key, e.g. "F / RMB".
local CONTROLS: { { label: string, action: Keybinds.Action?, fixed: string?, format: string? } } = {
	{ label = "Attack", fixed = "LMB" },
	{ label = "Sword Throw", action = "Throw", format = "%s / RMB" },
	{ label = "Ground Slam", action = "Skill" },
	{ label = "Whirlwind", action = "Ultimate" },
	{ label = "Dodge", action = "Dodge" },
	{ label = "Interact / pick up", action = "Interact" },
	{ label = "Sprint", action = "Sprint" },
	{ label = "Draw / sheathe", action = "Sword", format = "%s or 1" },
	{ label = "Camera lock", action = "CameraLock" },
	{ label = "Hotbar", fixed = "1 - 0" },
	{ label = "Inventory", action = "Inventory" },
	{ label = "Profile", action = "Profile" },
	{ label = "Skills", action = "Skills" },
	{ label = "Map", action = "Map" },
	{ label = "Menu", action = "Menu" },
	{ label = "Join a party", action = "AcceptInvite" },
	{ label = "Turn down a party", action = "DeclineInvite" },
}
local ROW_HEIGHT = 30
local ROW_GAP = 6
local KEY_WIDTH = 120
local DEFAULT_HINT = "Click a key, then press the new one. Keys reset when you leave for now."

local GameMenu = {}

function GameMenu.build(parent: Instance, close: () -> ()): View
	local root = Widgets.make("Frame", {
		Name = "Menu",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})

	-- Header: ◆ MENU ────────── [P] X
	local headerBox, header = Widgets.panel(root, "Header", true)
	headerBox.Size = UDim2.fromOffset(WIDTH, WindowParts.HEADER_HEIGHT)
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 22),
		PaddingRight = UDim.new(0, 8),
		Parent = header,
	})
	local titleRow = Widgets.titleRule(header, "Menu")
	titleRow.AnchorPoint = Vector2.new(0, 0.5)
	titleRow.Position = UDim2.fromScale(0, 0.5)
	titleRow.Size = UDim2.new(1, -110, 0, 28)
	local closeHolder = Widgets.make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(90, 44),
		BackgroundTransparency = 1,
		Parent = header,
	})
	Widgets.list(closeHolder, Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Right)
	WindowParts.closeButton(closeHolder, "Menu", close)

	local bodyTop = WindowParts.HEADER_HEIGHT + 14
	local bodyHeight = HEIGHT - bodyTop

	local pages: { [string]: Frame } = {}
	local contentBox, content = Widgets.panel(root, "Content")
	contentBox.Position = UDim2.fromOffset(NAV_WIDTH + 14, bodyTop)
	contentBox.Size = UDim2.fromOffset(WIDTH - NAV_WIDTH - 14, bodyHeight)
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 24),
		PaddingRight = UDim.new(0, 24),
		PaddingTop = UDim.new(0, 20),
		PaddingBottom = UDim.new(0, 20),
		Parent = content,
	})
	local function page(id: string, gap: number?): Frame
		local frame = Widgets.make("Frame", {
			Name = id,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = content,
		})
		Widgets.list(frame, Enum.FillDirection.Vertical, gap or 14)
		pages[id] = frame
		return frame
	end

	-- Cancels a key change in progress (set by the Controls page below).
	local stopListening: () -> () = function() end

	local nav: WindowParts.Tabs
	local function show(id: string)
		if COMING_SOON[id] then
			return
		end
		if id == "MainMenu" then
			close()
			HudEvents.toMainMenu:fire()
			return
		end
		stopListening()
		for pageId, frame in pages do
			frame.Visible = pageId == id
		end
		nav.select(id)
	end
	nav = WindowParts.tabs(root, SECTIONS, show, true)
	nav.frame.Position = UDim2.fromOffset(0, bodyTop)
	nav.frame.Size = UDim2.fromOffset(NAV_WIDTH, bodyHeight)
	for id in COMING_SOON do
		local button = nav.frame:FindFirstChild(id :: string, true)
		if button and button:IsA("TextButton") then
			button.AutoButtonColor = false
			local text = button:FindFirstChild("Text")
			if text and text:IsA("TextLabel") then
				text.TextTransparency = 0.45
			end
			local soon = Widgets.label(button, "SOON", 10, Theme.MUTED, Theme.FONT_BOLD)
			soon.AnchorPoint = Vector2.new(1, 0.5)
			soon.Position = UDim2.fromScale(1, 0.5)
			soon.Size = UDim2.fromOffset(40, 14)
			soon.TextXAlignment = Enum.TextXAlignment.Right
		end
	end

	-------------------------------------------------------------- Settings
	local settingsPage = page("Settings", 10)
	local values = Settings.get()
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function sliderRow(label: string, key: Settings.Key, value: number)
		local row = Widgets.make("Frame", {
			Name = label,
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
			Parent = settingsPage,
		})
		local name = Widgets.label(row, label, 14, Theme.TEXT, Theme.FONT_BOLD)
		name.AnchorPoint = Vector2.new(0, 0.5)
		name.Position = UDim2.fromScale(0, 0.5)
		name.Size = UDim2.fromOffset(140, 18)
		local amount = Widgets.label(row, `{math.floor(value * 100 + 0.5)}%`, 13, Theme.MUTED)
		amount.AnchorPoint = Vector2.new(1, 0.5)
		amount.Position = UDim2.fromScale(1, 0.5)
		amount.Size = UDim2.fromOffset(46, 18)
		amount.TextXAlignment = Enum.TextXAlignment.Right
		local holder = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 150, 0.5, 0),
			Size = UDim2.new(1, -150 - 60, 0, 10),
			BackgroundTransparency = 1,
			Parent = row,
		})
		WindowParts.slider(holder, value, function(fraction)
			amount.Text = `{math.floor(fraction * 100 + 0.5)}%`
			Settings.set(key, fraction)
		end)
	end

	local function toggleRow(label: string, key: Settings.Key, on: boolean)
		local row = Widgets.make("Frame", {
			Name = label,
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
			Parent = settingsPage,
		})
		local name = Widgets.label(row, label, 14, Theme.TEXT, Theme.FONT_BOLD)
		name.AnchorPoint = Vector2.new(0, 0.5)
		name.Position = UDim2.fromScale(0, 0.5)
		name.Size = UDim2.new(1, -70, 0, 18)
		local toggle = WindowParts.toggle(row, on, function(state)
			Settings.set(key, state)
		end)
		toggle.AnchorPoint = Vector2.new(1, 0.5)
		toggle.Position = UDim2.fromScale(1, 0.5)
	end

	Widgets.titleRule(settingsPage, "Sound", nextOrder())
	sliderRow("UI sounds", "uiVolume", values.uiVolume)
	sliderRow("Combat sounds", "combatVolume", values.combatVolume)
	sliderRow("World sounds", "worldVolume", values.worldVolume)
	sliderRow("Ambience", "ambienceVolume", values.ambienceVolume)
	sliderRow("Music", "musicVolume", values.musicVolume)
	Widgets.titleRule(settingsPage, "Display", nextOrder())
	toggleRow("Show XP popups", "showXpPopups", values.showXpPopups)
	toggleRow("Show damage numbers", "showDamageNumbers", values.showDamageNumbers)
	local note = Widgets.label(
		settingsPage,
		"Settings reset when you leave for now. Saving them comes later.",
		12,
		Theme.MUTED
	)
	note.LayoutOrder = nextOrder()

	-------------------------------------------------------------- Controls
	-- Click a key to change it: the next key pressed takes its place
	-- (Backspace cancels). The mouse buttons and the hotbar stay put.
	local controlsPage = page("Controls")
	Widgets.titleRule(controlsPage, "Controls", 0)
	local rows = math.ceil(#CONTROLS / 2)
	local grid = Widgets.make("Frame", {
		Name = "Keys",
		Size = UDim2.new(1, 0, 0, rows * ROW_HEIGHT + (rows - 1) * ROW_GAP),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = controlsPage,
	})
	Widgets.make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -12, 0, ROW_HEIGHT),
		CellPadding = UDim2.fromOffset(24, ROW_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Parent = grid,
	})

	local footer = Widgets.make("Frame", {
		Name = "Footer",
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = controlsPage,
	})
	local hint = Widgets.label(footer, DEFAULT_HINT, 12, Theme.MUTED)
	hint.AnchorPoint = Vector2.new(0, 0.5)
	hint.Position = UDim2.fromScale(0, 0.5)
	hint.Size = UDim2.new(1, -160, 1, 0)
	hint.TextWrapped = true
	local function setHint(text: string, bad: boolean?)
		hint.Text = text
		hint.TextColor3 = if bad then Theme.BAD else Theme.MUTED
	end

	type Listening = {
		action: Keybinds.Action,
		label: string,
		stroke: UIStroke,
		cap: TextLabel,
		refresh: () -> (),
	}
	local listening: Listening? = nil

	stopListening = function()
		local current = listening
		if current == nil then
			return
		end
		listening = nil
		ContextActionService:UnbindAction("SekaiRebind")
		current.stroke.Color = Theme.SILVER
		current.stroke.Transparency = 0.5
		current.refresh()
	end

	local function onRebindKey(
		_action: string,
		state: Enum.UserInputState,
		input: InputObject
	): Enum.ContextActionResult
		local current = listening
		if current == nil or state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Backspace then
			stopListening()
			setHint(DEFAULT_HINT)
			return Enum.ContextActionResult.Sink
		end
		local ok, reason = Keybinds.set(current.action, key)
		if ok then
			stopListening()
			setHint(DEFAULT_HINT)
		else
			setHint(`{Keybinds.text(key)} is kept for {reason}. Try another key.`, true)
		end
		return Enum.ContextActionResult.Sink
	end

	local function startListening(entry: Listening)
		local was = listening
		stopListening()
		if was and was.action == entry.action then
			setHint(DEFAULT_HINT) -- clicking the same key again cancels
			return
		end
		listening = entry
		entry.cap.Text = "..."
		entry.stroke.Color = Theme.ACCENT
		entry.stroke.Transparency = 0
		setHint(`Press a new key for {entry.label}. Backspace cancels.`)
		-- Above every other key binding (menus, combat), so the key only
		-- goes here.
		ContextActionService:BindActionAtPriority(
			"SekaiRebind",
			onRebindKey,
			false,
			Enum.ContextActionPriority.High.Value + 100,
			Enum.UserInputType.Keyboard
		)
	end

	for index, control in CONTROLS do
		local action = control.action
		local row = Widgets.make(if action then "TextButton" else "Frame", {
			Name = control.label,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = grid,
		})
		local what =
			Widgets.label(row, control.label, 13, if action then Theme.TEXT else Theme.MUTED)
		what.AnchorPoint = Vector2.new(0, 0.5)
		what.Position = UDim2.fromScale(0, 0.5)
		what.Size = UDim2.new(1, -KEY_WIDTH, 0, 18)
		local keyHolder = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(KEY_WIDTH, 20),
			BackgroundTransparency = 1,
			Parent = row,
		})
		Widgets.list(
			keyHolder,
			Enum.FillDirection.Horizontal,
			0,
			Enum.HorizontalAlignment.Right,
			Enum.VerticalAlignment.Center
		)
		local cap = Widgets.keycap(keyHolder, control.fixed or "")
		cap.Size = UDim2.fromOffset(14, 18)
		cap.TextSize = 12
		local line = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Theme.SILVER,
			BackgroundTransparency = 0.88,
			BorderSizePixel = 0,
			Parent = row,
		})
		line.ZIndex = 1

		if action then
			local button = row :: TextButton
			button.Text = ""
			button.AutoButtonColor = false
			local stroke = cap:FindFirstChildOfClass("UIStroke") :: UIStroke
			local bind: Keybinds.Action = action :: any
			local entry: Listening = {
				action = bind,
				label = control.label,
				stroke = stroke,
				cap = cap,
				refresh = Keybinds.label(cap, bind, control.format),
			}
			button.MouseEnter:Connect(function()
				what.TextColor3 = Theme.TITLE
			end)
			button.MouseLeave:Connect(function()
				what.TextColor3 = Theme.TEXT
			end)
			button.Activated:Connect(function()
				startListening(entry)
			end)
		end
	end

	local reset = Widgets.make("TextButton", {
		Name = "Reset",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(150, 30),
		BackgroundColor3 = Theme.TRACK,
		AutoButtonColor = false,
		Text = "Reset to defaults",
		TextSize = 13,
		FontFace = Theme.FONT_BOLD,
		TextColor3 = Theme.TEXT,
		Parent = footer,
	})
	Widgets.corner(reset, 4)
	local resetStroke = Widgets.stroke(reset, Theme.SILVER, 1, 0.5)
	reset.MouseEnter:Connect(function()
		resetStroke.Transparency = 0.15
	end)
	reset.MouseLeave:Connect(function()
		resetStroke.Transparency = 0.5
	end)
	reset.Activated:Connect(function()
		stopListening()
		Keybinds.reset()
		setHint(DEFAULT_HINT)
	end)

	show("Settings")

	return {
		root = root,
		refresh = function() end,
		closed = function()
			stopListening()
		end,
	}
end

return GameMenu
