--!strict
-- HudController: the in-game HUD along the bottom of the screen, plus XP
-- popups and level-up banners.
--
--   * Health and mana bars (health from your Humanoid, mana from the
--     Mana/MaxMana attributes VitalsService publishes): rounded, in a
--     silver ring, split into sections; the health bar has a silver notch
--     over each section line.
--   * Stamina (Stamina/MaxStamina) is an upright line beside your
--     character, not a bar here: it only shows while stamina is going down
--     or coming back up, and fades once it's full again (or stops changing).
--     A bar or the stamina line flashes when something needs more than you
--     have.
--   * The hotbar: slot 1 is always your primary weapon; the other slots
--     (keys 2-9 and 0) show only once you bind an item to them in the
--     Inventory (UI/Hotbar), so empty slots don't take room. Hovering a
--     slot names the item above it. Pressing slot 1's key (or clicking it)
--     draws or sheathes the weapon; a tool's key takes it in hand
--     (InventoryController), and food or a potion is used. The drawn
--     weapon's or held tool's slot glows; a potion's darkens and counts
--     down until you can use another.
--   * A small character XP bar with your level, above the health bar. It
--     only shows for a few seconds after your XP changes.
--
-- A phone has its thumbs at the bottom, so the bars go up into the strip
-- beside Roblox's own buttons, with the XP bar under them, and the hotbar
-- sits between the thumbstick and the attack buttons (UI/TouchButtons), in
-- rows of five.
--
-- Skill levels and stats are in the Profile window, the Warrior's moves in
-- the Skills window (MenuController). The skill keys are CombatController's
-- list in the bottom right.
--
-- Display only: reads what the server publishes and never changes game
-- state.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local LevelTags = require(ReplicatedStorage.Shared.Progression.LevelTags)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in
	{
		"Device",
		"Theme",
		"TouchButtons",
		"Widgets",
		"HudEvents",
		"Hotbar",
		"Keybinds",
		"Settings",
		"UiSounds",
		"ItemIcon",
		"Consumables",
	}
do
	uiFolder:WaitForChild(name)
end
local Consumables = require(script.Parent.Parent.UI.Consumables)
local Device = require(script.Parent.Parent.UI.Device)
local Hotbar = require(script.Parent.Parent.UI.Hotbar)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local ItemIcon = require(script.Parent.Parent.UI.ItemIcon)
local ItemText = require(script.Parent.Parent.UI.ItemText)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Settings = require(script.Parent.Parent.UI.Settings)
local Theme = require(script.Parent.Parent.UI.Theme)
local TouchButtons = require(script.Parent.Parent.UI.TouchButtons)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Widgets = require(script.Parent.Parent.UI.Widgets)

type SkillName = Types.SkillName
type StatName = Types.StatName

type HotbarItem = {
	id: string,
	name: string,
	rarity: string,
	weapon: boolean,
	count: number?,
}

type SlotView = {
	index: number,
	button: TextButton,
	stroke: UIStroke,
	glow: Frame,
	-- Food and potions: a shade that drains as they cool down, and the
	-- seconds left.
	shade: Frame?,
	wait: TextLabel?,
}

local PHONE = Device.PHONE
local SLOT_SIZE = if PHONE then 40 else 54
local SLOT_GAP = 6
local HOTBAR_PADDING = if PHONE then 7 else 10
local HOTBAR_ROW = if PHONE then 5 else Hotbar.SLOTS -- slots side by side
local HOTBAR_HEIGHT = SLOT_SIZE + 2 * HOTBAR_PADDING -- with one row
local BAR_WIDTH = if PHONE then 220 else 470
local NAV_WIDTH = 285 -- the menu buttons beside the bars on a phone (MenuController)
local XP_SHOW_TIME = 4 -- seconds the XP bar stays up after a change
local HEALTH_HEIGHT = if PHONE then 18 else 24
local MANA_HEIGHT = if PHONE then 11 else 16
local VITALS_GAP = if PHONE then 5 else 7
local VITALS_HEIGHT = HEALTH_HEIGHT + VITALS_GAP + MANA_HEIGHT
local BAR_SECTIONS = 8

-- The stamina line: an upright gauge left of your character (a
-- BillboardGui on the HumanoidRootPart, offset in camera space so it is
-- always on screen-left), sized in pixels at the HUD's design height.
local STAMINA_SIZE = Vector2.new(12, 104)
local STAMINA_OFFSET = Vector3.new(-2.4, 0.3, 0) -- studs: X = left of the body, Y = up
local STAMINA_LINES = 7 -- sections (6 lines)
local STAMINA_FULL_HOLD = 0.5 -- seconds it stays after filling up
-- Seconds without a change before it fades anyway. Longer than
-- Config.VITALS.STAMINA_REGEN_DELAY, so the pause before refilling doesn't
-- hide it.
local STAMINA_IDLE_HIDE = 2.5

