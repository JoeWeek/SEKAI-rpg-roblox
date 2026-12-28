--!strict
-- The item catalog: every item that can be in a bag, one entry per id.
--
--   ItemDefs.get("HealthPotion")   the entry, or nil
--   ItemDefs.all()                 every entry, sorted by kind then name
--   ItemDefs.find("iron sword")    by id or name, ignoring case and spaces
--
-- The entries live in Catalog/, one file per kind (Weapons, Armor,
-- Accessories, Consumables, Materials, Tools). To add an item, add a row
-- to the right file; see ItemTypes.ItemRow for the fields. Weapons get
-- their name, damage and look from the Weapons catalog.
--
-- Shared, so the Inventory can show names and tooltips; the server decides
-- what each player actually has (InventoryService).

local Config = require(script.Parent.Parent.Config)
local Types = require(script.Parent.Parent.Types)
local ItemTypes = require(script.Parent.ItemTypes)
local Weapons = require(script.Parent.Weapons)

export type ItemDef = ItemTypes.ItemDef
export type ItemKind = ItemTypes.ItemKind
export type Rarity = ItemTypes.Rarity
export type EquipSlot = ItemTypes.EquipSlot
export type ToolKind = ItemTypes.ToolKind

local catalogFolder = script.Parent:WaitForChild("Catalog")
local CATALOG_FILES =
	{ "Weapons", "Armor", "Accessories", "Consumables", "Materials", "Fish", "Tools" }

-- Equipment slots, in the order the Inventory shows them (left column,
-- then right column).
local EQUIP_SLOTS: { EquipSlot } =
	{ "Helmet", "Chest", "Legs", "Boots", "Weapon", "OffHand", "Ring", "Amulet" }
table.freeze(EQUIP_SLOTS)

local SLOT_LABELS: { [string]: string } = {
	Helmet = "Helmet",
	Chest = "Chest",
	Legs = "Legs",
	Boots = "Boots",
	Weapon = "Weapon",
	OffHand = "Off-hand",
	Ring = "Ring",
	Amulet = "Amulet",
}
table.freeze(SLOT_LABELS)

local RARITIES: { Rarity } = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
table.freeze(RARITIES)

local KINDS: { ItemKind } = { "Weapon", "Armor", "Accessory", "Consumable", "Material", "Tool" }
table.freeze(KINDS)

local KIND_LABELS: { [string]: string } = {
	Weapon = "Weapon",
	Armor = "Armour",
	Accessory = "Accessory",
	Consumable = "Consumable",
	Material = "Material",
	Tool = "Tool",
}
table.freeze(KIND_LABELS)

local GEAR_KINDS: { [string]: boolean } = { Weapon = true, Armor = true, Accessory = true }

local byId: { [string]: ItemDef } = {}
local sorted: { ItemDef } = {}

