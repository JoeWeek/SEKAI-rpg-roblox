--!strict
-- Off-hand items, rings and amulets. Rings and amulets give % bonuses
-- (added to stat%, see StatMath) rather than flat stats.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local WOOD = Color3.fromRGB(120, 82, 50)
local IRON = Color3.fromRGB(150, 155, 165)
local COPPER = Color3.fromRGB(196, 112, 68)
local SILVER = Color3.fromRGB(200, 204, 212)
local GOLD = Color3.fromRGB(222, 178, 70)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "WoodenBuckler",
		name = "Wooden Buckler",
		kind = "Accessory",
		rarity = "Common",
		slot = "OffHand",
		stats = { Defense = 3 },
		note = "A small round shield of oak and iron.",
		icon = IconShapes.shield(WOOD, IRON, Enum.Material.Wood),
	},
	{
		id = "KiteShield",
		name = "Knight's Kite Shield",
		kind = "Accessory",
		rarity = "Epic",
		slot = "OffHand",
		stats = { Defense = 10, Health = 40 },
		requires = { skill = "Combat", level = 15 },
		note = "Painted with the castle's old crest.",
		icon = IconShapes.shield(Color3.fromRGB(120, 30, 40), SILVER, Enum.Material.Metal),
	},
	{
		id = "CopperRing",
		name = "Copper Ring",
		kind = "Accessory",
		rarity = "Uncommon",
		slot = "Ring",
		bonus = { Damage = 5 },
		note = "A plain band that warms on the finger.",
		icon = IconShapes.ring(COPPER, Color3.fromRGB(220, 80, 70)),
	},
	-- The castle dungeon's first clear (DungeonService/Rewards).
	{
		id = "ShacklebreakerRing",
		name = "Shacklebreaker Ring",
		kind = "Accessory",
		rarity = "Rare",
		slot = "Ring",
		bonus = { Damage = 6, Health = 6 },
		note = "Forged from the Castellan's own chain, broken open at last.",
		icon = IconShapes.shackleRing(),
	},
	{
		id = "MoonstoneRing",
		name = "Moonstone Ring",
		kind = "Accessory",
		rarity = "Epic",
		slot = "Ring",
		bonus = { Health = 10, Intelligence = 10 },
		note = "The stone glows under a full moon.",
		icon = IconShapes.ring(SILVER, Color3.fromRGB(170, 200, 255)),
	},
	{
		id = "WolfToothAmulet",
		name = "Wolf Tooth Amulet",
		kind = "Accessory",
		rarity = "Rare",
		slot = "Amulet",
		bonus = { Damage = 8 },
		note = "A fang from the forest's grey wolves.",
		icon = IconShapes.amulet(SILVER, Color3.fromRGB(235, 230, 215)),
	},
	{
		id = "StarAmulet",
		name = "Orion's Star",
		kind = "Accessory",
		rarity = "Legendary",
		slot = "Amulet",
		bonus = { Damage = 15, Speed = 5 },
		note = "A shard of a fallen star on a golden chain.",
		icon = IconShapes.amulet(GOLD, Color3.fromRGB(150, 200, 255)),
	},
}

return rows
