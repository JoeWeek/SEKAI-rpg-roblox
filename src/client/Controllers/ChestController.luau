--!strict
-- ChestController: the dungeon's reward chest on this client. The server
-- raises it and hands over what's in it (DungeonService); this shows it
-- (Combat/ChestFx) and takes the prompt away once you've opened yours.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

script.Parent.Parent:WaitForChild("Combat"):WaitForChild("ChestFx")
local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ChestFx = require(script.Parent.Parent.Combat.ChestFx)
local Moving = require(script.Parent.Parent.Combat.Moving)

local ChestController = {}

local function opened(model: Model?, loot: ChestFx.Loot)
	if model == nil or model.Parent == nil then
		return
	end
	local prompt = model.Parent:FindFirstChild("ChestPrompt", true)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
	end
	ChestFx.open(model, loot)
end

function ChestController.start()
	Moving.track(Keep.TAGS.CHEST, ChestFx.add, ChestFx.remove)
	Remotes.get("DungeonEvent").OnClientEvent:Connect(function(kind: string, ...: any)
		if kind == "ChestOpened" then
			opened(...)
		end
	end)
end

return ChestController
