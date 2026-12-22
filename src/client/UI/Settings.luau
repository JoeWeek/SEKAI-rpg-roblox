--!strict
-- Settings: the player's choices from the Menu window (sound volumes,
-- popups). Kept for this session only for now; saving them comes later.
--
--   Settings.get().uiVolume
--   Settings.set("uiVolume", 0.5)
--   Settings.changed:connect(function(key) ... end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)

export type Values = {
	uiVolume: number, -- 0..1, menu and item sounds
	combatVolume: number, -- 0..1, swings, hits and other combat sounds
	worldVolume: number, -- 0..1, footsteps, gathering, fishing and the forge
	ambienceVolume: number, -- 0..1, birds, wind, the market crowd, water and the caves
	musicVolume: number, -- 0..1, the background songs
	showXpPopups: boolean,
	showDamageNumbers: boolean,
}

export type Key =
	"uiVolume"
	| "combatVolume"
	| "worldVolume"
	| "ambienceVolume"
	| "musicVolume"
	| "showXpPopups"
	| "showDamageNumbers"

local values: Values = {
	uiVolume = 0.8,
	combatVolume = 1,
	worldVolume = 1,
	ambienceVolume = 0.8,
	musicVolume = 0.8,
	showXpPopups = true,
	showDamageNumbers = true,
}

local Settings = {}

-- (key) Fires after a setting changes.
Settings.changed = Signal.new() :: Signal.Signal<Key>

function Settings.get(): Values
	return values
end

function Settings.set(key: Key, value: number | boolean)
	if (values :: any)[key] == value then
		return
	end
	(values :: any)[key] = value
	Settings.changed:fire(key)
end

return Settings
