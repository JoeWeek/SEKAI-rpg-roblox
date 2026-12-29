--!strict
-- The Castellan's placeholder animations, made in code (RigPoser) until the
-- Moon Animator ones are in. Each attack's poses are timed around its events
-- in Shared/Combat/Castellan, so they land when the damage does. Once an
-- attack has a real `animation` there, its motion here is no longer used.
--
-- He floats, so his "feet" are a trail of mist: a crouch is his whole body
-- dipping (RootJoint, up/down).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local RigPoser = require(script.Parent.RigPoser)

type Turn = RigPoser.Turn
type Key = RigPoser.Key
type Motion = RigPoser.Motion

local Back = Enum.EasingStyle.Back
local Quart = Enum.EasingStyle.Quart
local Linear = Enum.EasingStyle.Linear
local In = Enum.EasingDirection.In
local Out = Enum.EasingDirection.Out

local NONE: { [string]: Turn } = {}

local cleave = Castellan.attack("TwinCleave")
local hook = Castellan.attack("ChainHook")
local slam = Castellan.attack("GraveSlam")
local ward = Castellan.attack("ShackleWard")
local whirl = Castellan.attack("ChainWhirl")
local fire = Castellan.attack("Gravefire")

local poses: { [string]: Motion } = {}

-- Twin Cleave: the cleaver is drawn back to his right, swept across, held on
-- the left, and swept back. The arm hangs low enough for the blade to pass at
-- a player's height, not over their heads.
do
	local hit1, hit2 = cleave.events.Hit1, cleave.events.Hit2
	local drawnRight: { [string]: Turn } = {
		RootJoint = { -8, -48, 0, 0, -1.4, 0.8 },
		Neck = { -4, 40, 0 },
		RightShoulder = { 34, -78, 0 },
		RightElbow = { 22, 0, 0 },
		WeaponGrip = { -84, 0, -90 },
		LeftShoulder = { 40, -20, -20 },
		LeftElbow = { 40, 0, 0 },
		Waist = { 8, 14, 0 },
	}
	local sweptLeft: { [string]: Turn } = {
		JawJoint = { -14, 0, 0 },
		RootJoint = { -14, 58, 0, 0, -2, -1 },
		Neck = { -4, -46, 0 },
		RightShoulder = { 36, 66, 0 },
		RightElbow = { 6, 0, 0 },
		WeaponGrip = { -84, 0, -90 },
		LeftShoulder = { -30, 0, -45 },
		LeftElbow = { 30, 0, 0 },
		Waist = { 14, -18, 0 },
	}
	local sweptRight: { [string]: Turn } = {
		JawJoint = { -14, 0, 0 },
		RootJoint = { -12, -56, 0, 0, -0.9, -1 },
		Neck = { -4, 46, 0 },
		RightShoulder = { 52, -84, 0 },
		RightElbow = { 6, 0, 0 },
		WeaponGrip = { -84, 0, 90 },
		LeftShoulder = { 30, 0, -50 },
		LeftElbow = { 30, 0, 0 },
		Waist = { 14, 18, 0 },
	}
	poses.TwinCleave = {
		keys = {
			{ at = 0, joints = NONE },
			{ at = hit1 * 0.45, joints = drawnRight, style = Back, direction = Out },
			-- (The blade is right in front of him as it hits.)
			{ at = hit1 - 0.05, joints = drawnRight },
			{ at = hit1 + 0.2, joints = sweptLeft, style = Quart, direction = Out },
			{ at = hit2 - 0.05, joints = sweptLeft },
			{ at = hit2 + 0.2, joints = sweptRight, style = Quart, direction = Out },
			{ at = hit2 + 0.3, joints = sweptRight },
			{ at = cleave.length, joints = NONE },
		},
	}
end