local function add(row: ItemTypes.ItemRow, source: string)
	assert(byId[row.id] == nil, `ItemDefs: {row.id} is in the catalog twice ({source})`)
	assert(table.find(KINDS, row.kind), `ItemDefs: {row.id} has an unknown kind "{row.kind}"`)
	assert(
		table.find(RARITIES, row.rarity),
		`ItemDefs: {row.id} has an unknown rarity "{row.rarity}"`
	)

	local isGear = GEAR_KINDS[row.kind] == true
	local slot: EquipSlot? = row.slot
	local name = row.name
	local weaponId: string? = nil
	local class: Types.ClassName? = nil
	local stats: { [Types.StatName]: number }? = row.stats
	if row.kind == "Weapon" then
		local weapon = Weapons.get(row.id)
		assert(weapon, `ItemDefs: weapon {row.id} isn't in the Weapons catalog`)
		name = name or weapon.displayName
		slot = "Weapon"
		weaponId = weapon.id
		class = weapon.class
		local all: { [Types.StatName]: number } = if stats then table.clone(stats) else {}
		all["Damage" :: Types.StatName] = weapon.damage
		stats = all
	end
	if stats then
		table.freeze(stats)
	end
	assert(name, `ItemDefs: {row.id} needs a name`)
	assert(not isGear or slot ~= nil, `ItemDefs: {row.id} is gear, so it needs a slot`)
	assert(slot == nil or table.find(EQUIP_SLOTS, slot), `ItemDefs: {row.id} has an unknown slot`)

	local stack = if isGear or row.kind == "Tool"
		then 1
		else row.stack or Config.ITEMS.DEFAULT_STACK
	local def: ItemDef = {
		id = row.id,
		name = name,
		kind = row.kind,
		rarity = row.rarity,
		note = row.note or "",
		stack = math.max(1, math.floor(stack)),
		sellable = row.sellable ~= false,
		slot = slot,
		stats = stats,
		requires = row.requires,
		tool = row.tool,
		toolPower = row.toolPower or 1,
		tier = row.tier or 0,
		use = row.use,
		icon = row.icon,
		weapon = weaponId,
		class = class,
	}
	if row.use then
		assert(row.kind == "Consumable", `ItemDefs: {row.id} has a use, so it's a Consumable`)
		assert(
			(row.use.seconds or 0) <= row.use.cooldown,
			`ItemDefs: {row.id} can't last longer than its cooldown`
		)
		table.freeze(row.use)
	end
	table.freeze(def)
	byId[def.id] = def
	table.insert(sorted, def)
end

for _, fileName in CATALOG_FILES do
	local module = catalogFolder:WaitForChild(fileName)
	local rows = (require :: any)(module) :: { ItemTypes.ItemRow }
	for _, row in rows do
		add(row, fileName)
	end
end
-- Every weapon is an item, even one nobody gave a row.
for _, id in Weapons.ids() do
	if byId[id] == nil then
		add({ id = id, kind = "Weapon", rarity = "Common" }, "Weapons catalog")
	end
end

table.sort(sorted, function(a, b)
	local kindA, kindB = table.find(KINDS, a.kind) or 0, table.find(KINDS, b.kind) or 0
	if kindA ~= kindB then
		return kindA < kindB
	end
	local rarityA, rarityB =
		table.find(RARITIES, a.rarity) or 0, table.find(RARITIES, b.rarity) or 0
	if rarityA ~= rarityB then
		return rarityA < rarityB
	end
	return a.name < b.name
end)
table.freeze(sorted)

local ItemDefs = {
	EQUIP_SLOTS = EQUIP_SLOTS,
	SLOT_LABELS = SLOT_LABELS,
	RARITIES = RARITIES,
	KINDS = KINDS,
	KIND_LABELS = KIND_LABELS,
}

function ItemDefs.get(id: string): ItemDef?
	return byId[id]
end

-- Every item, sorted by kind, then rarity, then name.
function ItemDefs.all(): { ItemDef }
	return sorted
end

local function squash(text: string): string
	return (text:lower():gsub("[%s'_%-]", ""))
end

-- Finds an item by id or name, ignoring case, spaces and apostrophes
-- ("iron sword", "IronSword", "smiths hammer"). Falls back to the first
-- item whose id or name contains the text ("potion").
function ItemDefs.find(text: string): ItemDef?
	local wanted = squash(text)
	if wanted == "" then
		return nil
	end
	for _, def in sorted do
		if squash(def.id) == wanted or squash(def.name) == wanted then
			return def
		end
	end
	for _, def in sorted do
		if squash(def.id):find(wanted, 1, true) or squash(def.name):find(wanted, 1, true) then
			return def
		end
	end
	return nil
end

-- True for weapons, armour and accessories (things worn in a slot).
function ItemDefs.isGear(def: ItemDef): boolean
	return def.slot ~= nil
end

-- True for things that can go on the hotbar (consumables and tools).
function ItemDefs.canHotbar(def: ItemDef): boolean
	return def.kind == "Consumable" or def.kind == "Tool"
end

table.freeze(ItemDefs)

return ItemDefs
