--!strict
-- The Menu window (Tab): settings and other odds and ends.
--
--   Settings    sound volumes, XP popups, damage numbers, place markers
--   Graphics    presets, shadows, effects, brightness... (GraphicsPage)
--   Controls    every key; click one to change it (ControlsPage). Not on a
--               phone, which has none
--   Main menu   leaves the world, to switch characters (MainMenuController);
--               not in the dungeon's own place
--
-- Everything on the first three is saved with the account
-- (SettingsController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Device = require(script.Parent.Parent.Device)
local HudEvents = require(script.Parent.Parent.HudEvents)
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

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 780
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 580
local NAV_WIDTH = if PHONE then 190 else 210
local GAP = if PHONE then 8 else 14

local SECTIONS = {
	{ id = "Settings", label = "Settings" },
	{ id = "Graphics", label = "Graphics" },
	{ id = "Controls", label = "Controls" },
	{ id = "MainMenu", label = "Main menu" },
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

	WindowParts.titleBar(root, WIDTH, "Menu", "Menu", close)

	local bodyTop = WindowParts.HEADER_HEIGHT + GAP
	local bodyHeight = HEIGHT - bodyTop

	local pages: { [string]: GuiObject } = {}
	local contentBox, content = Widgets.panel(root, "Content")
	contentBox.Position = UDim2.fromOffset(NAV_WIDTH + GAP, bodyTop)
	contentBox.Size = UDim2.fromOffset(WIDTH - NAV_WIDTH - GAP, bodyHeight)
	if not PHONE then
		Widgets.padding(content, 24, 20)
	end
	-- (A phone's pages scroll.)
	local function page(id: string, gap: number?): GuiObject
		local frame: GuiObject
		if PHONE then
			frame = WindowParts.scroll(content)
			frame.Name = id
			frame.Visible = false
		else
			frame = Widgets.make("Frame", {
				Name = id,
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Visible = false,
				Parent = content,
			})
		end
		Widgets.list(frame, Enum.FillDirection.Vertical, gap or 14)
		pages[id] = frame
		return frame
	end

	-- Gives up a key change in progress (set by the Controls page below).
	local stopListening: () -> () = function() end

	local nav: WindowParts.Tabs
	local function show(id: string)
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
	local sections = table.clone(SECTIONS)
	if Places.isDungeon() then
		table.remove(sections) -- no main menu there
	end
	if PHONE then
		table.remove(sections, 3) -- Controls
	end
	nav = WindowParts.tabs(root, sections, show, true)
	nav.frame.Position = UDim2.fromOffset(0, bodyTop)
	nav.frame.Size = UDim2.fromOffset(NAV_WIDTH, bodyHeight)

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
	SettingRows.toggle(settingsPage, 10, "Show place markers", "showPlaceMarkers")

	GraphicsPage.build(page("Graphics", 6))
	if not PHONE then
		stopListening = ControlsPage.build(page("Controls"))
	end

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
