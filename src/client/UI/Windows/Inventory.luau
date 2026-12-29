--!strict
-- The Inventory window (I): your character with its eight equipment
-- slots, your stats, the bag (60 slots) and, in a box of its own under
-- them, the hotbar's ten keys.
--
-- Every item can be moved two ways:
--   Drag and drop
--     bag -> bag          move it, stack it onto the same item, or swap
--     bag -> its gear slot  put it on (what was worn takes its place)
--     gear slot -> bag    take it off (onto gear for the same slot: swap)
--     bag -> hotbar 2-0   bind a consumable or tool to that key
--     hotbar -> hotbar    swap two keys; hotbar -> anywhere else clears it
--     anything -> outside the window   drop it on the ground
--   Click (or right-click) an item for a small menu: Enhance, Equip /
--   Unequip, Use, Add to hotbar / Remove from hotbar, Drop one, Drop all.
--
-- Enhance opens a box of its own over the window (EnhancePopup). Gear shows
-- how far it's enhanced ("+3") in the corner of its slot.
--
-- Hover any item for its tooltip: stats, how it compares with what you
-- wear, what it needs, and what's in the stack.
--
-- The bag is always packed: items fill it left to right, top to bottom,
-- and close up behind anything taken out (Bag.pack). The tabs above it
-- show only one kind of item, packed the same way.
--
-- Moves show straight away and the server checks them (UI/Items).
--
-- By touch, a tap opens the menu with the tooltip beside it. On a phone the
-- bag scrolls and the hotbar is under it in the same box; hold an item for a
-- moment to drag it. The stats are only in the Profile there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Enhance = require(ReplicatedStorage.Shared.Items.Enhance)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local WornArmor = require(ReplicatedStorage.Shared.Items.WornArmor)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Device = require(script.Parent.Parent.Device)
local Consumables = require(script.Parent.Parent.Consumables)
local Hotbar = require(script.Parent.Parent.Hotbar)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local Items = require(script.Parent.Parent.Items)
local ItemText = require(script.Parent.Parent.ItemText)
local PlayerStats = require(script.Parent.Parent.PlayerStats)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local EnhancePopup = require(script.Parent.EnhancePopup)
local WindowParts = require(script.Parent.WindowParts)

type StatName = Types.StatName
type SkillName = Types.SkillName
type Stack = Types.ItemStack
type ItemDef = ItemDefs.ItemDef

type TooltipLine = { text: string, color: Color3, size: number?, title: boolean? }

-- A place an item can be. `index` is the bag slot, the hotbar key (1-10),
-- or the position in ItemDefs.EQUIP_SLOTS.
type SpotKind = "bag" | "equip" | "hotbar"
type Spot = { kind: SpotKind, index: number }

-- One slot on screen.
type Cell = {
	spot: Spot,
	button: TextButton,
	stroke: UIStroke,
	icon: ViewportFrame,
	gem: Frame,
	count: TextLabel,
	key: TextLabel?, -- bag cells: the hotbar key the item is on
	empty: TextLabel?, -- equipment slots: the slot's name
	drawnId: string?, -- the item the icon shows now
	edgeColor: Color3, -- the edge when nothing is highlighting it
	edgeTransparency: number,
}

-- An item being dragged.
type Drag = {
	from: Spot,
	stack: Stack,
	start: Vector2,
	ghost: Frame?,
	-- A phone's bag: moving before this is scrolling (os.clock()).
	holdUntil: number?,
}

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 1152
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 672
local GAP = if PHONE then 8 else 16
local BODY_TOP = WindowParts.HEADER_HEIGHT + GAP
local LEFT_WIDTH = if PHONE then 296 else 360
local EQUIP_HEIGHT = if PHONE then HEIGHT - BODY_TOP else 420
local SHADOW_WIDTH = if PHONE then 102 else 140 -- under your feet
local GRID_PADDING = if PHONE then 14 else 18
local GRID_COLUMNS = if PHONE then 8 else 10
local GRID_GAP = if PHONE then 6 else 8
local EQUIP_SLOT = if PHONE then 62 else 60
local EQUIP_SLOT_GAP = if PHONE then 26 else 27
local HOTBAR_SLOT = if PHONE then 48 else 58
local HOTBAR_GAP = if PHONE then 6 else 8
local HOTBAR_WIDTH = Hotbar.SLOTS * HOTBAR_SLOT + (Hotbar.SLOTS - 1) * HOTBAR_GAP + 40
local HOTBAR_HEIGHT = HOTBAR_SLOT + 66
local TOTAL_HEIGHT = if PHONE then HEIGHT else HEIGHT + 16 + HOTBAR_HEIGHT
local DRAG_START = 6 -- pixels the pointer moves before a press becomes a drag
local HOLD_TIME = 0.3 -- seconds to hold an item before it drags in a phone's bag
local FADED = 0.75 -- icon transparency for hotbar keys you have none of

