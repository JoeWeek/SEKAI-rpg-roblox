--!strict
-- Gathering and crafting tools. The skill NPCs hand out the starter ones
-- (tier 0); the copper ones (tier I) are forged at the Smith
-- (Config.FORGING) and never sold. A tool of tier N breaks resources up to
-- tier N + 1 (Config.TOOL_TIERS, and each node's `tier` in
-- Config.GATHERING.NODES). Tools don't go in an equipment slot: hold one
-- from the hotbar. They never stack.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local IRON = Color3.fromRGB(150, 155, 165)
local COPPER = Color3.fromRGB(184, 108, 64)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "StarterPickaxe",
		name = "Starter Pickaxe",
		kind = "Tool",
		rarity = "Common",
		tool = "Pickaxe",
		tier = 0,
		sellable = false,
		note = "A gift from the miner. Mines coal and copper. Iron needs a copper pickaxe.",
		icon = IconShapes.pickaxe(IRON),
	},
	{
		id = "StarterSickle",
		name = "Starter Sickle",
		kind = "Tool",
		rarity = "Common",
		tool = "Sickle",
		tier = 0,
		sellable = false,
		note = "A gift from the farmer. Harvests corn, berries and apples. Wheat needs a copper sickle.",
		icon = IconShapes.sickle(IRON),
	},
	{
		id = "SmithHammer",
		name = "Smith's Hammer",
		kind = "Tool",
		rarity = "Common",
		tool = "Hammer",
		tier = 0,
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
		tier = 0,
		sellable = false,
		note = "A gift from the lumberjack. Chops the small oaks, the softest wood. Old oaks and fruit trees need a copper axe.",
		icon = IconShapes.axe(IRON),
	},
	{
		id = "StarterRod",
		name = "Starter Rod",
		kind = "Tool",
		rarity = "Common",
		tool = "Rod",
		tier = 0,
		sellable = false,
		note = "A simple rod for the lake. Click to cast, click again when a fish bites.",
		icon = IconShapes.rod(),
	},
	-- Copper tools (tier I): forged at the Smith from copper bars.
	{
		id = "CopperPickaxe",
		name = "Copper Pickaxe",
		kind = "Tool",
		rarity = "Uncommon",
		tool = "Pickaxe",
		tier = 1,
		note = "Tier I. Mines coal, copper and iron.",
		icon = IconShapes.pickaxe(COPPER),
	},
	{
		id = "CopperAxe",
		name = "Copper Axe",
		kind = "Tool",
		rarity = "Uncommon",
		tool = "Axe",
		tier = 1,
		note = "Tier I. Chops every tree. A fruit tree drops its fruit as well as logs.",
		icon = IconShapes.axe(COPPER),
	},
	{
		id = "CopperSickle",
		name = "Copper Sickle",
		kind = "Tool",
		rarity = "Uncommon",
		tool = "Sickle",
		tier = 1,
		note = "Tier I. Harvests wheat as well as corn, berries and apples.",
		icon = IconShapes.sickle(COPPER),
	},
}

return rows
