--!strict
-- ArmorService: keeps what each player wears showing on their character
-- (Shared/Items/WornArmor does the building). It looks again when they
-- change gear or character, when a new body spawns, and when Roblox swaps
-- a body part or adds a hat after that.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WornArmor = require(ReplicatedStorage.Shared.Items.WornArmor)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local ArmorService = {}

local queued: { [Player]: true } = {}
local connections: { [Player]: { RBXScriptConnection } } = {}

local function refresh(player: Player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character == nil or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local data = PlayerDataService.getActiveCharacter(player)
	WornArmor.wear(character, if data then WornArmor.fromEquipped(data.equipped) else {})
end

-- Once, after everything that's changing right now.
local function queueRefresh(player: Player)
	if queued[player] then
		return
	end
	queued[player] = true
	task.defer(function()
		queued[player] = nil
		if player.Parent == Players then
			refresh(player)
		end
	end)
end

local function forget(player: Player)
	local list = connections[player]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		connections[player] = nil
	end
end

local function onCharacterAdded(player: Player, character: Model)
	forget(player)
	local function onChild(child: Instance)
		if child:IsA("BasePart") or child:IsA("Accessory") then
			queueRefresh(player)
		end
	end
	connections[player] = {
		character.ChildAdded:Connect(onChild),
		character.ChildRemoved:Connect(onChild),
	}
	queueRefresh(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

function ArmorService.init()
	InventoryService.equippedChanged:connect(queueRefresh)
end

function ArmorService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(forget)
end

return ArmorService
