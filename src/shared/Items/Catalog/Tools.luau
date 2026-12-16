--!strict
-- Gathering and crafting tools. The skill NPCs hand out the starter ones.
-- Tools don't go in an equipment slot: carrying one in your bag is enough,
-- and gathering finds it with InventoryService.findTool. They never stack.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local IRON = Color3.fromRGB(150, 155, 165)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "StarterPickaxe",
		name = "Starter Pickaxe",
		kind = "Tool",
		rarity = "Common",
		tool = "Pickaxe",
		sellable = false,
		note = "A gift from the miner. Mines copper and iron.",
		icon = IconShapes.pickaxe(IRON),
	},
	{
		id = "StarterSickle",
		name = "Starter Sickle",
		kind = "Tool",
		rarity = "Common",
		tool = "Sickle",
		sellable = false,
		note = "A gift from the farmer. Harvests wheat and corn.",
		icon = IconShapes.sickle(IRON),
	},
	{
		id = "SmithHammer",
		name = "Smith's Hammer",
		kind = "Tool",
		rarity = "Common",
		tool = "Hammer",
		sellable = false,
		note = "A gift from the smith, for smelting and refining.",
		icon = IconShapes.hammer(Color3.fromRGB(95, 98, 108)),
	},
	{
		id = "StarterAxe",
		name = "Woodcutter's Axe",
		kind = "Tool",
		rarity = "Common",
		tool = "Axe",
		sellable = false,
		note = "Chops full-grown forest trees into logs.",
		icon = IconShapes.axe(IRON),
	},
	{
		id = "StarterRod",
		name = "Starter Rod",
		kind = "Tool",
		rarity = "Common",
		tool = "Rod",
		sellable = false,
		note = "A simple rod for the lake. Click to cast, click again when a fish bites.",
		icon = IconShapes.rod(),
	},
}

return rows