local LEFT_SLOTS = { "Helmet", "Chest", "Legs", "Boots" }
local RIGHT_SLOTS = { "Weapon", "OffHand", "Ring", "Amulet" }

-- The filter chips and the kinds each one shows (nil = everything).
local FILTERS: { { label: string, kind: ItemDefs.ItemKind? } } = {
	{ label = "All", kind = nil },
	{ label = "Weapons", kind = "Weapon" },
	{ label = "Armour", kind = "Armor" },
	{ label = "Accessories", kind = "Accessory" },
	{ label = "Consumables", kind = "Consumable" },
	{ label = "Materials", kind = "Material" },
	{ label = "Tools", kind = "Tool" },
}

local player = Players.LocalPlayer

local Inventory = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local statLabel = ItemText.stat

local function rarityColor(def: ItemDef?): Color3
	return if def then Theme.RARITY_COLORS[def.rarity] or Theme.TEXT else Theme.DIM
end

-- Why you can't put `def` on right now (nil if you can).
local function equipProblem(def: ItemDef): string?
	if def.class and player:GetAttribute("CharacterClass") ~= def.class then
		return `{def.class} only`
	end
	local need = def.requires
	if need and SkillMath.levelFromXp(getNumber(`Xp_{need.skill}`)) < need.level then
		return `Needs {need.skill} {need.level}`
	end
	return nil
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local pointer = WindowParts.pointer

