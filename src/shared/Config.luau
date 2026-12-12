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

-- Stats a fresh level-1 character of each class starts with.
local CLASS_BASE_STATS: { [ClassName]: Types.Stats } = {
	Warrior = { Damage = 10, Health = 100, Defense = 0, Speed = 16, Intelligence = 0 },
}
table.freeze(CLASS_BASE_STATS)

-- How much each level above 1 of the linked skill adds to a stat.
-- Example: Combat level 11 adds 10 x 1 = +10 Damage.
local STAT_PER_LEVEL: { [StatName]: number } = {
	Damage = 1, -- from Combat
	Health = 5, -- from Farming
	Defense = 1, -- from Mining; each point cuts damage taken (see CombatMath)
	Speed = 0.04, -- from Foraging; WalkSpeed, so level 100 = about +4
	Intelligence = 1, -- from Artisanry (provisional, no effect yet)
}
table.freeze(STAT_PER_LEVEL)

local Config = {
	SKILLS = SKILLS,
	-- Which stat each skill boosts.
	SKILL_STATS = SKILL_STATS,
	STATS = STATS,
	CLASSES = CLASSES,

	-- Skills and stats
	MAX_SKILL_LEVEL = 100,
	-- XP needed to go from level L to L + 1 = XP_CURVE_BASE * L ^ XP_CURVE_EXPONENT
	XP_CURVE_BASE = 100,
	XP_CURVE_EXPONENT = 1.5,
	CLASS_BASE_STATS = CLASS_BASE_STATS,
	STAT_PER_LEVEL = STAT_PER_LEVEL,

	-- Spawn practice enemies near the spawn point (see TestArena).
	TEST_ARENA = true,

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
