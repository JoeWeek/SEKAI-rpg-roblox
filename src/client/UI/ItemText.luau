--!strict
-- ItemText: what an item does, in words, the same way everywhere it's
-- shown (the Inventory's tooltip, the Forge, the General Store).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)

type ItemDef = ItemDefs.ItemDef
type StatName = Types.StatName

local ItemText = {}

-- 5 -> "5", 5.25 -> "5.3"
function ItemText.number(value: number): string
	local rounded = math.round(value * 10) / 10
	return if rounded == math.round(rounded)
		then string.format("%d", rounded)
		else string.format("%.1f", rounded)
end

-- An item's name (its id if there's no such item).
function ItemText.name(id: string): string
	local def = ItemDefs.get(id)
	return if def then def.name else id
end

-- A stat's name as players read it ("CritChance" -> "Crit Chance").
function ItemText.stat(stat: StatName): string
	return Config.STAT_LABELS[stat] or stat
end

-- A stat's value: "15" (Damage), "10%" (Strength).
function ItemText.value(stat: StatName, value: number): string
	local number = ItemText.number(value)
	return if Config.PERCENT_STATS[stat] then `{number}%` else number
end

-- What something adds to a stat: "+15 Damage", "+10% Strength".
function ItemText.bonus(stat: StatName, value: number): string
	local sign = if value >= 0 then "+" else ""
	return `{sign}{ItemText.value(stat, value)} {ItemText.stat(stat)}`
end

-- What it gives, a line each: "+15 Damage", "+10% Strength",
-- "Restores 50 health".
function ItemText.effects(def: ItemDef): { string }
	local lines: { string } = {}
	for _, stat: StatName in Config.STATS do
		local value = if def.stats then def.stats[stat] else nil
		if value then
			table.insert(lines, ItemText.bonus(stat, value))
		end
	end
	local use = def.use
	if use then
		local over = if use.seconds then ` over {use.seconds} s` else ""
		table.insert(lines, `Restores {use.amount} {use.vital:lower()}{over}`)
		if use.stopsWhenHit then
			table.insert(lines, "Stops if you get hit")
		end
	end
	return lines
end

return ItemText
