--!strict
-- Builds a weapon and its sheath and puts them on a character. Runs on the
-- server so every player sees everyone's weapon.
--
-- Inside the character:
--   Weapon (Model)
--     Part        invisible grip part, joined to RightHand by the Motor6D
--                 "WeaponGrip" with no offset: the same as the sword part in
--                 the Moon Animator rig, so animations move it the same way
--     Sword       second invisible grip part, joined to RightHand by the
--                 Motor6D "ThrowGrip": the sword part the throw animation
--                 flies out and back (see SwordThrow)
--     Handle      the weapon's root part, held by one of these welds:
--                   HandWeld    to the grip part (drawn)
--                   SheathWeld  to the LowerTorso (put away)
--                   ThrowWeld   to the Sword grip (in the air; clients
--                               switch to it during a throw)
--     Blade, Guard, ...  welded to the Handle
--   Sheath (Model)  the scabbard on the left hip, welded to the LowerTorso:
--                   the weapon's modelled sheath (Assets > Sheaths) if it
--                   has one, else a plain one built around the blade
--
-- The sheath is placed so the hilt sits right where the hand grabs it in
-- the draw animation (see DrawPose). WeaponHold switches the two welds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SwordDraw = require(ReplicatedStorage.Shared.Combat.SwordDraw)
local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local WeaponHold = require(ReplicatedStorage.Shared.Items.WeaponHold)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local DrawPose = require(script.Parent.DrawPose)

type Weapon = Weapons.Weapon

local WeaponRig = {}

