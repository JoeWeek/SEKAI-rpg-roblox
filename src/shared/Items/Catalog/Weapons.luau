--!strict
-- Weapons as items. Each weapon's name, damage and look live in the
-- Weapons catalog (Shared/Items/Weapons); this adds what the bag needs and
-- its second stat (`stats`): Strength for swords.
-- A weapon missing from this list still shows up as a Common item.

local ItemTypes = require(script.Parent.Parent.ItemTypes)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "TrainingSword",
		kind = "Weapon",
		rarity = "Common",
		stats = { Strength = 5 },
		note = "A beech practice sword. Every Warrior starts with one.",
	},
	{
		id = "CopperSword",
		kind = "Weapon",
		rarity = "Common",
		stats = { Strength = 10 },
		note = "Soft copper, but it holds an edge.",
	},
	{
		id = "KnightBlade",
		kind = "Weapon",
		rarity = "Uncommon",
		stats = { Strength = 10 },
		note = "A sapphire glints in the guard.",
	},
	{
		id = "SteelLongsword",
		kind = "Weapon",
		rarity = "Uncommon",
		stats = { Strength = 15 },
		note = "Plain, heavy and dependable.",
	},
	{
		id = "GoldTrimSword",
		kind = "Weapon",
		rarity = "Rare",
		stats = { Strength = 20 },
		note = "Once carried by Sir Lupus of the village guard.",
	},
	{
		id = "AzureSword",
		kind = "Weapon",
		rarity = "Epic",
		stats = { Strength = 30 },
		note = "Duchess Lyra's claymore, blue as a winter sky.",
	},
	{
		id = "GoldenSword",
		kind = "Weapon",
		rarity = "Legendary",
		stats = { Strength = 40 },
		note = "Orion's blade. It hums faintly in the dark.",
	},
}

return rows
