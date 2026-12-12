--!strict
-- StatsService: works out a character's stats (Damage, Health, Defense,
-- Speed, Intelligence) from their skill levels, class and gear.
-- Stats are always computed on the server and never taken from the client.
--
-- TODO (next step):
--   * stat formula per skill level (see Config.SKILL_STATS)
--   * apply gear bonuses
--   * push the result to the owning client for the HUD

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local StatsService = {}

function StatsService.getStats(_character: Types.CharacterData): { [Types.StatName]: number }
	return {}
end

function StatsService.init() end

function StatsService.start() end

return StatsService
