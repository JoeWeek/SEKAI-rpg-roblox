--!strict
-- A levelling curve from level 0 to maxLevel. XP to go from level L to
-- L + 1 is base * (L + 1) ^ exponent, so the first level-up (0 -> 1) costs
-- `base`. Skills (SkillMath) and character level (CharLevel) each build one.
-- Levels start at 0 with 0 XP.

export type XpCurve = {
	maxLevel: number,
	-- Total XP at the max level; XP stops counting past this.
	maxXp: number,
	xpToNext: (level: number) -> number,
	-- Total XP needed to reach `level`.
	xpForLevel: (level: number) -> number,
	levelFromXp: (xp: number) -> number,
	-- Level, XP earned into it, XP it needs (0 at max), for XP bars.
	progress: (xp: number) -> (number, number, number),
}

local XpCurve = {}

function XpCurve.new(base: number, exponent: number, maxLevel: number): XpCurve
	local function xpToNext(level: number): number
		return math.floor(base * (math.max(level, 0) + 1) ^ exponent)
	end

	-- reach[level + 1] = total XP needed to reach `level` (Luau arrays
	-- start at 1, levels at 0).
	local reach: { number } = { 0 }
	for level = 0, maxLevel - 1 do
		reach[level + 2] = reach[level + 1] + xpToNext(level)
	end
	table.freeze(reach)

	local function xpForLevel(level: number): number
		return reach[math.clamp(math.floor(level), 0, maxLevel) + 1]
	end

	local function levelFromXp(xp: number): number
		-- Binary search for the highest level whose requirement is <= xp.
		local low, high = 0, maxLevel
		while low < high do
			local mid = (low + high + 1) // 2
			if reach[mid + 1] <= xp then
				low = mid
			else
				high = mid - 1
			end
		end
		return low
	end

	local function progress(xp: number): (number, number, number)
		local level = levelFromXp(xp)
		if level >= maxLevel then
			return level, 0, 0
		end
		return level, xp - reach[level + 1], reach[level + 2] - reach[level + 1]
	end

	local curve: XpCurve = {
		maxLevel = maxLevel,
		maxXp = reach[maxLevel + 1],
		xpToNext = xpToNext,
		xpForLevel = xpForLevel,
		levelFromXp = levelFromXp,
		progress = progress,
	}
	table.freeze(curve)
	return curve
end

return XpCurve
