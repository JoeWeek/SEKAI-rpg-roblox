--!strict
-- Enhancing: every weapon, armour piece and accessory goes from +0 to +10.
-- Each level makes all of the item's own stats a little better, costs coins
-- and Ectoplasm, and trains Artisanry. It never fails.
--
-- The level is part of the item (`plus` in Types.ItemStack), so it stays on
-- it when it's taken off, dropped or picked up. The server charges for it
-- and does it (InventoryService "Enhance"); the Inventory's Enhance popup
-- shows the same numbers.
--
-- At +10 an item has half as much again: a +10 sword is about as strong as
-- the next sword up at +0, so finding better gear always pays.

local Types = require(script.Parent.Parent.Types)
local ItemDefs = require(script.Parent.ItemDefs)

type ItemDef = ItemDefs.ItemDef
type StatName = Types.StatName

export type Cost = {
	coins: number,
	item: string, -- the material it takes...
	count: number, -- ...and how many
	xp: number, -- Artisanry XP it gives
}

local Enhance = {}

Enhance.MAX = 10
Enhance.PER_LEVEL = 0.05 -- share of the item's +0 stats that each level adds
Enhance.MATERIAL = "Ectoplasm"

-- Going to +N costs `coins` * N ^ COIN_GROWTH coins and `material` * N
-- Ectoplasm, by rarity. All the way to +10 is about 143 * `coins` coins and
-- 55 * `material` Ectoplasm: for a Common item some 40 minutes of a new
-- player's earnings.
local COIN_GROWTH = 1.5
local COSTS: { [string]: { coins: number, material: number } } = {
	Common = { coins = 50, material = 1 },
	Uncommon = { coins = 100, material = 1 },
	Rare = { coins = 250, material = 2 },
	Epic = { coins = 600, material = 3 },
	Legendary = { coins = 1500, material = 4 },
}
local XP_PER_LEVEL = 40 -- going to +N gives N times this

-- Whether `def` can be enhanced at all.
function Enhance.can(def: ItemDef): boolean
	return ItemDefs.isGear(def)
end

-- A saved or received level as a whole number from 0 to MAX.
function Enhance.clean(value: unknown): number
	if typeof(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, Enhance.MAX)
end

-- What `def` gives at +`plus`: every one of its stats, grown.
function Enhance.stats(def: ItemDef, plus: number?): { [StatName]: number }
	local grown: { [StatName]: number } = {}
	if def.stats then
		local scale = 1 + (plus or 0) * Enhance.PER_LEVEL
		for stat: StatName, value in def.stats do
			-- To 2 decimals, so what's shown is what counts.
			grown[stat] = math.round(value * scale * 100) / 100
		end
	end
	return grown
end

-- What taking `def` from +`plus` to the next level costs (nil at +10, or
-- if it can't be enhanced).
function Enhance.cost(def: ItemDef, plus: number): Cost?
	local base = COSTS[def.rarity]
	if not Enhance.can(def) or base == nil or plus < 0 or plus >= Enhance.MAX then
		return nil
	end
	local to = plus + 1
	return {
		coins = math.round(base.coins * to ^ COIN_GROWTH / 10) * 10,
		item = Enhance.MATERIAL,
		count = base.material * to,
		xp = XP_PER_LEVEL * to,
	}
end

-- "Copper Sword", "Copper Sword +3"
function Enhance.name(def: ItemDef, plus: number?): string
	return if plus and plus > 0 then `{def.name} +{plus}` else def.name
end

return table.freeze(Enhance)
