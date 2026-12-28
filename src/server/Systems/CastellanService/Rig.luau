--!strict
-- Stand-in models for the boss fight, built from plain parts until the
-- finished Castellan is modelled: the Castellan himself, the ward's shackle
-- anchors, and the shades that guard them.
--
-- The Castellan uses the Elite Ghost's skeleton (same joint names, 1.7 times
-- the size), so animations made on that rig fit this one and the finished
-- model. HumanoidRootPart -RootJoint- Torso; from Torso: Neck (Head), Waist
-- (Tail1, Tail2Joint, Tail3Joint), CapeJoint (Cape), Left/RightShoulder and
-- Left/RightElbow; WeaponGrip (the cleaver, right hand) and HookGrip (the
-- hook, left hand).

local Rig = {}

-- Everything below is in the Elite Ghost's size, then scaled up by this.
local SCALE = 1.7

-- The root rides this far above the floor (he floats).
Rig.ROOT_HEIGHT = 5.9 * SCALE

-- The Elite Ghost's colours (ModelBank).
local IRON_DARK = Color3.fromRGB(64, 60, 58)
local IRON = Color3.fromRGB(100, 96, 92)
local RUST = Color3.fromRGB(124, 76, 50)
local GOLD = Color3.fromRGB(200, 162, 80)
local BURGUNDY = Color3.fromRGB(112, 30, 38)
local LEATHER = Color3.fromRGB(64, 45, 34)
local SPECTRAL = Color3.fromRGB(160, 224, 210)
local GLOW = Color3.fromRGB(120, 232, 200)
-- What that glow throws on things near it: pale, or his dark armour turns
-- green.
local GLOW_LIGHT = Color3.fromRGB(222, 240, 234)
local BONE = Color3.fromRGB(206, 196, 172)
local STONE = Color3.fromRGB(92, 94, 100)

type Look = {
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
}

local function look(color: Color3, material: Enum.Material?, transparency: number?): Look
	return { color = color, material = material, transparency = transparency }
end

local PLATE_DARK = look(IRON_DARK)
local PLATE = look(IRON)
local RUSTED = look(RUST)
local TRIM = look(GOLD)
local CLOTH = look(BURGUNDY, Enum.Material.Fabric)
local STRAP = look(LEATHER, Enum.Material.Fabric)
local GHOST = look(SPECTRAL, nil, 0.24)
local GHOST_THIN = look(SPECTRAL, nil, 0.45)
local SKULL = look(BONE)
local LIGHT = look(GLOW, Enum.Material.Neon, 0.05)

local function newPart(name: string, size: Vector3, style: Look): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = style.color
	part.Material = style.material or Enum.Material.SmoothPlastic
	part.Transparency = style.transparency or 0
	part.Shape = style.shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	-- He floats and you can dodge through him: nothing on him is solid.
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	return part
end

local function addHumanoid(model: Model, displayName: string, maxHealth: number): Humanoid
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayName = displayName
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.NameDisplayDistance = 80
	humanoid.HealthDisplayDistance = 80
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	-- It only holds health: no walking, no falling over.
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = model
	return humanoid
end

-- The Castellan ------------------------------------------------------------------

