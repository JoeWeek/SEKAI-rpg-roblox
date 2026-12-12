--!strict
-- Tunable game values. NOTE: this replicates to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

local Types = require(script.Parent.Types)

type SkillName = Types.SkillName
type StatName = Types.StatName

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

return table.freeze({
	SKILLS = SKILLS,
	-- Which stat each skill boosts.
	SKILL_STATS = SKILL_STATS,

	FREE_CHARACTER_SLOTS = 2,
	AUTOSAVE_INTERVAL = 60, -- seconds
})
