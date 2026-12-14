--!strict
-- Everything that awards character XP, and how much.
--
-- XP for one award = base * (level) ^ Config.CHAR_REWARD_GROWTH, where level
-- is the content's level (a quest's, boss's, dungeon's or region's) or, for
-- dailies, the player's own level (level 0 counts as 1). So a level 100
-- dungeon pays 10x a level 1 dungeon. Then the rules in Config.CHAR_XP_RULES apply (outlevelled
-- content pays less, parties pay more), plus each activity's limit:
--
--   Once   pays one time per key (a quest id, a landmark id, ...)
--   Daily  pays full XP `fullPerDay` times a day, then `afterCap` x XP
--          (0 = nothing). Counted per key, or for all keys together when
--          perKey is false. Days roll over at 00:00 UTC.
--
-- Regular mobs give no character XP; they feed the Combat skill instead.
-- Skill level-ups pay separately (see CharacterLevelService).
--
-- Award XP with CharacterLevelService.awardActivity(player, name, options).

export type ActivityName =
	"StoryQuest"
	| "StoryFinale"
	| "SideQuest"
	| "SideChainFinale"
	| "DailyQuest"
	| "DailyAllBonus"
	| "BossKill"
	| "BossFirstKill"
	| "WorldBoss"
	| "DungeonClear"
	| "DungeonFirstClear"
	| "Landmark"
	| "SecretArea"
	| "RegionExplored"
	| "LogEntry"
	| "LogPage"

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type Activity = {
	base: number,
	-- Which level the reward grows with.
	scale: "Content" | "Player",
	limit: "Once" | "Daily",
	fullPerDay: number, -- Daily only
	afterCap: number, -- Daily only: XP multiplier once the day's full XP is used
	perKey: boolean, -- Daily only: count each key separately
	party: boolean, -- party bonus applies
}

local function once(base: number, party: boolean?): Activity
	return {
		base = base,
		scale = "Content",
		limit = "Once",
		fullPerDay = 0,
		afterCap = 0,
		perKey = true,
		party = party == true,
	}
end

local function daily(
	base: number,
	scale: "Content" | "Player",
	fullPerDay: number,
	afterCap: number,
	perKey: boolean,
	party: boolean
): Activity
	return {
		base = base,
		scale = scale,
		limit = "Daily",
		fullPerDay = fullPerDay,
		afterCap = afterCap,
		perKey = perKey,
		party = party,
	}
end

local LIST: { [ActivityName]: Activity } = {
	-- One-time quests and finales.
	StoryQuest = once(1000),
	StoryFinale = once(5000),
	SideQuest = once(600),
	SideChainFinale = once(2000),

	-- Daily quests use the player's level: 3 a day, plus a bonus for all 3.
	DailyQuest = daily(800, "Player", 3, 0, false, false),
	DailyAllBonus = daily(1500, "Player", 1, 0, false, false),

	-- Bosses: 5 full-XP kills of each boss a day, then 25%. First kill pays 5x.
	BossKill = daily(500, "Content", 5, 0.25, true, true),
	BossFirstKill = once(2500, true),
	-- World boss events: once per spawn (key = the spawn's id).
	WorldBoss = daily(2000, "Content", 1, 0, true, true),

	-- Dungeons: 3 full-XP clears of each dungeon a day, then 50%. First clear pays 3x.
	DungeonClear = daily(1800, "Content", 3, 0.5, true, true),
	DungeonFirstClear = once(5400, true),

	-- Exploration, using the region's level.
	Landmark = once(200),
	SecretArea = once(750),
	RegionExplored = once(4000),

	-- Collection log. LogEntry's base comes from LOG_ENTRY_BASE by rarity.
	LogEntry = once(0),
	LogPage = once(4000),
}
for _, activity in LIST do
	table.freeze(activity)
end
table.freeze(LIST)

local LOG_ENTRY_BASE: { [Rarity]: number } = {
	Common = 50,
	Uncommon = 150,
	Rare = 500,
	Epic = 1500,
	Legendary = 5000,
}
table.freeze(LOG_ENTRY_BASE)

local Activities = {
	LIST = LIST,
	LOG_ENTRY_BASE = LOG_ENTRY_BASE,
}

function Activities.get(name: string): Activity?
	return (LIST :: any)[name]
end

-- Base XP for an activity (LogEntry depends on the item's rarity).
function Activities.baseFor(name: ActivityName, rarity: Rarity?): number
	if name == "LogEntry" then
		return if rarity then LOG_ENTRY_BASE[rarity] or 0 else 0
	end
	return LIST[name].base
end

return Activities
