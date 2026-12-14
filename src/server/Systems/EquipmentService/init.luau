--!strict
-- EquipmentService: what each player is holding, keeping it on their
-- character, and whether it's drawn or in its sheath.
--
-- Right now that's just the weapon. It's kept in memory: switching
-- character or rejoining goes back to the class's starter weapon (see
-- Weapons.STARTER). The inventory system will call setWeapon later and
-- save the choice.
--
-- Every character starts with the sword in its sheath on the left hip. The
-- client draws it with the draw animation and tells the server (see
-- CombatService "Draw"/"Sheathe"); setDrawn records it in the character
-- attribute "WeaponDrawn" and moves the sword for everyone.
--
-- Why the weapon gets re-checked: Roblox can swap a character's body parts
-- after it spawns (when the avatar's look finishes loading). Anything
-- joined to the old parts is left floating, and the sheath's position
-- depends on the body's size, so whenever those parts change we rebuild.
--
-- Sets Player attribute "Weapon" to the held weapon's id (nil if none).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)
local WeaponHold = require(ReplicatedStorage.Shared.Items.WeaponHold)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local PlayerDataService = require(script.Parent.PlayerDataService)
local DrawPose = require(script.DrawPose)
local WeaponRig = require(script.WeaponRig)

type Weapon = Weapons.Weapon

-- Body parts the weapon and sheath hang from, or that decide where the
-- sheath goes (the right arm's joints, see DrawPose).
local RIG_PARTS = {
	RightHand = true,
	RightLowerArm = true,
	RightUpperArm = true,
	UpperTorso = true,
	LowerTorso = true,
	["Right Arm"] = true,
}

local EquipmentService = {}

-- (player) Fires when the weapon a player holds (or will hold) changes.
EquipmentService.weaponChanged = Signal.new() :: Signal.Signal<Player>

local equipped: { [Player]: string } = {} -- weapon id picked this session
local characterConnections: { [Player]: { RBXScriptConnection } } = {}
local rebuildQueued: { [Player]: boolean } = {}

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

local function aliveCharacter(player: Player): Model?
	local character = player.Character
	if character == nil or player.Parent ~= Players then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return nil
	end
	return character
end

-- Makes the player's character carry the right weapon, fixing it if it's
-- missing, the wrong one, or no longer joined to the body. `rebuild` builds
-- it again even if it looks fine (body size may have changed).
local function refresh(player: Player, rebuild: boolean?)
	local character = aliveCharacter(player)
	if character == nil then
		return
	end
	local weapon = weaponFor(player)
	player:SetAttribute("Weapon", if weapon then weapon.id else nil)
	if weapon == nil then
		WeaponRig.remove(character)
	elseif rebuild or not WeaponRig.isHeld(character, weapon.id) then
		WeaponRig.attach(character, weapon)
	end
end

-- Body parts tend to be swapped several at a time; rebuild once after.
local function queueRebuild(player: Player)
	if rebuildQueued[player] then
		return
	end
	rebuildQueued[player] = true
	task.defer(function()
		rebuildQueued[player] = nil
		refresh(player, true)
	end)
end

local function onCharacterAdded(player: Player, character: Model)
	disconnectAll(player)
	local function onLimbChanged(child: Instance)
		if child:IsA("BasePart") and RIG_PARTS[child.Name] then
			queueRebuild(player)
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
		queueRebuild(player)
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
	EquipmentService.weaponChanged:fire(player)
	return true, nil
end

-- Draws the player's weapon (true) or puts it in its sheath (false).
-- Returns false if they have no living character holding a weapon.
function EquipmentService.setDrawn(player: Player, drawn: boolean): boolean
	local character = aliveCharacter(player)
	local weapon = weaponFor(player)
	if character == nil or weapon == nil or not WeaponRig.isHeld(character, weapon.id) then
		return false
	end
	character:SetAttribute(WeaponHold.ATTRIBUTE, drawn)
	WeaponHold.place(character, drawn)
	return true
end

-- True if the player's weapon is out (in hand). Characters with no sheath
-- (R6) always have it out.
function EquipmentService.isDrawn(player: Player): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	return WeaponHold.isDrawn(character) or WeaponRig.findSheathAnchor(character) == nil
end

function EquipmentService.init()
	PlayerDataService.activeCharacterChanged:connect(function(player)
		-- Each character has its own gear; start the new one with its
		-- class's starter weapon.
		equipped[player] = nil
		refresh(player)
		EquipmentService.weaponChanged:fire(player)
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
		rebuildQueued[player] = nil
	end)

	-- Read the draw animation, then re-hang every sheath to match it.
	if DrawPose.load() then
		for _, player in Players:GetPlayers() do
			refresh(player, true)
		end
	end
end

return EquipmentService
