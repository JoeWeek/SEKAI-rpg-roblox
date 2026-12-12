--!strict
-- EquipmentService: what each player is holding, and keeping it in their
-- hand.
--
-- Right now that's just the weapon. It's kept in memory: switching
-- character or rejoining goes back to the class's starter weapon (see
-- Weapons.STARTER). The inventory system will call setWeapon later and
-- save the choice.
--
-- Why the weapon gets re-checked: Roblox can swap a character's body parts
-- after it spawns (when the avatar's look finishes loading). Anything
-- joined to the old hand is left floating, so whenever the hand changes we
-- put the weapon back in the new one.
--
-- Sets Player attribute "Weapon" to the held weapon's id (nil if none).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local PlayerDataService = require(script.Parent.PlayerDataService)
local WeaponRig = require(script.WeaponRig)

type Weapon = Weapons.Weapon

local EquipmentService = {}

local equipped: { [Player]: string } = {} -- weapon id picked this session
local characterConnections: { [Player]: { RBXScriptConnection } } = {}

local function disconnectAll(player: Player)
	local connections = characterConnections[player]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		characterConnections[player] = nil
	end
end

local function weaponFor(player: Player): Weapon?
	local data = PlayerDataService.getActiveCharacter(player)
	if data == nil then
		return nil
	end
	local id = equipped[player] or Weapons.STARTER[data.class]
	local weapon = if id then Weapons.get(id) else nil
	if weapon == nil or weapon.class ~= data.class then
		return nil
	end
	return weapon
end

-- Makes the player's character hold the right weapon, fixing it if the
-- weapon is missing, the wrong one, or no longer joined to the hand.
local function refresh(player: Player)
	local character = player.Character
	if character == nil or player.Parent ~= Players then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return
	end
	local weapon = weaponFor(player)
	player:SetAttribute("Weapon", if weapon then weapon.id else nil)
	if weapon == nil then
		WeaponRig.remove(character)
	elseif not WeaponRig.isHeld(character, weapon.id) then
		WeaponRig.attach(character, weapon)
	end
end

local function isHand(instance: Instance): boolean
	return instance:IsA("BasePart")
		and (instance.Name == "RightHand" or instance.Name == "Right Arm")
end

local function onCharacterAdded(player: Player, character: Model)
	disconnectAll(player)
	local function onLimbChanged(child: Instance)
		if isHand(child) then
			-- Wait until the swap is finished, then check the joint.
			task.defer(refresh, player)
		end
	end
	characterConnections[player] = {
		character.ChildAdded:Connect(onLimbChanged),
		character.ChildRemoved:Connect(onLimbChanged),
	}
	refresh(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		refresh(player)
	end)
	local character = player.Character
	if character then
		task.spawn(onCharacterAdded, player, character)
	end
end

-- The weapon the player is holding (or would hold once their character
-- spawns), or nil.
function EquipmentService.getWeapon(player: Player): Weapon?
	return weaponFor(player)
end

-- Swaps the player's weapon. Returns false and a reason ("unknownWeapon",
-- "notLoaded", "wrongClass") if it can't.
function EquipmentService.setWeapon(player: Player, weaponId: string): (boolean, string?)
	local weapon = Weapons.get(weaponId)
	if weapon == nil then
		return false, "unknownWeapon"
	end
	local data = PlayerDataService.getActiveCharacter(player)
	if data == nil then
		return false, "notLoaded"
	end
	if weapon.class ~= data.class then
		return false, "wrongClass"
	end
	equipped[player] = weapon.id
	refresh(player)
	return true, nil
end

function EquipmentService.init()
	PlayerDataService.activeCharacterChanged:connect(function(player)
		-- Each character has its own gear; start the new one with its
		-- class's starter weapon.
		equipped[player] = nil
		refresh(player)
	end)
end

function EquipmentService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		disconnectAll(player)
		equipped[player] = nil
	end)
end

return EquipmentService
