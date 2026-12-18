--!strict
-- HudController: the in-game HUD along the bottom of the screen, plus XP
-- popups and level-up banners.
--
--   * Health, mana and stamina bars (health from your Humanoid; mana and
--     stamina from the Mana/MaxMana and Stamina/MaxStamina attributes that
--     VitalsService publishes). A bar flashes when something needs more
--     than you have.
--   * The hotbar: slot 1 is always your primary weapon; the other slots
--     (keys 2-9 and 0) show only once you bind an item to them in the
--     Inventory (UI/Hotbar), so empty slots don't take room. Hovering a
--     slot names the item above it. Pressing slot 1's key (or clicking it)
--     draws or sheathes the weapon; a tool's key takes it in hand
--     (InventoryController). The drawn weapon's or held tool's slot glows.
--   * A small character XP bar with your level, above the health bar. It
--     only shows for a few seconds after your XP changes.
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
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local LevelTags = require(ReplicatedStorage.Shared.Progression.LevelTags)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Theme", "Widgets", "HudEvents", "Hotbar", "Settings", "UiSounds", "ItemIcon" } do
	uiFolder:WaitForChild(name)
end
local Hotbar = require(script.Parent.Parent.UI.Hotbar)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local ItemIcon = require(script.Parent.Parent.UI.ItemIcon)
local Settings = require(script.Parent.Parent.UI.Settings)
local Theme = require(script.Parent.Parent.UI.Theme)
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
}

local SLOT_SIZE = 54
local SLOT_GAP = 6
local BAR_WIDTH = 470
local HOTBAR_HEIGHT = SLOT_SIZE + 20
local XP_SHOW_TIME = 4 -- seconds the XP bar stays up after a change

local player = Players.LocalPlayer

local HudController = {}

local screenGui: ScreenGui
local bottom: Frame
local healthBar: Widgets.Bar
local manaBar: Widgets.Bar
local staminaBar: Widgets.Bar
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

local function formatStat(value: number): string
	if value == math.floor(value) then
		return tostring(value)
	end
	return string.format("%.1f", value)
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

