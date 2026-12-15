--!strict
-- Gathered and crafted materials: ores, bars and crops. Gathering (the
-- skill NPCs' system) gives these with InventoryService.give.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local COPPER = Color3.fromRGB(196, 112, 68)
local IRON = Color3.fromRGB(165, 170, 180)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "CopperOre",
		name = "Copper Ore",
		kind = "Material",
		rarity = "Common",
		note = "Smelt two into a copper bar.",
		icon = IconShapes.ore(COPPER),
	},
	{
		id = "IronOre",
		name = "Iron Ore",
		kind = "Material",
		rarity = "Uncommon",
		note = "Smelt two into an iron bar.",
		icon = IconShapes.ore(Color3.fromRGB(150, 110, 95)),
	},
	{
		id = "CopperBar",
		name = "Copper Bar",
		kind = "Material",
		rarity = "Common",
		note = "Smelted copper, ready for the smith.",
		icon = IconShapes.bar(COPPER),
	},
	{
		id = "IronBar",
		name = "Iron Bar",
		kind = "Material",
		rarity = "Uncommon",
		note = "Smelted iron, ready for the smith.",
		icon = IconShapes.bar(IRON),
	},
	{
		id = "Wheat",
		name = "Wheat",
		kind = "Material",
		rarity = "Common",
		note = "Golden sheaves from the north field.",
		icon = IconShapes.wheat(),
	},
	{
		id = "Corn",
		name = "Corn",
		kind = "Material",
		rarity = "Common",
		note = "Sweet corn from the south field.",
		icon = IconShapes.corn(),
	},
	{
		id = "Berries",
		name = "Berries",
		kind = "Material",
		rarity = "Common",
		note = "Picked from the bushes by the forest.",
		icon = IconShapes.berries(Color3.fromRGB(120, 40, 110)),
	},
	{
		id = "Apple",
		name = "Apple",
		kind = "Material",
		rarity = "Common",
		note = "Crisp and red, from the orchard.",
		icon = IconShapes.apple(Color3.fromRGB(190, 40, 40)),
	},
}

return rows