-- Chain Hook: the hook whirls over his head, then he throws his arm out.
do
	local throw = hook.events.Throw
	local function overhead(yaw: number): { [string]: Turn }
		return {
			RootJoint = { 6, 32, 0, 0, 0.3, 0.6 },
			Neck = { -4, -30, 0 },
			LeftShoulder = { 160, yaw, -12 },
			LeftElbow = { 24, 0, 0 },
			HookGrip = { 70, 0, 0 },
			RightShoulder = { -20, 0, 24 },
		}
	end
	local thrown: { [string]: Turn } = {
		JawJoint = { -18, 0, 0 },
		RootJoint = { -14, -34, 0, 0, -0.6, -1.4 },
		Neck = { 2, 32, 0 },
		LeftShoulder = { 88, 32, 0 },
		RightShoulder = { -45, 0, 30 },
		RightElbow = { 30, 0, 0 },
		Waist = { 18, 0, 0 },
	}
	poses.ChainHook = {
		keys = {
			{ at = 0, joints = NONE },
			{ at = throw * 0.3, joints = overhead(-20), direction = Out },
			{ at = throw * 0.45, joints = overhead(35), style = Linear },
			{ at = throw * 0.6, joints = overhead(-20), style = Linear },
			{ at = throw * 0.75, joints = overhead(35), style = Linear },
			{ at = throw - 0.1, joints = overhead(10), style = Linear },
			{ at = throw + 0.06, joints = thrown, style = Quart, direction = Out },
			{ at = hook.length - 0.12, joints = thrown },
			{ at = hook.length + 0.2, joints = NONE },
		},
	}
	-- Stuck: hauling on the chain, leaning back further with each pull.
	local function haul(lean: number, drop: number): { [string]: Turn }
		return {
			JawJoint = { -lean, 0, 0 },
			RootJoint = { lean, -26, 0, 0, drop, 1.2 },
			Neck = { -10, 24, 0 },
			LeftShoulder = { 86 - lean, 26, 0 },
			LeftElbow = { 8, 0, 0 },
			RightShoulder = { 40, 40, 0 },
			RightElbow = { 40, 0, 0 },
			Waist = { -22, 0, 0 },
		}
	end
	poses.Stuck = {
		loop = true,
		keys = {
			{ at = 0, joints = haul(8, -0.8) },
			{ at = 0.35, joints = haul(24, -1.4), style = Back, direction = Out },
			{ at = 0.55, joints = haul(20, -1.3) },
			{ at = 0.9, joints = haul(8, -0.8) },
		},
	}
	poses.TearOut = {
		keys = {
			{ at = 0, joints = haul(24, -1.4) },
			{
				at = 0.2,
				joints = {
					RootJoint = { 18, 52, 0, 0, 0.4, 1 },
					Neck = { 0, -30, 0 },
					LeftShoulder = { 70, 80, -30 },
					LeftElbow = { 50, 0, 0 },
					RightShoulder = { 0, 0, 50 },
					Waist = { -20, 0, 0 },
				},
				style = Quart,
				direction = Out,
			},
			{ at = 0.7, joints = NONE },
		},
	}
end

-- Grave Slam: dips, leaps with the cleaver overhead, drives it into the
-- ground.
do
	local jump, land = slam.events.Jump, slam.events.Land
	local crouch: { [string]: Turn } = {
		RootJoint = { -18, 0, 0, 0, -2.4, 0 },
		Neck = { 14, 0, 0 },
		RightShoulder = { -40, 0, 16 },
		LeftShoulder = { -40, 0, -16 },
		Waist = { 30, 0, 0 },
	}
	local overhead: { [string]: Turn } = {
		JawJoint = { -16, 0, 0 },
		CapeJoint = { -20, 0, 0 },
		Cape2Joint = { -14, 0, 0 },
		RootJoint = { 14, 0, 0 },
		Neck = { -20, 0, 0 },
		RightShoulder = { 172, 10, 0 },
		RightElbow = { 20, 0, 0 },
		WeaponGrip = { -30, 0, 0 },
		LeftShoulder = { 168, -14, 0 },
		LeftElbow = { 24, 0, 0 },
		Waist = { -26, 0, 0 },
		Tail2Joint = { -22, 0, 0 },
	}
	local driven: { [string]: Turn } = {
		JawJoint = { -28, 0, 0 },
		CapeJoint = { -58, 0, 0 },
		Cape2Joint = { -34, 0, 0 },
		RootJoint = { -40, 0, 0, 0, -3.8, -0.8 },
		Neck = { 28, 0, 0 },
		RightShoulder = { 56, 10, 0 },
		WeaponGrip = { -74, 0, 0 },
		LeftShoulder = { 60, -16, 0 },
		Waist = { -10, 0, 0 },
		Tail2Joint = { -24, 0, 0 },
		Tail3Joint = { -20, 0, 0 },
	}
	poses.GraveSlam = {
		keys = {
			{ at = 0, joints = NONE },
			{ at = jump - 0.05, joints = crouch, direction = Out },
			{ at = jump + (land - jump) * 0.45, joints = overhead, direction = Out },
			{ at = land - 0.14, joints = overhead },
			{ at = land, joints = driven, style = Quart, direction = In },
			{ at = land + 0.22, joints = driven },
			{ at = slam.length, joints = NONE },
		},
	}
end

