--!strict
-- Things you use up: press the hotbar key they're on, or click them in the
-- bag. `use` is what one does (ItemTypes.Use, carried out by
-- ConsumableService); the ones without it can't be used yet. The General
-- Store sells the basics (Shared/Items/StoreStock).

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "HealthPotion",
		name = "Health Potion",
		kind = "Consumable",
		rarity = "Common",
		stack = 20,
		use = { vital = "Health", amount = 50, cooldown = 20, sound = "Drink" },
		note = "Bitter, red and quick. Drink it when a fight turns.",
		icon = IconShapes.flask(Color3.fromRGB(200, 40, 55)),
	},
	{
		id = "BakedBread",
		name = "Baked Bread",
		kind = "Consumable",
		rarity = "Common",
		use = {
			vital = "Health",
			amount = 40,
			seconds = 10,
			cooldown = 10,
			stopsWhenHit = true,
			sound = "Eat",
		},
		note = "Fresh from the village oven. Best eaten between fights.",
		icon = IconShapes.loaf(Color3.fromRGB(176, 118, 60)),
	},
	{
		id = "SpeedTonic",
		name = "Speed Tonic",
		kind = "Consumable",
		rarity = "Uncommon",
		stack = 20,
		note = "Run faster for a short while.",
		icon = IconShapes.flask(Color3.fromRGB(120, 200, 90)),
	},
	{
		id = "ManaDraught",
		name = "Mana Draught",
		kind = "Consumable",
		rarity = "Uncommon",
		stack = 20,
		use = { vital = "Mana", amount = 50, cooldown = 20, sound = "Drink" },
		note = "It tingles all the way down.",
		icon = IconShapes.flask(Color3.fromRGB(60, 110, 220)),
	},
	{
		id = "ElderberryTea",
		name = "Elderberry Tea",
		kind = "Consumable",
		rarity = "Common",
		stack = 20,
		use = { vital = "Mana", amount = 80, seconds = 20, cooldown = 20, sound = "Drink" },
		note = "Brewed dark and sweet. It clears the head.",
		icon = IconShapes.mug(Color3.fromRGB(92, 40, 104)),
	},
	{
		id = "Moonleaf",
		name = "Moonleaf",
		kind = "Consumable",
		rarity = "Rare",
		note = "A silver herb that soothes wounds.",
		icon = IconShapes.sprig(Color3.fromRGB(170, 200, 190)),
	},
	{
		id = "EmberBomb",
		name = "Ember Bomb",
		kind = "Consumable",
		rarity = "Epic",
		stack = 10,
		note = "Bursts into flame where it lands.",
		icon = IconShapes.bomb(),
	},
	{
		id = "Torch",
		name = "Torch",
		kind = "Consumable",
		rarity = "Common",
		stack = 20,
		note = "Lights the way in dark places.",
		icon = IconShapes.torch(),
	},
	{
		id = "Antidote",
		name = "Antidote",
		kind = "Consumable",
		rarity = "Common",
		stack = 20,
		note = "Cures poison.",
		icon = IconShapes.flask(Color3.fromRGB(230, 200, 80)),
	},
	{
		id = "DragonScale",
		name = "Dragon Scale",
		kind = "Consumable",
		rarity = "Legendary",
		stack = 5,
		note = "Hardens your skin against fire.",
		icon = IconShapes.scale(Color3.fromRGB(200, 70, 40)),
	},
}

return rows
