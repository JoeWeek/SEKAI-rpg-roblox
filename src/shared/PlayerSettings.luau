--!strict
-- PlayerSettings: everything a player can change in Menu -> Settings,
-- Graphics and Controls, and what each choice may be. The client uses it for
-- its defaults, the server to check what it's asked to save (SettingsService)
-- and to repair old saves (PlayerDataService/Schema).
--
-- Saved on the account, so every character shares them (Types.SavedSettings).
-- Only choices that differ from the default are saved, so changing a default
-- here reaches everyone who never touched it.
--
-- Adding a setting: add it to VALUES here and to UI/Settings' Values type.
-- Adding a key: add the action to Action and DEFAULT_KEYS here, and its name
-- and place on the Controls page in UI/Keybinds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

type SavedSettings = Types.SavedSettings

export type Level = "Low" | "Medium" | "High"
export type Shadows = "Off" | "Sun" | "All"

-- Phones and tablets keep their own graphics, apart from the computer's.
export type Device = "Computer" | "Touch"

export type Rule = {
	default: number | boolean | string,
	-- Graphics: saved per device, and different by default on a phone.
	graphics: boolean?,
	touchDefault: (number | boolean | string)?,
	-- What a text setting can be.
	choices: { string }?,
}

local PlayerSettings = {}

-- Numbers are always 0..1 (a slider).
local VALUES: { [string]: Rule } = {
	uiVolume = { default = 0.8 },
	combatVolume = { default = 1 },
	worldVolume = { default = 1 },
	ambienceVolume = { default = 0.8 },
	musicVolume = { default = 0.8 },
	showXpPopups = { default = true },
	showDamageNumbers = { default = true },
	showPlaceMarkers = { default = true },
	cameraShake = { default = 1 },

	shadows = {
		default = "All",
		touchDefault = "Off",
		choices = { "Off", "Sun", "All" },
		graphics = true,
	},
	effects = {
		default = "High",
		touchDefault = "Low",
		choices = { "Low", "Medium", "High" },
		graphics = true,
	},
	details = {
		default = "High",
		touchDefault = "Low",
		choices = { "Low", "Medium", "High" },
		graphics = true,
	},
	glow = { default = true, touchDefault = false, graphics = true },
	leaves = { default = true, touchDefault = false, graphics = true },
	brightness = { default = 0.5, graphics = true },
	fieldOfView = { default = 0.25, graphics = true },
	showFps = { default = false, graphics = true },
}
table.freeze(VALUES)
PlayerSettings.VALUES = VALUES

-- What the Low, Medium and High buttons set.
PlayerSettings.PRESETS = table.freeze({
	Low = { shadows = "Off", effects = "Low", details = "Low", glow = false, leaves = false },
	Medium = {
		shadows = "Sun",
		effects = "Medium",
		details = "Medium",
		glow = true,
		leaves = true,
	},
	High = { shadows = "All", effects = "High", details = "High", glow = true, leaves = true },
}) :: { [Level]: { [string]: any } }

-- Keys ------------------------------------------------------------------------

export type Action =
	"Attack"
	| "Throw"
	| "Skill"
	| "Ultimate"
	| "Dodge"
	| "Sword"
	| "Forward"
	| "Back"
	| "Left"
	| "Right"
	| "Jump"
	| "Sprint"
	| "CameraLock"
	| "Interact"
	| "Hotbar1"
	| "Hotbar2"
	| "Hotbar3"
	| "Hotbar4"
	| "Hotbar5"
	| "Hotbar6"
	| "Hotbar7"
	| "Hotbar8"
	| "Hotbar9"
	| "Hotbar10"
	| "Inventory"
	| "Profile"
	| "Skills"
	| "Quests"
	| "Map"
	| "Menu"
	| "AcceptInvite"
	| "DeclineInvite"

-- Every action has a main key and a second one. NONE is an empty spot.
PlayerSettings.KEY_SLOTS = 2
local NONE = Enum.KeyCode.None
PlayerSettings.NONE = NONE

local K = Enum.KeyCode
local DEFAULT_KEYS: { [Action]: { Enum.KeyCode } } = {
	Attack = { K.MouseLeftButton, NONE },
	Throw = { K.F, K.MouseRightButton },
	Skill = { K.E, NONE },
	Ultimate = { K.R, NONE },
	Dodge = { K.Q, NONE },
	Sword = { K.Z, NONE },
	Forward = { K.W, K.Up },
	Back = { K.S, K.Down },
	Left = { K.A, NONE },
	Right = { K.D, NONE },
	Jump = { K.Space, NONE },
	Sprint = { K.LeftShift, NONE },
	CameraLock = { K.LeftAlt, NONE },
	-- Talks to NPCs, uses the furnace and the quest board, picks things up
	-- and closes the small windows those open.
	Interact = { Config.INTERACT.KEY, NONE },
	Hotbar1 = { K.One, NONE },
	Hotbar2 = { K.Two, NONE },
	Hotbar3 = { K.Three, NONE },
	Hotbar4 = { K.Four, NONE },
	Hotbar5 = { K.Five, NONE },
	Hotbar6 = { K.Six, NONE },
	Hotbar7 = { K.Seven, NONE },
	Hotbar8 = { K.Eight, NONE },
	Hotbar9 = { K.Nine, NONE },
	Hotbar10 = { K.Zero, NONE },
	Inventory = { K.I, NONE },
	Profile = { K.C, NONE },
	Skills = { K.K, NONE },
	Quests = { K.J, NONE },
	Map = { K.M, NONE },
	Menu = { K.Tab, NONE },
	-- Only while someone's invitation to a party is on screen.
	AcceptInvite = { K.Y, NONE },
	DeclineInvite = { K.N, NONE },
}
table.freeze(DEFAULT_KEYS)
PlayerSettings.DEFAULT_KEYS = DEFAULT_KEYS

