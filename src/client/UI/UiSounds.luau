--!strict
-- UiSounds: the short sounds the menus and HUD make.
--
-- PUT YOUR SOUND IDS HERE. In Studio: Toolbox > Creator Store > Audio, find
-- a sound, right-click it > Copy Asset ID, and paste it below as
-- "rbxassetid://<id>". An empty "" plays nothing.
--
--   Hover          hovering over an item (hotbar, inventory, equipment)
--   OpenMenu       opening the Menu or Profile window
--   OpenInventory  opening the Inventory
--   Close          closing any window ("" = silent)
--
-- Volumes are per sound (0..1) and get multiplied by the player's "UI
-- sounds" setting in the Menu. Combat sounds use the "Combat" group, set by
-- the "Combat sounds" setting.

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

local Settings = require(script.Parent.Settings)

export type SoundName = "Hover" | "OpenMenu" | "OpenInventory" | "Close"

local IDS: { [SoundName]: string } = {
	Hover = "",
	OpenMenu = "",
	OpenInventory = "",
	Close = "",
}

local VOLUMES: { [SoundName]: number } = {
	Hover = 0.35,
	OpenMenu = 0.6,
	OpenInventory = 0.6,
	Close = 0.45,
}

-- Small random pitch change so repeated sounds don't feel robotic.
local PITCH_JITTER = 0.04

local UiSounds = {}

local groups: { [string]: SoundGroup } = {}
local sounds: { [SoundName]: Sound } = {}
local random = Random.new()
local lastHover = 0

-- The SoundGroup named `name` ("UI" or "Combat"), made on first use.
function UiSounds.group(name: "UI" | "Combat"): SoundGroup
	local group: SoundGroup? = groups[name]
	if group == nil then
		local made = Instance.new("SoundGroup")
		made.Name = `Sekai{name}`
		made.Parent = SoundService
		groups[name] = made
		group = made
	end
	return group :: SoundGroup
end

local function applyVolumes()
	local values = Settings.get()
	UiSounds.group("UI").Volume = values.uiVolume
	UiSounds.group("Combat").Volume = values.combatVolume
end

-- Plays a UI sound (nothing if its ID is still empty).
function UiSounds.play(name: SoundName)
	local sound: Sound? = sounds[name]
	if sound == nil then
		return
	end
	if name == "Hover" then
		-- Sweeping the mouse across a row shouldn't machine-gun.
		local now = os.clock()
		if now - lastHover < 0.05 then
			return
		end
		lastHover = now
	end
	sound.PlaybackSpeed = 1 + random:NextNumber(-PITCH_JITTER, PITCH_JITTER)
	sound.TimePosition = 0
	sound:Play()
end

function UiSounds.init()
	local group = UiSounds.group("UI")
	local toLoad = {}
	for name: SoundName, id in IDS do
		if id ~= "" then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = id
			sound.Volume = VOLUMES[name]
			sound.SoundGroup = group
			sound.Parent = group
			sounds[name] = sound
			table.insert(toLoad, sound)
		end
	end
	applyVolumes()
	Settings.changed:connect(applyVolumes)
	if #toLoad > 0 then
		task.spawn(function()
			ContentProvider:PreloadAsync(toLoad)
		end)
	end
end

return UiSounds
