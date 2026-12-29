--!strict
-- The Castellan's body: the castle's lord, dead and still in chains. A horned
-- skull in a split helm and a broken crown, cracked plate over a burning
-- soul, a cleaver in his right hand and a hooked chain wound round his left
-- arm. Below the belt he's torn cloth and mist.
--
-- He has the Elite Ghost's skeleton (same joint names, 1.7 times the size),
-- so animations made on that rig fit him: HumanoidRootPart -RootJoint- Torso;
-- from Torso: Neck (Head), Waist (Tail1, Tail2Joint, Tail3Joint), CapeJoint
-- (Cape), Left/RightShoulder and Left/RightElbow; WeaponGrip (the cleaver,
-- right hand) and HookGrip (the hook, left hand). Two joints are his own and
-- may be left out of an animation: JawJoint (from Head; his mouth opens when
-- it tips down) and Cape2Joint (from Cape; its lower half).
--
-- What the effects look for (Client/Combat/CastellanFx): the parts "Head",
-- "Hook" (and every other name that starts with Hook) and "Blade" with its
-- TrailTip and TrailBase, and attachments named "Kindle", where he catches
-- fire in the last phase.
--
-- To change how he looks, change Head, Torso, Arms, Weapons or Mist and look
-- at him with /boss in Studio. Kit has the colours.

local Arms = require(script.Arms)
local Head = require(script.Head)
local Kit = require(script.Kit)
local Mist = require(script.Mist)
local Torso = require(script.Torso)
local Weapons = require(script.Weapons)

local Body = {}

-- Everything is in the Elite Ghost's size, then scaled up by this.
local SCALE = 1.7

-- The root rides this far above the floor (he floats).
Body.ROOT_HEIGHT = 5.9 * SCALE

local LOOKS = Kit.LOOKS
local v = Vector3.new

-- His parts, joints and effects, standing on `groundCFrame`. The root is
-- anchored; whoever wants him to move lets go of it.
function Body.build(groundCFrame: CFrame, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local origin = groundCFrame * CFrame.new(0, Body.ROOT_HEIGHT, 0)
	local build = Kit.new(model, origin, SCALE)

	local root = Kit.newPart("Part", "HumanoidRootPart", v(2.6, 2.6, 1.3) * SCALE, LOOKS.Iron)
	root.Transparency = 1
	root.CastShadow = false
	root.CFrame = origin
	root.Anchored = true
	root.Massless = false
	root.Parent = model
	model.PrimaryPart = root

	-- What sword swings hit: he floats, so his body alone would be out of
	-- reach of a swing at the ground.
	local hitbox = build.block(root, "Hitbox", v(3.4, 7.2, 2.6), CFrame.new(0, -2, 0), LOOKS.Iron)
	hitbox.Transparency = 1
	hitbox.CastShadow = false
	hitbox.CanQuery = true

	local bone = build.bone
	local torso =
		bone("Torso", "RootJoint", root, v(0, 0, 0), v(2.4, 2.1, 1.2), v(0, 0.325, 0), LOOKS.Ghost)
	local head =
		bone("Head", "Neck", torso, v(0, 1.5, 0), v(0.96, 1, 1), v(0, 2.45, -0.02), LOOKS.Bone)
	local jaw = bone(
		"Jaw",
		"JawJoint",
		head,
		v(0, 1.98, 0.1),
		v(0.66, 0.2, 0.62),
		v(0, 1.68, -0.3),
		LOOKS.Bone
	)
	Head.build(build, head, jaw)
	Torso.build(build, torso)

	local tail1 = bone(
		"Tail1",
		"Waist",
		torso,
		v(0, -1.1, 0),
		v(1.9, 1.6, 1.1),
		v(0, -1.9, 0.05),
		LOOKS.Ghost
	)
	local tail2 = bone(
		"Tail2",
		"Tail2Joint",
		tail1,
		v(0, -2.75, 0.1),
		v(1.4, 1.35, 0.9),
		v(0, -3.3, 0.2),
		LOOKS.GhostThin
	)
	local tail3 = bone(
		"Tail3",
		"Tail3Joint",
		tail2,
		v(0, -4, 0.3),
		v(0.8, 1.2, 0.55),
		v(0, -4.45, 0.4),
		LOOKS.GhostFaint
	)
	local cape = bone(
		"Cape",
		"CapeJoint",
		torso,
		v(0, 1.3, 0.94),
		v(2.5, 2.3, 0.08),
		v(0, 0.15, 1),
		LOOKS.ClothDark
	)
	local cape2 = bone(
		"Cape2",
		"Cape2Joint",
		cape,
		v(0, -0.95, 1),
		v(2.7, 1.7, 0.08),
		v(0, -1.8, 1),
		LOOKS.ClothDark
	)
	Mist.build(build, { tail1, tail2, tail3 }, cape, cape2)

	local hands: { [string]: Part } = {}
	for _, side in { "Left", "Right" } do
		local x = if side == "Left" then -1 else 1
		local upper = bone(
			`{side}UpperArm`,
			`{side}Shoulder`,
			torso,
			v(x * 1.45, 1.1, 0),
			v(0.78, 1.5, 0.78),
			v(x * 1.75, 0.45, 0),
			LOOKS.Ghost
		)
		local lower = bone(
			`{side}LowerArm`,
			`{side}Elbow`,
			upper,
			v(x * 1.75, -0.3, 0),
			v(0.7, 1.5, 0.7),
			v(x * 1.75, -1.05, 0),
			LOOKS.Ghost
		)
		hands[side] = Arms.build(build, x, upper, lower)
	end

	-- The cleaver is held out in front of his right hand, edge down.
	local weapon = bone(
		"Weapon",
		"WeaponGrip",
		hands.Right,
		v(1.75, -2, 0),
		v(0.24, 0.24, 2.1),
		v(1.75, -2, -0.3),
		LOOKS.Leather
	)
	Weapons.cleaver(build, weapon)
	local hook = bone(
		"Hook",
		"HookGrip",
		hands.Left,
		v(-1.75, -2.1, 0),
		v(0.24, 1, 0.24),
		v(-1.75, -2.75, 0),
		LOOKS.IronDark
	)
	Weapons.hook(build, hook)
	Weapons.woundChain(build, hands.Left)

	return model
end

return Body
