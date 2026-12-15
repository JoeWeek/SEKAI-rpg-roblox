--!strict
-- Tunable game values. NOTE: this replicates to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

local Types = require(script.Parent.Types)

type SkillName = Types.SkillName
type StatName = Types.StatName
type ClassName = Types.ClassName

local SKILL_STATS: { [SkillName]: StatName } = {
	Combat = "Damage",
	Farming = "Health",
	Mining = "Defense",
	Foraging = "Speed",
	Artisanry = "Intelligence", -- provisional
}
table.freeze(SKILL_STATS)

-- Skill list in display order.
local SKILLS: { SkillName } = { "Combat", "Farming", "Mining", "Foraging", "Artisanry" }
table.freeze(SKILLS)

-- Stat list in display order.
local STATS: { StatName } = { "Damage", "Health", "Defense", "Speed", "Intelligence" }
table.freeze(STATS)

-- Classes a new character can pick.
local CLASSES: { ClassName } = { "Warrior" }
table.freeze(CLASSES)

-- Flat stats each class starts with. Every stat is worked out as
--   flat value * stat% / 100
-- where stat% starts at 100 and every % bonus (skills, gear, buffs) is
-- added to it. Damage's flat value comes from the weapon held (this one is
-- only used with no weapon); Health also gets CHAR_HP_PER_LEVEL per
-- character level. Speed is the walk speed (Roblox's default is 16; SEKAI
-- walks 1.5x faster).
local CLASS_BASE_STATS: { [ClassName]: Types.Stats } = {
	Warrior = { Damage = 10, Health = 100, Defense = 0, Speed = 24, Intelligence = 0 },
}
table.freeze(CLASS_BASE_STATS)

-- % added to a stat for each level of its linked skill (level 0 = no bonus,
-- level 1 = +2.5%, level 100 = +250%).
local STAT_PERCENT_PER_SKILL_LEVEL: { [StatName]: number } = {
	Damage = 2.5, -- from Combat
	Health = 2.5, -- from Farming
	Defense = 2.5, -- from Mining; each Defense point cuts damage taken (see CombatMath)
	Speed = 2.5, -- from Foraging; WalkSpeed, so Foraging 100 = 24 * 3.5 = 84
	Intelligence = 2.5, -- from Artisanry (provisional, no effect yet)
}
table.freeze(STAT_PERCENT_PER_SKILL_LEVEL)

-- Class AP from character levels: +1 for every level up to PER_LEVEL_UNTIL,
-- plus 1 bonus AP at each BONUS_AT level (55 AP by level 50).
local CHAR_AP: { PER_LEVEL_UNTIL: number, BONUS_AT: { number } } = {
	PER_LEVEL_UNTIL = 50,
	BONUS_AT = { 10, 20, 30, 40, 50 },
}
table.freeze(CHAR_AP.BONUS_AT)
table.freeze(CHAR_AP)

-- Rules for activity XP (see Shared/Progression/Activities).
local CHAR_XP_RULES: {
	OUTLEVEL_GAP: number,
	OUTLEVEL_PENALTY_PER_LEVEL: number,
	OUTLEVEL_FLOOR: number,
	PARTY_BONUS_PER_MEMBER: number,
	PARTY_BONUS_MAX: number,
} =
	{
		-- Content more than OUTLEVEL_GAP levels below the player loses
		-- OUTLEVEL_PENALTY_PER_LEVEL of its XP per extra level, down to OUTLEVEL_FLOOR.
		OUTLEVEL_GAP = 10,
		OUTLEVEL_PENALTY_PER_LEVEL = 0.1,
		OUTLEVEL_FLOOR = 0.1,
		-- +10% per extra party member, at most +30% (a party of 4).
		PARTY_BONUS_PER_MEMBER = 0.1,
		PARTY_BONUS_MAX = 0.3,
	}
table.freeze(CHAR_XP_RULES)

-- Character level each feature unlocks at.
local UNLOCK_LEVELS: { [Types.Feature]: number } = {
	DailyQuests = 5,
	CollectionLog = 5,
	Parties = 8,
	Bazaar = 10,
	AuctionHouse = 15,
	WorldBosses = 35,
	HardModeDungeons = 50,
}
table.freeze(UNLOCK_LEVELS)

-- Stamina and mana. Max values are flat for now (gear or levels may raise
-- them later).
local VITALS = {
	MAX_STAMINA = 100,
	STAMINA_REGEN = 25, -- per second, once STAMINA_REGEN_DELAY has passed
	STAMINA_REGEN_DELAY = 0.8, -- seconds after spending any stamina
	SPRINT_STAMINA_PER_SECOND = 12, -- a full bar lasts about 8 seconds
	-- Run dry and you can't sprint again until stamina is back up to this.
	SPRINT_RESTART_STAMINA = 20,
	DODGE_STAMINA_COST = 25,
	MAX_MANA = 100,
	MANA_REGEN = 4, -- per second
}
table.freeze(VITALS)

-- Joseph's running, sprinting and sword idle animations (Moon Animator 2),
-- played on your own character (see Client/Movement/Locomotion).
local LOCOMOTION_ANIMATIONS = {
	RUN_ID = "rbxassetid://73216431558542",
	SPRINT_ID = "rbxassetid://106260198067641",
	-- Pose held while you stand still with the sword drawn. Export it with
	-- Looped on: Roblox doesn't send a Looped change made in code to other
	-- players, so a one-shot pose would snap back to Roblox's idle for them.
	SWORD_IDLE_ID = "rbxassetid://118039052263965",
	-- The walk speed each one plays at its normal speed at: SEKAI's walk and
	-- sprint at Foraging 0. Faster or slower than that (Foraging, a swing's
	-- slow, a half-tilted thumbstick) it plays faster or slower to match,
	-- within MIN_RATE and MAX_RATE times its normal speed.
	RUN_SPEED = 24,
	SPRINT_SPEED = 40,
	MIN_RATE = 0.5,
	MAX_RATE = 1.5,
	-- Where the sprint's cycle is (0..1) when the run's is at its start, so
	-- the legs line up while one blends into the other. Both lift the left
	-- knee highest there: the run at the start, the sprint halfway through.
	SPRINT_PHASE_OFFSET = 0.5,
	-- Seconds to blend between standing, moving and the air: the run in
	-- and out, and the sword idle pose in and out.
	FADE_TIME = 0.15,
}
table.freeze(LOCOMOTION_ANIMATIONS)

