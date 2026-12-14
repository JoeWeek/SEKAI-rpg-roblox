--!strict
-- A levelling curve: XP to go from level L to L + 1 is base * L ^ exponent,
-- up to maxLevel. Skills (SkillMath) and character level (CharLevel) each
-- build one. Levels start at 1 with 0 XP.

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
		return math.floor(base * level ^ exponent)
	end

	-- total[level] = total XP needed to reach that level.
	local total: { number } = { 0 }
	for level = 1, maxLevel - 1 do
		total[level + 1] = total[level] + xpToNext(level)
	end
	table.freeze(total)

	local function xpForLevel(level: number): number
		return total[math.clamp(math.floor(level), 1, maxLevel)]
	end

	local function levelFromXp(xp: number): number
		-- Binary search for the highest level whose requirement is <= xp.
		local low, high = 1, maxLevel
		while low < high do
			local mid = (low + high + 1) // 2
			if total[mid] <= xp then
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
		return level, xp - total[level], total[level + 1] - total[level]
	end

	local curve: XpCurve = {
		maxLevel = maxLevel,
		maxXp = total[maxLevel],
		xpToNext = xpToNext,
		xpForLevel = xpForLevel,
		levelFromXp = levelFromXp,
		progress = progress,
	}
	table.freeze(curve)
	return curve
end

return XpCurve
