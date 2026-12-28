--!strict
-- Armour: helmets, chest pieces, leggings and boots. Worn armour adds its
-- stats to your character (see StatsService). It doesn't show on your
-- character yet.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local LEATHER = Color3.fromRGB(112, 74, 46)
local LEATHER_TRIM = Color3.fromRGB(78, 52, 34)
local IRON = Color3.fromRGB(150, 155, 165)
local IRON_TRIM = Color3.fromRGB(105, 110, 120)
local CLOTH_GREEN = Color3.fromRGB(70, 92, 62)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "LeatherCap",
		name = "Leather Cap",
		kind = "Armor",
		rarity = "Common",
		slot = "Helmet",
		stats = { Defense = 2 },
		note = "Stitched from boiled leather.",
		icon = IconShapes.helm(LEATHER, LEATHER_TRIM, Enum.Material.Leather),
	},
	{
		id = "IronHelm",
		name = "Iron Helm",
		kind = "Armor",
		rarity = "Uncommon",
		slot = "Helmet",
		stats = { Defense = 5 },
		requires = { skill = "Mining", level = 5 },
		note = "Forged in the village smithy.",
		icon = IconShapes.helm(IRON, IRON_TRIM, Enum.Material.Metal),
	},
	{
		id = "LeatherTunic",
		name = "Leather Tunic",
		kind = "Armor",
		rarity = "Common",
		slot = "Chest",
		stats = { Defense = 3, Health = 10 },
		note = "Warm, and better than nothing.",
		icon = IconShapes.chest(LEATHER, LEATHER_TRIM, Enum.Material.Leather),
	},
	{
		id = "ChainmailHauberk",
		name = "Chainmail Hauberk",
		kind = "Armor",
		rarity = "Rare",
		slot = "Chest",
		stats = { Defense = 8, Health = 25 },
		requires = { skill = "Mining", level = 10 },
		note = "Thousands of tiny iron rings.",
		icon = IconShapes.chest(IRON, IRON_TRIM, Enum.Material.DiamondPlate),
	},
	{
		id = "LeatherLeggings",
		name = "Leather Leggings",
		kind = "Armor",
		rarity = "Common",
		slot = "Legs",
		stats = { Defense = 2 },
		note = "Patched at both knees.",
		icon = IconShapes.legs(LEATHER, LEATHER_TRIM, Enum.Material.Leather),
	},
	{
		id = "LeatherBoots",
		name = "Leather Boots",
		kind = "Armor",
		rarity = "Common",
		slot = "Boots",
		stats = { Defense = 1, Speed = 4 },
		note = "Broken in on the village roads.",
		icon = IconShapes.boots(LEATHER, LEATHER_TRIM, Enum.Material.Leather),
	},
	{
		id = "WayfarerBoots",
		name = "Wayfarer's Boots",
		kind = "Armor",
		rarity = "Uncommon",
		slot = "Boots",
		stats = { Defense = 1, Speed = 12 },
		note = "Light soles for long roads.",
		icon = IconShapes.boots(CLOTH_GREEN, LEATHER_TRIM, Enum.Material.Fabric),
	},
}

return rows
