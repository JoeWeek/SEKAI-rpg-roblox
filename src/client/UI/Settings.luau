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
	showXpPopups: boolean,
	showDamageNumbers: boolean,
}

export type Key = "uiVolume" | "combatVolume" | "showXpPopups" | "showDamageNumbers"

local values: Values = {
	uiVolume = 0.8,
	combatVolume = 1,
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
