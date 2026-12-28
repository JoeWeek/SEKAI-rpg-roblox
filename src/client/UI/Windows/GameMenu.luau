--!strict
-- The Menu window (Tab): settings and other odds and ends.
--
--   Settings    sound volumes, XP popups and damage numbers
--   Graphics    presets, shadows, effects, brightness... (GraphicsPage)
--   Controls    every key; click one to change it (ControlsPage)
--   Main menu   leaves the world, to switch characters (MainMenuController)
--   Map         the world map (coming)
--
-- Everything on the first three is saved with the account
-- (SettingsController).

local HudEvents = require(script.Parent.Parent.HudEvents)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)
local ControlsPage = require(script.Parent.ControlsPage)
local GraphicsPage = require(script.Parent.GraphicsPage)
local SettingRows = require(script.Parent.SettingRows)
local WindowParts = require(script.Parent.WindowParts)

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
	show: (page: string) -> (), -- "Settings", "Graphics" or "Controls"
}

local WIDTH = 780
local HEIGHT = 580
local NAV_WIDTH = 210

local SECTIONS = {
	{ id = "Settings", label = "Settings" },
	{ id = "Graphics", label = "Graphics" },
	{ id = "Controls", label = "Controls" },
	{ id = "MainMenu", label = "Main menu" },
	{ id = "Map", label = "Map" },
}
local COMING_SOON = { Map = true }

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

	-- Gives up a key change in progress (set by the Controls page below).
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

	local settingsPage = page("Settings", 10)
	Widgets.titleRule(settingsPage, "Sound", 1)
	SettingRows.slider(settingsPage, 2, "UI sounds", "uiVolume")
	SettingRows.slider(settingsPage, 3, "Combat sounds", "combatVolume")
	SettingRows.slider(settingsPage, 4, "World sounds", "worldVolume")
	SettingRows.slider(settingsPage, 5, "Ambience", "ambienceVolume")
	SettingRows.slider(settingsPage, 6, "Music", "musicVolume")
	Widgets.titleRule(settingsPage, "Display", 7)
	SettingRows.toggle(settingsPage, 8, "Show XP popups", "showXpPopups")
	SettingRows.toggle(settingsPage, 9, "Show damage numbers", "showDamageNumbers")

	GraphicsPage.build(page("Graphics", 6))
	stopListening = ControlsPage.build(page("Controls"))

	show("Settings")

	return {
		root = root,
		refresh = function() end,
		closed = function()
			stopListening()
		end,
		show = show,
	}
end

return GameMenu
