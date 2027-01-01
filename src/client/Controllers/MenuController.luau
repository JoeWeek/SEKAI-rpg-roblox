--!strict
-- MenuController: the menu buttons in the bottom left (on phones and tablets
-- the top right, clear of the thumbs) and the windows they open.
--
--   Tab  Menu       settings, graphics and controls (GameMenu)
--   I    Inventory  equipment, stats, items and the hotbar (Inventory)
--   C    Profile    character level, skill levels, stats and spending
--                   ability points (Profile); its button counts the points
--                   left to spend
--   K    Skills     your class's moves (Skills)
--   J    Quests     the story, side quests and today's jobs (Quests)
--   M    Map        the region, your quests and the places found (Map)
--
-- Those are the default keys; players can change them in Menu -> Controls
-- (UI/Keybinds), and the keycaps here follow.
--
-- Tab used to show Roblox's player list; that list is turned off so Tab
-- only opens the Menu.
--
-- The dungeon's own place leaves out Quests and Map: they're about the world
-- outside.
--
-- One window at a time. Its key (or its close button) closes it again;
-- another window's key swaps to that one. While a window is open the
-- world blurs and dims, the HUD and skill bar hide (HudEvents), and mouse
-- clicks don't swing the sword.
--
-- Windows are built the first time they open, and scale down to fit small
-- screens. Sounds come from UI/UiSounds (OpenInventory, OpenMenu, Close).
--
--   MenuController.openSettings("Graphics")   the Menu on that page, from
--       another screen (the main menu). It needs no character, and closing
--       it goes back to that screen.

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Device", "Theme", "Widgets", "HudEvents", "UiSounds", "Windows", "Keybinds" } do
	uiFolder:WaitForChild(name)
end
local windowsFolder = uiFolder:WaitForChild("Windows")
for _, name in
	{
		"WindowParts",
		"SettingRows",
		"GraphicsPage",
		"ControlsPage",
		"CollectionLog",
		"Attributes",
		"EnhancePopup",
		"Inventory",
		"Profile",
		"Skills",
		"Quests",
		"Map",
		"GameMenu",
	}
do
	windowsFolder:WaitForChild(name)
end
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Device = require(script.Parent.Parent.UI.Device)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Theme = require(script.Parent.Parent.UI.Theme)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Widgets = require(script.Parent.Parent.UI.Widgets)
local GameMenu = require(script.Parent.Parent.UI.Windows.GameMenu)
local Inventory = require(script.Parent.Parent.UI.Windows.Inventory)
local Map = require(script.Parent.Parent.UI.Windows.Map)
local Profile = require(script.Parent.Parent.UI.Windows.Profile)
local Quests = require(script.Parent.Parent.UI.Windows.Quests)
local Skills = require(script.Parent.Parent.UI.Windows.Skills)
local WindowParts = require(script.Parent.Parent.UI.Windows.WindowParts)

type WindowName = "Inventory" | "Profile" | "Skills" | "Quests" | "Map" | "Menu"

-- What every window module's build() returns.
type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

type Window = {
	view: View,
	fit: UIScale,
}

-- The window ids, which are also their Keybinds actions.
local KEY_ACTIONS: { WindowName } = { "Inventory", "Profile", "Skills", "Quests", "Map", "Menu" }

-- Windows the dungeon's own place doesn't have.
local WORLD_ONLY: { [WindowName]: true } = { Quests = true, Map = true }

-- The menu buttons, left to right.
local BUTTONS: { { id: WindowName, label: string } } = {
	{ id = "Menu", label = "Menu" },
	{ id = "Inventory", label = "Inventory" },
	{ id = "Profile", label = "Profile" },
	{ id = "Skills", label = "Skills" },
	{ id = "Quests", label = "Quests" },
	{ id = "Map", label = "Map" },
}
local BUTTON_SIZE = if Device.TOUCH then 40 else 44
local BUTTON_GAP = if Device.TOUCH then 7 else 10

-- Room kept around a window on small screens.
local WINDOW_MARGIN_X = if Device.PHONE then 16 else 80
local WINDOW_MARGIN_Y = if Device.PHONE then 12 else 60
local MIN_WINDOW_SCALE = 0.35

local DIM_TRANSPARENCY = 0.45
local BLUR_SIZE = 14
local OPEN_POP = 0.95 -- windows open from this size up to full
local TOAST_TIME = 1.8