-- Items and the bag (see Shared/Items and InventoryService).
local ITEMS = {
	BAG_SLOTS = 60, -- the Inventory shows them as 10 x 6
	HOTBAR_SLOTS = 10, -- keys 1-9 and 0; slot 1 is always the weapon
	-- Most of one item a bag slot holds, unless the item says otherwise.
	-- Gear and tools never stack.
	DEFAULT_STACK = 99,
	-- Dropped items lie on the ground for DROP_LIFETIME seconds. For the
	-- first DROP_PRIVATE_TIME only the player who dropped them can pick
	-- them up (so a slip of the mouse isn't a gift to a passer-by).
	DROP_PRIVATE_TIME = 60,
	DROP_LIFETIME = 180,
	DROP_PICKUP_DISTANCE = 10, -- studs
	-- The key that picks a dropped item up (E and F are Warrior skills).
	PICKUP_KEY = Enum.KeyCode.G,
}
table.freeze(ITEMS)

-- Character level each region opens at. Region 1 is the starting village.
local REGION_LEVELS: { number } = { 0, 15, 30, 45, 60, 75 }
table.freeze(REGION_LEVELS)

local Config = {
	SKILLS = SKILLS,
	-- Which stat each skill boosts.
	SKILL_STATS = SKILL_STATS,
	STATS = STATS,
	CLASSES = CLASSES,

	-- Skills and stats
	MAX_SKILL_LEVEL = 100,
	-- Skills start at level 0. XP to go from level L to L + 1 =
	-- XP_CURVE_BASE * (L + 1) ^ XP_CURVE_EXPONENT
	XP_CURVE_BASE = 100,
	XP_CURVE_EXPONENT = 1.5,
	CLASS_BASE_STATS = CLASS_BASE_STATS,
	STAT_PERCENT_PER_SKILL_LEVEL = STAT_PERCENT_PER_SKILL_LEVEL,

	-- Character level: its own progression, separate from skills.
	MAX_CHAR_LEVEL = 200, -- for now; may rise if the game turns out too easy
	-- Characters start at level 0. XP to go from level L to L + 1 =
	-- CHAR_XP_BASE * (L + 1) ^ CHAR_XP_EXPONENT
	CHAR_XP_BASE = 100,
	CHAR_XP_EXPONENT = 1.5,
	-- Activity XP = activity base * (content level) ^ CHAR_REWARD_GROWTH
	CHAR_REWARD_GROWTH = 0.5,
	CHAR_XP_RULES = CHAR_XP_RULES,
	-- Each skill level-up gives SKILL_LEVEL_UP_CHAR_XP * sqrt(new skill level)
	-- character XP. Reaching the max skill level also gives
	-- SKILL_MASTERY_CHAR_LEVELS whole levels' worth, so maxing a skill
	-- always levels the character up.
	SKILL_LEVEL_UP_CHAR_XP = 400,
	SKILL_MASTERY_CHAR_LEVELS = 1,
	CHAR_HP_PER_LEVEL = 5, -- flat HP per character level
	CHAR_AP = CHAR_AP,
	UNLOCK_LEVELS = UNLOCK_LEVELS,
	REGION_LEVELS = REGION_LEVELS,

	-- Sprint (Left Shift). Multiplies the Speed stat's walk speed, so it
	-- grows with Foraging. Sprint = 2.5x Roblox's default walk (16), which
	-- is 2.5 / 1.5 of SEKAI's walk: 24 -> 40 at Foraging 0, 84 -> 140 at
	-- Foraging 100. Sprinting costs stamina (see VITALS).
	SPRINT_SPEED_MULTIPLIER = 2.5 / 1.5,
	SPRINT_FOV_BOOST = 10, -- the camera widens by this many degrees (70 -> 80)
	SPRINT_RAMP_TIME = 0.5, -- seconds to speed up to a sprint, and to slow back down
	-- Running, sprinting and sword idle animations. The run blends into the
	-- sprint over SPRINT_RAMP_TIME as you speed up, and back as you slow down.
	LOCOMOTION_ANIMATIONS = LOCOMOTION_ANIMATIONS,

	-- Stamina and mana (VitalsService). Both refill on their own. Stamina
	-- pays for sprinting and dodging; nothing spends mana yet.
	VITALS = VITALS,

	-- Bag size, stacking and dropped items.
	ITEMS = ITEMS,

	-- true: spawn practice enemies in front of the spawn point every
	-- playtest (see TestArena). Off so the world stays clear for building;
	-- in Studio, type /arena in chat to spawn them on demand.
	TEST_ARENA = false,

	-- Saving
	FREE_CHARACTER_SLOTS = 2,
	MAX_CHARACTER_SLOTS = 10, -- hard cap, including bought slots
	AUTOSAVE_INTERVAL = 60, -- seconds
	-- DataStore that holds every account. Studio playtests use a separate
	-- "<name>_Studio" store so testing can't touch real players' saves.
	DATASTORE_NAME = "SEKAI_Accounts",
}
table.freeze(Config)

return Config
