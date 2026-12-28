--!strict
-- ConsumableController: shows and sounds everyone's eating and drinking
-- (Combat/UseFx). Using one is UI/Consumables: the hotbar keys
-- (InventoryController) and the Inventory's Use both go through it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

script.Parent.Parent:WaitForChild("Combat"):WaitForChild("UseFx")
script.Parent.Parent:WaitForChild("UI"):WaitForChild("Consumables")
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Fx = require(script.Parent.Parent.Combat.Fx)
local UseFx = require(script.Parent.Parent.Combat.UseFx)
local Consumables = require(script.Parent.Parent.UI.Consumables)

local ConsumableController = {}

function ConsumableController.start()
	Consumables.start()
	Consumables.used:connect(function(player, itemId)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local def = ItemDefs.get(itemId)
		local use = if def then def.use else nil
		if character == nil or use == nil or root == nil or not root:IsA("BasePart") then
			return
		end
		UseFx.play(character, itemId)
		Fx.sound(use.sound, root)
	end)
end

return ConsumableController
