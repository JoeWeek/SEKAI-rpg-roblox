--!strict
-- SettingsController: loads the player's saved settings and keys when they
-- join, and saves them after a change (Menu -> Settings, Graphics and
-- Controls). The server keeps them with the account (SettingsService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Keybinds", "Settings" } do
	uiFolder:WaitForChild(name)
end
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Settings = require(script.Parent.Parent.UI.Settings)

-- Seconds after the last change before saving, so dragging a slider or
-- changing a few keys is one save.
local SAVE_DELAY = 0.8

local SettingsController = {}

function SettingsController.start()
	local request = Remotes.get("SettingsRequest")
	-- Nothing is saved until the saved ones are in: an early change must not
	-- wipe them.
	local ready = false
	local loading = false
	local latest = 0

	local function changed()
		if not ready or loading then
			return
		end
		latest += 1
		local mine = latest
		task.delay(SAVE_DELAY, function()
			if latest == mine then
				local saved = PlayerSettings.empty()
				Settings.save(saved)
				Keybinds.save(saved)
				request:FireServer("Save", saved)
			end
		end)
	end
	Settings.changed:connect(changed)
	Keybinds.changed:connect(changed)

	Remotes.get("SettingsEvent").OnClientEvent:Connect(function(raw: unknown)
		local saved = PlayerSettings.clean(raw)
		loading = true
		Settings.load(saved)
		Keybinds.load(saved.keys)
		loading = false
		ready = true
	end)
	request:FireServer("Load")
end

return SettingsController
