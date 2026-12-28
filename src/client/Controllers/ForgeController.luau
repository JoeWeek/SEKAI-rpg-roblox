--!strict
-- ForgeController: the Forge window, which opens when you ask the Smith to
-- make something (UI/CraftWindow; the server side is ForgeService). He
-- hammers it out at his anvil and it flies into your bag.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "CraftWindow", "Items" } do
	uiFolder:WaitForChild(name)
end
local CraftWindow = require(script.Parent.Parent.UI.CraftWindow)
local Items = require(script.Parent.Parent.UI.Items)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local ForgeController = {}

function ForgeController.start()
	Items.start()
	local request = Remotes.get("ForgeRequest")
	local window = CraftWindow.new({
		name = "Forge",
		height = 520,
		recipes = Config.FORGING,
		reach = Config.FORGE.REACH,
		verb = "Forge",
		doing = "Forging",
		missing = "Missing materials",
		make = function(_smith, itemId)
			request:FireServer("forge", itemId)
		end,
		stop = function()
			request:FireServer("stop")
		end,
		made = function(smith)
			Sfx.playAt("SmeltDone", smith)
		end,
	})
	Remotes.get("ForgeEvent").OnClientEvent:Connect(window.onEvent)
end

return ForgeController
