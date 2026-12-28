--!strict
-- Settings: the player's choices from the Menu window (sound, popups,
-- graphics). What each one may be, and its default, is in
-- Shared/PlayerSettings. SettingsController loads and saves them.
--
--   Settings.get().uiVolume
--   Settings.set("uiVolume", 0.5)
--   Settings.changed:connect(function(key) ... end)
--   Settings.preset()              "Low" | "Medium" | "High", or nil if mixed
--   Settings.usePreset("Low")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)

type Level = PlayerSettings.Level

export type Values = {
	uiVolume: number, -- 0..1, menu and item sounds
	combatVolume: number, -- 0..1, swings, hits and other combat sounds
	worldVolume: number, -- 0..1, footsteps, gathering, fishing and the forge
	ambienceVolume: number, -- 0..1, birds, wind, the market crowd, water and the caves
	musicVolume: number, -- 0..1, the background songs
	showXpPopups: boolean,
	showDamageNumbers: boolean,
	showPlaceMarkers: boolean, -- the coins over places you've unlocked
	cameraShake: number, -- 0..1, how hard blows shake the screen

	-- Graphics: a phone or tablet keeps its own, apart from the computer's.
	-- GraphicsController (and MoodController, WindController) follow these.
	shadows: PlayerSettings.Shadows, -- none, the sun's, or lamps and fires too
	effects: Level, -- how many particles
	details: Level, -- how far away small details show
	glow: boolean, -- bloom and sun rays
	leaves: boolean, -- leaves sway in the wind
	brightness: number, -- 0..1, 0.5 = as designed
	fieldOfView: number, -- 0..1 of Settings.FOV_MIN..FOV_MAX
	showFps: boolean,
}

export type Key =
	"uiVolume"
	| "combatVolume"
	| "worldVolume"
	| "ambienceVolume"
	| "musicVolume"
	| "showXpPopups"
	| "showDamageNumbers"
	| "showPlaceMarkers"
	| "cameraShake"
	| "shadows"
	| "effects"
	| "details"
	| "glow"
	| "leaves"
	| "brightness"
	| "fieldOfView"
	| "showFps"

local Settings = {}

Settings.FOV_MIN = 60
Settings.FOV_MAX = 100

-- Phones and tablets: a touch screen and no keyboard.
local device: PlayerSettings.Device = if UserInputService.TouchEnabled
		and not UserInputService.KeyboardEnabled
	then "Touch"
	else "Computer"

local values: { [string]: any } = {}
for key in PlayerSettings.VALUES do
	values[key] = PlayerSettings.default(key, device)
end
-- The other device's graphics, kept as they were saved.
local otherGraphics: { [string]: any } = {}

-- (key) Fires after a setting changes.
Settings.changed = Signal.new() :: Signal.Signal<Key>

function Settings.get(): Values
	return (values :: any) :: Values
end

function Settings.set(key: Key, value: number | boolean | string)
	local clean = PlayerSettings.cleanValue(key, value)
	if clean == nil or values[key] == clean then
		return
	end
	values[key] = clean
	Settings.changed:fire(key)
end

-- The camera's field of view in degrees.
function Settings.fieldOfView(): number
	return Settings.FOV_MIN + (Settings.FOV_MAX - Settings.FOV_MIN) * values.fieldOfView
end

-- Presets ---------------------------------------------------------------------

-- The preset the graphics match, if any.
function Settings.preset(): Level?
	local levels: { Level } = { "Low", "Medium", "High" }
	for _, level: Level in levels do
		local same = true
		for key, value in PlayerSettings.PRESETS[level] do
			if values[key] ~= value then
				same = false
				break
			end
		end
		if same then
			return level
		end
	end
	return nil
end

function Settings.usePreset(name: Level)
	for key, value in PlayerSettings.PRESETS[name] do
		Settings.set(key :: Key, value)
	end
end

-- Saving ----------------------------------------------------------------------

-- Takes over saved settings (already checked by the server).
function Settings.load(saved: Types.SavedSettings)
	local graphics = if device == "Touch" then saved.touch else saved.computer
	otherGraphics = if device == "Touch" then saved.computer else saved.touch
	for key, rule in PlayerSettings.VALUES do
		local value = (if rule.graphics then graphics else saved.general)[key]
		if value ~= nil then
			Settings.set(key :: Key, value)
		end
	end
end

-- Writes what differs from the defaults into `saved`.
function Settings.save(saved: Types.SavedSettings)
	local graphics = if device == "Touch" then saved.touch else saved.computer
	for key, rule in PlayerSettings.VALUES do
		if values[key] ~= PlayerSettings.default(key, device) then
			(if rule.graphics then graphics else saved.general)[key] = values[key]
		end
	end
	if device == "Touch" then
		saved.computer = otherGraphics
	else
		saved.touch = otherGraphics
	end
end

return Settings
