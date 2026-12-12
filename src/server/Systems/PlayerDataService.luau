--!strict
-- PlayerDataService: loads, caches and saves each player's AccountProfile.
-- The one place that touches DataStores. Other systems read and change
-- player data only through this module.
--
-- TODO (next step):
--   * load profile on PlayerAdded with retry + session lock
--   * autosave every Config.AUTOSAVE_INTERVAL, save on PlayerRemoving and BindToClose
--   * schema versioning: migrate old profiles up to the current `version`

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local PlayerDataService = {}

local profiles: { [Player]: Types.AccountProfile } = {}

-- Returns the loaded profile, or nil if it has not finished loading.
function PlayerDataService.getProfile(player: Player): Types.AccountProfile?
	return profiles[player]
end

function PlayerDataService.init() end

function PlayerDataService.start() end

return PlayerDataService
