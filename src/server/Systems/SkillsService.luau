--!strict
-- SkillsService: owns skill XP and levels for Combat, Farming, Mining,
-- Foraging and Artisanry. Total level = sum of all skill levels.
-- XP is only ever granted by server-side actions, never by a client request.
--
-- TODO (next step):
--   * XP curve (xp needed per level)
--   * grantXp(player, skill, amount) with level-up events
--   * party XP bonus

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local SkillsService = {}

function SkillsService.getTotalLevel(_character: Types.CharacterData): number
	return 0
end

function SkillsService.init() end

function SkillsService.start() end

return SkillsService
