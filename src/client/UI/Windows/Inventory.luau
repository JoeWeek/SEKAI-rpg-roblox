--!strict
-- The Inventory window (I): your character with its equipment slots, your
-- stats, and the item grid.
--
-- Under it, in a box of its own, the hotbar's ten slots (keys 1-9 and 0):
-- drag a consumable from your items onto a slot to bind it to that key,
-- drag a slot onto another to swap them, and drag it off the bar (or
-- right-click it) to clear it. Slot 1 is always your primary weapon. On
-- the HUD only the filled slots show.
--
-- There's no item system yet: the weapon you hold shows in the Weapon slot
-- (drawn in 3D), armour slots are empty, and the item grid holds test
-- consumables from the Studio chat command /items <count>. Hover an item
-- for its tooltip.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Hotbar = require(script.Parent.Parent.Hotbar)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

type StatName = Types.StatName
type SkillName = Types.SkillName
type Item = Hotbar.Item

type TooltipLine = { text: string, color: Color3, size: number?, title: boolean? }

-- An item being dragged: from the grid (`from` nil) or a hotbar slot.
type Drag = {
	item: Item,
	from: number?,
	start: Vector2,
	ghost: Frame?,
}

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

local WIDTH = 1152
local HEIGHT = 672
local BODY_TOP = WindowParts.HEADER_HEIGHT + 16
local LEFT_WIDTH = 360
local EQUIP_HEIGHT = 420
local GRID_COLUMNS = 10
local GRID_ROWS = 6
local EQUIP_SLOT = 60
local HOTBAR_SLOT = 58
local HOTBAR_GAP = 8
local HOTBAR_WIDTH = Hotbar.SLOTS * HOTBAR_SLOT + (Hotbar.SLOTS - 1) * HOTBAR_GAP + 40
local HOTBAR_HEIGHT = HOTBAR_SLOT + 66
local TOTAL_HEIGHT = HEIGHT + 16 + HOTBAR_HEIGHT
local DRAG_START = 6 -- pixels the pointer moves before a press becomes a drag

local LEFT_SLOTS = { "Helmet", "Chest", "Legs", "Boots" }
local RIGHT_SLOTS = { "Weapon", "Off-hand", "Ring", "Amulet" }
local FILTERS = { "All", "Weapons", "Armor", "Accessories", "Consumables", "Materials" }

local player = Players.LocalPlayer

local Inventory = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function formatStat(value: number): string
	if value == math.floor(value) then
		return tostring(value)
	end
	return string.format("%.1f", value)
end

-- The skill that raises each stat ("Damage" -> "Combat").
local function skillFor(stat: StatName): SkillName?
	for _, skill: SkillName in Config.SKILLS do
		if Config.SKILL_STATS[skill] == stat then
			return skill
		end
	end
	return nil
end