-- Icons, drawn on a 24x24 grid like the mockup's: each is a list of
-- strokes; a stroke is a list of points { x, y, closed? }. Curves use
-- control points with tangents (see `arc`).
type Point = { x: number, y: number, lt: Vector2?, rt: Vector2? }
type Stroke = { points: { Point }, closed: boolean? }

local player = Players.LocalPlayer

local MenuController = {}

local windowsGui: ScreenGui
local dim: Frame
local blur: BlurEffect
local tooltip: WindowParts.Tooltip
local navGui: ScreenGui
local toast: Frame
local toastToken = 0

local windows: { [WindowName]: Window } = {}
local current: WindowName? = nil
local showMenuPage: ((page: string) -> ())? = nil -- set once the Menu is built
-- The screen that opened the settings (openSettings), to go back to.
local returnTo: string? = nil
local refreshQueued = false
local fadeTweens: { Tween } = {}

-- Icons ----------------------------------------------------------------------

local function pt(x: number, y: number, lt: Vector2?, rt: Vector2?): Point
	return { x = x, y = y, lt = lt, rt = rt }
end

-- A half circle (radius r, centre cx,cy) over the top, from left to right,
-- as three Bezier control points.
local function arc(cx: number, cy: number, r: number): { Point }
	local k = r * 0.5523 -- Bezier handle length for a quarter circle
	return {
		pt(cx - r, cy, nil, Vector2.new(0, -k)),
		pt(cx, cy - r, Vector2.new(-k, 0), Vector2.new(k, 0)),
		pt(cx + r, cy, Vector2.new(0, -k), nil),
	}
end

-- The bag's handle: up from the bag's top, over a half circle, back down.
local BAG_HANDLE = { pt(9, 8) }
for _, p in arc(12, 6, 3) do
	table.insert(BAG_HANDLE, p)
end
table.insert(BAG_HANDLE, pt(15, 8))

local ICONS: { [string]: { Stroke } } = {
	Menu = {
		{ points = { pt(4, 6), pt(20, 6) } },
		{ points = { pt(4, 12), pt(20, 12) } },
		{ points = { pt(4, 18), pt(20, 18) } },
	},
	Inventory = {
		-- Bag body, handle, clasp line.
		{ points = { pt(6, 8), pt(18, 8), pt(19, 21), pt(5, 21) }, closed = true },
		{ points = BAG_HANDLE },
		{ points = { pt(9, 12), pt(15, 12) } },
	},
	Profile = {
		-- Shoulders (the head is a ring, see buildIcon).
		{ points = arc(12, 21, 8) },
	},
	Skills = {
		-- A lightning bolt.
		{
			points = { pt(13, 2), pt(4, 14), pt(11, 14), pt(10, 22), pt(20, 9), pt(13, 9) },
			closed = true,
		},
	},
	Quests = {
		-- A sheet with a folded corner and its writing.
		{
			points = { pt(5, 3), pt(15, 3), pt(19, 7), pt(19, 21), pt(5, 21) },
			closed = true,
		},
		{ points = { pt(9, 10), pt(15, 10) } },
		{ points = { pt(9, 14), pt(15, 14) } },
		{ points = { pt(9, 18), pt(12, 18) } },
	},
	Map = {
		{
			points = {
				pt(3, 6),
				pt(9, 3),
				pt(15, 6),
				pt(21, 3),
				pt(21, 18),
				pt(15, 21),
				pt(9, 18),
				pt(3, 21),
			},
			closed = true,
		},
		{ points = { pt(9, 3), pt(9, 18) } },
		{ points = { pt(15, 6), pt(15, 21) } },
	},
}

local ICON_SIZE = 20
local ICON_LINE = 1.6

