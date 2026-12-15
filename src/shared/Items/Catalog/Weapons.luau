--!strict
-- Weapons as items. Each weapon's name, damage and look live in the
-- Weapons catalog (Shared/Items/Weapons); this adds what the bag needs.
-- A weapon missing from this list still shows up as a Common item.

local ItemTypes = require(script.Parent.Parent.ItemTypes)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "TrainingSword",
		kind = "Weapon",
		rarity = "Common",
		note = "A beech practice sword. Every Warrior starts with one.",
	},
	{
		id = "CopperSword",
		kind = "Weapon",
		rarity = "Common",
		note = "Soft copper, but it holds an edge.",
	},
	{
		id = "KnightBlade",
		kind = "Weapon",
		rarity = "Uncommon",
		note = "A sapphire glints in the guard.",
	},
	{
		id = "SteelLongsword",
		kind = "Weapon",
		rarity = "Uncommon",
		note = "Plain, heavy and dependable.",
	},
	{
		id = "GoldTrimSword",
		kind = "Weapon",
		rarity = "Rare",
		note = "Once carried by Sir Lupus of the village guard.",
	},
	{
		id = "AzureSword",
		kind = "Weapon",
		rarity = "Epic",
		note = "Duchess Lyra's claymore, blue as a winter sky.",
	},
	{
		id = "GoldenSword",
		kind = "Weapon",
		rarity = "Legendary",
		note = "Orion's blade. It hums faintly in the dark.",
	},
}

return rows
