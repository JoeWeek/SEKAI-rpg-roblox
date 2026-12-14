--!strict
-- Pure skill level math. Shared so the server (the authority) and the
-- client (HUD) always agree. No game state lives here.
--
-- Levels start at 0 with 0 XP. XP to go from level L to L + 1 is
-- Config.XP_CURVE_BASE * (L + 1) ^ Config.XP_CURVE_EXPONENT (100 x (L+1)^1.5),
-- so early levels come fast and later ones slow down.
--
-- Stats are worked out in Shared/Progression/StatMath.

local Config = require(script.Parent.Config)
local XpCurve = require(script.Parent.XpCurve)

local curve = XpCurve.new(Config.XP_CURVE_BASE, Config.XP_CURVE_EXPONENT, Config.MAX_SKILL_LEVEL)

local SkillMath = {}

SkillMath.MAX_LEVEL = curve.maxLevel
-- XP stops counting past this (max level reached).
SkillMath.MAX_XP = curve.maxXp

function SkillMath.xpToNext(level: number): number
	return curve.xpToNext(level)
end

-- Total XP needed to reach `level`.
function SkillMath.xpForLevel(level: number): number
	return curve.xpForLevel(level)
end

function SkillMath.levelFromXp(xp: number): number
	return curve.levelFromXp(xp)
end

-- Level plus progress through it, for XP bars.
-- Returns level, XP earned into this level, XP this level needs (0 at max).
function SkillMath.progress(xp: number): (number, number, number)
	return curve.progress(xp)
end

return SkillMath