local function refreshVitals()
	manaBar.set(getNumber("Mana") / math.max(getNumber("MaxMana", 1), 1))
	staminaBar.set(getNumber("Stamina") / math.max(getNumber("MaxStamina", 1), 1))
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

	local key = Widgets.label(button, Hotbar.KEY_LABELS[index], 12, Theme.MUTED, Theme.FONT_BOLD)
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
	button.MouseEnter:Connect(function()
		setHover(view, item, true)
		UiSounds.play("Hover")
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
	for _, child in hotbarContent:GetChildren() do
		if child.Name == "Divider" then
			child:Destroy()
		end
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
	local hasExtras = count > (if slotItems[1] then 1 else 0)
	if slotItems[1] and hasExtras then
		-- A small stud sets the primary weapon apart from the rest.
		local divider = Widgets.make("Frame", {
			Name = "Divider",
			Size = UDim2.fromOffset(8, SLOT_SIZE),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			Parent = hotbarContent,
		})
		local d = Widgets.diamond(divider, 6, Theme.SILVER)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(0.5, 0.5)
	end
	local width = 20 + count * SLOT_SIZE + math.max(count - 1, 0) * SLOT_GAP
	if slotItems[1] and hasExtras then
		width += 8 + SLOT_GAP
	end
	hotbarBox.Size = UDim2.fromOffset(width, HOTBAR_HEIGHT)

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
	local index = table.find(Hotbar.KEY_CODES, input.KeyCode)
	if index == nil or slotItems[index] == nil or HudEvents.openWindow ~= nil then
		return Enum.ContextActionResult.Pass
	end
	local view = slotViews[index]
	if view then
		Widgets.pop(view.button)
	end
	HudEvents.hotbarUsed:fire(index)
	return Enum.ContextActionResult.Sink
end

-- Building -------------------------------------------------------------------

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
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(660, 150),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Widgets.autoScale(bottom, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)

	-- Bottom up: hotbar, then health with mana and stamina side by side
	-- under it, then the XP bar.
	local vitalsBottom = HOTBAR_HEIGHT + 10
	local vitals = Widgets.make("Frame", {
		Name = "Vitals",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -vitalsBottom),
		Size = UDim2.fromOffset(BAR_WIDTH, 39),
		BackgroundTransparency = 1,
		Parent = bottom,
	})
	healthBar = Widgets.bar(vitals, "Health", Theme.HEALTH, 20, true, true)
	local half = (BAR_WIDTH - 16) / 2
	manaBar = Widgets.bar(vitals, "Mana", Theme.MANA, 12)
	manaBar.frame.Size = UDim2.fromOffset(half, 12)
	manaBar.frame.Position = UDim2.fromOffset(0, 27)
	staminaBar = Widgets.bar(vitals, "Stamina", Theme.STAMINA, 12)
	staminaBar.frame.Size = UDim2.fromOffset(half, 12)
	staminaBar.frame.Position = UDim2.fromOffset(BAR_WIDTH - half, 27)

	-- Hotbar.
	hotbarBox, hotbarContent = Widgets.panel(bottom, "Hotbar", true)
	hotbarBox.AnchorPoint = Vector2.new(0.5, 1)
	hotbarBox.Position = UDim2.fromScale(0.5, 1)
	Widgets.padding(hotbarContent, 10, 10)
	Widgets.list(
		hotbarContent,
		Enum.FillDirection.Horizontal,
		SLOT_GAP,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)

	-- Character XP above the health bar: "LV 12  [=====-----]  2,140 /
	-- 4,687 XP". A CanvasGroup, so the whole row fades in and out at once.
	xpRow = Widgets.make("CanvasGroup", {
		Name = "Xp",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(vitalsBottom + 39 + 10)),
		Size = UDim2.fromOffset(BAR_WIDTH, 16),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		Parent = bottom,
	})
	levelLabel = Widgets.label(xpRow, "LV 0", 13, Theme.TITLE, Theme.FONT_TITLE)
	levelLabel.Size = UDim2.fromOffset(56, 16)
	xpBar = Widgets.bar(xpRow, "Bar", Theme.XP, 8)
	xpBar.frame.AnchorPoint = Vector2.new(0, 0.5)
	xpBar.frame.Position = UDim2.new(0, 60, 0.5, 0)
	xpBar.frame.Size = UDim2.new(1, -60 - 130, 0, 8)
	xpLabel = Widgets.label(xpRow, "", 12, Theme.MUTED, Theme.FONT_BOLD)
	xpLabel.AnchorPoint = Vector2.new(1, 0)
	xpLabel.Position = UDim2.fromScale(1, 0)
	xpLabel.Size = UDim2.fromOffset(120, 16)
	xpLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- XP popups stack on the right.
	popupList = Widgets.make("Frame", {
		Name = "XpPopups",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -24, 0.5, 0),
		Size = UDim2.fromOffset(300, 220),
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

local function refresh()
	refreshQueued = false
	local charXp = getNumber("CharXp")
	-- Only a change shows the bar, not the first load.
	if lastCharXp ~= nil and charXp ~= lastCharXp then
		showXpBar()
	end
	if player:GetAttribute("DataLoaded") == true then
		lastCharXp = charXp
	end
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
		{ Scale = 1 }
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

local function showSkillLevelUp(skill: SkillName, newLevel: number, levelsGained: number)
	local lines = {}
	for _, stat: StatName in Config.SKILL_STATS[skill] do
		local gain = levelsGained * Config.STAT_PERCENT_PER_SKILL_LEVEL[stat]
		table.insert(lines, `+{formatStat(gain)}% {Config.STAT_LABELS[stat] or stat}`)
	end
	UiSounds.play("LevelUp")
	showBanner(`{skill:upper()} LEVEL {newLevel}`, Theme.SKILL_COLORS[skill], lines, 0.24)
end

local function showCharLevelUp(newLevel: number, oldLevel: number)
	UiSounds.play("LevelUp")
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
	showBanner(`LEVEL {newLevel}`, Theme.TITLE, lines, 0.12)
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
		showSkillLevelUp(skill, newLevel, newLevel - oldLevel)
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
		showCharLevelUp(newLevel, oldLevel)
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
			staminaBar.flash()
		elseif vital == "Mana" then
			manaBar.flash()
		end
	end)
	HudEvents.windowChanged:connect(function(window)
		bottom.Visible = window == nil
	end)

	ContextActionService:BindAction(
		"SekaiHotbar",
		onHotbarKey,
		false,
		table.unpack(Hotbar.KEY_CODES)
	)
	Hotbar.changed:connect(queueHotbar)

	Remotes.get("XpGained").OnClientEvent:Connect(onXpGained)
	Remotes.get("CharXpGained").OnClientEvent:Connect(onCharXpGained)
end

return HudController
