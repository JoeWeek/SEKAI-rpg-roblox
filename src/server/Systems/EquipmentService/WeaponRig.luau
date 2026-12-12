--!strict
-- Builds a weapon's model and joins it to a character's right hand with a
-- Motor6D, so it moves with the arm (code swings now, animations later).
-- Runs on the server so every player sees everyone's weapon.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)

type Weapon = Weapons.Weapon

local WeaponRig = {}

-- Standard sword hold: blade tilted 60 degrees forward from straight down,
-- so it points ahead of you at rest instead of into the ground.
WeaponRig.DEFAULT_GRIP = CFrame.Angles(math.rad(-120), 0, 0)

local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

-- The character's right hand: RightHand on R15, Right Arm on R6.
function WeaponRig.findHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

local function makeCosmetic(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end

local function buildFromParts(weapon: Weapon): Model
	local model = Instance.new("Model")
	for _, spec in weapon.parts do
		local part = Instance.new("Part")
		part.Name = spec.name
		part.Size = spec.size
		part.CFrame = spec.offset
		part.Color = spec.color
		part.Material = spec.material
		part.Shape = SHAPES[spec.shape or "Block"]
		part.Reflectance = spec.reflectance or 0
		part.Parent = model
	end
	return model
end

local function cloneAsset(weapon: Weapon): Model?
	if weapon.asset == nil then
		return nil
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Weapons") else nil
	local source = if folder then folder:FindFirstChild(weapon.asset) else nil
	if source == nil or not source:IsA("Model") then
		warn(`[Weapons] asset "{weapon.asset}" for {weapon.id} not found, using parts`)
		return nil
	end
	local handle = source:FindFirstChild(Weapons.ROOT_PART, true)
	if handle == nil or not handle:IsA("BasePart") then
		warn(`[Weapons] asset "{weapon.asset}" has no part named Handle, using parts`)
		return nil
	end
	return source:Clone()
end

local function addTrail(model: Model, weapon: Weapon)
	local spec = weapon.trail
	if spec == nil then
		return
	end
	local part = model:FindFirstChild(spec.part, true)
	if part == nil or not part:IsA("BasePart") then
		return
	end
	local base = Instance.new("Attachment")
	base.Name = "TrailBase"
	base.Position = spec.base
	base.Parent = part
	local tip = Instance.new("Attachment")
	tip.Name = "TrailTip"
	tip.Position = spec.tip
	tip.Parent = part

	local trail = Instance.new("Trail")
	trail.Name = Weapons.TRAIL_NAME
	trail.Attachment0 = base
	trail.Attachment1 = tip
	trail.Lifetime = 0.16
	trail.FaceCamera = false
	trail.LightEmission = 0.7
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), spec.color)
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.Enabled = false -- clients switch it on while a swing plays
	trail.Parent = part
end

-- Makes the weapon's model (not yet attached to anyone). Every part is
-- welded to the Handle, so moving the Handle moves the whole weapon.
function WeaponRig.build(weapon: Weapon): (Model, BasePart)
	local model = cloneAsset(weapon) or buildFromParts(weapon)
	model.Name = Weapons.MODEL_NAME
	model:SetAttribute("WeaponId", weapon.id)

	local handle = model:FindFirstChild(Weapons.ROOT_PART, true) :: BasePart
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			makeCosmetic(descendant)
			if descendant ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = handle
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end
	addTrail(model, weapon)
	model.PrimaryPart = handle
	return model, handle
end

local function heldModel(character: Model): Model?
	local model = character:FindFirstChild(Weapons.MODEL_NAME)
	return if model and model:IsA("Model") then model else nil
end

-- True if the character holds this weapon and its joint is still connected
-- to the hand the character has right now.
function WeaponRig.isHeld(character: Model, weaponId: string): boolean
	local model = heldModel(character)
	local hand = WeaponRig.findHand(character)
	if model == nil or hand == nil or model:GetAttribute("WeaponId") ~= weaponId then
		return false
	end
	local handle = model.PrimaryPart
	local joint = if handle then handle:FindFirstChild(Weapons.JOINT_NAME) else nil
	return joint ~= nil
		and joint:IsA("Motor6D")
		and joint.Part0 == hand
		and joint.Part1 == handle
		and joint.Enabled
end

function WeaponRig.remove(character: Model)
	local model = heldModel(character)
	while model do
		model:Destroy()
		model = heldModel(character)
	end
end

-- Puts the weapon in the character's right hand, replacing whatever was
-- there. Returns false if the character has no hand to hold it.
function WeaponRig.attach(character: Model, weapon: Weapon): boolean
	local hand = WeaponRig.findHand(character)
	if hand == nil then
		return false
	end
	WeaponRig.remove(character)

	local model, handle = WeaponRig.build(weapon)

	-- Grip point: the hand's RightGripAttachment (where Roblox puts tools),
	-- or the bottom of the hand if the rig doesn't have one.
	local gripAttachment = hand:FindFirstChild("RightGripAttachment")
	local gripPosition = if gripAttachment and gripAttachment:IsA("Attachment")
		then gripAttachment.Position
		else Vector3.new(0, -hand.Size.Y / 2, 0)

	local joint = Instance.new("Motor6D")
	joint.Name = Weapons.JOINT_NAME
	joint.Part0 = hand
	joint.Part1 = handle
	joint.C0 = CFrame.new(gripPosition) * (weapon.grip or WeaponRig.DEFAULT_GRIP)
	joint.C1 = CFrame.identity
	joint.Parent = handle

	-- Line the model up with the hand before it goes in, so it doesn't
	-- flash at the world origin for a frame.
	local handleTarget = hand.CFrame * joint.C0
	model:PivotTo(handleTarget * handle.CFrame:ToObjectSpace(model:GetPivot()))
	model.Parent = character
	return true
end

return WeaponRig