-- Level-ups: how far down the screen a skill's and the character's show (so
-- one can stand over the other), and how big.
local SKILL_BANNER = if PHONE then 0.36 else 0.24
local CHARACTER_BANNER = 0.12
local BANNER_SCALE = if PHONE then 0.72 else 1

local player = Players.LocalPlayer

local HudController = {}

local screenGui: ScreenGui
local bottom: Frame
local topbar: ScreenGui? = nil -- where a phone's bars are
local healthBar: Widgets.Bar
local manaBar: Widgets.Bar
local staminaGui: BillboardGui
local staminaGauge: Widgets.Bar
local staminaAlpha: NumberValue
local staminaShown = false
local staminaToken = 0
local lastStamina: number? = nil
local xpBar: Widgets.Bar
local xpRow: CanvasGroup
local xpToken = 0
local lastCharXp: number? = nil
local levelLabel: TextLabel
local xpLabel: TextLabel
local hotbarBox: Frame
local hotbarContent: Frame
local popupList: Frame
local slotViews: { [number]: SlotView } = {}
local slotItems: { [number]: HotbarItem } = {}
local lastCharLevel = -1
local refreshQueued = false
local hotbarQueued = false
local hotbarKey = "" -- what the built hotbar shows (see signature)
local characterConnections: { RBXScriptConnection } = {}

local function formatNumber(value: number): string
	local text = tostring(math.floor(value))
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function getNumber(name: string, default: number?): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default or 0
end

