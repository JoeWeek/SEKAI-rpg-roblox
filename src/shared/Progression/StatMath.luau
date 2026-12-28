--!strict
-- Works out a character's stats. Every stat is one plain sum:
--
--   stat = what the class starts with + skill levels + ability points
--          + worn gear (and character levels, for Health)
--
-- Damage, Health and Mana are flat numbers. Strength, Defense,
-- Intelligence, Speed and the crit stats are percentages
-- (Config.PERCENT_STATS), and that's where the multiplying happens:
--
--   total damage = Damage * (100% + Strength)
--   mana bar     = Mana * (100% + Intelligence)
--   walk speed   = Config.WALK_SPEED * (100% + Speed)
--   hits taken   = hit / (100% + Defense)    (CombatMath)
--
-- Example: a Copper Sword (15 Damage, 10% Strength), 10 points in Strength
-- (20%) and Combat 10 (25%) hit for 15 * (100% + 55%) = 23.25.

local Config = require(script.Parent.Parent.Config)
local SkillMath = require(script.Parent.Parent.SkillMath)
local Types = require(script.Parent.Parent.Types)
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
	armed: boolean, -- a weapon's Damage replaces the class's own
	gear: { [StatName]: number }, -- what worn gear adds, the weapon included
}

local StatMath = {}

-- `flat` raised by a percentage: 15 and 20 -> 18.
function StatMath.raise(flat: number, percent: number): number
	return flat * (100 + percent) / 100
end

function StatMath.compute(input: StatInput): Stats
	local base = Config.CLASS_BASE_STATS[input.class]
	local stats: { [StatName]: number } = {}
	for _, stat: StatName in Config.STATS do
		stats[stat] = (base :: any)[stat] + (input.gear[stat] or 0)
	end
	if input.armed then
		stats["Damage" :: StatName] -= base.Damage
	end
	stats["Health" :: StatName] += CharLevel.flatHp(input.charLevel)
	for _, skill: SkillName in Config.SKILLS do
		local level = SkillMath.levelFromXp(input.skillXp[skill] or 0)
		for _, stat: StatName in Config.SKILL_STATS[skill] do
			stats[stat] += level * Config.STAT_PER_SKILL_LEVEL[stat]
		end
	end
	for _, attribute: AttributeName in Config.ATTRIBUTES do
		local points = input.attributes[attribute] or 0
		for stat: StatName, each in Config.CLASS_ATTRIBUTES[input.class][attribute] do
			stats[stat] += points * each
		end
	end
	return (stats :: any) :: Stats
end

-- What a 100% move hits for, before the enemy's Defense.
function StatMath.totalDamage(stats: Stats): number
	return StatMath.raise(stats.Damage, stats.Strength)
end

-- The size of the mana bar.
function StatMath.totalMana(stats: Stats): number
	return StatMath.raise(stats.Mana, stats.Intelligence)
end

-- Studs a second, walking.
function StatMath.walkSpeed(speed: number): number
	return StatMath.raise(Config.WALK_SPEED, speed)
end

return StatMath