function Inventory.build(parent: ScreenGui, close: () -> (), tooltip: WindowParts.Tooltip): View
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
	-- Coins, beside the close button.
	WindowParts.purse(header.right).LayoutOrder = -1
	WindowParts.closeButton(header.right, "Inventory", close)

	local cells: { Cell } = {}
	local cellsFrame: GuiObject
	local bagCells: { Cell } = {}
	local equipCells: { Cell } = {}
	local hotbarCells: { Cell } = {}
	local drag: Drag? = nil
	local filter: ItemDefs.ItemKind? = nil
	local menu: WindowParts.ContextMenu
	local popup = EnhancePopup.build(root)

	-- Builds the inside of a slot: the 3D icon, a gem for items with no
	-- look, and the stack count.
	local function makeCell(
		button: TextButton,
		stroke: UIStroke,
		spot: Spot,
		iconScale: number
	): Cell
		local icon = Widgets.make("ViewportFrame", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(iconScale, iconScale),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(170, 160, 150),
			LightColor = Color3.fromRGB(255, 244, 228),
			LightDirection = Vector3.new(-1, -1, -1),
			Visible = false,
			ZIndex = 2,
			Parent = button,
		})
		local gem = Widgets.diamond(button, 16, Theme.TEXT, Theme.SILVER)
		gem.Name = "Gem"
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		gem.Position = UDim2.fromScale(0.5, 0.5)
		gem.BackgroundTransparency = 0.15
		gem.Visible = false
		gem.ZIndex = 2
		local count = Widgets.label(button, "", 12, Theme.TEXT, Theme.FONT_BOLD)
		count.Name = "Count"
		count.AnchorPoint = Vector2.new(1, 1)
		count.Position = UDim2.new(1, -5, 1, -2)
		count.Size = UDim2.fromOffset(30, 14)
		count.TextXAlignment = Enum.TextXAlignment.Right
		count.TextStrokeTransparency = 0.5
		count.Visible = false
		count.ZIndex = 4
		local cell: Cell = {
			spot = spot,
			button = button,
			stroke = stroke,
			icon = icon,
			gem = gem,
			count = count,
			key = nil,
			empty = nil,
			drawnId = nil,
			edgeColor = Theme.SILVER,
			edgeTransparency = 0.6,
		}
		table.insert(cells, cell)
		return cell
	end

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
		-- Wide enough to go behind the slots, so a shield isn't cut off.
		Size = UDim2.fromOffset(LEFT_WIDTH - 34, 330),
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
		Size = UDim2.fromOffset(SHADOW_WIDTH, 18),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		Parent = equip,
	})
	Widgets.corner(shadow, 9)

	local function buildColumn(names: { string }, side: number)
		local column = Widgets.make("Frame", {
			Name = if side == 0 then "LeftSlots" else "RightSlots",
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.new(side, 0, 0, 40),
			Size = UDim2.fromOffset(EQUIP_SLOT, 330),
			BackgroundTransparency = 1,
			Parent = equip,
		})
		-- Spread the four slots down the avatar's height.
		Widgets.list(
			column,
			Enum.FillDirection.Vertical,
			EQUIP_SLOT_GAP,
			Enum.HorizontalAlignment.Center
		)
		for order, name in names do
			local label = ItemDefs.SLOT_LABELS[name] or name
			local holder = Widgets.make("Frame", {
				Name = name,
				Size = UDim2.fromOffset(EQUIP_SLOT, EQUIP_SLOT),
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Parent = column,
			})
			local slot, stroke = Widgets.slot(holder, "Slot", EQUIP_SLOT)
			local hint = Widgets.label(slot, label, 11, Theme.DIM, Theme.FONT_BOLD)
			hint.Name = "Empty"
			hint.Size = UDim2.fromScale(1, 1)
			hint.TextXAlignment = Enum.TextXAlignment.Center
			local index = table.find(ItemDefs.EQUIP_SLOTS, name :: any) or 1
			local cell = makeCell(slot, stroke, { kind = "equip", index = index }, 0.9)
			cell.empty = hint
			equipCells[index] = cell
		end
	end
	buildColumn(LEFT_SLOTS, 0)
	buildColumn(RIGHT_SLOTS, 1)

	local statValues: { [string]: TextLabel } = {}
	if not PHONE then
		local statsBox, stats = Widgets.panel(root, "Stats")
		statsBox.Position = UDim2.fromOffset(0, BODY_TOP + EQUIP_HEIGHT + 16)
		statsBox.Size = UDim2.fromOffset(LEFT_WIDTH, HEIGHT - BODY_TOP - EQUIP_HEIGHT - 16)
		-- Nine stats, three to a row: 3 * 41 + 2 * 6 = 135 of the 136 there.
		Widgets.padding(stats, 14, 12)
		Widgets.make("UIGridLayout", {
			CellSize = UDim2.new(1 / 3, -4, 0, 41),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = stats,
		})
		for index, stat: StatName in Config.STATS do
			local tile = WindowParts.row(stats, 41, index)
			local name = Widgets.label(tile, statLabel(stat), 12, Theme.MUTED, Theme.FONT_BOLD)
			name.Position = UDim2.fromOffset(10, 4)
			name.Size = UDim2.new(1, -14, 0, 15)
			local value = Widgets.label(tile, "0", 16, Theme.TEXT, Theme.FONT_HEAVY)
			value.Position = UDim2.fromOffset(10, 19)
			value.Size = UDim2.new(1, -14, 0, 19)
			statValues[stat] = value
		end
	end

	-- Right: the bag.
	local gridBox, grid = Widgets.panel(root, "Items", true)
	gridBox.Position = UDim2.fromOffset(LEFT_WIDTH + GAP, BODY_TOP)
	gridBox.Size = UDim2.fromOffset(WIDTH - LEFT_WIDTH - GAP, HEIGHT - BODY_TOP)
	Widgets.padding(grid, GRID_PADDING, GRID_PADDING)
	local gridTitle = Widgets.titleRule(grid, "Items")
	local countLabel = Widgets.label(gridTitle, `0 / {Bag.SLOTS}`, 12, Theme.MUTED)
	countLabel.AutomaticSize = Enum.AutomaticSize.X
	countLabel.Size = UDim2.fromOffset(0, 16)
	countLabel.LayoutOrder = 4

	local refreshItems: () -> ()
	local filterLabels = {}
	for index, info in FILTERS do
		filterLabels[index] = info.label
	end
	local chips = WindowParts.chips(grid, filterLabels, function(index)
		filter = FILTERS[index].kind
		refreshItems()
	end)
	chips.Position = UDim2.fromOffset(0, 36)

	local gridWidth = WIDTH - LEFT_WIDTH - GAP - 2 * GRID_PADDING
	if PHONE then
		-- The count goes beside the coins, so the bag gets the title's room.
		countLabel.LayoutOrder = -2
		countLabel.Parent = header.right
		gridTitle.Visible = false
		chips.Position = UDim2.new()
		local top = WindowParts.CHIP_HEIGHT + 8
		cellsFrame = Widgets.make("ScrollingFrame", {
			Name = "Grid",
			Position = UDim2.fromOffset(0, top),
			Size = UDim2.new(1, 0, 1, -(top + HOTBAR_SLOT + 36)),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.SILVER,
			ScrollBarImageTransparency = 0.5,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			Parent = grid,
		})
		-- (Room for the slots' edges and the scroll bar.)
		Widgets.make("UIPadding", {
			PaddingLeft = UDim.new(0, 1),
			PaddingTop = UDim.new(0, 1),
			PaddingBottom = UDim.new(0, 1),
			Parent = cellsFrame,
		})
		gridWidth -= 10
	else
		cellsFrame = Widgets.make("Frame", {
			Name = "Grid",
			Position = UDim2.fromOffset(0, 86),
			Size = UDim2.new(1, 0, 1, -86 - 22),
			BackgroundTransparency = 1,
			Parent = grid,
		})
	end
	local cellSize = math.floor((gridWidth - (GRID_COLUMNS - 1) * GRID_GAP) / GRID_COLUMNS)
	Widgets.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(cellSize, cellSize),
		CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
		FillDirectionMaxCells = GRID_COLUMNS,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = cellsFrame,
	})
	for index = 1, Bag.SLOTS do
		local button, stroke = Widgets.slot(cellsFrame, `Cell{index}`, cellSize)
		button.LayoutOrder = index
		local cell = makeCell(button, stroke, { kind = "bag", index = index }, 0.86)
		local key = Widgets.keycap(button, "")
		key.Position = UDim2.fromOffset(3, 3)
		key.Visible = false
		cell.key = key
		bagCells[index] = cell
	end

	-- Below: the hotbar, a box of its own (on a phone, the bottom of the bag's).
	local hotbarContent: Frame
	if PHONE then
		hotbarContent = Widgets.make("Frame", {
			Name = "Hotbar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, HOTBAR_SLOT + 28),
			BackgroundTransparency = 1,
			Parent = grid,
		})
	else
		local hotbarBox, content = Widgets.panel(root, "Hotbar", true)
		hotbarBox.AnchorPoint = Vector2.new(0.5, 0)
		hotbarBox.Position = UDim2.new(0.5, 0, 0, HEIGHT + 16)
		hotbarBox.Size = UDim2.fromOffset(HOTBAR_WIDTH, HOTBAR_HEIGHT)
		Widgets.padding(content, 20, 14)
		hotbarContent = content
	end
	Widgets.titleRule(hotbarContent, "Hotbar")
	local hotbarRow = Widgets.make("Frame", {
		Name = "Slots",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, HOTBAR_SLOT),
		BackgroundTransparency = 1,
		Parent = hotbarContent,
	})
	Widgets.list(hotbarRow, Enum.FillDirection.Horizontal, HOTBAR_GAP)
	for slot = 1, Hotbar.SLOTS do
		local button, stroke = Widgets.slot(hotbarRow, `Slot{slot}`, HOTBAR_SLOT)
		button.LayoutOrder = slot
		local key = Widgets.label(button, "", 12, Theme.MUTED, Theme.FONT_BOLD)
		Keybinds.label(key, Hotbar.ACTIONS[slot])
		key.Position = UDim2.fromOffset(5, 2)
		key.Size = UDim2.fromOffset(16, 14)
		key.ZIndex = 5
		hotbarCells[slot] = makeCell(button, stroke, { kind = "hotbar", index = slot }, 0.86)
	end

	-- What's in each spot -----------------------------------------------------

	local function stackAt(spot: Spot): Stack?
		local data = Items.data()
		if spot.kind == "bag" then
			return Bag.get(data, spot.index)
		elseif spot.kind == "equip" then
			return data.equipped[ItemDefs.EQUIP_SLOTS[spot.index]]
		end
		if spot.index == 1 then
			return data.equipped.Weapon
		end
		local id = Hotbar.boundId(spot.index)
		return if id then { id = id, n = Items.count(id) } else nil
	end

	-- The slot under the pointer. (In a filtered bag several empty cells
	-- can stand for the same bag slot, so the cell, not its spot, says
	-- which one the pointer is on.)
	local function cellAt(at: Vector2): Cell?
		local inBag = WindowParts.isOver(parent, cellsFrame, at)
		for _, cell in cells do
			if cell.spot.kind == "bag" and not inBag then
				continue -- (scrolled out of sight)
			elseif WindowParts.isOver(parent, cell.button, at) then
				return cell
			end
		end
		return nil
	end

	local function sameSpot(a: Spot, b: Spot): boolean
		return a.kind == b.kind and a.index == b.index
	end

	-- Could the dragged item land on `to`?
	local function canLand(from: Spot, stack: Stack, to: Spot): boolean
		if sameSpot(from, to) then
			return false
		end
		local def = ItemDefs.get(stack.id)
		if to.kind == "bag" then
			-- Index 0: an empty cell with no free bag slot behind it.
			return from.kind ~= "hotbar" and to.index >= 1
		elseif to.kind == "equip" then
			return from.kind == "bag" and def ~= nil and def.slot == ItemDefs.EQUIP_SLOTS[to.index]
		end
		if to.index == 1 then
			return false
		end
		return from.kind == "hotbar"
			or (from.kind == "bag" and def ~= nil and ItemDefs.canHotbar(def))
	end

	-- Tooltips ------------------------------------------------------------------

	local function compareLines(def: ItemDef, plus: number, lines: { TooltipLine })
		local slotName = def.slot
		if slotName == nil then
			return
		end
		local worn = Items.data().equipped[slotName]
		local wornDef = if worn then ItemDefs.get(worn.id) else nil
		if worn == nil or wornDef == nil then
			table.insert(lines, { text = "Nothing worn there yet", color = Theme.DIM, size = 12 })
			return
		end
		local wornPlus = worn.plus or 0
		if wornDef.id == def.id and wornPlus == plus then
			return
		end
		local newStats = Enhance.stats(def, plus)
		local wornStats = Enhance.stats(wornDef, wornPlus)
		local wornName = Enhance.name(wornDef, wornPlus)
		local any = false
		for _, stat: StatName in Config.STATS do
			local new = newStats[stat] or 0
			local old = wornStats[stat] or 0
			if new ~= old then
				any = true
				table.insert(lines, {
					text = `{ItemText.bonus(stat, new - old)} vs {wornName}`,
					color = if new > old then Theme.GOOD else Theme.BAD,
					size = 12,
				})
			end
		end
		if not any then
			table.insert(lines, { text = `Same stats as {wornName}`, color = Theme.DIM, size = 12 })
		end
	end

	-- `beside`: the menu it goes with, when there's no mouse.
	local function showTooltip(spot: Spot, beside: GuiObject?)
		local stack = stackAt(spot)
		if stack == nil then
			return
		end
		local def = ItemDefs.get(stack.id)
		if def == nil then
			tooltip.show({
				{ text = "Unknown item", color = Theme.DIM, size = 15, title = true },
				{ text = stack.id, color = Theme.MUTED, size = 12 },
			}, beside)
			return
		end
		local plus = stack.plus or 0
		local kind = ItemDefs.KIND_LABELS[def.kind] or def.kind
		local slotName = def.slot
		local where = if slotName and def.kind ~= "Weapon"
			then ` · {ItemDefs.SLOT_LABELS[slotName]}`
			else ""
		local lines: { TooltipLine } = {
			{ text = Enhance.name(def, plus), color = rarityColor(def), size = 15, title = true },
			{ text = `{def.rarity} {kind}{where}`, color = Theme.MUTED, size = 12 },
		}
		for _, text in ItemText.effects(def, plus) do
			table.insert(lines, { text = text, color = Theme.TEXT, size = 14 })
		end
		if def.weapon then
			local worn = Items.data().equipped.Weapon
			local wornDef = if worn then ItemDefs.get(worn.id) else nil
			local total = PlayerStats.damageWith(
				Enhance.stats(def, plus),
				if worn and wornDef then Enhance.stats(wornDef, worn.plus) else {}
			)
			table.insert(lines, {
				text = `Hits for {ItemText.number(total)} with your bonuses`,
				color = Theme.MUTED,
				size = 12,
			})
		end
		if spot.kind ~= "equip" and not (spot.kind == "hotbar" and spot.index == 1) then
			compareLines(def, plus, lines)
		end
		local need = def.requires
		if need then
			local met = equipProblem(def) == nil
			table.insert(lines, {
				text = `Needs {need.skill} level {need.level}`,
				color = if met then Theme.MUTED else Theme.BAD,
				size = 12,
			})
		end
		if def.note ~= "" then
			table.insert(lines, { text = def.note, color = Theme.MUTED, size = 12 })
		end
		if spot.kind == "bag" and stack.n > 1 then
			table.insert(
				lines,
				{ text = `{stack.n} in this stack`, color = Theme.MUTED, size = 12 }
			)
		elseif spot.kind == "hotbar" and spot.index > 1 then
			table.insert(lines, { text = `{stack.n} in your bag`, color = Theme.MUTED, size = 12 })
		end
		local key = Hotbar.slotOf(def.id)
		if beside then
			tooltip.show(lines, beside)
			return
		end
		if key and spot.kind ~= "hotbar" then
			table.insert(
				lines,
				{ text = `On hotbar key {Hotbar.keyText(key)}`, color = Theme.GOOD, size = 12 }
			)
		end
		local tip = if spot.kind == "equip"
			then "Worn · drag to the bag to take it off"
			elseif spot.kind == "hotbar" and spot.index == 1 then "This key is always your weapon"
			elseif spot.kind == "hotbar" then "Drag off the hotbar to clear the key"
			elseif def.slot then "Drag onto its slot to wear it · click for more"
			elseif
				ItemDefs.canHotbar(def)
			then "Drag onto the hotbar to bind a key · click for more"
			else "Click for more"
		table.insert(lines, { text = tip, color = Theme.DIM, size = 12 })
		tooltip.show(lines)
	end

	-- Drawing -------------------------------------------------------------------

	-- Shows `stack` in `cell` (nil = empty). `faded` greys it out.
	local function drawCell(cell: Cell, stack: Stack?, faded: boolean, countText: string?)
		local id = if stack then stack.id else nil
		local def = if id then ItemDefs.get(id) else nil
		if cell.drawnId ~= id then
			cell.drawnId = id
			local drawn = false
			if def then
				drawn = ItemIcon.item(cell.icon, def)
			end
			cell.icon.Visible = drawn
			cell.gem.Visible = stack ~= nil and not drawn
			cell.gem.BackgroundColor3 = rarityColor(def)
		end
		cell.icon.ImageTransparency = if faded then FADED else 0
		cell.gem.BackgroundTransparency = if faded then FADED else 0.15
		cell.count.Text = countText or ""
		cell.count.Visible = countText ~= nil
		cell.count.TextTransparency = if faded then 0.5 else 0
		local empty = cell.empty
		if empty then
			empty.Visible = stack == nil
		end
		cell.edgeColor = if stack then rarityColor(def) else Theme.SILVER
		cell.edgeTransparency = if stack == nil then 0.65 elseif faded then 0.75 else 0.3
		cell.stroke.Color = cell.edgeColor
		cell.stroke.Transparency = cell.edgeTransparency
	end

	-- Lights up where a dragged item could go.
	-- While dragging, only the box under the pointer lights up: in the
	-- accent if the item can go there, red if it can't.
	local function paintTargets(over: Cell?)
		local current = drag
		for _, cell in cells do
			local color, transparency = cell.edgeColor, cell.edgeTransparency
			if current and current.ghost then
				if cell == over and not sameSpot(current.from, cell.spot) then
					local fits = canLand(current.from, current.stack, cell.spot)
					color, transparency = if fits then Theme.ACCENT else Theme.BAD, 0
				end
			elseif cell.spot.kind == "hotbar" and cell.spot.index == Hotbar.heldSlot() then
				color, transparency = Theme.ACCENT, 0
			end
			cell.stroke.Color = color
			cell.stroke.Transparency = transparency
		end
	end

	-- What the corner of a slot says: how far gear is enhanced, or how many
	-- there are.
	local function cornerText(stack: Stack?): string?
		if stack == nil then
			return nil
		elseif stack.plus then
			return `+{stack.plus}`
		end
		return if stack.n ~= 1 then tostring(stack.n) else nil
	end

	local function matches(stack: Stack?): boolean
		if filter == nil or stack == nil then
			return true
		end
		local def = ItemDefs.get(stack.id)
		return def ~= nil and def.kind == filter
	end

	refreshItems = function()
		local data = Items.data()
		-- The bag is always packed from the first slot (Bag.pack). The grid
		-- shows only the items the chosen tab matches, packed the same way;
		-- each cell remembers which bag slot it shows. Empty cells stand
		-- for the first free slot (0 if the bag is full).
		local used = 0
		local shown: { number } = {}
		for slot = 1, Bag.SLOTS do
			local stack = Bag.get(data, slot)
			if stack then
				used += 1
				if matches(stack) then
					table.insert(shown, slot)
				end
			end
		end
		local free = Bag.firstEmpty(data) or 0
		for index, cell in bagCells do
			local slot = shown[index]
			cell.spot.index = slot or free
			local stack = if slot then Bag.get(data, slot) else nil
			drawCell(cell, stack, false, cornerText(stack))
			local key = cell.key
			if key then
				local hotbarSlot = if stack then Hotbar.slotOf(stack.id) else nil
				key.Visible = hotbarSlot ~= nil
				key.Text = if hotbarSlot then Hotbar.keyText(hotbarSlot) else ""
			end
		end
		countLabel.Text = `{used} / {Bag.SLOTS}`

		local worn = 0
		for index, cell in equipCells do
			local stack = data.equipped[ItemDefs.EQUIP_SLOTS[index]]
			if stack then
				worn += 1
			end
			drawCell(cell, stack, false, cornerText(stack))
		end
		filledLabel.Text = `{worn} of {#ItemDefs.EQUIP_SLOTS} slots`

		for _, cell in hotbarCells do
			local stack = stackAt(cell.spot)
			local empty = stack ~= nil and stack.n <= 0
			drawCell(cell, stack, empty, cornerText(stack))
		end
		local current = drag
		paintTargets(if current and current.ghost then cellAt(pointer()) else nil)
	end

	-- The avatar only redraws when what you wear changes (it copies your
	-- whole character).
	local avatarKey = ""
	local function refreshAvatar()
		local character = player.Character
		if character == nil then
			return
		end
		local parts = { tostring(character) }
		local weapon = character:FindFirstChild("Weapon")
		table.insert(parts, if weapon then tostring(weapon:GetAttribute("WeaponId")) else "-")
		local held = character:FindFirstChild("HeldTool")
		table.insert(parts, if held then tostring(held:GetAttribute("ItemId")) else "-")
		table.insert(parts, tostring(character:GetAttribute("WeaponDrawn")))
		table.insert(parts, tostring(character:GetAttribute(WornArmor.ATTRIBUTE)))
		local key = table.concat(parts, "|")
		if key ~= avatarKey then
			avatarKey = key
			ItemIcon.avatar(avatar, character)
		end
	end

	-- The click menu --------------------------------------------------------------

	menu = WindowParts.contextMenu(parent, tooltip.hide)

	local function openMenu(spot: Spot, at: Vector2)
		local stack = stackAt(spot)
		if stack == nil or (spot.kind == "hotbar" and spot.index == 1) then
			return
		end
		local def = ItemDefs.get(stack.id)
		local plus = stack.plus or 0
		local options: { WindowParts.MenuOption } = {}
		if def and Enhance.can(def) and spot.kind ~= "hotbar" then
			local worn = spot.kind == "equip"
			table.insert(options, {
				label = "Enhance",
				run = function()
					popup.open(def.id, plus, worn)
				end,
				blocked = if plus >= Enhance.MAX then "Max level" else nil,
			})
		end
		if spot.kind == "hotbar" then
			table.insert(options, {
				label = "Remove from hotbar",
				run = function()
					Items.bind(spot.index, nil)
				end,
			})
		elseif spot.kind == "equip" then
			local slotName = ItemDefs.EQUIP_SLOTS[spot.index]
			table.insert(options, {
				label = "Unequip",
				run = function()
					Items.unequip(slotName, nil)
				end,
				blocked = if Bag.firstEmpty(Items.data()) == nil then "Bag full" else nil,
			})
			table.insert(options, {
				label = "Drop",
				danger = true,
				run = function()
					Items.dropEquipped(slotName)
				end,
			})
		else
			local from = spot.index
			if def and def.slot then
				table.insert(options, {
					label = "Equip",
					run = function()
						Items.equip(from)
					end,
					blocked = equipProblem(def),
				})
			end
			if def and def.use then
				table.insert(options, {
					label = "Use",
					run = function()
						Consumables.use(def.id)
					end,
				})
			end
			if def and ItemDefs.canHotbar(def) then
				local bound = Hotbar.slotOf(def.id)
				if bound then
					table.insert(options, {
						label = "Remove from hotbar",
						run = function()
							Items.bind(bound, nil)
						end,
					})
				else
					table.insert(options, {
						label = "Add to hotbar",
						run = function()
							Items.bindFirstFree(def.id)
						end,
						blocked = if Bag.freeHotbarSlot(Items.data()) == nil
							then "Hotbar full"
							else nil,
					})
				end
			end
			if stack.n > 1 then
				table.insert(options, {
					label = "Drop one",
					danger = true,
					run = function()
						Items.dropFromBag(from, 1)
					end,
				})
				table.insert(options, {
					label = `Drop all ({stack.n})`,
					danger = true,
					run = function()
						Items.dropFromBag(from, nil)
					end,
				})
			else
				table.insert(options, {
					label = "Drop",
					danger = true,
					run = function()
						Items.dropFromBag(from, nil)
					end,
				})
			end
		end
		tooltip.hide()
		UiSounds.play("Hover")
		local title = if def then Enhance.name(def, plus) else stack.id
		menu.open(title, rarityColor(def), options, at)
		if Device.byTouch() then
			showTooltip(spot, menu.frame)
		end
	end

	-- Dragging --------------------------------------------------------------------

	local function endDrag()
		local current = drag
		drag = nil
		if current and current.ghost then
			current.ghost:Destroy()
		end
		if cellsFrame:IsA("ScrollingFrame") then
			cellsFrame.ScrollingEnabled = true
		end
		paintTargets(nil)
	end

	-- The dragged item, under the pointer.
	local function makeGhost(current: Drag, at: Vector2): Frame
		tooltip.hide()
		menu.close()
		local made = Widgets.make("Frame", {
			Name = "DragGhost",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(at.X, at.Y),
			Size = UDim2.fromOffset(HOTBAR_SLOT, HOTBAR_SLOT),
			BackgroundColor3 = Theme.SLOT_HOVER,
			BackgroundTransparency = 0.15,
			ZIndex = 70,
			Parent = parent,
		})
		Widgets.corner(made, Theme.SLOT_RADIUS)
		local def = ItemDefs.get(current.stack.id)
		Widgets.stroke(made, rarityColor(def), 1, 0)
		local icon = Widgets.make("ViewportFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(170, 160, 150),
			LightColor = Color3.fromRGB(255, 244, 228),
			ZIndex = 71,
			Parent = made,
		})
		if def == nil or not ItemIcon.item(icon, def) then
			icon:Destroy()
			local gem = Widgets.diamond(made, 18, rarityColor(def), Theme.SILVER)
			gem.AnchorPoint = Vector2.new(0.5, 0.5)
			gem.Position = UDim2.fromScale(0.5, 0.5)
			gem.ZIndex = 71
		end
		current.ghost = made
		return made
	end

	-- A phone's bag: the item comes loose once it has been held a moment.
	local function pickUpAfterHold(current: Drag)
		task.wait(HOLD_TIME)
		if drag == current and current.ghost == nil and root.Visible then
			if cellsFrame:IsA("ScrollingFrame") then
				cellsFrame.ScrollingEnabled = false
			end
			Widgets.pop(makeGhost(current, current.start))
		end
	end

	-- Does what dropping the dragged item on `to` (nil = outside) means.
	local function land(from: Spot, stack: Stack, to: Spot?)
		if to == nil then
			if from.kind == "bag" then
				Items.dropFromBag(from.index, nil)
			elseif from.kind == "equip" then
				Items.dropEquipped(ItemDefs.EQUIP_SLOTS[from.index])
			elseif from.index > 1 then
				Items.bind(from.index, nil)
			end
			return
		end
		if not canLand(from, stack, to) then
			-- Off the hotbar onto anything else clears the key.
			if from.kind == "hotbar" and from.index > 1 and to.kind ~= "hotbar" then
				Items.bind(from.index, nil)
			end
			return
		end
		-- Plain strings: the type checker mis-narrows the kinds across these
		-- branches.
		local fromKind: string, toKind: string = from.kind, to.kind
		if fromKind == "bag" and toKind == "bag" then
			Items.move(from.index, to.index)
		elseif fromKind == "bag" and toKind == "equip" then
			local def = ItemDefs.get(stack.id)
			local problem = if def then equipProblem(def) else "Unknown item"
			if problem then
				Items.notice:fire(`{problem}.`)
				return
			end
			Items.equip(from.index)
		elseif fromKind == "equip" and toKind == "bag" then
			Items.unequip(ItemDefs.EQUIP_SLOTS[from.index], to.index)
		elseif toKind == "hotbar" then
			if fromKind == "hotbar" then
				Items.swapHotbar(from.index, to.index)
			else
				Items.bind(to.index, stack.id)
			end
		end
		UiSounds.play("Hover")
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
			if current.holdUntil and os.clock() < current.holdUntil then
				endDrag() -- scrolling
				return
			end
			ghost = makeGhost(current, at)
		end
		if ghost then
			ghost.Position = UDim2.fromOffset(at.X, at.Y)
		end
		paintTargets(cellAt(at))
	end)

	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if current == nil or not isPress(input) then
			return
		end
		local at = pointer(input)
		local moved = current.ghost ~= nil and (at - current.start).Magnitude >= DRAG_START
		endDrag()
		if not moved then
			-- A click (or, on a phone, a long press): the menu.
			openMenu(current.from, at)
			return
		end
		if WindowParts.isOver(parent, root, at) then
			local to = cellAt(at)
			if to then
				land(current.from, current.stack, to.spot)
			end
		else
			land(current.from, current.stack, nil)
		end
	end)

	-- Every slot: hover for the tooltip, press to drag or click, right-click
	-- for the menu.
	for _, cell in cells do
		local spot = cell.spot
		cell.button.MouseEnter:Connect(function()
			if drag ~= nil or menu.isOpen() or popup.isOpen() or Device.byTouch() then
				return
			end
			cell.button.BackgroundColor3 = Theme.SLOT_HOVER
			if stackAt(spot) then
				UiSounds.play("Hover")
				showTooltip(spot)
			end
		end)
		cell.button.MouseLeave:Connect(function()
			cell.button.BackgroundColor3 = Theme.SLOT
			tooltip.hide()
		end)
		cell.button.InputBegan:Connect(function(input)
			if not isPress(input) or drag ~= nil or popup.isOpen() then
				return
			end
			local stack = stackAt(spot)
			if stack == nil or (spot.kind == "hotbar" and spot.index == 1) then
				return
			end
			local mustHold = spot.kind == "bag" and cellsFrame:IsA("ScrollingFrame")
			local started: Drag = {
				-- A copy: a bag cell's slot can change while you drag.
				from = { kind = spot.kind, index = spot.index },
				stack = table.clone(stack),
				start = pointer(input),
				ghost = nil,
				holdUntil = if mustHold then os.clock() + HOLD_TIME else nil,
			}
			drag = started
			if mustHold then
				task.spawn(pickUpAfterHold, started)
			end
		end)
		cell.button.MouseButton2Click:Connect(function()
			if drag == nil and not popup.isOpen() then
				openMenu(spot, pointer())
			end
		end)
	end

	Items.changed:connect(function()
		if root.Visible then
			refreshItems()
			task.defer(refreshAvatar)
		end
	end)
	-- The server puts armour on your character a moment after that.
	local function watchArmor(character: Model)
		character:GetAttributeChangedSignal(WornArmor.ATTRIBUTE):Connect(function()
			if root.Visible then
				refreshAvatar()
			end
		end)
	end
	player.CharacterAdded:Connect(watchArmor)
	if player.Character then
		watchArmor(player.Character)
	end

	local function refresh()
		local level = CharLevel.levelFromXp(getNumber("CharXp"))
		WindowParts.fillHeader(header, level)
		refreshItems()
		refreshAvatar()
		for _, stat: StatName in Config.STATS do
			local value = statValues[stat]
			if value then
				value.Text = ItemText.value(stat, PlayerStats.get(stat))
			end
		end
	end

	return {
		root = root,
		refresh = refresh,
		closed = function()
			endDrag()
			popup.close()
			menu.close()
			tooltip.hide()
		end,
	}
end

return Inventory