function Rig.castellan(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model = Instance.new("Model")
	model.Name = displayName
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local origin = groundCFrame * CFrame.new(0, Rig.ROOT_HEIGHT, 0)

	-- (x, y, z) from the root, in the Elite Ghost's size; -Z is forward.
	local function at(x: number, y: number, z: number, turn: CFrame?): CFrame
		return origin * CFrame.new(Vector3.new(x, y, z) * SCALE) * (turn or CFrame.identity)
	end
	local function tilt(pitch: number, yaw: number, roll: number): CFrame
		return CFrame.fromEulerAnglesYXZ(math.rad(pitch), math.rad(yaw), math.rad(roll))
	end

	local root = newPart("HumanoidRootPart", Vector3.new(2.6, 2.6, 1.3) * SCALE, PLATE)
	root.Transparency = 1
	root.CFrame = origin
	root.Anchored = true
	root.Massless = false
	root.Parent = model

	-- A part of the skeleton, on a joint at `jointAt`. The joints aren't
	-- turned, so a pose's pitch, yaw and roll are his own.
	local function bone(
		name: string,
		jointName: string,
		parent: BasePart,
		jointAt: CFrame,
		size: Vector3,
		cframe: CFrame,
		style: Look
	): Part
		local part = newPart(name, size * SCALE, style)
		part.CFrame = cframe
		part.Parent = model
		local joint = Instance.new("Motor6D")
		joint.Name = jointName
		joint.Part0 = parent
		joint.Part1 = part
		joint.C0 = parent.CFrame:ToObjectSpace(jointAt)
		joint.C1 = part.CFrame:ToObjectSpace(jointAt)
		joint.Parent = parent
		return part
	end
	-- Something fixed to a bone.
	local function detail(
		name: string,
		parent: BasePart,
		size: Vector3,
		cframe: CFrame,
		style: Look
	): Part
		local part = newPart(name, size * SCALE, style)
		part.CFrame = cframe
		part.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = parent
		weld.Part1 = part
		weld.C0 = parent.CFrame:ToObjectSpace(cframe)
		weld.Parent = part
		return part
	end
	local function cylinder(style: Look): Look
		local copy = table.clone(style)
		copy.shape = Enum.PartType.Cylinder
		return copy
	end

	-- What sword swings hit: he floats, so his body alone would be out of
	-- reach of a swing at the ground.
	local hitbox = detail("Hitbox", root, Vector3.new(3.4, 7.2, 2.6), at(0, -2, 0), PLATE)
	hitbox.Transparency = 1

	-- Body: a ghost in cracked plate, the soul burning in the split.
	local torso = bone(
		"Torso",
		"RootJoint",
		root,
		at(0, 0, 0),
		Vector3.new(2.5, 2.2, 1.4),
		at(0, 0.325, 0),
		GHOST
	)
	detail("PlateLeft", torso, Vector3.new(1.05, 1.7, 0.4), at(-0.82, 0.6, -0.68), PLATE_DARK)
	detail("PlateRight", torso, Vector3.new(1.05, 1.7, 0.4), at(0.82, 0.6, -0.68), PLATE_DARK)
	detail("PlateLow", torso, Vector3.new(2.6, 0.42, 0.45), at(0, -0.42, -0.66), PLATE)
	detail("PlateTrim", torso, Vector3.new(2.7, 0.12, 0.5), at(0, -0.65, -0.66), RUSTED)
	detail("Backplate", torso, Vector3.new(2.8, 2.05, 0.32), at(0, 0.4, 0.8), PLATE_DARK)
	detail("Gorget", torso, Vector3.new(2.1, 0.5, 1.75), at(0, 1.45, 0), PLATE_DARK)
	detail("GorgetTrim", torso, Vector3.new(2.2, 0.14, 1.85), at(0, 1.22, 0), TRIM)
	detail("Belt", torso, Vector3.new(2.7, 0.38, 1.6), at(0, -0.94, 0), STRAP)
	detail("Buckle", torso, Vector3.new(0.55, 0.45, 0.12), at(0, -0.94, -0.83), TRIM)
	local core = detail("SoulCore", torso, Vector3.new(0.5, 1.5, 0.5), at(0, 0.6, -0.55), LIGHT)
	local glow = Instance.new("PointLight")
	glow.Color = GLOW_LIGHT
	glow.Brightness = 0.35
	glow.Range = 12
	glow.Shadows = false
	glow.Parent = core

	-- Head: a horned skull in an iron helm.
	local head = bone(
		"Head",
		"Neck",
		torso,
		at(0, 1.5, 0),
		Vector3.new(1.15, 1.2, 1.2),
		at(0, 2.35, -0.05),
		SKULL
	)
	detail("Helm", head, Vector3.new(1.45, 0.6, 1.5), at(0, 2.85, 0), PLATE_DARK)
	detail("HelmRidge", head, Vector3.new(0.22, 0.3, 1.55), at(0, 3.2, 0), RUSTED)
	detail("Brow", head, Vector3.new(1.5, 0.22, 0.3), at(0, 2.6, -0.68), RUSTED)
	detail("NoseGuard", head, Vector3.new(0.2, 0.62, 0.14), at(0, 2.28, -0.7), PLATE_DARK)
	detail("Jaw", head, Vector3.new(0.8, 0.32, 0.9), at(0, 1.72, -0.15), SKULL)
	for _, side in { -1, 1 } do
		detail("Eye", head, Vector3.new(0.28, 0.18, 0.1), at(side * 0.3, 2.36, -0.66), LIGHT)
		detail(
			"CheekGuard",
			head,
			Vector3.new(0.2, 0.9, 0.85),
			at(side * 0.66, 2.2, -0.15),
			PLATE_DARK
		)
		-- A horn: out, then up, then in to a point.
		detail(
			"Horn1",
			head,
			Vector3.new(0.95, 0.42, 0.42),
			at(side * 1.05, 2.95, 0, tilt(0, 0, side * 18)),
			SKULL
		)
		detail(
			"Horn2",
			head,
			Vector3.new(0.85, 0.32, 0.32),
			at(side * 1.62, 3.3, 0, tilt(0, 0, side * 58)),
			SKULL
		)
		detail(
			"Horn3",
			head,
			Vector3.new(0.75, 0.2, 0.2),
			at(side * 1.72, 3.92, 0, tilt(0, 0, side * 102)),
			SKULL
		)
	end

	-- Below the waist he trails off into mist under a torn tabard.
	local tail1 = bone(
		"Tail1",
		"Waist",
		torso,
		at(0, -1.1, 0),
		Vector3.new(2.1, 1.6, 1.25),
		at(0, -1.95, 0.05),
		GHOST
	)
	detail("Tabard", tail1, Vector3.new(1.15, 2.6, 0.12), at(0, -2.35, -0.72), CLOTH)
	detail("TabardTrim", tail1, Vector3.new(1.2, 0.14, 0.16), at(0, -3.6, -0.72), TRIM)
	for _, side in { -1, 1 } do
		detail(
			"Fauld",
			tail1,
			Vector3.new(0.75, 1, 1.5),
			at(side * 1.05, -1.65, 0, tilt(0, 0, side * 12)),
			PLATE
		)
	end
	local tail2 = bone(
		"Tail2",
		"Tail2Joint",
		tail1,
		at(0, -2.75, 0.1),
		Vector3.new(1.55, 1.35, 1),
		at(0, -3.35, 0.2),
		GHOST_THIN
	)
	bone(
		"Tail3",
		"Tail3Joint",
		tail2,
		at(0, -4, 0.3),
		Vector3.new(0.9, 1.3, 0.65),
		at(0, -4.55, 0.4),
		look(SPECTRAL, nil, 0.62)
	)

	local cape = bone(
		"Cape",
		"CapeJoint",
		torso,
		at(0, 1.3, 0.94),
		Vector3.new(2.6, 4.6, 0.12),
		at(0, -1, 1.02),
		CLOTH
	)
	detail("CapeTrim", cape, Vector3.new(2.7, 0.16, 0.16), at(0, -3.25, 1.02), TRIM)

	-- Arms.
	local hands: { [string]: Part } = {}
	for _, side in { "Left", "Right" } do
		local x = if side == "Left" then -1 else 1
		local upper = bone(
			`{side}UpperArm`,
			`{side}Shoulder`,
			torso,
			at(x * 1.45, 1.1, 0),
			Vector3.new(0.8, 1.5, 0.8),
			at(x * 1.75, 0.45, 0),
			GHOST
		)
		detail(
			"Pauldron",
			upper,
			Vector3.new(1.45, 0.5, 1.8),
			at(x * 1.8, 1.2, 0, tilt(0, 0, x * -14)),
			PLATE_DARK
		)
		detail(
			"PauldronTrim",
			upper,
			Vector3.new(1.3, 0.3, 1.6),
			at(x * 2, 0.8, 0, tilt(0, 0, x * -14)),
			RUSTED
		)
		local lower = bone(
			`{side}LowerArm`,
			`{side}Elbow`,
			upper,
			at(x * 1.75, -0.3, 0),
			Vector3.new(0.75, 1.5, 0.75),
			at(x * 1.75, -1.05, 0),
			GHOST
		)
		detail("Gauntlet", lower, Vector3.new(0.92, 0.8, 0.92), at(x * 1.75, -1.3, 0), PLATE)
		hands[side] =
			detail("Hand", lower, Vector3.new(0.7, 0.55, 0.75), at(x * 1.75, -1.95, 0), PLATE_DARK)
	end

	-- The chain wound round his left arm, and the hook on its end.
	local wound = cylinder(PLATE)
	for i = 0, 2 do
		detail(
			"ChainWrap",
			hands.Left,
			Vector3.new(0.2, 1.2, 1.2),
			at(-1.75, -0.65 - i * 0.32, 0, tilt(0, 0, 90 + (i - 1) * 8)),
			wound
		)
	end
	local hook = bone(
		"Hook",
		"HookGrip",
		hands.Left,
		at(-1.75, -2.1, 0),
		Vector3.new(0.26, 1, 0.26),
		at(-1.75, -2.75, 0),
		PLATE
	)
	detail("HookBend", hook, Vector3.new(0.26, 0.26, 0.8), at(-1.75, -3.2, -0.3), PLATE)
	detail(
		"HookPoint",
		hook,
		Vector3.new(0.22, 0.75, 0.22),
		at(-1.75, -2.95, -0.62, tilt(14, 0, 0)),
		RUSTED
	)

	-- The cleaver, held out in front of the right hand, edge down.
	local weapon = bone(
		"Weapon",
		"WeaponGrip",
		hands.Right,
		at(1.75, -2, 0),
		Vector3.new(0.24, 0.24, 2),
		at(1.75, -2, -0.35),
		STRAP
	)
	detail("Pommel", weapon, Vector3.new(0.38, 0.38, 0.3), at(1.75, -2, 0.75), RUSTED)
	detail("Collar", weapon, Vector3.new(0.34, 0.6, 0.3), at(1.75, -2, -1.4), RUSTED)
	local blade = detail("Blade", weapon, Vector3.new(0.2, 1.5, 3), at(1.75, -2.35, -3), PLATE_DARK)
	detail("BladeEdge", weapon, Vector3.new(0.1, 0.35, 3), at(1.75, -3.22, -3), PLATE)
	detail(
		"BladeTip",
		weapon,
		Vector3.new(0.2, 0.9, 0.9),
		at(1.75, -2.05, -4.45, tilt(45, 0, 0)),
		PLATE_DARK
	)
	-- The swing's trail runs between these two.
	local tip = Instance.new("Attachment")
	tip.Name = "TrailTip"
	tip.CFrame = blade.CFrame:ToObjectSpace(at(1.75, -2.6, -4.9))
	tip.Parent = blade
	local base = Instance.new("Attachment")
	base.Name = "TrailBase"
	base.CFrame = blade.CFrame:ToObjectSpace(at(1.75, -2.6, -2))
	base.Parent = blade

	local humanoid = addHumanoid(model, displayName, maxHealth)
	-- His health is the bar at the top of the screen.
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	model.PrimaryPart = root
	return model
end

-- The ward -----------------------------------------------------------------------

-- A small still model: parts on an anchored, invisible root.
local function still(
	groundCFrame: CFrame,
	displayName: string,
	maxHealth: number,
	hitboxSize: Vector3
): (Model, (name: string, size: Vector3, cframe: CFrame, style: Look) -> Part)
	local model = Instance.new("Model")
	model.Name = displayName
	local root = newPart("HumanoidRootPart", hitboxSize, PLATE)
	root.Transparency = 1
	root.CFrame = groundCFrame * CFrame.new(0, hitboxSize.Y / 2, 0)
	root.Anchored = true
	root.Parent = model
	addHumanoid(model, displayName, maxHealth)
	model.PrimaryPart = root
	return model,
		function(name: string, size: Vector3, cframe: CFrame, style: Look): Part
			local part = newPart(name, size, style)
			part.CFrame = groundCFrame * cframe
			part.Anchored = true
			part.Parent = model
			return part
		end
end

-- A shackle anchor: an iron ring on a stone block, a soul light held in it.
function Rig.anchor(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model, add = still(groundCFrame, displayName, maxHealth, Vector3.new(4, 6, 4))
	local stone = look(STONE, Enum.Material.Slate)
	add("Base", Vector3.new(4.4, 1.2, 4.4), CFrame.new(0, 0.6, 0), stone)
	add("Step", Vector3.new(3.2, 0.8, 3.2), CFrame.new(0, 1.6, 0), stone)
	for _, side in { -1, 1 } do
		add("Post", Vector3.new(0.5, 3.6, 0.7), CFrame.new(side * 1.3, 3.8, 0), PLATE_DARK)
		add("PostCap", Vector3.new(0.7, 0.4, 0.9), CFrame.new(side * 1.3, 5.7, 0), RUSTED)
	end
	add("Bar", Vector3.new(3.1, 0.4, 0.6), CFrame.new(0, 5.3, 0), PLATE_DARK)
	local light = add(
		"Head",
		Vector3.new(1.3, 1.3, 1.3),
		CFrame.new(0, 3.7, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
		LIGHT
	)
	local glow = Instance.new("PointLight")
	glow.Color = GLOW_LIGHT
	glow.Brightness = 0.5
	glow.Range = 10
	glow.Parent = light
	return model
end

-- A hooded shade standing guard. Stands in for the Ghost until that mob
-- type exists.
function Rig.shade(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model, add = still(groundCFrame, displayName, maxHealth, Vector3.new(3, 6, 2.4))
	add("Skirt", Vector3.new(2.2, 1.6, 1.6), CFrame.new(0, 1.6, 0), GHOST_THIN)
	add("Body", Vector3.new(1.8, 2.2, 1.3), CFrame.new(0, 3.3, 0), GHOST)
	add("Hood", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 5, 0.05), look(IRON_DARK))
	add("Head", Vector3.new(1, 1, 0.9), CFrame.new(0, 4.9, -0.35), look(Color3.fromRGB(20, 22, 26)))
	for _, side in { -1, 1 } do
		add("Eye", Vector3.new(0.22, 0.16, 0.1), CFrame.new(side * 0.24, 5, -0.82), LIGHT)
		add(
			"Arm",
			Vector3.new(0.6, 0.6, 1.7),
			CFrame.new(side * 1.05, 3.8, -0.7) * CFrame.Angles(math.rad(-12), 0, 0),
			GHOST
		)
	end
	return model
end

return Rig