-- A quick leap: to the middle, or away to make room.
poses.Leap = {
	keys = {
		{ at = 0, joints = NONE },
		{
			at = 0.18,
			joints = { RootJoint = { -14, 0, 0, 0, -2, 0 }, Waist = { 24, 0, 0 } },
			direction = Out,
		},
		{
			at = 0.5,
			joints = {
				RootJoint = { 10, 0, 0 },
				RightShoulder = { 20, 0, 50 },
				LeftShoulder = { 20, 0, -50 },
				Waist = { -20, 0, 0 },
			},
			direction = Out,
		},
		{ at = 0.8, joints = { RootJoint = { -12, 0, 0, 0, -1.6, 0 } } },
		{ at = 0.95, joints = NONE },
	},
}

-- Shackle Ward: kneels with the cleaver planted, head bowed.
local kneel: { [string]: Turn } = {
	RootJoint = { -16, 0, 0, 0, -3.6, 0 },
	Neck = { -24, 0, 0 },
	RightShoulder = { 62, 26, 0 },
	RightElbow = { 34, 0, 0 },
	WeaponGrip = { -140, 0, 0 },
	LeftShoulder = { 62, -26, 0 },
	LeftElbow = { 34, 0, 0 },
	Waist = { 46, 0, 0 },
	Tail2Joint = { 24, 0, 0 },
}
poses.ShackleWard = {
	hold = true,
	keys = {
		{ at = 0, joints = NONE },
		{
			at = ward.events.Kneel * 0.55,
			joints = {
				RootJoint = { 10, 0, 0, 0, 0.6, 0 },
				Neck = { 14, 0, 0 },
				RightShoulder = { 140, 0, 30 },
				LeftShoulder = { 140, 0, -30 },
				WeaponGrip = { -60, 0, 0 },
			},
			direction = Out,
		},
		{ at = ward.events.Kneel, joints = kneel, style = Quart, direction = In },
	},
}
poses.Dormant = { hold = true, keys = { { at = 0, joints = kneel } } }

-- He wakes: up from his knees, arms flung wide, a roar at the roof.
do
	local wide: { [string]: Turn } = {
		JawJoint = { -36, 0, 0 },
		CapeJoint = { -24, 0, 0 },
		Cape2Joint = { -18, 0, 0 },
		RootJoint = { 14, 0, 0, 0, 0.9, 0 },
		Neck = { 28, 0, 0 },
		RightShoulder = { 34, 0, 74 },
		RightElbow = { 30, 0, 0 },
		LeftShoulder = { 34, 0, -74 },
		LeftElbow = { 30, 0, 0 },
		Waist = { -16, 0, 0 },
	}
	poses.Roar = {
		keys = {
			{ at = 0, joints = kneel },
			{ at = 0.7, joints = { RootJoint = { -20, 0, 0, 0, -1.4, 0 }, Neck = { -20, 0, 0 } } },
			{ at = 1.05, joints = wide, style = Back, direction = Out },
			{ at = 1.95, joints = wide },
			{ at = 2.4, joints = NONE },
		},
	}
end

-- The ward broke: he sags and sways.
do
	local function daze(roll: number): { [string]: Turn }
		return {
			JawJoint = { -20, 0, 0 },
			RootJoint = { -20, 0, roll, 0, -2.6, 0 },
			Neck = { -26, 0, roll * 2 },
			RightShoulder = { 18, 0, 8 },
			LeftShoulder = { 18, 0, -8 },
			Waist = { 34, 0, -roll },
		}
	end
	poses.Stunned = {
		loop = true,
		keys = {
			{ at = 0, joints = daze(-7) },
			{ at = 0.9, joints = daze(7) },
			{ at = 1.8, joints = daze(-7) },
		},
	}
end

-- Chain Whirl: he winds up, then spins with the chain at arm's length, one
-- turn per sweep.
do
	local first = whirl.events.Sweep1
	local turn = whirl.events.Sweep2 - first
	local passes = Castellan.WHIRL.PASSES
	local function spun(degrees: number): { [string]: Turn }
		return {
			JawJoint = { -14, 0, 0 },
			CapeJoint = { -34, 0, 0 },
			Cape2Joint = { -20, 0, 0 },
			RootJoint = { -8, degrees, 0, 0, -1.6, 0 },
			LeftShoulder = { 58, 6, 0 },
			RightShoulder = { -30, 0, 46 },
			RightElbow = { 20, 0, 0 },
			Waist = { 16, 0, 0 },
		}
	end
	local keys: { Key } = {
		{ at = 0, joints = NONE },
		{
			at = first * 0.5,
			joints = {
				RootJoint = { 4, -70, 0, 0, -1, 0 },
				Neck = { 0, 60, 0 },
				LeftShoulder = { 60, -60, 0 },
				LeftElbow = { 40, 0, 0 },
				RightShoulder = { 20, 0, 40 },
			},
			direction = Out,
		},
		{
			at = first - 0.12,
			joints = {
				RootJoint = { 0, -84, 0, 0, -1.4, 0 },
				Neck = { 0, 70, 0 },
				LeftShoulder = { 74, -40, 0 },
				LeftElbow = { 24, 0, 0 },
				RightShoulder = { 0, 0, 46 },
			},
		},
	}
	for i = 0, passes do
		table.insert(keys, { at = first + turn * i, joints = spun(360 * i), style = Linear })
	end
	table.insert(keys, {
		at = whirl.length,
		joints = { RootJoint = { 0, 360 * passes, 0 } },
		direction = Out,
	})
	poses.ChainWhirl = { keys = keys }
