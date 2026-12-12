--!strict
-- Pure skill, level and stat math. Shared so the server (the authority) and
-- the client (HUD) always agree. No game state lives here.
--
-- Levels start at 1 with 0 XP. XP to go from level L to L + 1 is
-- Config.XP_CURVE_BASE * L ^ Config.XP_CURVE_EXPONENT (100 x L^1.5), so early
-- levels come fast and later ones slow down.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

type SkillName = Types.SkillName
type StatName = Types.StatName

local SkillMath = {}

local MAX_LEVEL = Config.MAX_SKILL_LEVEL

function SkillMath.xpToNext(level: number): number
	return math.floor(Config.XP_CURVE_BASE * level ^ Config.XP_CURVE_EXPONENT)
end

-- TOTAL_XP[level] = total XP needed to reach that level.
local TOTAL_XP: { number } = { 0 }
for level = 1, MAX_LEVEL - 1 do
	TOTAL_XP[level + 1] = TOTAL_XP[level] + SkillMath.xpToNext(level)
end
table.freeze(TOTAL_XP)

SkillMath.MAX_LEVEL = MAX_LEVEL
-- XP stops counting past this (max level reached).
SkillMath.MAX_XP = TOTAL_XP[MAX_LEVEL]

-- Total XP needed to reach `level`.
function SkillMath.xpForLevel(level: number): number
	return TOTAL_XP[math.clamp(level, 1, MAX_LEVEL)]
end

function SkillMath.levelFromXp(xp: number): number
	-- Binary search for the highest level whose requirement is <= xp.
	local low, high = 1, MAX_LEVEL
	while low < high do
		local mid = (low + high + 1) // 2
		if TOTAL_XP[mid] <= xp then
			low = mid
		else
			high = mid - 1
		end
	end
	return low
end

-- Level plus progress through it, for XP bars.
-- Returns level, XP earned into this level, XP this level needs (0 at max).
function SkillMath.progress(xp: number): (number, number, number)
	local level = SkillMath.levelFromXp(xp)
	if level >= MAX_LEVEL then
		return level, 0, 0
	end
	return level, xp - TOTAL_XP[level], TOTAL_XP[level + 1] - TOTAL_XP[level]
end

-- Sum of all skill levels.
function SkillMath.totalLevel(skillXp: { [SkillName]: number }): number
	local total = 0
	for _, skill: SkillName in Config.SKILLS do
		total += SkillMath.levelFromXp(skillXp[skill] or 0)
	end
	return total
end

-- Stats for a class with the given skill XP: class base stats plus
-- STAT_PER_LEVEL for every level above 1 in the linked skill.
function SkillMath.computeStats(
	class: Types.ClassName,
	skillXp: { [SkillName]: number }
): Types.Stats
	local stats: { [StatName]: number } = table.clone(Config.CLASS_BASE_STATS[class]) :: any
	for _, skill: SkillName in Config.SKILLS do
		local stat: StatName = Config.SKILL_STATS[skill]
		local level = SkillMath.levelFromXp(skillXp[skill] or 0)
		stats[stat] = (stats[stat] or 0) + (level - 1) * Config.STAT_PER_LEVEL[stat]
	end
	return (stats :: any) :: Types.Stats
end

return SkillMath