local function weaponDrawn(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("WeaponDrawn") == true
end

-- Vitals ---------------------------------------------------------------------

local function refreshHealth()
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil then
		return
	end
	local max = math.max(humanoid.MaxHealth, 1)
	local health = math.max(humanoid.Health, 0)
	healthBar.set(
		health / max,
		`{formatNumber(math.ceil(health))} / {formatNumber(math.floor(max + 0.5))}`
	)
end

local function fadeStamina(show: boolean)
	if staminaShown == show then
		return
	end
	staminaShown = show
	local info = if show then Theme.FAST else TweenInfo.new(0.4)
	TweenService:Create(staminaAlpha, info, { Value = if show then 1 else 0 }):Play()
end

-- Shows the stamina line, then fades it after `hold` seconds unless it
-- changes again first.
local function showStamina(hold: number)
	fadeStamina(true)
	staminaToken += 1
	local token = staminaToken
	task.delay(hold, function()
		if staminaToken == token then
			fadeStamina(false)
		end
	end)
end

local function refreshStamina()
	local max = math.max(getNumber("MaxStamina", 1), 1)
	local value = getNumber("Stamina", max)
	local fraction = value / max
	local previous = lastStamina
	lastStamina = value
	-- The first value only sets the line up; a full line that didn't
	-- change (or only refilled on spawn) stays hidden.
	staminaGauge.set(fraction, nil, previous == nil)
	if previous == nil or value == previous then
		return
	end
	local full = fraction >= 0.999
	if full and not staminaShown then
		return
	end
	showStamina(if full then STAMINA_FULL_HOLD else STAMINA_IDLE_HIDE)
end

local function refreshVitals()
	manaBar.set(getNumber("Mana") / math.max(getNumber("MaxMana", 1), 1))
	refreshStamina()
end

-- Hotbar ---------------------------------------------------------------------

-- Slot 1 (the weapon) and every bound slot you have items for, by slot
-- number.
local function currentItems(): { [number]: HotbarItem }
	local list: { [number]: HotbarItem } = {}
	local weaponId = player:GetAttribute("Weapon")
	local weapon = if typeof(weaponId) == "string" then Weapons.get(weaponId) else nil
	if weapon then
		local def = ItemDefs.get(weapon.id)
		list[1] = {
			id = weapon.id,
			name = weapon.displayName,
			rarity = if def then def.rarity else "Common",
			weapon = true,
		}
	end
	for slot = 2, Hotbar.SLOTS do
		local item = Hotbar.get(slot)
		if item then
			list[slot] = {
				id = item.id,
				name = item.name,
				rarity = item.rarity,
				weapon = false,
				count = item.count,
			}
		end
	end
	return list
end

-- What the hotbar shows, as text: unchanged means no rebuild.
local function signature(items: { [number]: HotbarItem }): string
	local parts = {}
	for slot = 1, Hotbar.SLOTS do
		local item = items[slot]
		if item then
			table.insert(parts, `{slot}:{item.id}:{item.count or 1}`)
		end
	end
	return table.concat(parts, ",")
end

-- Slot 1 while the sword is out, or the slot of the tool in your hand.
local function isActive(index: number): boolean
	if index == 1 then
		return weaponDrawn()
	end
	return Hotbar.heldSlot() == index
end

local function setHover(view: SlotView, item: HotbarItem, on: boolean)
	local plate = view.button:FindFirstChild("NamePlate")
	if plate and plate:IsA("Frame") then
		plate.Visible = on
	end
	view.button.BackgroundColor3 = if on then Theme.SLOT_HOVER else Theme.SLOT
	local active = isActive(view.index)
	view.stroke.Color = if on or active then Theme.ACCENT else Theme.SILVER
	view.stroke.Transparency = if on or active then 0 elseif item.weapon then 0.4 else 0.7
end

-- Lights up the drawn weapon's slot and the held tool's slot.
local function refreshActive()
	for index, view in slotViews do
		local item = slotItems[index]
		if item then
			view.glow.Visible = isActive(index)
			setHover(view, item, false)
		end
	end
end

local function drawWeaponIcon(view: SlotView)
	local viewport = view.button:FindFirstChild("Icon")
	local character = player.Character
	local model = if character then character:FindFirstChild("Weapon") else nil
	if viewport and viewport:IsA("ViewportFrame") and model and model:IsA("Model") then
		local fallback = view.button:FindFirstChild("Fallback")
		local ok = ItemIcon.weapon(viewport, model)
		if fallback and fallback:IsA("TextLabel") then
			fallback.Visible = not ok
		end
	end
end

local function buildSlot(index: number, item: HotbarItem): SlotView
	local button, stroke = Widgets.slot(hotbarContent, `Slot{index}`, SLOT_SIZE)
	button.LayoutOrder = index * 2
	local color = Theme.RARITY_COLORS[item.rarity] or Theme.TEXT

	-- Accent glow along the bottom while the weapon is drawn or the tool is
	-- in your hand.
	local glow = Widgets.make("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.5),
		BackgroundColor3 = Theme.ACCENT,
		BorderSizePixel = 0,
		Visible = false,
		Parent = button,
	})
	Widgets.corner(glow, Theme.SLOT_RADIUS)
	Widgets.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(1, 0.45),
		Parent = glow,
	})

	local viewport = Widgets.make("ViewportFrame", {
		Name = "Icon",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 160, 150),
		LightColor = Color3.fromRGB(255, 244, 228),
		Parent = button,
	})
	local fallback = Widgets.label(button, item.name:sub(1, 1):upper(), 22, color, Theme.FONT_TITLE)
	fallback.Name = "Fallback"
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.TextXAlignment = Enum.TextXAlignment.Center
	fallback.Visible = false
	if not item.weapon then
		-- The weapon's icon is drawn from the one in your hand (below);
		-- other items get their 3D model.
		local def = ItemDefs.get(item.id)
		fallback.Visible = def == nil or not ItemIcon.item(viewport, def)
	end

	local key = Widgets.label(button, "", 12, Theme.MUTED, Theme.FONT_BOLD)
	Keybinds.label(key, Hotbar.ACTIONS[index])
	key.Position = UDim2.fromOffset(5, 2)
	key.Size = UDim2.fromOffset(16, 14)
	key.ZIndex = 4
	if item.count and item.count > 1 then
		local count = Widgets.label(button, tostring(item.count), 12, Theme.TEXT, Theme.FONT_BOLD)
		count.AnchorPoint = Vector2.new(1, 1)
		count.Position = UDim2.new(1, -5, 1, -2)
		count.Size = UDim2.fromOffset(30, 14)
		count.TextXAlignment = Enum.TextXAlignment.Right
		count.TextStrokeTransparency = 0.6
		count.ZIndex = 4
	end

	local plate = Widgets.namePlate(button)
	plate.set(item.name, color)

	local view: SlotView = { index = index, button = button, stroke = stroke, glow = glow }
	local def = ItemDefs.get(item.id)
	if def and def.use then
		local shade = Widgets.make("Frame", {
			Name = "Cooldown",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.35,
			Visible = false,
			ZIndex = 3,
			Parent = button,
		})
		Widgets.corner(shade, Theme.SLOT_RADIUS)
		local wait = Widgets.label(button, "", 20, Theme.TITLE, Theme.FONT_HEAVY)
		wait.Name = "Seconds"
		wait.Size = UDim2.fromScale(1, 1)
		wait.TextXAlignment = Enum.TextXAlignment.Center
		wait.TextStrokeTransparency = 0.5
		wait.Visible = false
		wait.ZIndex = 4
		view.shade = shade
		view.wait = wait
	end
	button.MouseEnter:Connect(function()
		if not Device.byTouch() then
			setHover(view, item, true)
			UiSounds.play("Hover")
		end
	end)
	button.MouseLeave:Connect(function()
		setHover(view, item, false)
	end)
	button.Activated:Connect(function()
		Widgets.pop(button)
		HudEvents.hotbarUsed:fire(index)
	end)
	setHover(view, item, false)
	return view
