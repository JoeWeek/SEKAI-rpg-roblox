--!strict
-- Works out a character's stats. Every stat follows one rule:
--
--   stat = flat value * stat% / 100
--
-- stat% starts at 100 and every % bonus is added to it (never multiplied):
-- each level of the linked skill adds Config.STAT_PERCENT_PER_SKILL_LEVEL,
-- each ability point its Config.CLASS_ATTRIBUTES, and gear or buffs add
-- theirs the same way.
--
-- Flat values: the class's base stats, the held weapon's damage (instead
-- of the class's base Damage), Config.CHAR_HP_PER_LEVEL Health per
-- character level, and worn gear's flat stats (armour's Defense...).
--
-- The weapon's damage is raised by the holder's ability points first:
--
--   base damage * (100 + points in each attribute * its rating) / 100
--
-- (ratings: `scaling` in Items/Weapons, worth Config.SCALING). Example: a
-- 50-damage sword rated A (2% a point) with Strength, 10 Strength and
-- Combat 50 (stat% = 100 + 125) deals 50 * 120 / 100 * 225 / 100 = 135.
--
-- Config.POINT_STATS (Crit Chance, Crit Damage) are percentages already:
-- their bonuses add straight onto the flat value (5% + 2% = 7%), and
-- their stat% is 100 + those bonuses, for display only.

local Config = require(script.Parent.Parent.Config)
local SkillMath = require(script.Parent.Parent.SkillMath)
local Types = require(script.Parent.Parent.Types)
local Weapons = require(script.Parent.Parent.Items.Weapons)
local CharLevel = require(script.Parent.CharLevel)

type Stats = Types.Stats
type StatName = Types.StatName
type SkillName = Types.SkillName
type AttributeName = Types.AttributeName

export type StatInput = {
	class: Types.ClassName,
	skillXp: { [SkillName]: number },
	attributes: { [AttributeName]: number }, -- ability points in each
	charLevel: number,
	weapon: Weapons.Weapon?, -- nil = no weapon
	-- Flat points per stat from worn gear (added to the flat value).
	gearFlat: { [StatName]: number }?,
	-- Extra % per stat from gear, buffs, ... (added to stat%).
	bonusPercent: { [StatName]: number }?,
}

local StatMath = {}

-- How much of its base damage `weapon` has with these ability points, in %
-- (100 with none).
function StatMath.weaponPercent(
	weapon: Weapons.Weapon,
	attributes: { [AttributeName]: number }
): number
	local percent = 100
	for attribute: AttributeName, rating: Types.ScalingRating in weapon.scaling do
		percent += (attributes[attribute] or 0) * Config.SCALING[rating]
	end
	return percent
end

-- Returns the final stats, the flat values and each stat%.
function StatMath.compute(input: StatInput): (Stats, Stats, Stats)
	local base = Config.CLASS_BASE_STATS[input.class]

	local flat: { [StatName]: number } = {}
	for _, stat: StatName in Config.STATS do
		flat[stat] = (base :: any)[stat]
	end
	local damage: StatName = "Damage"
	local health: StatName = "Health"
	local weapon = input.weapon
	if weapon then
		flat[damage] = weapon.damage * StatMath.weaponPercent(weapon, input.attributes) / 100
	end
	flat[health] += CharLevel.flatHp(input.charLevel)
	if input.gearFlat then
		for _, stat: StatName in Config.STATS do
			flat[stat] += input.gearFlat[stat] or 0
		end
	end

	local percent: { [StatName]: number } = {}
	for _, stat: StatName in Config.STATS do
		percent[stat] = 100 + (if input.bonusPercent then input.bonusPercent[stat] or 0 else 0)
	end
	for _, skill: SkillName in Config.SKILLS do
		local level = SkillMath.levelFromXp(input.skillXp[skill] or 0)
		for _, stat: StatName in Config.SKILL_STATS[skill] do
			percent[stat] += level * Config.STAT_PERCENT_PER_SKILL_LEVEL[stat]
		end
	end

	for _, attribute: AttributeName in Config.ATTRIBUTES do
		local points = input.attributes[attribute] or 0
		for stat: StatName, each in Config.CLASS_ATTRIBUTES[input.class][attribute] do
			percent[stat] += points * each
		end
	end

	local final: { [StatName]: number } = {}
	for _, stat: StatName in Config.STATS do
		final[stat] = if Config.POINT_STATS[stat]
			then flat[stat] + percent[stat] - 100
			else flat[stat] * percent[stat] / 100
	end
	return (final :: any) :: Stats, (flat :: any) :: Stats, (percent :: any) :: Stats
end

return StatMath