end

-- Gravefire: draws the cleaver up out of the ground, then drives it down.
do
	local ignite = fire.events.Ignite
	poses.Gravefire = {
		keys = {
			{ at = 0, joints = NONE },
			{ at = 0.3, joints = { RootJoint = { -14, 0, 0, 0, -2, 0 }, Neck = { -20, 0, 0 } } },
			{
				at = ignite - 0.2,
				joints = {
					JawJoint = { -30, 0, 0 },
					RootJoint = { 14, 0, 0, 0, 2.2, 0 },
					Neck = { 22, 0, 0 },
					RightShoulder = { 168, 0, 14 },
					WeaponGrip = { -90, 0, 0 },
					LeftShoulder = { 150, 0, -34 },
					Waist = { -20, 0, 0 },
				},
			},
			{
				at = ignite,
				joints = {
					JawJoint = { -24, 0, 0 },
					CapeJoint = { -46, 0, 0 },
					Cape2Joint = { -30, 0, 0 },
					RootJoint = { -34, 0, 0, 0, -3.2, 0 },
					Neck = { 20, 0, 0 },
					RightShoulder = { 70, 12, 0 },
					WeaponGrip = { -110, 0, 0 },
					LeftShoulder = { 20, 0, -60 },
					Waist = { 40, 0, 0 },
				},
				style = Quart,
				direction = In,
			},
			{ at = ignite + 0.3, joints = { RootJoint = { -30, 0, 0, 0, -3, 0 } } },
			{ at = fire.length, joints = NONE },
		},
	}
end

-- He falls apart: sags back, arms open.
poses.Death = {
	hold = true,
	keys = {
		{ at = 0, joints = NONE },
		{
			at = 0.5,
			joints = {
				JawJoint = { -16, 0, 0 },
				RootJoint = { -24, 0, 6, 0, -2.6, 0 },
				Neck = { -30, 0, 0 },
				RightShoulder = { 30, 0, 10 },
				LeftShoulder = { 30, 0, -10 },
				Waist = { 30, 0, 0 },
			},
			direction = Out,
		},
		{
			at = 2.2,
			joints = {
				JawJoint = { -36, 0, 0 },
				RootJoint = { 20, 0, 0, 0, 3.4, 0 },
				Neck = { 34, 0, 0 },
				RightShoulder = { 20, 0, 70 },
				LeftShoulder = { 20, 0, -70 },
				Waist = { -20, 0, 0 },
			},
		},
	},
}

local CastellanPoses = {}
CastellanPoses.MOTIONS = poses

-- How he hangs in the air between attacks: a slow bob, the cape and the tail
-- of mist drifting behind, leaning into the way he moves.
function CastellanPoses.ambient(now: number, model: Model): { [string]: Turn }
	local root = model.PrimaryPart
	local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local along = if root then root.CFrame:VectorToObjectSpace(velocity) else Vector3.zero
	-- How fast he's going forward and to the side, 0 to 1.
	local forward = math.clamp(-along.Z / 24, -1, 1)
	local side = math.clamp(along.X / 24, -1, 1)
	local bob = math.sin(now * 1.7)
	local drift = math.sin(now * 1.7 - 0.9)
	return {
		RootJoint = { -9 * forward, 0, -7 * side, 0, bob * 0.35, 0 },
		RightShoulder = { 14 + drift * 3, 0, 9 },
		RightElbow = { 14, 0, 0 },
		LeftShoulder = { 12 - drift * 3, 0, -9 },
		LeftElbow = { 18, 0, 0 },
		JawJoint = { -3 - 2 * bob, 0, 0 },
		CapeJoint = { -7 - 26 * math.max(forward, 0) + drift * 3, 0, 5 * side },
		Cape2Joint = {
			-5 - 18 * math.max(forward, 0) + math.sin(now * 1.7 - 1.8) * 5,
			0,
			4 * side,
		},
		Waist = { -4 - 14 * forward + bob * 2, 0, -8 * side },
		Tail2Joint = { -8 - 16 * forward + drift * 5, 0, math.sin(now * 1.1) * 4 },
		Tail3Joint = { -10 - 16 * forward + drift * 8, 0, math.sin(now * 1.1 - 0.8) * 6 },
	}
end

return CastellanPoses