function Inventory.build(parent: Instance, close: () -> (), tooltip: WindowParts.Tooltip): View
	local root = Widgets.make("Frame", {
		Name = "Inventory",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, TOTAL_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})

	local header = WindowParts.header(root, WIDTH)
	WindowParts.titlePlate(header.center, "Inventory")
	WindowParts.closeButton(header.right, "I", close)

	-- Left column: equipped gear around your character, then stats.
	local equipBox, equip = Widgets.panel(root, "Equipped")
	equipBox.Position = UDim2.fromOffset(0, BODY_TOP)
	equipBox.Size = UDim2.fromOffset(LEFT_WIDTH, EQUIP_HEIGHT)
	Widgets.padding(equip, 18, 18)
	local equipTitle = Widgets.titleRule(equip, "Equipped")
	local filledLabel = Widgets.label(equipTitle, "", 12, Theme.MUTED)
	filledLabel.AutomaticSize = Enum.AutomaticSize.X
	filledLabel.Size = UDim2.fromOffset(0, 16)
	filledLabel.LayoutOrder = 4

	local avatar = Widgets.make("ViewportFrame", {
		Name = "Avatar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.fromOffset(170, 330),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(150, 140, 130),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -1),
		Parent = equip,
	})
	-- A shadow under your feet.
	local shadow = Widgets.make("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 360),
		Size = UDim2.fromOffset(140, 18),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		Parent = equip,
	})
	Widgets.corner(shadow, 9)

	local weaponSlot: TextButton? = nil
	local weaponIcon: ViewportFrame? = nil
	local function buildColumn(names: { string }, side: number)
		local column = Widgets.make("Frame", {
			Name = if side == 0 then "LeftSlots" else "RightSlots",
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.new(side, 0, 0, 40),
			Size = UDim2.fromOffset(EQUIP_SLOT, 330),
			BackgroundTransparency = 1,
			Parent = equip,
		})
		Widgets.list(column, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
		for index, name in names do
			local cell = Widgets.make("Frame", {
				Name = name,
				Size = UDim2.fromOffset(EQUIP_SLOT, EQUIP_SLOT + 16),
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Parent = column,
			})
			local slot, stroke = Widgets.slot(cell, "Slot", EQUIP_SLOT)
			stroke.Transparency = 0.55
			local hint = Widgets.label(slot, name, 11, Theme.DIM, Theme.FONT_BOLD)
			hint.Name = "Empty"
			hint.Size = UDim2.fromScale(1, 1)
			hint.TextXAlignment = Enum.TextXAlignment.Center
			local caption = Widgets.label(cell, name, 11, Theme.MUTED)
			caption.Position = UDim2.fromOffset(0, EQUIP_SLOT + 2)
			caption.Size = UDim2.new(1, 0, 0, 14)
			caption.TextXAlignment = Enum.TextXAlignment.Center
			if name == "Weapon" then
				weaponSlot = slot
				weaponIcon = Widgets.make("ViewportFrame", {
					Name = "Icon",
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Ambient = Color3.fromRGB(170, 160, 150),
					LightColor = Color3.fromRGB(255, 244, 228),
					Parent = slot,
				})
			end
		end
	end
	buildColumn(LEFT_SLOTS, 0)
	buildColumn(RIGHT_SLOTS, 1)

	local statsBox, stats = Widgets.panel(root, "Stats")
	statsBox.Position = UDim2.fromOffset(0, BODY_TOP + EQUIP_HEIGHT + 16)
	statsBox.Size = UDim2.fromOffset(LEFT_WIDTH, HEIGHT - BODY_TOP - EQUIP_HEIGHT - 16)
	Widgets.padding(stats, 14, 14)
	Widgets.make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -4, 0, 38),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = stats,
	})
	local statValues: { [string]: TextLabel } = {}
	local statSources: { [string]: TextLabel } = {}
	for index, stat: StatName in Config.STATS do
		local tile = WindowParts.row(stats, 38, index)
		local name = Widgets.label(tile, stat, 13, Theme.TEXT, Theme.FONT_BOLD)
		name.Position = UDim2.fromOffset(10, 3)
		name.Size = UDim2.new(1, -70, 0, 16)
		local source = Widgets.label(tile, "", 11, Theme.MUTED)
		source.Position = UDim2.fromOffset(10, 19)
		source.Size = UDim2.new(1, -70, 0, 14)
		local value = Widgets.label(tile, "0", 18, Theme.TEXT, Theme.FONT_HEAVY)
		value.AnchorPoint = Vector2.new(1, 0.5)
		value.Position = UDim2.new(1, -10, 0.5, 0)
		value.Size = UDim2.fromOffset(70, 22)
		value.TextXAlignment = Enum.TextXAlignment.Right
		statValues[stat] = value
		statSources[stat] = source
	end

	-- Right: the item grid.
	local gridBox, grid = Widgets.panel(root, "Items", true)
	gridBox.Position = UDim2.fromOffset(LEFT_WIDTH + 16, BODY_TOP)
	gridBox.Size = UDim2.fromOffset(WIDTH - LEFT_WIDTH - 16, HEIGHT - BODY_TOP)
	Widgets.padding(grid, 18, 18)
	local gridTitle = Widgets.titleRule(grid, "Items")
	local countLabel = Widgets.label(gridTitle, "0 / 60", 12, Theme.MUTED)
	countLabel.AutomaticSize = Enum.AutomaticSize.X
	countLabel.Size = UDim2.fromOffset(0, 16)
	countLabel.LayoutOrder = 4

	local chips = Widgets.make("Frame", {
		Name = "Filters",
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Parent = grid,
	})
	Widgets.list(chips, Enum.FillDirection.Horizontal, 6)
	local chipButtons: { TextButton } = {}
	local function paintChips(selected: number)
		for index, chip in chipButtons do
			local on = index == selected
			chip.BackgroundColor3 = if on then Theme.ACCENT else Color3.new(0, 0, 0)
			chip.BackgroundTransparency = if on then 0 else 0.7
			chip.TextColor3 = if on then Color3.new(1, 1, 1) else Theme.TEXT
		end
	end
	for index, filter in FILTERS do
		local chip = Widgets.make("TextButton", {
			Name = filter,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 36),
			AutoButtonColor = false,
			Text = filter,
			TextSize = 13,
			FontFace = Theme.FONT_BOLD,
			LayoutOrder = index,
			Parent = chips,
		})
		Widgets.corner(chip, 4)
		Widgets.stroke(chip, Theme.SILVER, 1, 0.75)
		Widgets.make("UIPadding", {
			PaddingLeft = UDim.new(0, 14),
			PaddingRight = UDim.new(0, 14),
			Parent = chip,
		})
		chip.Activated:Connect(function()
			paintChips(index)
		end)
		table.insert(chipButtons, chip)
	end
	paintChips(1)

	local cells = Widgets.make("Frame", {
		Name = "Grid",
		Position = UDim2.fromOffset(0, 86),
		Size = UDim2.new(1, 0, 1, -86 - 22),
		BackgroundTransparency = 1,
		Parent = grid,
	})
	local cellGap = 8
	local cellSize =
		math.floor(((WIDTH - LEFT_WIDTH - 16 - 36) - (GRID_COLUMNS - 1) * cellGap) / GRID_COLUMNS)
	Widgets.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(cellSize, cellSize),
		CellPadding = UDim2.fromOffset(cellGap, cellGap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = cells,
	})
	local cellFrames: { Frame } = {}
	for index = 1, GRID_COLUMNS * GRID_ROWS do
		local cell = Widgets.make("Frame", {
			Name = `Cell{index}`,
			BackgroundColor3 = Theme.SLOT,
			LayoutOrder = index,
			Parent = cells,
		})
		Widgets.corner(cell, 4)
		Widgets.stroke(cell, Theme.ROW_EDGE, 1, 0)
		table.insert(cellFrames, cell)
	end
	local hint = Widgets.label(grid, "Items you find will show up here.", 12, Theme.DIM)
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Position = UDim2.fromScale(0, 1)
	hint.Size = UDim2.new(1, 0, 0, 16)

	-- Hovering the weapon shows its tooltip.
	local function weaponTooltip(note: string?)
		local id = player:GetAttribute("Weapon")
		local weapon = if typeof(id) == "string" then Weapons.get(id) else nil
		if weapon == nil then
			return
		end
		local pct = getNumber("StatPct_Damage")
		local hits = if pct > 0 then weapon.damage * pct / 100 else weapon.damage
		tooltip.show({
			{
				text = weapon.displayName,
				color = Theme.RARITY_COLORS.Common,
				size = 15,
				title = true,
			},
			{ text = "Common · Weapon", color = Theme.MUTED, size = 12 },
			{ text = `+{formatStat(weapon.damage)} Damage`, color = Theme.TEXT, size = 14 },
			{
				text = `Hits for {formatStat(hits)} with your Combat bonus`,
				color = Theme.MUTED,
				size = 12,
			},
			{ text = note or "Currently equipped", color = Theme.GOOD, size = 12 },
		})
	end
	local slotForWeapon = weaponSlot
	if slotForWeapon then
		slotForWeapon.MouseEnter:Connect(function()
			if player:GetAttribute("Weapon") ~= nil then
				UiSounds.play("Hover")
				weaponTooltip(nil)
			end
		end)
		slotForWeapon.MouseLeave:Connect(tooltip.hide)
	end

	-- Below: the hotbar, a box of its own.
	local hotbarBox, hotbarContent = Widgets.panel(root, "Hotbar", true)
	hotbarBox.AnchorPoint = Vector2.new(0.5, 0)
	hotbarBox.Position = UDim2.new(0.5, 0, 0, HEIGHT + 16)
	hotbarBox.Size = UDim2.fromOffset(HOTBAR_WIDTH, HOTBAR_HEIGHT)
	Widgets.padding(hotbarContent, 20, 14)
	local hotbarTitle = Widgets.titleRule(hotbarContent, "Hotbar")
	local hotbarHint = Widgets.label(
		hotbarTitle,
		"Drag consumables onto a key · drag off or right-click to clear",
		12,
		Theme.MUTED
	)
	hotbarHint.AutomaticSize = Enum.AutomaticSize.X
	hotbarHint.Size = UDim2.fromOffset(0, 16)
	hotbarHint.LayoutOrder = 4
	local hotbarRow = Widgets.make("Frame", {
		Name = "Slots",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, HOTBAR_SLOT),
		BackgroundTransparency = 1,
		Parent = hotbarContent,
	})
	Widgets.list(hotbarRow, Enum.FillDirection.Horizontal, HOTBAR_GAP)

	local hotbarSlots: { [number]: TextButton } = {}
	local hotbarStrokes: { [number]: UIStroke } = {}
	local hotbarWeaponIcon: ViewportFrame? = nil
	for slot = 1, Hotbar.SLOTS do
		local button, stroke = Widgets.slot(hotbarRow, `Slot{slot}`, HOTBAR_SLOT)
		button.LayoutOrder = slot
		local key = Widgets.label(button, Hotbar.KEY_LABELS[slot], 12, Theme.MUTED, Theme.FONT_BOLD)
		key.Position = UDim2.fromOffset(5, 2)
		key.Size = UDim2.fromOffset(16, 14)
		key.ZIndex = 5
		if slot == 1 then
			hotbarWeaponIcon = Widgets.make("ViewportFrame", {
				Name = "Icon",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Ambient = Color3.fromRGB(170, 160, 150),
				LightColor = Color3.fromRGB(255, 244, 228),
				Parent = button,
			})
		end
		hotbarSlots[slot] = button
		hotbarStrokes[slot] = stroke
	end

	-- Item art until items have models: a gem in the rarity colour, and the
	-- stack count.
	local function drawItem(host: GuiObject, item: Item, gemSize: number): Frame
		local holder = Widgets.make("Frame", {
			Name = "Item",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = host,
		})
		local color = Theme.RARITY_COLORS[item.rarity] or Theme.TEXT
		local gem = Widgets.diamond(holder, gemSize, color, Theme.SILVER)
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		gem.Position = UDim2.fromScale(0.5, 0.5)
		gem.BackgroundTransparency = 0.15
		gem.ZIndex = 3
		if item.count and item.count > 1 then
			local count =
				Widgets.label(holder, tostring(item.count), 12, Theme.TEXT, Theme.FONT_BOLD)
			count.AnchorPoint = Vector2.new(1, 1)
			count.Position = UDim2.new(1, -5, 1, -2)
			count.Size = UDim2.fromOffset(30, 14)
			count.TextXAlignment = Enum.TextXAlignment.Right
			count.TextStrokeTransparency = 0.6
			count.ZIndex = 4
		end
		return holder
	end

	local function itemTooltip(item: Item)
		local slot = Hotbar.slotOf(item.id)
		local lines: { TooltipLine } = {
			{
				text = item.name,
				color = Theme.RARITY_COLORS[item.rarity] or Theme.TEXT,
				size = 15,
				title = true,
			},
			{ text = `{item.rarity} · {item.kind}`, color = Theme.MUTED, size = 12 },
			{ text = item.note, color = Theme.TEXT, size = 13 },
		}
		if item.count and item.count > 1 then
			table.insert(
				lines,
				{ text = `{item.count} in your bag`, color = Theme.MUTED, size = 12 }
			)
		end
		if slot then
			table.insert(
				lines,
				{ text = `On hotbar key {Hotbar.KEY_LABELS[slot]}`, color = Theme.GOOD, size = 12 }
			)
		else
			table.insert(
				lines,
				{ text = "Drag onto the hotbar to bind it to a key", color = Theme.DIM, size = 12 }
			)
		end
		tooltip.show(lines)
	end

	-- What's in the grid right now, cell by cell.
	local bagItems: { Item } = {}

	-- Dragging --------------------------------------------------------------
	local drag: Drag? = nil

	-- Where a press or move happened, in the same space as AbsolutePosition
	-- (this ScreenGui ignores the top bar inset).
	local function pointer(input: InputObject): Vector2
		local inset = GuiService:GetGuiInset()
		return Vector2.new(input.Position.X, input.Position.Y) + inset
	end

	local function slotAt(at: Vector2): number?
		for slot, button in hotbarSlots do
			local corner, size = button.AbsolutePosition, button.AbsoluteSize
			if
				at.X >= corner.X
				and at.X <= corner.X + size.X
				and at.Y >= corner.Y
				and at.Y <= corner.Y + size.Y
			then
				return slot
			end
		end
		return nil
	end

	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	local function beginDrag(input: InputObject, item: Item, from: number?)
		if isPress(input) and drag == nil then
			drag = { item = item, from = from, start = pointer(input), ghost = nil }
		end
	end

	local function endDrag()
		local current = drag
		drag = nil
		if current and current.ghost then
			current.ghost:Destroy()
		end
		for slot, stroke in hotbarStrokes do
			if slot > 1 then
				stroke.Color = Theme.SILVER
			end
		end
	end

	UserInputService.InputChanged:Connect(function(input)
		local current = drag
		if current == nil or not root.Visible then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local at = pointer(input)
		local ghost = current.ghost
		if ghost == nil then
			if (at - current.start).Magnitude < DRAG_START then
				return
			end
			tooltip.hide()
			local made = Widgets.make("Frame", {
				Name = "DragGhost",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(HOTBAR_SLOT, HOTBAR_SLOT),
				BackgroundColor3 = Theme.SLOT_HOVER,
				BackgroundTransparency = 0.15,
				ZIndex = 70,
				Parent = parent,
			})
			Widgets.corner(made, Theme.SLOT_RADIUS)
			Widgets.stroke(made, Theme.RARITY_COLORS[current.item.rarity] or Theme.SILVER, 1, 0)
			local art = drawItem(made, current.item, 20)
			art.ZIndex = 71
			for _, child in art:GetDescendants() do
				if child:IsA("GuiObject") then
					child.ZIndex = 71
				end
			end
			current.ghost = made
			ghost = made
		end
		if ghost then
			ghost.Position = UDim2.fromOffset(at.X, at.Y)
		end
		-- Light up the slot it would land on.
		local over = slotAt(at)
		for slot, stroke in hotbarStrokes do
			if slot > 1 then
				stroke.Color = if slot == over then Theme.ACCENT else Theme.SILVER
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if current == nil or not isPress(input) then
			return
		end
		local dragged = current.ghost ~= nil
		endDrag()
		if not dragged then
			return -- a click, not a drag
		end
		local target = slotAt(pointer(input))
		if target and target >= 2 then
			local from = current.from
			if from then
				Hotbar.swap(from, target)
			else
				Hotbar.bind(target, current.item.id)
			end
			UiSounds.play("Hover")
		elseif target == nil and current.from then
			Hotbar.bind(current.from, nil)
		end
	end)

	-- Grid cells: hover for the tooltip, press to start dragging.
	for index, cell in cellFrames do
		cell.MouseEnter:Connect(function()
			local item = bagItems[index]
			if item and drag == nil then
				UiSounds.play("Hover")
				itemTooltip(item)
			end
		end)
		cell.MouseLeave:Connect(tooltip.hide)
		cell.InputBegan:Connect(function(input)
			local item = bagItems[index]
			if item then
				beginDrag(input, item, nil)
			end
		end)
	end

	-- Hotbar slots: the same, plus right-click to clear.
	for slot, button in hotbarSlots do
		button.MouseEnter:Connect(function()
			if drag ~= nil then
				return
			end
			if slot == 1 then
				if player:GetAttribute("Weapon") ~= nil then
					UiSounds.play("Hover")
					weaponTooltip("Slot 1 is always your primary weapon")
				end
				return
			end
			local item = Hotbar.get(slot)
			if item then
				UiSounds.play("Hover")
				itemTooltip(item)
			end
		end)
		button.MouseLeave:Connect(tooltip.hide)
		if slot > 1 then
			button.InputBegan:Connect(function(input)
				local item = Hotbar.get(slot)
				if item then
					beginDrag(input, item, slot)
				end
			end)
			button.MouseButton2Click:Connect(function()
				if Hotbar.get(slot) then
					tooltip.hide()
					Hotbar.bind(slot, nil)
				end
			end)
		end
	end

	-- Redraws the grid's items and the hotbar's bound slots.
	local function refreshItems()
		bagItems = Hotbar.bag()
		countLabel.Text = `{#bagItems} / {GRID_COLUMNS * GRID_ROWS}`
		hint.Text = if #bagItems > 0
			then "Drag a consumable onto the hotbar below to bind it to a key."
			else "Items you find will show up here."
		for index, cell in cellFrames do
			local old = cell:FindFirstChild("Item")
			if old then
				old:Destroy()
			end
			local item = bagItems[index]
			local stroke = cell:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if item
					then Theme.RARITY_COLORS[item.rarity] or Theme.ROW_EDGE
					else Theme.ROW_EDGE
				stroke.Transparency = if item then 0.35 else 0
			end
			if item then
				local holder = drawItem(cell, item, 18)
				-- Items on the hotbar show their key.
				local slot = Hotbar.slotOf(item.id)
				if slot then
					local key = Widgets.keycap(holder, Hotbar.KEY_LABELS[slot])
					key.Position = UDim2.fromOffset(3, 3)
				end
			end
		end
		for slot = 2, Hotbar.SLOTS do
			local button = hotbarSlots[slot]
			local old = button:FindFirstChild("Item")
			if old then
				old:Destroy()
			end
			local item = Hotbar.get(slot)
			hotbarStrokes[slot].Transparency = if item then 0.2 else 0.65
			if item then
				drawItem(button, item, 20)
			end
		end
	end
	Hotbar.changed:connect(function()
		if root.Visible then
			refreshItems()
		end
	end)

	local function refresh()
		local level = CharLevel.levelFromXp(getNumber("CharXp"))
		WindowParts.fillHeader(header, level)

		local character = player.Character
		local hasWeapon = false
		local weaponModel = if character then character:FindFirstChild("Weapon") else nil
		local icon = weaponIcon
		local slot = weaponSlot
		if icon and slot then
			if weaponModel and weaponModel:IsA("Model") then
				hasWeapon = ItemIcon.weapon(icon, weaponModel)
			end
			icon.Visible = hasWeapon
			local empty = slot:FindFirstChild("Empty")
			if empty and empty:IsA("TextLabel") then
				empty.Visible = not hasWeapon
			end
			local stroke = slot:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if hasWeapon then Theme.RARITY_COLORS.Common else Theme.SILVER
				stroke.Transparency = if hasWeapon then 0.2 else 0.55
			end
		end
		filledLabel.Text = `{if hasWeapon then 1 else 0} of 8 slots`

		local barIcon = hotbarWeaponIcon
		if barIcon then
			local drawn = false
			if weaponModel and weaponModel:IsA("Model") then
				drawn = ItemIcon.weapon(barIcon, weaponModel)
			end
			barIcon.Visible = drawn
			hotbarStrokes[1].Color = if drawn then Theme.ACCENT else Theme.SILVER
			hotbarStrokes[1].Transparency = if drawn then 0.3 else 0.65
		end
		refreshItems()

		if character then
			ItemIcon.avatar(avatar, character)
		end

		for _, stat: StatName in Config.STATS do
			statValues[stat].Text = formatStat(getNumber(`Stat_{stat}`))
			local skill = skillFor(stat)
			statSources[stat].Text = if skill
				then `{skill} Lv {SkillMath.levelFromXp(getNumber(`Xp_{skill}`))}`
				else ""
		end
	end

	return {
		root = root,
		refresh = refresh,
		closed = function()
			endDrag()
			tooltip.hide()
		end,
	}
end

return Inventory