end

-- Drains the shade of whatever is cooling down (every frame).
local function updateCooldowns()
	for index, view in slotViews do
		local shade, wait, item = view.shade, view.wait, slotItems[index]
		if shade and wait and item then
			local left, whole = Consumables.cooldown(item.id)
			local cooling = left > 0
			shade.Visible = cooling
			wait.Visible = cooling
			if cooling then
				shade.Size = UDim2.fromScale(1, left / whole)
				wait.Text = tostring(math.ceil(left))
			end
		end
	end
end

local function rebuildHotbar()
	hotbarQueued = false
	local items = currentItems()
	local key = signature(items)
	if key == hotbarKey then
		-- Same items: only the drawn/held highlight may have changed.
		refreshActive()
		return
	end
	hotbarKey = key

	for _, view in slotViews do
		view.button:Destroy()
	end
	table.clear(slotViews)
	slotItems = items

	local count = 0
	for slot = 1, Hotbar.SLOTS do
		local item = slotItems[slot]
		if item then
			slotViews[slot] = buildSlot(slot, item)
			count += 1
		end
	end
	hotbarBox.Visible = count > 0
	local across, down = math.min(count, HOTBAR_ROW), math.ceil(count / HOTBAR_ROW)
	local width = 2 * HOTBAR_PADDING + across * (SLOT_SIZE + SLOT_GAP) - SLOT_GAP
	hotbarBox.Size =
		UDim2.fromOffset(width, HOTBAR_HEIGHT + math.max(down - 1, 0) * (SLOT_SIZE + SLOT_GAP))
	if PHONE then
		-- In the middle, or as near it as the attack buttons leave room for.
		local most = screenGui.AbsoluteSize.X - TouchButtons.WIDTH - 8 - width / 2
		hotbarBox.Position = UDim2.new(0.5, math.min(0, most - screenGui.AbsoluteSize.X / 2), 1, 0)
	end

	local weaponView = slotViews[1]
	if weaponView then
		drawWeaponIcon(weaponView)
	end
	refreshActive()
end

local function queueHotbar()
	if not hotbarQueued then
		hotbarQueued = true
		task.defer(rebuildHotbar)
	end
end

-- The weapon model was (re)built: redraw slot 1's icon from it.
local function redrawWeaponIcon()
	local view = slotViews[1]
	if view then
		drawWeaponIcon(view)
	end
end

local function onHotbarKey(_: string, state: Enum.UserInputState, input: InputObject)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local index = Hotbar.slotFor(input)
	if index == nil or slotItems[index] == nil or HudEvents.openWindow ~= nil then
		return Enum.ContextActionResult.Pass
	end
	local view = slotViews[index]
	if view then
		Widgets.pop(view.button)
	end
	HudEvents.hotbarUsed:fire(index)
	return Keybinds.sink(input)
end

local function bindHotbarKeys()
	ContextActionService:UnbindAction("SekaiHotbar")
	ContextActionService:BindAction(
		"SekaiHotbar",
		onHotbarKey,
		false,
		table.unpack(Hotbar.inputs())
	)
end

-- Building -------------------------------------------------------------------

