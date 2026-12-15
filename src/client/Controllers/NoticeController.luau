--!strict
-- NoticeController: short messages from the server (the Notice remote),
-- such as "Your bag is full." or "Iron Rock needs Mining level 5.", shown
-- as the HUD's toast (HudEvents.toast; MenuController draws it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
script.Parent.Parent:WaitForChild("UI"):WaitForChild("HudEvents")
local HudEvents = require(script.Parent.Parent.UI.HudEvents)

local NoticeController = {}

function NoticeController.start()
	Remotes.get("Notice").OnClientEvent:Connect(function(message: unknown)
		if typeof(message) == "string" then
			HudEvents.toast:fire(message)
		end
	end)
end

return NoticeController
