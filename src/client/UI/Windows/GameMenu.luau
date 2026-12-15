--!strict
-- The Menu window (Tab): settings and other odds and ends.
--
--   Settings    UI and combat sound volumes, XP popups and damage numbers
--               (kept for this session; saving them comes later)
--   Controls    every key
--   Characters  switching characters (coming)
--   Map         the world map (coming)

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
	{ id = "Characters", label = "Characters" },
	{ id = "Map", label = "Map" },
}
local COMING_SOON = { Characters = true, Map = true }

local CONTROLS = {
	{ "Attack", "LMB" },
	{ "Sword Throw", "F / RMB" },
	{ "Ground Slam", "E" },
	{ "Whirlwind", "R" },
	{ "Dodge", "Q" },
	{ "Sprint", "Shift" },
	{ "Draw / sheathe", "Z or 1" },
	{ "Camera lock", "Alt" },
	{ "Hotbar", "1 - 0" },
	{ "Inventory", "I" },
	{ "Profile", "C" },
	{ "Skills", "K" },
	{ "Map", "M" },
	{ "Menu", "Tab" },
}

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
	WindowParts.closeButton(closeHolder, "Tab", close)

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
	local function page(id: string): Frame
		local frame = Widgets.make("Frame", {
			Name = id,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = content,
		})
		Widgets.list(frame, Enum.FillDirection.Vertical, 14)
		pages[id] = frame
		return frame
	end

	local nav: WindowParts.Tabs
	local function show(id: string)
		if COMING_SOON[id] then
			return
		end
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
	local settingsPage = page("Settings")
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
			Size = UDim2.new(1, 0, 0, 40),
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
	local controlsPage = page("Controls")
	Widgets.titleRule(controlsPage, "Controls", 0)
	local grid = Widgets.make("Frame", {
		Name = "Keys",
		Size = UDim2.new(1, 0, 1, -40),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = controlsPage,
	})
	Widgets.make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -12, 0, 30),
		CellPadding = UDim2.fromOffset(24, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Parent = grid,
	})
	for index, control in CONTROLS do
		local row = Widgets.make("Frame", {
			Name = control[1],
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = grid,
		})
		local what = Widgets.label(row, control[1], 13, Theme.TEXT)
		what.AnchorPoint = Vector2.new(0, 0.5)
		what.Position = UDim2.fromScale(0, 0.5)
		what.Size = UDim2.new(1, -90, 0, 18)
		local keyHolder = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(90, 18),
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
		Widgets.keycap(keyHolder, control[2])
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
	end

	show("Settings")

	return {
		root = root,
		refresh = function() end,
		closed = function() end,
	}
end

return GameMenu