-- Same size as the sword part in the Moon Animator rig (it's invisible).
local GRIP_SIZE = Vector3.new(1, 0.25, 0.25)
local DEFAULT_SHEATH: Weapons.SheathLook = {
	color = Color3.fromRGB(70, 48, 32),
	trim = Color3.fromRGB(212, 166, 72),
}
local SHEATH_WALL = 0.08 -- scabbard thickness around the blade
local SCABBARD_WELD = "ScabbardWeld" -- holds the scabbard to the LowerTorso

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

-- The part the sheath hangs from (LowerTorso). R6 bodies have none, so
-- they get no sheath and always hold the weapon.
function WeaponRig.findSheathAnchor(character: Model): BasePart?
	local anchor = character:FindFirstChild(SwordDraw.SHEATH_ANCHOR)
	return if anchor and anchor:IsA("BasePart") then anchor else nil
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

-- ReplicatedStorage > Assets > `folderName` > `name`, if it's there.
local function findAsset(folderName: string, name: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild(folderName) else nil
	return if folder then folder:FindFirstChild(name) else nil
end

local function cloneAsset(weapon: Weapon): Model?
	if weapon.asset == nil then
		return nil
	end
	local source = findAsset("Weapons", weapon.asset)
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

-- The part of the weapon the sheath has to cover: the trail's part (the
-- blade), or a part named Blade.
local function bladeSpec(weapon: Weapon): Weapons.WeaponPart?
	local name = if weapon.trail then weapon.trail.part else "Blade"
	for _, spec in weapon.parts do
		if spec.name == name then
			return spec
		end
	end
	return nil
end

local function sheathPart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	makeCosmetic(part)
	return part
end

-- Builds the scabbard around where the blade sits when the weapon is put
-- away (`handleInAnchor`: the Handle's position relative to `anchor`), and
-- welds it to `anchor`.
local function buildSheath(weapon: Weapon, anchor: BasePart, handleInAnchor: CFrame): Model
	-- Blade extent along the Handle's +Y, and its cross-section.
	local spec = bladeSpec(weapon)
	local bottom = if spec then spec.offset.Y - spec.size.Y / 2 else 0.7
	local top = if spec then spec.offset.Y + spec.size.Y / 2 else 4.2
	local width = if spec then spec.size.X else 0.32
	local depth = if spec then spec.size.Z else 0.08
	local length = top - bottom + 0.15
	local look = weapon.sheath or DEFAULT_SHEATH

	local model = Instance.new("Model")
	model.Name = Weapons.SHEATH_MODEL
	model:SetAttribute("WeaponId", weapon.id)

	local body = sheathPart(
		"Scabbard",
		Vector3.new(width + SHEATH_WALL * 2, length, depth + SHEATH_WALL * 2),
		look.color,
		Enum.Material.Leather
	)
	local bodyInAnchor = handleInAnchor * CFrame.new(0, bottom + length / 2, 0)
	body.CFrame = anchor.CFrame * bodyInAnchor
	body.Parent = model

	-- Metal band at the mouth and a cap on the tip.
	local trims = {
		{ name = "Throat", height = 0.22, y = -length / 2 + 0.11 },
		{ name = "Chape", height = 0.3, y = length / 2 - 0.15 },
	}
	for _, trim in trims do
		local part = sheathPart(
			trim.name,
			Vector3.new(width + SHEATH_WALL * 3, trim.height, depth + SHEATH_WALL * 3),
			look.trim,
			Enum.Material.Metal
		)
		part.CFrame = body.CFrame * CFrame.new(0, trim.y, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = part
		weld.Parent = part
		part.Parent = model
	end

	local weld = Instance.new("Weld")
	weld.Name = SCABBARD_WELD
	weld.Part0 = anchor
	weld.Part1 = body
	weld.C0 = bodyInAnchor
	weld.Parent = body

	model.PrimaryPart = body
	return model
end

-- The weapon's own modelled sheath (Assets > Sheaths, named like its
-- asset), placed so its SwordMount lands where the Handle sits when put
-- away (`handleInAnchor`), and welded to `anchor` like the plain one.
-- Returns nil if the weapon has none, so the plain one is built instead.
local function cloneSheathAsset(weapon: Weapon, anchor: BasePart, handleInAnchor: CFrame): Model?
	if weapon.asset == nil then
		return nil
	end
	local source = findAsset("Sheaths", weapon.asset)
	if source == nil then
		return nil
	end
	local sourceMount = if source:IsA("Model")
		then source:FindFirstChild(Weapons.SHEATH_MOUNT, true)
		else nil
	local sourceBody = if sourceMount then sourceMount.Parent else nil
	if
		sourceMount == nil
		or not sourceMount:IsA("Attachment")
		or sourceBody == nil
		or not sourceBody:IsA("BasePart")
	then
		warn(
			`[Weapons] sheath "{weapon.asset}" needs an Attachment named {Weapons.SHEATH_MOUNT} in a part, using a plain one`
		)
		return nil
	end

	local model = source:Clone() :: Model
	local mount = model:FindFirstChild(Weapons.SHEATH_MOUNT, true) :: Attachment
	local body = mount.Parent :: BasePart
	model.Name = Weapons.SHEATH_MODEL
	model:SetAttribute("WeaponId", weapon.id)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			makeCosmetic(descendant)
			if descendant ~= body then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = body
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end

	local bodyInAnchor = handleInAnchor * mount.CFrame:Inverse()
	model:PivotTo(anchor.CFrame * bodyInAnchor * body.CFrame:ToObjectSpace(model:GetPivot()))
	local weld = Instance.new("Weld")
	weld.Name = SCABBARD_WELD
	weld.Part0 = anchor
	weld.Part1 = body
	weld.C0 = bodyInAnchor
	weld.Parent = body

	model.PrimaryPart = body
	return model
end

local function findModel(character: Model, name: string): Model?
	local model = character:FindFirstChild(name)
	return if model and model:IsA("Model") then model else nil
end

local function isJoinedTo(joint: Instance?, part0: BasePart, part1: BasePart?): boolean
	return joint ~= nil
		and joint:IsA("JointInstance")
		and part1 ~= nil
		and joint.Part0 == part0
		and joint.Part1 == part1
end

-- True if the character has this weapon and its sheath, still joined to
-- the hand and LowerTorso the character has right now.
function WeaponRig.isHeld(character: Model, weaponId: string): boolean
	local model = findModel(character, Weapons.MODEL_NAME)
	local hand = WeaponRig.findHand(character)
	if model == nil or hand == nil or model:GetAttribute("WeaponId") ~= weaponId then
		return false
	end
	local gripJoint = model:FindFirstChild(Weapons.JOINT_NAME, true)
	if
		gripJoint == nil
		or not gripJoint:IsA("Motor6D")
		or gripJoint.Part0 ~= hand
		or gripJoint.Part1 == nil
		or not gripJoint.Enabled
	then
		return false
	end

	local anchor = WeaponRig.findSheathAnchor(character)
	local handle = model.PrimaryPart
	local sheathWeld = if handle then handle:FindFirstChild(Weapons.SHEATH_WELD) else nil
	if anchor == nil then
		return sheathWeld == nil
	end
	local sheath = findModel(character, Weapons.SHEATH_MODEL)
	local body = if sheath then sheath.PrimaryPart else nil
	local scabbardWeld = if body then body:FindFirstChild(SCABBARD_WELD) else nil
	return isJoinedTo(sheathWeld, anchor, handle) and isJoinedTo(scabbardWeld, anchor, body)
end

function WeaponRig.remove(character: Model)
	for _, name in { Weapons.MODEL_NAME, Weapons.SHEATH_MODEL } do
		local model = findModel(character, name)
		while model do
			model:Destroy()
			model = findModel(character, name)
		end
	end
end

-- Gives the character the weapon (and its sheath), replacing whatever it
-- had, drawn or put away to match its WeaponDrawn attribute. Returns false
-- if the character has no hand to hold it.
function WeaponRig.attach(character: Model, weapon: Weapon): boolean
	local hand = WeaponRig.findHand(character)
	if hand == nil then
		return false
	end
	WeaponRig.remove(character)

	local model, handle = WeaponRig.build(weapon)

	-- The grip part, joined to the hand exactly like in the Moon rig.
	local grip = Instance.new("Part")
	grip.Name = Weapons.GRIP_PART
	grip.Size = GRIP_SIZE
	grip.Transparency = 1
	makeCosmetic(grip)
	local joint = Instance.new("Motor6D")
	joint.Name = Weapons.JOINT_NAME
	joint.Part0 = hand
	joint.Part1 = grip
	joint.Parent = grip

	local handWeld = Instance.new("Weld")
	handWeld.Name = Weapons.HAND_WELD
	handWeld.Part0 = grip
	handWeld.Part1 = handle
	handWeld.C0 = weapon.grip or Weapons.HOLD
	handWeld.Parent = handle

	-- The flying grip for the sword throw: a second invisible part, named
	-- like the sword part in the throw animation's rig, that the animation
	-- carries out and back. Clients move the Handle onto it while the sword
	-- is in the air (ThrowWeld), placed so that in the held pose it sits
	-- exactly where the hand grip holds it.
	local throwGrip = Instance.new("Part")
	throwGrip.Name = SwordThrow.GRIP_PART
	throwGrip.Size = GRIP_SIZE
	throwGrip.Transparency = 1
	makeCosmetic(throwGrip)
	local throwJoint = Instance.new("Motor6D")
	throwJoint.Name = SwordThrow.JOINT_NAME
	throwJoint.Part0 = hand
	throwJoint.Part1 = throwGrip
	throwJoint.Parent = throwGrip

	local throwWeld = Instance.new("Weld")
	throwWeld.Name = SwordThrow.WELD
	throwWeld.Part0 = throwGrip
	throwWeld.Part1 = handle
	throwWeld.C0 = SwordThrow.HELD_POSE:Inverse() * handWeld.C0
	throwWeld.Enabled = false
	throwWeld.Parent = handle

	-- Drawn or not: only one of the two welds may be on. Set before anything
	-- is parented, so it never replicates with both on.
	local anchor = WeaponRig.findSheathAnchor(character)
	local drawn = anchor == nil or WeaponHold.isDrawn(character)
	handWeld.Enabled = drawn
	local handleTarget = hand.CFrame * handWeld.C0

	local sheath: Model? = nil
	if anchor then
		-- In the sheath, the Handle sits wherever the hand will be holding
		-- it at the moment the draw animation grabs the hilt.
		local inSheath = DrawPose.gripInAnchor(grip, anchor) * handWeld.C0
		local sheathWeld = Instance.new("Weld")
		sheathWeld.Name = Weapons.SHEATH_WELD
		sheathWeld.Part0 = anchor
		sheathWeld.Part1 = handle
		sheathWeld.C0 = inSheath
		sheathWeld.Enabled = not drawn
		sheathWeld.Parent = handle
		sheath = cloneSheathAsset(weapon, anchor, inSheath) or buildSheath(weapon, anchor, inSheath)
		if not drawn then
			handleTarget = anchor.CFrame * inSheath
		end
	end

	-- Line everything up before it goes in, so nothing flashes at the world
	-- origin for a frame.
	model:PivotTo(handleTarget * handle.CFrame:ToObjectSpace(model:GetPivot()))
	grip.CFrame = hand.CFrame
	grip.Parent = model
	throwGrip.CFrame = hand.CFrame
	throwGrip.Parent = model
	if sheath then
		sheath.Parent = character
	end
	model.Parent = character
	return true
end

return WeaponRig
