--!strict
-- CharacterLevelService: owns character level, a progression separate from
-- skills (1 to Config.MAX_CHAR_LEVEL). The math lives in
-- Shared/Progression/CharLevel; the rewards in Shared/Progression/Activities.
--
-- Character XP comes from:
--   * activities: quests, bosses, dungeons, exploration, the collection log
--     (other systems call awardActivity when the player finishes one)
--   * skill level-ups: SKILL_LEVEL_UP_CHAR_XP * sqrt(new skill level), plus
--     a whole character level's worth when a skill reaches its max level
-- Regular mobs give none.
--
-- XP is only granted by server code, never because a client asked.
--
-- Levels also earn ability points (AP). The owner puts them into their
-- attributes (Strength, Vitality...) with SpendAP; what a point does is in
-- Config.CLASS_ATTRIBUTES, and StatsService adds it to their stats. ResetAP
-- takes every point back out, for coins (Config.AP_RESET).
--
-- Publishes to clients as Player attributes (read-only for them):
--   CharXp = total XP, CharLevel = level, ClassAP = unspent AP,
--   AP_<Attribute> = points in that attribute
-- and fires CharXpGained to the owner for popups.
--
-- TODO later: real party sizes once parties exist (callers pass partySize).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local Activities = require(ReplicatedStorage.Shared.Progression.Activities)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local CoinService = require(script.Parent.CoinService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillsService = require(script.Parent.SkillsService)

type CharacterData = Types.CharacterData
type SkillName = Types.SkillName
type AttributeName = Types.AttributeName
type ActivityName = Activities.ActivityName

export type AwardOptions = {
	-- Level of the quest, boss, dungeon or region. Ignored by activities
	-- that use the player's level (dailies). Defaults to the player's level.
	contentLevel: number?,
	-- Which quest, boss, dungeon, landmark, ... Needed for one-time
	-- rewards and per-thing daily limits.
	key: string?,
	partySize: number?, -- players in the party; 1 (solo) if left out
	rarity: Activities.Rarity?, -- LogEntry only
}

local CharacterLevelService = {}

-- (player, amountGained, reason)
CharacterLevelService.xpGained = Signal.new() :: Signal.Signal<Player, number, string>
-- (player, newLevel, oldLevel). Fires on any level change, up or down.
CharacterLevelService.levelChanged = Signal.new() :: Signal.Signal<Player, number, number>
-- (player) They put AP into their attributes, or took it back out.
CharacterLevelService.attributesChanged = Signal.new() :: Signal.Signal<Player>

local xpGainedRemote: RemoteEvent

local function isGoodNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function today(): number
	return os.time() // 86400
end

local function publish(player: Player, character: CharacterData)
	local level = CharLevel.levelFromXp(character.charXp)
	player:SetAttribute("CharXp", character.charXp)
	player:SetAttribute("CharLevel", level)
	player:SetAttribute("ClassAP", CharLevel.apLeft(level, character.attributes))
	for _, attribute: AttributeName in Config.ATTRIBUTES do
		player:SetAttribute(`AP_{attribute}`, character.attributes[attribute])
	end
end

-- Adds XP to `character` (the player's active one). Returns XP added.
local function addXp(
	player: Player,
	character: CharacterData,
	amount: number,
	reason: string
): number
	if not isGoodNumber(amount) or amount < 1 then
		return 0
	end
	local before = character.charXp
	local after = math.min(before + math.floor(amount), CharLevel.MAX_XP)
	local gained = after - before
	if gained <= 0 then
		return 0
	end
	character.charXp = after

	local oldLevel = CharLevel.levelFromXp(before)
	local newLevel = CharLevel.levelFromXp(after)
	publish(player, character)
	xpGainedRemote:FireClient(player, gained, after, reason)

	CharacterLevelService.xpGained:fire(player, gained, reason)
	if newLevel ~= oldLevel then
		CharacterLevelService.levelChanged:fire(player, newLevel, oldLevel)
	end
	return gained
end

-- Pays character XP for every skill level not paid for yet. Safe to call
-- any time: each skill level pays once per character, ever.
local function paySkillLevels(player: Player, character: CharacterData)
	for _, skill: SkillName in Config.SKILLS do
		local level = SkillMath.levelFromXp(character.skillXp[skill] or 0)
		local paid = character.skillLevelsPaid[skill] or 0
		if level > paid then
			-- Mark first, so nothing can pay these levels twice.
			character.skillLevelsPaid[skill] = level
			local amount = 0
			for skillLevel = paid + 1, level do
				amount += CharLevel.skillLevelUpXp(skillLevel)
			end
			addXp(player, character, amount, skill)

			if level >= SkillMath.MAX_LEVEL and paid < SkillMath.MAX_LEVEL then
				-- Mastery: a whole level's worth on top of whatever the player
				-- has into their current level, so it always levels them up.
				local charLevel = CharLevel.levelFromXp(character.charXp)
				addXp(
					player,
					character,
					CharLevel.xpToNext(charLevel) * Config.SKILL_MASTERY_CHAR_LEVELS,
					`{skill} mastery`
				)
			end
		end
	end
end

local function activeCharacter(player: Player): CharacterData?
	if not PlayerDataService.isLoaded(player) then
		return nil
	end
	return PlayerDataService.getActiveCharacter(player)
end

-- Public API ---------------------------------------------------------------

function CharacterLevelService.getXp(player: Player): number
	local character = PlayerDataService.getActiveCharacter(player)
	return if character then character.charXp else 0
end

function CharacterLevelService.getLevel(player: Player): number
	return CharLevel.levelFromXp(CharacterLevelService.getXp(player))
end

-- True if the player's character level has unlocked `feature`.
function CharacterLevelService.isUnlocked(player: Player, feature: Types.Feature): boolean
	return CharLevel.isUnlocked(CharacterLevelService.getLevel(player), feature)
end

-- True if the player may enter region `regionIndex` (1 = starting village).
function CharacterLevelService.canEnterRegion(player: Player, regionIndex: number): boolean
	return regionIndex <= CharLevel.regionsOpen(CharacterLevelService.getLevel(player))
end

function CharacterLevelService.getUnspentAP(player: Player): number
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return 0
	end
	return CharLevel.apLeft(CharLevel.levelFromXp(character.charXp), character.attributes)
end

-- Puts AP into attributes: `points` is how many to add to each. All or
-- nothing: false if it isn't a sound request or they don't have that many.
function CharacterLevelService.spendAP(player: Player, points: unknown): boolean
	local character = activeCharacter(player)
	if character == nil or typeof(points) ~= "table" then
		return false
	end
	local total = 0
	for attribute, amount in points :: { [any]: any } do
		if
			not table.find(Config.ATTRIBUTES, attribute)
			or not isGoodNumber(amount)
			or amount < 1
			or amount ~= math.floor(amount)
		then
			return false
		end
		total += amount
	end
	if total < 1 or total > CharacterLevelService.getUnspentAP(player) then
		return false
	end
	for attribute: AttributeName, amount in points :: { [AttributeName]: number } do
		character.attributes[attribute] += amount
	end
	publish(player, character)
	CharacterLevelService.attributesChanged:fire(player)
	return true
end

-- Takes every spent point back out of the attributes, for coins. `price` is
-- what the player was shown: false (and nothing happens) if it isn't the
-- price any more, if they can't pay it, or if there's nothing to take back.
function CharacterLevelService.resetAP(player: Player, price: unknown): boolean
	local character = activeCharacter(player)
	if character == nil then
		return false
	end
	local spent = CharLevel.apSpent(character.attributes)
	local cost = CharLevel.apResetCost(CharLevel.levelFromXp(character.charXp), spent)
	if spent < 1 or price ~= cost then
		return false
	end
	if cost > 0 and not CoinService.spend(player, cost) then
		return false
	end
	-- Every one that's saved, also any that only newer code knows: they all
	-- count as spent.
	for attribute: AttributeName in character.attributes do
		character.attributes[attribute] = 0
	end
	publish(player, character)
	CharacterLevelService.attributesChanged:fire(player)
	return true
end

-- Adds character XP directly. Server code only; prefer awardActivity.
-- Returns the XP actually added (0 at max level).
function CharacterLevelService.grantXp(player: Player, amount: number, reason: string): number
	local character = activeCharacter(player)
	if character == nil then
		return 0
	end
	return addXp(player, character, amount, reason)
end

-- What finishing `activity` pays `character` now. Returns the XP (0 if it was
-- a one-time reward they have), its id in their save, and how many times
-- they've done it today (daily ones).
local function worthTo(
	character: CharacterData,
	activity: ActivityName,
	def: Activities.Activity,
	opts: AwardOptions
): (number, string, number)
	local playerLevel = CharLevel.levelFromXp(character.charXp)
	local contentLevel = if isGoodNumber(opts.contentLevel)
		then math.clamp(math.floor(opts.contentLevel :: number), 0, CharLevel.MAX_LEVEL)
		else playerLevel
	local level = if def.scale == "Player" then playerLevel else contentLevel

	local multiplier = 1
	local count = 0
	local id = `{activity}:{if def.limit == "Daily" and not def.perKey then "" else opts.key or ""}`
	if def.limit == "Once" then
		if character.activityDone[id] then
			return 0, id, 0
		end
	else
		if character.activityDay == today() then
			count = character.activityCounts[id] or 0
		end
		if count >= def.fullPerDay then
			multiplier = def.afterCap
		end
	end

	if def.scale == "Content" then
		multiplier *= CharLevel.outlevelMultiplier(playerLevel, contentLevel)
	end
	if def.party then
		local partySize = if isGoodNumber(opts.partySize) then opts.partySize :: number else 1
		multiplier *= CharLevel.partyMultiplier(partySize)
	end
	local base = Activities.baseFor(activity, opts.rarity)
	return CharLevel.rewardXp(base, level) * multiplier, id, count
end

-- What `activity` would pay the player right now, and for a daily one how
-- many times it still pays in full today. Changes nothing.
function CharacterLevelService.preview(
	player: Player,
	activity: ActivityName,
	options: AwardOptions?
): (number, number)
	local def = Activities.get(activity)
	local character = activeCharacter(player)
	if def == nil or character == nil then
		return 0, 0
	end
	local xp, _, count = worthTo(character, activity, def, options or {})
	return math.round(xp), math.max(0, def.fullPerDay - count)
end

-- Awards the XP for finishing `activity` (see Shared/Progression/Activities),
-- applying its limit, the outlevel penalty and the party bonus. Returns the
-- XP actually added (0 if already claimed, capped for today, or max level).
function CharacterLevelService.awardActivity(
	player: Player,
	activity: ActivityName,
	options: AwardOptions?
): number
	local def = Activities.get(activity)
	local character = activeCharacter(player)
	if def == nil or character == nil then
		return 0
	end
	local opts: AwardOptions = options or {}
	if def.limit == "Once" and opts.key == nil then
		warn(`[CharacterLevel] {activity} needs a key (which one was finished)`)
		return 0
	end
	local xp, id = worthTo(character, activity, def, opts)
	if def.limit == "Once" then
		character.activityDone[id] = true
	else
		if character.activityDay ~= today() then
			character.activityDay = today()
			table.clear(character.activityCounts)
		end
		character.activityCounts[id] = (character.activityCounts[id] or 0) + 1
	end
	-- To the nearest whole XP, the way the windows show it.
	return addXp(player, character, math.round(xp), activity)
end

-- Sets character XP directly (testing tools, admin fixes). Server only.
function CharacterLevelService.setXp(player: Player, xp: number)
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil or not isGoodNumber(xp) then
		return
	end
	local oldLevel = CharLevel.levelFromXp(character.charXp)
	character.charXp = math.clamp(math.floor(xp), 0, CharLevel.MAX_XP)
	local newLevel = CharLevel.levelFromXp(character.charXp)
	publish(player, character)
	if newLevel ~= oldLevel then
		CharacterLevelService.levelChanged:fire(player, newLevel, oldLevel)
	end
end

-- Forgets one-time rewards and today's counts (testing tools). Server only.
function CharacterLevelService.resetActivities(player: Player)
	local character = PlayerDataService.getActiveCharacter(player)
	if character then
		table.clear(character.activityDone)
		table.clear(character.activityCounts)
	end
end

function CharacterLevelService.init()
	xpGainedRemote = Remotes.get("CharXpGained")
	Remotes.get("SpendAP").OnServerEvent:Connect(function(player: Player, points: unknown)
		if RateLimiter.allow(player, "SpendAP", 2, 5) then
			CharacterLevelService.spendAP(player, points)
		end
	end)
	Remotes.get("ResetAP").OnServerEvent:Connect(function(player: Player, price: unknown)
		if RateLimiter.allow(player, "ResetAP", 1, 3) then
			CharacterLevelService.resetAP(player, price)
		end
	end)

	PlayerDataService.activeCharacterChanged:connect(function(player, character)
		if player.Parent == Players then
			publish(player, character)
			paySkillLevels(player, character)
		end
	end)

	SkillsService.levelChanged:connect(function(player, _skill, newLevel, oldLevel)
		local character = PlayerDataService.getActiveCharacter(player)
		if newLevel > oldLevel and character and player.Parent == Players then
			paySkillLevels(player, character)
		end
	end)
end

return CharacterLevelService