local function buildIcon(parent: GuiObject, id: string)
	local icon = Widgets.make("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	})
	local unit = ICON_SIZE / 24
	local function udim(x: number, y: number): UDim2
		return UDim2.fromOffset(x * unit, y * unit)
	end
	local strokes: { Stroke } = ICONS[id] or {}
	for _, stroke in strokes do
		local controls = {}
		for _, p in stroke.points do
			local lt = p.lt or Vector2.zero
			local rt = p.rt or Vector2.zero
			table.insert(
				controls,
				Path2DControlPoint.new(udim(p.x, p.y), udim(lt.X, lt.Y), udim(rt.X, rt.Y))
			)
		end
		local line = Instance.new("Path2D")
		line.Color3 = Theme.TEXT
		line.Thickness = ICON_LINE
		line.Closed = stroke.closed == true
		line.ZIndex = 3
		line:SetControlPoints(controls)
		line.Parent = icon
	end
	if id == "Profile" then
		-- The head: a ring, radius 4 at (12, 8).
		local head = Widgets.make("Frame", {
			Name = "Head",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = udim(12, 8),
			Size = udim(8, 8),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = icon,
		})
		Widgets.corner(head, 99)
		Widgets.stroke(head, Theme.TEXT, ICON_LINE, 0)
	end
end

-- Toast ----------------------------------------------------------------------

local function showToast(text: string)
	toastToken += 1
	local token = toastToken
	local label = toast:FindFirstChild("Text", true) :: TextLabel?
	if label then
		label.Text = text
	end
	toast.Visible = true
	Widgets.pop(toast)
	task.delay(TOAST_TIME, function()
		if toastToken == token then
			toast.Visible = false
		end
	end)
end

-- Windows --------------------------------------------------------------------

-- How much a window of this design size must shrink to fit the screen.
local function fitScale(root: Frame): number
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return 1
	end
	local viewport = camera.ViewportSize
	local width = root.Size.X.Offset + WINDOW_MARGIN_X
	local height = root.Size.Y.Offset + WINDOW_MARGIN_Y
	return math.clamp(math.min(viewport.X / width, viewport.Y / height), MIN_WINDOW_SCALE, 1)
end

-- Whether this place has the window at all.
local function isHere(name: WindowName): boolean
	return not (WORLD_ONLY[name] and Places.isDungeon())
end

local close: () -> ()

local function getWindow(name: WindowName): Window
	local existing = windows[name]
	if existing then
		return existing
	end
	local view: View
	if name == "Inventory" then
		view = Inventory.build(windowsGui, close, tooltip)
	elseif name == "Profile" then
		view = Profile.build(windowsGui, close)
	elseif name == "Skills" then
		view = Skills.build(windowsGui, close)
	elseif name == "Quests" then
		view = Quests.build(windowsGui, close)
	elseif name == "Map" then
		view = Map.build(windowsGui, close)
	else
		local menu = GameMenu.build(windowsGui, close)
		showMenuPage = menu.show
		view = menu
	end
	view.root.Visible = false
	view.root.ZIndex = 2
	local fit = Widgets.make("UIScale", { Name = "Fit", Parent = view.root })
	local window = { view = view, fit = fit }
	windows[name] = window
	return window
end

-- Fades the dim and blur in (`shown`) or out.
local function fadeBackdrop(shown: boolean)
	for _, tween in fadeTweens do
		tween:Cancel()
	end
	table.clear(fadeTweens)
	if shown then
		dim.Visible = true
		blur.Enabled = true
	end
	local dimTween = TweenService:Create(dim, Theme.SMOOTH, {
		BackgroundTransparency = if shown then DIM_TRANSPARENCY else 1,
	})
	local blurTween =
		TweenService:Create(blur, Theme.SMOOTH, { Size = if shown then BLUR_SIZE else 0 })
	table.insert(fadeTweens, dimTween)
	table.insert(fadeTweens, blurTween)
	if not shown then
		dimTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				dim.Visible = false
				blur.Enabled = false
			end
		end)
	end
	dimTween:Play()
	blurTween:Play()
end

local function setOpen(name: WindowName?)
	current = name
	HudEvents.openWindow = name
	HudEvents.windowChanged:fire(name)
	navGui.Enabled = name == nil and player:GetAttribute("DataLoaded") == true
end

local function hide(name: WindowName)
	local window = windows[name]
	if window then
		window.view.root.Visible = false
		window.view.closed()
	end
	tooltip.hide()
end

close = function()
	local open: WindowName? = current
	if open == nil then
		return
	end
	hide(open)
	setOpen(nil)
	local back = returnTo
	if back then
		returnTo = nil
		HudEvents.openWindow = back
		HudEvents.windowChanged:fire(back)
	end
	fadeBackdrop(false)
	UiSounds.play(if open == "Inventory" then "CloseInventory" else "Close")
end

local function open(name: WindowName, anywhere: boolean?)
	if current == name then
		close()
		return
	end
	if not anywhere and (returnTo or player:GetAttribute("DataLoaded") ~= true) then
		return
	end
	local previous: WindowName? = current
	if previous then
		hide(previous)
	end

	local window = getWindow(name)
	window.view.refresh()
	window.view.root.Visible = true
	local fit = fitScale(window.view.root)
	window.fit.Scale = fit * OPEN_POP
	TweenService:Create(window.fit, Theme.SMOOTH, { Scale = fit }):Play()

	if previous == nil then
		fadeBackdrop(true)
	end
	UiSounds.play(if name == "Inventory" then "OpenInventory" else "OpenMenu")
	setOpen(name)
