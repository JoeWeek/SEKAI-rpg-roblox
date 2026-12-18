--!strict
-- NoticeController: short messages from the server (the Notice remote),
-- such as "Your bag is full." or "Iron Rock needs Mining level 5.", shown
-- as the HUD's toast (HudEvents.toast; MenuController draws it) with a
-- soft chime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
uiFolder:WaitForChild("HudEvents")
uiFolder:WaitForChild("UiSounds")
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)

local NoticeController = {}

function NoticeController.start()
	Remotes.get("Notice").OnClientEvent:Connect(function(message: unknown)
		if typeof(message) == "string" then
			HudEvents.toast:fire(message)
			UiSounds.play("Notice")
		end
	end)
end

return NoticeController