-- The stamina line beside your character. Hidden (faded out) until
-- stamina changes; see refreshStamina.
local function buildStaminaLine()
	staminaGui = Widgets.make("BillboardGui", {
		Name = "SekaiStamina",
		Size = UDim2.fromOffset(STAMINA_SIZE.X, STAMINA_SIZE.Y),
		StudsOffset = STAMINA_OFFSET,
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	staminaGauge = Widgets.gauge(staminaGui, "Stamina", Theme.STAMINA, STAMINA_SIZE.X, {
		trail = true,
		sections = STAMINA_LINES,
		vertical = true,
	})
	local holder = staminaGauge.frame
	holder.Size = UDim2.fromScale(1, 1)
	-- Same size on screen as the HUD: scale with the screen height.
	local function rescale()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else Widgets.HUD_DESIGN_HEIGHT
		local scale = math.clamp(height / Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE, 1)
		staminaGui.Size =
			UDim2.fromOffset(math.round(STAMINA_SIZE.X * scale), math.round(STAMINA_SIZE.Y * scale))
	end
	rescale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	local setAlpha = Widgets.fader(holder)
	staminaAlpha = Widgets.make("NumberValue", { Name = "StaminaAlpha", Value = 0 })
	staminaAlpha.Changed:Connect(setAlpha)
	setAlpha(0)
	staminaGui.Parent = player:WaitForChild("PlayerGui")
end

local function buildHud()
	screenGui = Widgets.make("ScreenGui", {
		Name = "SekaiHud",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})

	bottom = Widgets.make("Frame", {
		Name = "Bottom",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if PHONE then -6 else -14),
		Size = if PHONE then UDim2.new(1, 0, 0, 160) else UDim2.fromOffset(660, 160),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	if not PHONE then -- (a phone's sizes are its own)
		Widgets.autoScale(bottom, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	end

	-- Bottom up: hotbar, then mana under health, then the XP bar.
	local vitalsBottom = HOTBAR_HEIGHT + VITALS_GAP
	local vitals = Widgets.make("Frame", {
		Name = "Vitals",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -vitalsBottom),
		Size = UDim2.fromOffset(BAR_WIDTH, VITALS_HEIGHT),
		BackgroundTransparency = 1,
		Parent = bottom,
	})
	if PHONE then
		local strip = Widgets.make("ScreenGui", {
			Name = "SekaiVitals",
			ResetOnSpawn = false,
			ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			Enabled = false,
		})
		topbar = strip
		vitals.AnchorPoint = Vector2.new(0, 0.5)
		vitals.Position = UDim2.new(0, 6, 0.5, 0)
		-- (Shorter on a small phone, to end before the menu buttons.)
		vitals.Size = UDim2.new(1, -NAV_WIDTH - 16, 0, VITALS_HEIGHT)
		Widgets.make("UISizeConstraint", {
			MaxSize = Vector2.new(BAR_WIDTH, math.huge),
			Parent = vitals,
		})
		vitals.Parent = strip
	end
	healthBar = Widgets.gauge(vitals, "Health", Theme.HEALTH, HEALTH_HEIGHT, {
		text = true,
		trail = true,
		sections = BAR_SECTIONS,
		notches = true,
	})
	manaBar = Widgets.gauge(vitals, "Mana", Theme.MANA, MANA_HEIGHT, { sections = BAR_SECTIONS })
	manaBar.frame.Position = UDim2.fromOffset(0, HEALTH_HEIGHT + VITALS_GAP)

	-- Hotbar (no corner brackets).
	hotbarBox, hotbarContent = Widgets.panel(bottom, "Hotbar", true, false)
	hotbarBox.AnchorPoint = Vector2.new(0.5, 1)
	hotbarBox.Position = UDim2.fromScale(0.5, 1)
	Widgets.padding(hotbarContent, HOTBAR_PADDING, HOTBAR_PADDING)
	local row = Widgets.list(
		hotbarContent,
		Enum.FillDirection.Horizontal,
		SLOT_GAP,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	row.Wraps = PHONE

	-- Character XP above the health bar: "LV 12  [=====-----]  2,140 /
	-- 4,687 XP". A CanvasGroup, so the whole row fades in and out at once.
	xpRow = Widgets.make("CanvasGroup", {
		Name = "Xp",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(vitalsBottom + VITALS_HEIGHT + 10)),
		Size = UDim2.fromOffset(BAR_WIDTH, 16),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		Parent = bottom,
	})
	if topbar then
		xpRow.AnchorPoint = Vector2.zero
		xpRow.Position = UDim2.new(0, 6, 1, 4)
		xpRow.Size = UDim2.fromOffset(300, 16)
		xpRow.Parent = topbar
	end
	levelLabel = Widgets.label(xpRow, "LV 0", 13, Theme.TITLE, Theme.FONT_TITLE)
	levelLabel.Size = UDim2.fromOffset(56, 16)
	xpBar = Widgets.gauge(xpRow, "Bar", Theme.XP, 12, { sections = BAR_SECTIONS })
	xpBar.frame.AnchorPoint = Vector2.new(0, 0.5)
	xpBar.frame.Position = UDim2.new(0, 56, 0.5, 0)
	xpBar.frame.Size = UDim2.new(1, -56 - 124, 0, 12)
	xpLabel = Widgets.label(xpRow, "", 12, Theme.MUTED, Theme.FONT_BOLD)
	xpLabel.AnchorPoint = Vector2.new(1, 0)
	xpLabel.Position = UDim2.fromScale(1, 0)
	xpLabel.Size = UDim2.fromOffset(120, 16)
	xpLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- XP popups stack on the right, clear of a touch player's buttons.
	popupList = Widgets.make("Frame", {
		Name = "XpPopups",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, if Device.TOUCH then -(TouchButtons.WIDTH + 12) else -24, 0.5, 0),
		Size = UDim2.fromOffset(300, if PHONE then 130 else 220),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Widgets.list(
		popupList,
		Enum.FillDirection.Vertical,
		2,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Bottom
	)

	screenGui.Parent = player:WaitForChild("PlayerGui")
	if topbar then
		topbar.Parent = screenGui.Parent
	end
	buildStaminaLine()
end

-- Refresh --------------------------------------------------------------------

-- Shows the XP bar for XP_SHOW_TIME seconds (longer if XP keeps coming).
local function showXpBar()
	xpToken += 1
	local token = xpToken
	xpRow.Visible = true
	TweenService:Create(xpRow, Theme.SMOOTH, { GroupTransparency = 0 }):Play()
	task.delay(XP_SHOW_TIME, function()
		if xpToken ~= token then
			return
		end
		local fade = TweenService:Create(xpRow, TweenInfo.new(0.6), { GroupTransparency = 1 })
		fade.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and xpToken == token then
				xpRow.Visible = false
			end
		end)
		fade:Play()
	end)
end

-- The bars that aren't part of the bottom of the screen.
local function showBars()
	local shown = screenGui.Enabled and HudEvents.openWindow == nil
	staminaGui.Enabled = shown
	if topbar then
		topbar.Enabled = shown
	end
end

local function refresh()
	refreshQueued = false
	local charXp = getNumber("CharXp")
	-- Only a change shows the bar, not the first load.
	if lastCharXp ~= nil and charXp ~= lastCharXp then
		showXpBar()
	end
	-- (Forgotten in the main menu: the next character has its own XP.)
	lastCharXp = if player:GetAttribute("DataLoaded") == true then charXp else nil
	local charLevel, charInto, charNeeded = CharLevel.progress(charXp)
	levelLabel.Text = `LV {charLevel}`
	xpLabel.Text = if charNeeded > 0
		then `{formatNumber(charInto)} / {formatNumber(charNeeded)} XP`
		else "MAX"
	-- A level-up wraps the bar around; don't animate it backwards.
	xpBar.set(if charNeeded > 0 then charInto / charNeeded else 1, nil, charLevel ~= lastCharLevel)
	lastCharLevel = charLevel
	refreshVitals()
	screenGui.Enabled = player:GetAttribute("DataLoaded") == true
	showBars()
end

local function queueRefresh()
	if not refreshQueued then
		refreshQueued = true
		task.defer(refresh)
	end
end

local function watchCharacter(character: Model)
	for _, connection in characterConnections do
		connection:Disconnect()
	end
	table.clear(characterConnections)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		table.insert(characterConnections, humanoid.HealthChanged:Connect(refreshHealth))
		table.insert(
			characterConnections,
			humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(refreshHealth)
		)
		healthBar.set(1, nil, true)
		refreshHealth()
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root and root:IsA("BasePart") then
		staminaGui.Adornee = root
	end
	table.insert(
		characterConnections,
		character:GetAttributeChangedSignal("WeaponDrawn"):Connect(refreshActive)
	)
	-- The weapon model gets (re)built after spawning: redraw its icon.
	table.insert(
		characterConnections,
		character.ChildAdded:Connect(function(child)
			if child.Name == "Weapon" then
				task.defer(redrawWeaponIcon)
			end
		end)
	)
	queueHotbar()
end

-- Popups and banners -----------------------------------------------------------

local function showXpPopup(text: string, color: Color3)
	if not Settings.get().showXpPopups then
		return
	end
	local popup = Widgets.label(popupList, text, 16, color, Theme.FONT_BOLD)
	popup.Size = UDim2.new(1, 0, 0, 20)
	popup.TextXAlignment = Enum.TextXAlignment.Right
	popup.TextStrokeTransparency = 0.55
	popup.LayoutOrder = os.clock() * 1000 // 1
	task.delay(1.4, function()
		local fade = TweenService:Create(
			popup,
			TweenInfo.new(0.5),
			{ TextTransparency = 1, TextStrokeTransparency = 1 }
		)
		fade:Play()
		fade.Completed:Wait()
		popup:Destroy()
	end)
	-- Keep the stack short.
	local popups = popupList:GetChildren()
	if #popups > 8 then
		for _, child in popups do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
end

-- A big title with up to two lines under it, popping in at `height`
-- (fraction of the screen) and fading out.
local function showBanner(titleText: string, color: Color3, lines: { string }, height: number)
	local banner = Widgets.make("Frame", {
		Name = "LevelUp",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, height),
		Size = UDim2.fromOffset(520, 96),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})

	local title = Widgets.label(banner, titleText, 32, color, Theme.FONT_TITLE)
	title.Size = UDim2.new(1, 0, 0, 40)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextStrokeTransparency = 0.35

	-- ◆ ─── ◆ under the title.
	local rule = Widgets.make("Frame", {
		Name = "Rule",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 44),
		Size = UDim2.fromOffset(220, 1),
		BackgroundColor3 = Theme.SILVER,
		BorderSizePixel = 0,
		Parent = banner,
	})
	Widgets.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = rule,
	})
	local stud = Widgets.diamond(banner, 7, color)
	stud.AnchorPoint = Vector2.new(0.5, 0.5)
	stud.Position = UDim2.new(0.5, 0, 0, 44)

	local subs = {}
	for index, text in lines do
		if index > 2 then
			break
		end
		local sub = Widgets.label(banner, text, 17, Theme.TITLE, Theme.FONT_BOLD)
		sub.Size = UDim2.new(1, 0, 0, 20)
		sub.Position = UDim2.fromOffset(0, 30 + 22 * index)
		sub.TextXAlignment = Enum.TextXAlignment.Center
		sub.TextStrokeTransparency = 0.6
		table.insert(subs, sub)
	end

	local pop = Widgets.make("UIScale", { Scale = 0.4, Parent = banner })
	TweenService:Create(
		pop,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = BANNER_SCALE }
	):Play()

	task.delay(2.4, function()
		local info = TweenInfo.new(0.6)
		local fade =
			TweenService:Create(title, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
		fade:Play()
		TweenService:Create(rule, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stud, info, { BackgroundTransparency = 1 }):Play()
		for _, sub in subs do
			TweenService:Create(sub, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
		fade.Completed:Wait()
		banner:Destroy()
	end)
end

-- A skill level-up pays character XP, so it often levels the character up in
-- the same moment. The character's banner and sound then wait this long, so
-- the two sounds play one after the other instead of on top of each other.
local CHAR_LEVEL_UP_WAIT = 1.1
local lastSkillLevelUp = -math.huge -- os.clock() of the last one

local function showSkillLevelUp(skill: SkillName, newLevel: number, levelsGained: number)
	local lines = {}
	for _, stat: StatName in Config.SKILL_STATS[skill] do
		table.insert(lines, ItemText.bonus(stat, levelsGained * Config.STAT_PER_SKILL_LEVEL[stat]))
	end
	lastSkillLevelUp = os.clock()
	UiSounds.play("SkillLevelUp")
	showBanner(`{skill:upper()} LEVEL {newLevel}`, Theme.SKILL_COLORS[skill], lines, SKILL_BANNER)
end

local function showCharLevelUp(newLevel: number, oldLevel: number)
	local gained = newLevel - oldLevel
	local rewards = { `+{formatNumber(gained * Config.CHAR_HP_PER_LEVEL)} HP` }
	local ap = CharLevel.apEarned(newLevel) - CharLevel.apEarned(oldLevel)
	if ap > 0 then
		table.insert(rewards, `+{ap} AP`)
	end

	local news = {}
	for level = oldLevel + 1, newLevel do
		for _, unlock in CharLevel.unlocksAt(level) do
			table.insert(news, `{unlock} unlocked`)
		end
	end
	if LevelTags.forLevel(newLevel).from > oldLevel then
		table.insert(news, `New level tag: {LevelTags.forLevel(newLevel).name}`)
	end

	local lines = { table.concat(rewards, "  ·  ") }
	if #news > 0 then
		table.insert(lines, table.concat(news, "  ·  "))
	end
	local function show()
		UiSounds.play("CharLevelUp")
		showBanner(`LEVEL {newLevel}`, Theme.TITLE, lines, CHARACTER_BANNER)
	end
	local wait = lastSkillLevelUp + CHAR_LEVEL_UP_WAIT - os.clock()
	if wait > 0 then
		task.delay(wait, show)
	else
		show()
	end
end

-- Level-ups that come while a window is open (something finished at the forge)
-- wait until it's closed, because the window would cover them. Several levels
-- of one skill, or of the character, then show as one.
type LevelUp = { key: string, from: number, to: number, show: (from: number, to: number) -> () }
local CHARACTER = "Character"
local HELD_WAIT = 0.4 -- a talk closes just before the window it opens
local HELD_GAP = 3 -- between two skills, which use the same spot
local heldLevelUps: { LevelUp } = {}
local showingHeld = false

local function levelUp(key: string, from: number, to: number, show: (number, number) -> ())
	if HudEvents.openWindow == nil then
		show(from, to)
		return
	end
	for _, held in heldLevelUps do
		if held.key == key then
			held.to = to
			return
		end
	end
	table.insert(heldLevelUps, { key = key, from = from, to = to, show = show })
end

local function showHeldLevelUps()
	if showingHeld or #heldLevelUps == 0 then
		return
	end
	showingHeld = true
	task.wait(HELD_WAIT)
	local nextSkillAt = 0
	while HudEvents.openWindow == nil and #heldLevelUps > 0 do
		local isSkill = heldLevelUps[1].key ~= CHARACTER
		if isSkill and os.clock() < nextSkillAt then
			task.wait(0.1)
			continue
		end
		local held = table.remove(heldLevelUps, 1) :: LevelUp
		if isSkill then
			nextSkillAt = os.clock() + HELD_GAP
		end
		held.show(held.from, held.to)
	end
	showingHeld = false
end

local function onXpGained(rawSkill: unknown, rawAmount: unknown, rawTotal: unknown)
	if
		typeof(rawSkill) ~= "string"
		or typeof(rawAmount) ~= "number"
		or typeof(rawTotal) ~= "number"
	then
		return
	end
	if not table.find(Config.SKILLS, rawSkill :: any) then
		return
	end
	local skill: SkillName = rawSkill :: any
	showXpPopup(`+{formatNumber(rawAmount)} {skill} XP`, Theme.SKILL_COLORS[skill])
	local oldLevel = SkillMath.levelFromXp(rawTotal - rawAmount)
	local newLevel = SkillMath.levelFromXp(rawTotal)
	if newLevel > oldLevel then
		levelUp(skill, oldLevel, newLevel, function(from, to)
			showSkillLevelUp(skill, to, to - from)
		end)
	end
end

local function onCharXpGained(rawAmount: unknown, rawTotal: unknown, rawReason: unknown)
	if typeof(rawAmount) ~= "number" or typeof(rawTotal) ~= "number" then
		return
	end
	-- "DungeonClear" -> "Dungeon Clear"
	local reason = if typeof(rawReason) == "string"
		then (rawReason:gsub("(%l)(%u)", "%1 %2"))
		else ""
	showXpPopup(`+{formatNumber(rawAmount)} XP  {reason}`, Theme.TITLE)
	local oldLevel = CharLevel.levelFromXp(rawTotal - rawAmount)
	local newLevel = CharLevel.levelFromXp(rawTotal)
	if newLevel > oldLevel then
		levelUp(CHARACTER, oldLevel, newLevel, function(from, to)
			showCharLevelUp(to, from)
		end)
	end
end

function HudController.init()
	UiSounds.init()
end

function HudController.start()
	-- Our HUD replaces Roblox's health bar, and nothing uses Roblox's
	-- backpack (its 1-9 keys are the hotbar's now).
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

	buildHud()
	player.AttributeChanged:Connect(function(name)
		if name == "Weapon" or name == "HeldItem" then
			queueHotbar()
		elseif name == "Stamina" or name == "MaxStamina" or name == "Mana" or name == "MaxMana" then
			refreshVitals()
		else
			queueRefresh()
		end
	end)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	refresh()
	queueHotbar()

	HudEvents.notEnough:connect(function(vital)
		if vital == "Stamina" then
			showStamina(STAMINA_IDLE_HIDE)
			staminaGauge.flash()
		elseif vital == "Mana" then
			manaBar.flash()
		end
	end)
	HudEvents.windowChanged:connect(function(window)
		bottom.Visible = window == nil
		showBars()
		if player:GetAttribute("DataLoaded") ~= true then
			table.clear(heldLevelUps) -- at the main menu: they were another character's
		elseif window == nil then
			task.spawn(showHeldLevelUps)
		end
	end)

	bindHotbarKeys()
	Keybinds.changed:connect(bindHotbarKeys)
	Hotbar.changed:connect(queueHotbar)
	RunService.RenderStepped:Connect(updateCooldowns)

	Remotes.get("XpGained").OnClientEvent:Connect(onXpGained)
	Remotes.get("CharXpGained").OnClientEvent:Connect(onCharXpGained)
end

return HudController