end

local function activate(id: WindowName)
	if not isHere(id) then
		return
	end
	if HudEvents.openWindow ~= nil and HudEvents.openWindow ~= current then
		return -- something else has the screen (talking to an NPC)
	end
	open(id)
end

function MenuController.openSettings(page: string?)
	if current ~= "Menu" then
		local from = HudEvents.openWindow
		if from ~= nil and from ~= current then
			returnTo = from
		end
		open("Menu", true)
	end
	local show = showMenuPage
	if show then
		show(page or "Settings")
	end
end

local function queueRefresh()
	if refreshQueued or current == nil then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		local name: WindowName? = current
		local window = if name then windows[name] else nil
		if window then
			window.view.refresh()
		end
	end)
end

local function rescaleOpenWindow()
	local name: WindowName? = current
	local window = if name then windows[name] else nil
	if window then
		window.fit.Scale = fitScale(window.view.root)
	end
end

-- Building -------------------------------------------------------------------

local function buildWindowsGui()
	windowsGui = Widgets.make("ScreenGui", {
		Name = "SekaiWindows",
		ResetOnSpawn = false,
		IgnoreGuiInset = true, -- the tooltip follows the mouse in screen space
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	dim = Widgets.make("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true, -- clicks on the backdrop don't reach the world
		Visible = false,
		ZIndex = 1,
		Parent = windowsGui,
	})
	tooltip = WindowParts.tooltip(windowsGui)

	blur = Lighting:FindFirstChild("SekaiMenuBlur") :: BlurEffect?
		or Widgets.make("BlurEffect", { Name = "SekaiMenuBlur", Parent = Lighting })
	blur.Size = 0
	blur.Enabled = false

	-- Short notes, top centre, over every window.
	local toastGui = Widgets.make("ScreenGui", {
		Name = "SekaiToast",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 21,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	toast = Widgets.make("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if Device.PHONE then 62 else 90),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = Theme.PANEL_TRANSPARENCY,
		Visible = false,
		Parent = toastGui,
	})
	Widgets.gradient(toast, Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	Widgets.corner(toast, Theme.RADIUS)
	Widgets.stroke(toast, Theme.SILVER, 1, 0.55)
	Widgets.brackets(toast)
	local toastText = Widgets.label(toast, "", 15, Theme.TITLE, Theme.FONT_TITLE)
	toastText.Name = "Text"
	toastText.AutomaticSize = Enum.AutomaticSize.X
	toastText.Size = UDim2.fromScale(0, 1)
	Widgets.padding(toastText, 22, 0) -- (on the box it would push the brackets in)

	windowsGui.Parent = player:WaitForChild("PlayerGui")
	toastGui.Parent = player:WaitForChild("PlayerGui")
end

local function buildNav()
	navGui = Widgets.make("ScreenGui", {
		Name = "SekaiMenuButtons",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	if Device.TOUCH then
		navGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	end
	local buttons = {}
	for _, info in BUTTONS do
		if isHere(info.id) then
			table.insert(buttons, info)
		end
	end
	local count = #buttons
	local nav = Widgets.make("Frame", {
		Name = "Buttons",
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(count * BUTTON_SIZE + (count - 1) * BUTTON_GAP, BUTTON_SIZE),
		BackgroundTransparency = 1,
		Parent = navGui,
	})
	if Device.TOUCH then
		nav.AnchorPoint = Vector2.new(1, 0.5)
		nav.Position = UDim2.new(1, -10, 0.5, 0)
	else
		nav.Position = UDim2.new(0, 16, 1, -16)
		Widgets.autoScale(nav, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	end
	Widgets.list(nav, Enum.FillDirection.Horizontal, BUTTON_GAP)

	for index, info in buttons do
		local button = Widgets.make("TextButton", {
			Name = info.id,
			Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE),
			BackgroundColor3 = Color3.new(1, 1, 1),
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
			Parent = nav,
		})
		local fill = Widgets.gradient(button, Color3.fromHex("#30271f"), Color3.fromHex("#18130f"))
		Widgets.corner(button, 8)
		local edge = Widgets.stroke(button, Theme.SILVER, 1, 0.5)
		local inner = Widgets.make("Frame", {
			Name = "InnerLine",
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 1, -4),
			BackgroundTransparency = 1,
			Parent = button,
		})
		Widgets.corner(inner, 6)
		Widgets.stroke(inner, Color3.new(0, 0, 0), 2, 0.3)
		buildIcon(button, info.id)

		local key = Widgets.keycap(button, "")
		Keybinds.label(key, info.id :: Keybinds.Action)
		key.AnchorPoint = Vector2.new(1, 1)
		key.Position = UDim2.new(1, 5, 1, 6)
		key.BackgroundColor3 = Theme.TRACK

		-- Hover: name above the button, brighter edge.
		local plate = Widgets.namePlate(button)
		plate.set(info.label, Theme.TITLE)
		plate.frame.Visible = false
		button.MouseEnter:Connect(function()
			if Device.byTouch() then
				return -- a finger doesn't hover
			end
			edge.Transparency = 0.1
			fill.Color = ColorSequence.new(Color3.fromHex("#3a3027"), Color3.fromHex("#1e1813"))
			plate.frame.Visible = true
			UiSounds.play("Hover")
		end)
		button.MouseLeave:Connect(function()
			edge.Transparency = 0.5
			fill.Color = ColorSequence.new(Color3.fromHex("#30271f"), Color3.fromHex("#18130f"))
			plate.frame.Visible = false
		end)
		button.Activated:Connect(function()
			Widgets.pop(button)
			plate.frame.Visible = false
			activate(info.id)
		end)
	end

	local profileButton = nav:FindFirstChild("Profile") :: TextButton
	local badge = Widgets.make("TextLabel", {
		Name = "PointsLeft",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Theme.ACCENT,
		TextSize = 13,
		FontFace = Theme.FONT_HEAVY,
		TextColor3 = Theme.TITLE,
		ZIndex = 3,
		Parent = profileButton,
	})
	Widgets.corner(badge, 11)
	Widgets.stroke(badge, Theme.SILVER, 1, 0.35)
	local function onPoints()
		local points = player:GetAttribute("ClassAP")
		local some = typeof(points) == "number" and points > 0
		if some and not badge.Visible then
			Widgets.pop(profileButton)
		end
		badge.Visible = some
		badge.Text = tostring(points)
	end
	player:GetAttributeChangedSignal("ClassAP"):Connect(onPoints)
	onPoints()

	navGui.Parent = player:WaitForChild("PlayerGui")
end

-- Keys -----------------------------------------------------------------------

-- Bound above Roblox's camera keys, so I opens the Inventory instead of
-- zooming the camera in. ContextActionService skips this while typing in
-- chat.
local function onMenuKey(
	_action: string,
	state: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		for _, id: WindowName in KEY_ACTIONS do
			if Keybinds.matches(id, input) then
				activate(id)
				break
			end
		end
	end
	return Keybinds.sink(input)
end

-- (Re)binds the window keys to the player's current Keybinds.
local function bindKeys()
	ContextActionService:UnbindAction("SekaiMenus")
	ContextActionService:BindActionAtPriority(
		"SekaiMenus",
		onMenuKey,
		false,
		Enum.ContextActionPriority.High.Value,
		table.unpack(Keybinds.inputs(table.unpack(KEY_ACTIONS :: { any })))
	)
end

function MenuController.start()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	buildWindowsGui()
	buildNav()

	local function onDataLoaded()
		local loaded = player:GetAttribute("DataLoaded") == true
		navGui.Enabled = loaded and current == nil
		if not loaded then
			close()
		end
	end
	player:GetAttributeChangedSignal("DataLoaded"):Connect(onDataLoaded)
	onDataLoaded()
	HudEvents.toast:connect(showToast)

	-- Other screens (talking to an NPC) hide the menu buttons too.
	HudEvents.windowChanged:connect(function(name)
		if current ~= nil and name == "Cutscene" then
			-- A scene has taken the screen: put the window away under it.
			hide(current)
			current = nil
			returnTo = nil
			fadeBackdrop(false)
		end
		if current == nil then
			navGui.Enabled = name == nil and player:GetAttribute("DataLoaded") == true
		end
	end)

	-- Keep the open window's numbers live (XP, levels, stats, weapon).
	player.AttributeChanged:Connect(queueRefresh)
	player.CharacterAdded:Connect(function()
		-- The new body needs a moment to load its appearance.
		task.delay(1, queueRefresh)
	end)

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescaleOpenWindow)
	end

	bindKeys()
	Keybinds.changed:connect(bindKeys)
end

return MenuController
