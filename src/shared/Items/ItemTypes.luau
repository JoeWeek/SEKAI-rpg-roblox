--!strict
-- Types for the item catalog (see ItemDefs). Kept apart so the catalog
-- files under Catalog/ can use them without requiring ItemDefs.

local IconShapes = require(script.Parent.IconShapes)
local Types = require(script.Parent.Parent.Types)

export type ItemKind = "Weapon" | "Armor" | "Accessory" | "Consumable" | "Material" | "Tool"

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

-- The eight equipment slots in the Inventory.
export type EquipSlot =
	"Helmet"
	| "Chest"
	| "Legs"
	| "Boots"
	| "Weapon"
	| "OffHand"
	| "Ring"
	| "Amulet"

-- What a tool is for (gathering checks this, see InventoryService.findTool).
export type ToolKind = "Pickaxe" | "Sickle" | "Hammer" | "Axe" | "Rod"

-- A skill level an item needs before it can be equipped.
export type Requirement = {
	skill: Types.SkillName,
	level: number,
}

-- What a consumable does when you use it (ConsumableService).
export type Use = {
	vital: "Health" | "Mana",
	amount: number, -- how much it gives back in all
	seconds: number?, -- spread over this long (default: all at once)
	cooldown: number, -- seconds before you can use another of the same item
	stopsWhenHit: boolean?, -- taking damage ends it early
	sound: "Eat" | "Drink", -- Client/Audio/SoundList
}

-- One row in a Catalog/ file. Leave out what doesn't apply.
export type ItemRow = {
	id: string, -- never change it once players have the item: saves use it
	name: string?, -- weapons take theirs from the Weapons catalog
	kind: ItemKind,
	rarity: Rarity,
	note: string?, -- a line of flavour or what it does, for the tooltip
	stack: number?, -- most per bag slot (default Config.ITEMS.DEFAULT_STACK; gear and tools 1)
	sellable: boolean?, -- default true
	slot: EquipSlot?, -- gear: where it's worn
	-- Gear: flat stats added while it's worn (a weapon's damage comes from
	-- the Weapons catalog instead).
	stats: { [Types.StatName]: number }?,
	-- Gear: % added to each stat% while it's worn (see StatMath).
	bonus: { [Types.StatName]: number }?,
	requires: Requirement?,
	tool: ToolKind?,
	toolPower: number?, -- better tools gather faster (default 1)
	-- Tools: the gear tier (Config.TOOL_TIERS; default 0, the NPCs' starter
	-- tools). Tougher resources need a higher tier.
	tier: number?,
	use: Use?, -- consumables: what using one does (without it, nothing yet)
	icon: IconShapes.Look?, -- part-built look (see IconShapes)
}

-- A finished catalog entry (ItemDefs fills in the defaults).
export type ItemDef = {
	id: string,
	name: string,
	kind: ItemKind,
	rarity: Rarity,
	note: string,
	stack: number,
	sellable: boolean,
	slot: EquipSlot?,
	stats: { [Types.StatName]: number }?,
	bonus: { [Types.StatName]: number }?,
	requires: Requirement?,
	tool: ToolKind?,
	toolPower: number,
	tier: number,
	use: Use?,
	icon: IconShapes.Look?,
	weapon: string?, -- Weapons catalog id, for weapons
	class: Types.ClassName?, -- only this class can equip it
}

return nil
