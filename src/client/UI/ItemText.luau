--!strict
-- ItemText: what an item does, in words, the same way everywhere it's
-- shown (the Inventory's tooltip, the Forge, the General Store).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)

type ItemDef = ItemDefs.ItemDef
type StatName = Types.StatName
type AttributeName = Types.AttributeName

local ItemText = {}

-- 5 -> "5", 5.25 -> "5.3"
function ItemText.number(value: number): string
	if value == math.floor(value) then
		return tostring(value)
	end
	return string.format("%.1f", value)
end

-- 5 -> "+5"
function ItemText.signed(value: number): string
	return if value >= 0 then `+{ItemText.number(value)}` else ItemText.number(value)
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

-- What it gives, a line each: "22 Damage", "Strength scaling A",
-- "+5 Defense", "+5% Damage", "Restores 50 health".
function ItemText.effects(def: ItemDef): { string }
	local lines: { string } = {}
	local weapon = ItemDefs.weapon(def)
	if weapon then
		table.insert(lines, `{ItemText.number(weapon.damage)} Damage`)
		for _, attribute: AttributeName in Config.ATTRIBUTES do
			local rating = weapon.scaling[attribute]
			if rating then
				table.insert(lines, `{attribute} scaling {rating}`)
			end
		end
	end
	for _, stat: StatName in Config.STATS do
		local flat = if def.stats then def.stats[stat] else nil
		if flat then
			table.insert(lines, `{ItemText.signed(flat)} {ItemText.stat(stat)}`)
		end
		local percent = if def.bonus then def.bonus[stat] else nil
		if percent then
			table.insert(lines, `{ItemText.signed(percent)}% {ItemText.stat(stat)}`)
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

-- The same in as few lines as it can, for beside an item's picture: a
-- weapon's ratings go under its damage.
function ItemText.summary(def: ItemDef): string
	local lines = ItemText.effects(def)
	local damage = if ItemDefs.weapon(def) then table.remove(lines, 1) else nil
	local rest = table.concat(lines, " · ")
	return if damage then `{damage}\n{rest}` else rest
end

return ItemText
