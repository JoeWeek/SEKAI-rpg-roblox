--!strict
-- Gathered and crafted materials: ores, coal, bars, logs, crops and forest
-- forage (gathering gives these with InventoryService.give), and what mobs
-- drop.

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
		note = "Smelt two with a lump of coal into a copper bar.",
		icon = IconShapes.ore(COPPER),
	},
	{
		id = "IronOre",
		name = "Iron Ore",
		kind = "Material",
		rarity = "Uncommon",
		note = "Smelt two with a lump of coal into an iron bar.",
		icon = IconShapes.ore(Color3.fromRGB(150, 110, 95)),
	},
	{
		id = "Coal",
		name = "Coal",
		kind = "Material",
		rarity = "Common",
		note = "Burns hot. The furnace needs it to smelt ore into bars.",
		icon = IconShapes.coal(),
	},
	{
		id = "CopperBar",
		name = "Copper Bar",
		kind = "Material",
		rarity = "Common",
		note = "Smelted copper. The Smith forges it into tools and a sword.",
		icon = IconShapes.bar(COPPER),
	},
	{
		id = "IronBar",
		name = "Iron Bar",
		kind = "Material",
		rarity = "Uncommon",
		note = "Smelted iron. The Smith forges it into arms and armour.",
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
	{
		id = "Logs",
		name = "Logs",
		kind = "Material",
		rarity = "Common",
		note = "Cut from a full-grown forest tree. Handles and hilts start here.",
		icon = IconShapes.logs(),
	},
	{
		id = "Blackberries",
		name = "Blackberries",
		kind = "Material",
		rarity = "Common",
		note = "Picked from the brambles in the forest.",
		icon = IconShapes.berries(Color3.fromRGB(40, 28, 48)),
	},
	{
		id = "Elderberries",
		name = "Elderberries",
		kind = "Material",
		rarity = "Uncommon",
		note = "Tiny dark berries from the elder bushes deep in the forest.",
		icon = IconShapes.berries(Color3.fromRGB(70, 34, 80)),
	},
	{
		id = "WildPlum",
		name = "Wild Plum",
		kind = "Material",
		rarity = "Common",
		note = "Sweet and dusty purple, from the plum trees in the forest.",
		icon = IconShapes.apple(Color3.fromRGB(96, 42, 92)),
	},
	-- Mob drops (MobService/MobTypes).
	{
		id = "Ectoplasm",
		name = "Ectoplasm",
		kind = "Material",
		rarity = "Common",
		note = "Cold to the touch, and it won't hold still. Ghosts leave it behind.",
		icon = IconShapes.ectoplasm(),
	},
	{
		id = "Leather",
		name = "Leather",
		kind = "Material",
		rarity = "Common",
		note = "Cut from what the castle's dead still wear. The Smith makes armour of it.",
		icon = IconShapes.leatherRoll(
			IconShapes.COLORS.LEATHER,
			IconShapes.COLORS.LEATHER:Lerp(Color3.new(0, 0, 0), 0.32)
		),
	},
	-- The castle dungeon's chest (DungeonService/Rewards).
	{
		id = "ShackleLink",
		name = "Shackle Link",
		kind = "Material",
		rarity = "Uncommon",
		note = "A link of the chains that held the castle's dead. The iron never warms.",
		icon = IconShapes.shackleLink(),
	},
}

return rows