-- Keys Roblox (or the Controls page itself) keeps, and what for.
local RESERVED: { [Enum.KeyCode]: string } = {
	[K.Slash] = "chat",
	[K.Return] = "chat",
	[K.Backspace] = "clearing a key",
	[K.Escape] = "Roblox's menu",
	[K.BackSlash] = "Roblox's menu",
	[K.LeftMeta] = "your computer",
	[K.RightMeta] = "your computer",
	[K.LeftSuper] = "your computer",
	[K.RightSuper] = "your computer",
	[K.Print] = "screenshots",
	[K.F9] = "Roblox's console",
	[K.F11] = "full screen",
	[K.F12] = "recording",
}
table.freeze(RESERVED)

-- The mouse buttons a key can be.
local MOUSE: { [Enum.KeyCode]: boolean } = {
	[K.MouseLeftButton] = true,
	[K.MouseRightButton] = true,
	[K.MouseMiddleButton] = true,
}
-- KeyCodes above this one are gamepad, mouse and sensor inputs.
local LAST_KEYBOARD_VALUE = K.ButtonX.Value

-- Why `key` can't be used for an action, or nil if it can.
function PlayerSettings.reserved(key: Enum.KeyCode): string?
	local reason = RESERVED[key]
	if reason then
		return reason
	end
	if key ~= NONE and not MOUSE[key] and key.Value >= LAST_KEYBOARD_VALUE then
		return "something else"
	end
	return nil
end

-- How a key spot is saved: "Dodge/1" -> "Q" ("None" for an emptied spot).
function PlayerSettings.keySpot(action: string, slot: number): string
	return `{action}/{slot}`
end

local KEY_BY_NAME: { [string]: Enum.KeyCode } = {}
for _, item in Enum.KeyCode:GetEnumItems() do
	KEY_BY_NAME[item.Name] = item :: Enum.KeyCode
end

function PlayerSettings.keyNamed(name: string): Enum.KeyCode?
	return KEY_BY_NAME[name]
end

-- Checking --------------------------------------------------------------------

function PlayerSettings.default(key: string, device: Device): number | boolean | string
	local rule = VALUES[key]
	if device == "Touch" and rule.touchDefault ~= nil then
		return rule.touchDefault
	end
	return rule.default
end

-- `value` if the setting `key` can be that, or nil.
function PlayerSettings.cleanValue(key: string, value: unknown): (number | boolean | string)?
	local rule = VALUES[key]
	if rule == nil or typeof(value) ~= typeof(rule.default) then
		return nil
	end
	if typeof(value) == "number" then
		if value ~= value then
			return nil
		end
		return math.clamp(math.round(value * 100) / 100, 0, 1)
	elseif typeof(value) == "string" then
		local choices = rule.choices
		return if choices and table.find(choices, value) then value else nil
	end
	return value :: boolean
end

function PlayerSettings.empty(): SavedSettings
	return { general = {}, computer = {}, touch = {}, keys = {} }
end

-- A tidy copy of saved (or sent) settings: anything unknown or malformed is
-- dropped, so it can never hold more than the settings above.
function PlayerSettings.clean(raw: unknown): SavedSettings
	local result = PlayerSettings.empty()
	if typeof(raw) ~= "table" then
		return result
	end
	local source = raw :: { [string]: any }
	local function copy(from: unknown, to: { [string]: any }, graphics: boolean)
		if typeof(from) ~= "table" then
			return
		end
		local list = from :: { [string]: unknown }
		for key, rule in VALUES do
			if (rule.graphics == true) == graphics then
				to[key] = PlayerSettings.cleanValue(key, list[key])
			end
		end
	end
	copy(source.general, result.general, false)
	copy(source.computer, result.computer, true)
	copy(source.touch, result.touch, true)

	if typeof(source.keys) == "table" then
		local keys = source.keys :: { [string]: unknown }
		for action in DEFAULT_KEYS do
			for slot = 1, PlayerSettings.KEY_SLOTS do
				local spot = PlayerSettings.keySpot(action :: string, slot)
				local name = keys[spot]
				local key = if typeof(name) == "string" then KEY_BY_NAME[name] else nil
				if key and PlayerSettings.reserved(key) == nil then
					result.keys[spot] = key.Name
				end
			end
		end
	end
	return result
end

return PlayerSettings
