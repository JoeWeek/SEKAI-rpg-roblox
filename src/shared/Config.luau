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

-- Classes a new character can pick.
local CLASSES: { ClassName } = { "Warrior" }
table.freeze(CLASSES)

local Config = {
	SKILLS = SKILLS,
	-- Which stat each skill boosts.
	SKILL_STATS = SKILL_STATS,
	CLASSES = CLASSES,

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
