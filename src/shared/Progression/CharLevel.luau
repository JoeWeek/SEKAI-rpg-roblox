--!strict
-- Pure character level math, shared so the server (the authority) and the
-- client (HUD, level tags) agree. No game state lives here.
--
-- Character level is its own progression, separate from skills: 0 to
-- Config.MAX_CHAR_LEVEL, with XP to go from L to L + 1 =
-- CHAR_XP_BASE * (L + 1) ^ CHAR_XP_EXPONENT (100 x (L+1)^1.5). Every level
-- gives flat HP; levels 1 to 50 give class AP; some levels unlock features
-- and regions (Config.UNLOCK_LEVELS, Config.REGION_LEVELS).

local Config = require(script.Parent.Parent.Config)
local Types = require(script.Parent.Parent.Types)
local XpCurve = require(script.Parent.Parent.XpCurve)

type Feature = Types.Feature

local curve = XpCurve.new(Config.CHAR_XP_BASE, Config.CHAR_XP_EXPONENT, Config.MAX_CHAR_LEVEL)
local rules = Config.CHAR_XP_RULES

local CharLevel = {}

CharLevel.MAX_LEVEL = curve.maxLevel
CharLevel.MAX_XP = curve.maxXp

-- Names shown when a feature unlocks.
CharLevel.FEATURE_NAMES = table.freeze({
	DailyQuests = "Daily quests",
	CollectionLog = "Collection log",
	Parties = "Parties",
	Bazaar = "Bazaar",
	AuctionHouse = "Auction House",
	WorldBosses = "World bosses",
	HardModeDungeons = "Hard-mode dungeons",
} :: { [Feature]: string })

function CharLevel.xpToNext(level: number): number
	return curve.xpToNext(level)
end

-- Total XP needed to reach `level`.
function CharLevel.xpForLevel(level: number): number
	return curve.xpForLevel(level)
end

function CharLevel.levelFromXp(xp: number): number
	return curve.levelFromXp(xp)
end

-- Level, XP earned into it, XP it needs (0 at max).
function CharLevel.progress(xp: number): (number, number, number)
	return curve.progress(xp)
end

-- AP earned by reaching `level` (what it went into is saved separately).
function CharLevel.apEarned(level: number): number
	local ap = math.max(0, math.min(level, Config.CHAR_AP.PER_LEVEL_UNTIL))
	for _, bonusLevel in Config.CHAR_AP.BONUS_AT do
		if level >= bonusLevel then
			ap += 1
		end
	end
	return ap
end

-- AP put into attributes.
function CharLevel.apSpent(attributes: { [Types.AttributeName]: number }): number
	local spent = 0
	for _, points in attributes do
		spent += points
	end
	return spent
end

-- AP a character has left: earned by `level`, less the points it has put
-- into its attributes.
function CharLevel.apLeft(level: number, attributes: { [Types.AttributeName]: number }): number
	return math.max(0, CharLevel.apEarned(level) - CharLevel.apSpent(attributes))
end

-- Coins it costs to take `spent` points back at `level`.
function CharLevel.apResetCost(level: number, spent: number): number
	if level < Config.AP_RESET.FREE_BELOW then
		return 0
	end
	return Config.AP_RESET.COINS_PER_POINT * spent
end

-- Flat HP from character level (+5 per level).
function CharLevel.flatHp(level: number): number
	return Config.CHAR_HP_PER_LEVEL * math.max(level, 0)
end

-- Character XP for a skill reaching `skillLevel`.
function CharLevel.skillLevelUpXp(skillLevel: number): number
	return math.floor(Config.SKILL_LEVEL_UP_CHAR_XP * math.sqrt(math.max(skillLevel, 1)))
end

-- An activity's XP before limits and bonuses: base * level ^ growth
-- (level 0 content pays the same as level 1).
function CharLevel.rewardXp(base: number, level: number): number
	return base * math.max(level, 1) ^ Config.CHAR_REWARD_GROWTH
end

-- XP multiplier for content `contentLevel` done at `playerLevel`: content
-- more than OUTLEVEL_GAP levels below the player pays less.
function CharLevel.outlevelMultiplier(playerLevel: number, contentLevel: number): number
	local extra = playerLevel - contentLevel - rules.OUTLEVEL_GAP
	if extra <= 0 then
		return 1
	end
	local share = math.max(rules.OUTLEVEL_FLOOR, 1 - rules.OUTLEVEL_PENALTY_PER_LEVEL * extra)
	-- To a whole percent: 1 - 0.1 * 7 lands just under 0.3, which made 600 XP pay 179.
	return math.round(share * 100) / 100
end

-- XP multiplier for a party of `partySize` players (1 = solo).
function CharLevel.partyMultiplier(partySize: number): number
	local extraMembers = math.max(0, math.floor(partySize) - 1)
	return 1 + math.min(rules.PARTY_BONUS_MAX, rules.PARTY_BONUS_PER_MEMBER * extraMembers)
end

function CharLevel.isUnlocked(level: number, feature: Feature): boolean
	local needed = Config.UNLOCK_LEVELS[feature]
	return needed ~= nil and level >= needed
end

-- How many regions are open at `level` (region 1 is always open).
function CharLevel.regionsOpen(level: number): number
	local count = 0
	for _, regionLevel in Config.REGION_LEVELS do
		if level >= regionLevel then
			count += 1
		end
	end
	return count
end

-- What opens exactly at `level`: feature names and "Region N", for the
-- level-up banner.
function CharLevel.unlocksAt(level: number): { string }
	local list = {}
	for index, regionLevel in Config.REGION_LEVELS do
		if regionLevel == level and index > 1 then
			table.insert(list, `Region {index}`)
		end
	end
	local features: { Feature } = {}
	for feature: Feature, unlockLevel in Config.UNLOCK_LEVELS do
		if unlockLevel == level then
			table.insert(features, feature)
		end
	end
	table.sort(features)
	for _, feature: Feature in features do
		table.insert(list, CharLevel.FEATURE_NAMES[feature])
	end
	return list
end

return CharLevel
