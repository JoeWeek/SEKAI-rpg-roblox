--!strict
-- How the Castellan moves (played by Performer): how he stands, glides and
-- breathes, and a motion for each attack, timed around its events in
-- Shared/Combat/Castellan so it lands when the damage does. An attack with a
-- real `animation` there plays that instead, and its motion here is unused.
--
-- He floats, so his "feet" are a trail of mist: a crouch is his whole body
-- dipping (RootJoint, up/down). Hands and the cleaver are placed in studs from
-- the floor under him, -z ahead (see Performer.Pose): standing, his shoulders
-- are about 12 up, an arm reaches 5.3, and the cleaver 9 from his hand.
--
-- Every blow is built the same way: a small move the other way, a wind-up
-- that keeps creeping back, the blow in a few frames, and a long, heavy
-- follow-through that turns into whatever comes next.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Performer = require(script.Parent.Performer)

type Turn = Performer.Turn
type Pose = Performer.Pose
type Key = Performer.Key
type Motion = Performer.Motion

local cleave = Castellan.attack("TwinCleave")
local hook = Castellan.attack("ChainHook")
local slam = Castellan.attack("GraveSlam")
local ward = Castellan.attack("ShackleWard")
local whirl = Castellan.attack("ChainWhirl")
local fire = Castellan.attack("Gravefire")

-- `pose` with some of it changed.
local function with(pose: Pose, changes: Pose): Pose
	local changed = table.clone(pose)
	for name, turn in changes do
		changed[name] = turn
	end
	return changed
end

-- On guard: right side back, the cleaver low, the chain hand out in front.
local STANCE: Pose = {
	RootJoint = { -5, -16, 0, 0, -0.5, 0 },
	RightHand = { 3.9, 6.3, -0.4 },
	Blade = { -34, -14, 0 },
	LeftHand = { -3.3, 8, -3.6 },
	Waist = { 4, 6, 0 },
	JawJoint = { -3, 0, 0 },
}

local poses: { [string]: Motion } = {}

-- Hips first, then the blade; the other arm and the head come after.
local SWING_LAG = {
	RootJoint = -0.05,
	Waist = 0.05,
	Blade = 0.012,
	LeftHand = 0.05,
	Neck = 0.03,
	JawJoint = 0.02,
}

-- Twin Cleave: coils to his right, sweeps the cleaver across low, lets it
-- carry him round, and brings it back in a rising backhand.
do
	local hit1, hit2 = cleave.events.Hit1, cleave.events.Hit2
	poses.TwinCleave = {
		lag = SWING_LAG,
		life = 0.15,
		look = 0.85,
		keys = {
			{ at = 0, pose = STANCE },
			{
				at = 0.14,
				pose = {
					RootJoint = { -10, 2, 2, 0, -1.3, -0.5 },
					RightHand = { 2.6, 5.4, -2.6 },
					Blade = { -36, 6, -30 },
					LeftHand = { -3.6, 7.2, -2 },
					Waist = { 10, 0, 0 },
					Stretch = { -0.4 },
				},
			},
			{
				at = hit1 - 0.38,
				pose = {
					RootJoint = { 5, -52, -5, 0.4, 0.3, 1 },
					RightHand = { 6, 8.2, 2.2 },
					Blade = { 6, -138, -78 },
					LeftHand = { -0.6, 8.8, -4.8 },
					Waist = { -6, 22, 0 },
					Stretch = { 0.5 },
					JawJoint = { -6, 0, 0 },
				},
			},
			{
				at = hit1 - 0.17,
				pose = {
					RootJoint = { 7, -64, -6, 0.5, 0.5, 1.5 },
					RightHand = { 5.4, 8.8, 3.4 },
					Blade = { 13, -160, -84 },
					LeftHand = { 0.2, 9, -5 },
					Waist = { -8, 26, 0 },
					Stretch = { 0.7 },
					JawJoint = { -8, 0, 0 },
				},
			},
			{
				at = hit1 - 0.06,
				pose = {
					RootJoint = { -8, -26, -2, 0.2, -1.7, -0.6 },
					RightHand = { 5.4, 5.2, -2.6 },
					Blade = { -8, -92, -90 },
					LeftHand = { -3, 8, -3.6 },
					Waist = { 8, 22, 0 },
					JawJoint = { -20, 0, 0 },
				},
			},
			{
				at = hit1,
				pose = {
					RootJoint = { -17, 10, 3, -0.2, -2.6, -1.9 },
					RightHand = { 1, 4.7, -5.8 },
					Blade = { -10, 0, -92 },
					LeftHand = { -5.4, 7.6, 0 },
					Waist = { 16, 4, 0 },
					Stretch = { 0.4 },
					JawJoint = { -26, 0, 0 },
				},
			},
			{
				at = hit1 + 0.08,
				pose = {
					RootJoint = { -16, 46, 7, -0.6, -2.5, -1.7 },
					RightHand = { -3.6, 4.9, -4.2 },
					Blade = { -7, 88, -92 },
					LeftHand = { -5.2, 8.6, 3 },
					Waist = { 14, -20, 0 },
					JawJoint = { -22, 0, 0 },
				},
			},
			{
				at = hit1 + 0.25,
				pose = {
					RootJoint = { -11, 68, 8, -0.7, -2, -1 },
					RightHand = { -4, 5.4, -2.6 },
					Blade = { 0, 136, -84 },
					LeftHand = { -4, 9.6, 4.2 },
					Waist = { 8, -30, 0 },
					Stretch = { -0.3 },
					JawJoint = { -12, 0, 0 },
				},
			},
			-- The blade's own weight is the next wind-up: his wrist turns over.
			{
				at = hit1 + 0.48,
				pose = {
					RootJoint = { -8, 72, 7, -0.6, -1.7, -0.2 },
					RightHand = { -3.8, 5.9, -2.4 },
					Blade = { -4, 150, 0 },
					LeftHand = { -3.6, 9, 4 },
					Waist = { 4, -30, 0 },
				},
			},
			{
				at = hit2 - 0.17,
				pose = {
					RootJoint = { -4, 80, 6, -0.5, -1.9, 0.6 },
					RightHand = { -3.6, 4.8, -2 },
					Blade = { -10, 164, 76 },
					LeftHand = { -3, 8.4, 4.4 },
					Waist = { 6, -32, 0 },
					Stretch = { -0.5 },
					JawJoint = { -8, 0, 0 },
				},
			},
			{
				at = hit2 - 0.06,
				pose = {
					RootJoint = { -13, 44, 3, -0.3, -2.5, -1 },
					RightHand = { -4, 4.2, -4.4 },
					Blade = { -10, 90, 88 },
					LeftHand = { -5, 7.8, 2 },
					Waist = { 14, -22, 0 },
					JawJoint = { -22, 0, 0 },
				},
			},
			{
				at = hit2,
				pose = {
					RootJoint = { -12, 2, -2, 0.1, -1.7, -1.9 },
					RightHand = { -0.2, 4.9, -6 },
					Blade = { -7, 0, 92 },
					LeftHand = { -5, 7.4, -2 },
					Waist = { 14, 0, 0 },
					Stretch = { 0.5 },
					JawJoint = { -30, 0, 0 },
				},
			},
			{
				at = hit2 + 0.09,
				pose = {
					RootJoint = { -3, -42, -7, 0.5, -0.4, -1.3 },
					RightHand = { 5.2, 7.6, -3.6 },
					Blade = { 12, -84, 96 },
					LeftHand = { -3.4, 8, -4.4 },
					Waist = { 4, 20, 0 },
					Stretch = { 0.7 },
					JawJoint = { -26, 0, 0 },
				},
			},
			{
				at = hit2 + 0.26,
				pose = {
					RootJoint = { 3, -62, -7, 0.6, 0.2, -0.3 },
					RightHand = { 6.4, 9.6, 0 },
					Blade = { 26, -128, 90 },
					LeftHand = { -1.8, 8.6, -4.8 },
					Waist = { -4, 26, 0 },
					Stretch = { 0.3 },
					JawJoint = { -12, 0, 0 },
				},
			},
			{ at = cleave.length + 0.12, pose = STANCE },
		},
	}
end

-- Chain Hook: swings the hook overhead like a lasso, coils, and throws his
-- whole left side after it. (CastellanFx swings the chain to the same rounds.)
local LASSO = { FROM = 0.32, TO = hook.events.Throw - 0.24, ROUNDS = 2.5 }
do
	local throw = hook.events.Throw
	local keys: { Key } = {
		{ at = 0, pose = STANCE },
		{
			at = 0.13,
			pose = with(STANCE, {
				RootJoint = { -11, -22, 0, 0, -1.4, 0.2 },
				LeftHand = { -3.6, 5.6, -2.2 },
				Stretch = { -0.5 },
			}),
		},
	}
	-- Three quick rounds, his hand leading the hook.
	local from, to, rounds = LASSO.FROM, LASSO.TO, LASSO.ROUNDS
	for index = 0, 10 do
		local share = index / 10
		local angle = share * rounds * math.pi * 2
		table.insert(keys, {
			at = from + (to - from) * share,
			pose = {
				RootJoint = {
					5 + 2 * math.sin(angle),
					20 + 10 * share,
					-3 + 2 * math.cos(angle),
					-0.2,
					0.3,
					0.4,
				},
				RightHand = { 4.6, 6.6, 1 },
				Blade = { -30, -40, 0 },
				LeftHand = {
					-3 + 1 * math.cos(angle),
					16.7 + 0.2 * math.sin(angle * 2),
					-0.4 - 1 * math.sin(angle),
					20,
				},
				Waist = { -4, -8, 0 },
				Stretch = { 0.7 },
				JawJoint = { -8, 0, 0 },
			},
		})
	end
	local thrown: Pose = {
		RootJoint = { -20, -44, -2, 0.4, -1.7, -2.2 },
		RightHand = { 5, 7.4, 3 },
		Blade = { -12, -120, 0 },
		LeftHand = { -0.4, 7.2, -6.2 },
		Waist = { 22, 16, 0 },
		Stretch = { 0.8 },
		JawJoint = { -24, 0, 0 },
	}
	for _, key in
		{
			{
				at = throw - 0.1,
				pose = {
					RootJoint = { 13, 44, 5, -0.4, 0.2, 1.8 },
					RightHand = { 2.6, 7.6, -4.4 },
					Blade = { -22, 14, 0 },
					LeftHand = { -4.4, 13.4, 3.6, 10 },
					Waist = { -10, -22, 0 },
					Stretch = { 0.6 },
					JawJoint = { -10, 0, 0 },
				},
			},
			{
				at = throw,
				pose = {
					RootJoint = { -9, -10, 0, 0.1, -0.8, -1.4 },
					RightHand = { 4.4, 7.2, -0.6 },
					Blade = { -18, -50, 0 },
					LeftHand = { -1.8, 10.2, -5.6 },
					Waist = { 14, 6, 0 },
					Stretch = { 1 },
					JawJoint = { -26, 0, 0 },
				},
			},
			{ at = throw + 0.1, pose = thrown },
			{
				at = hook.length - 0.1,
				pose = with(thrown, {
					RootJoint = { -17, -40, -2, 0.4, -1.4, -1.9 },
					LeftHand = { -0.8, 7.6, -5.8 },
					Stretch = { 0.3 },
					JawJoint = { -10, 0, 0 },
				}),
			},
			{ at = hook.length + 0.25, pose = STANCE },
		} :: { Key }
	do
		table.insert(keys, key)
	end
	poses.ChainHook = {
		lag = {
			RootJoint = -0.05,
			Waist = 0.05,
			RightHand = 0.04,
			Blade = 0.07,
			Neck = 0.03,
		},
		life = 0.15,
		look = 0.9,
		keys = keys,
	}

	-- It caught someone: he hauls them in, hand over hip.
	poses.Yank = {
		lag = { RootJoint = -0.03, Waist = 0.06, RightHand = 0.05, Blade = 0.08 },
		look = 0.9,
		keys = {
			{ at = 0, pose = thrown },
			{
				at = 0.2,
				pose = {
					RootJoint = { 12, 30, 4, -0.3, -0.9, 1.6 },
					RightHand = { 3.6, 7, -3 },
					Blade = { -26, 6, 0 },
					LeftHand = { -4.8, 7.6, 2.2 },
					Waist = { -10, -14, 0 },
					Stretch = { -0.4 },
					JawJoint = { -28, 0, 0 },
				},
				ease = "Over",
			},
			{ at = 0.55, pose = STANCE },
		},
	}

	-- Stuck: the cleaver driven into the floor to pull against, a heave that
	-- gets nowhere, a breath, and a harder one.
	local grip = { 4.6, 6.4, -2.2 }
	local dug = { -52, -10, 0 }
	local function haul(lean: number, back: number, yaw: number, strain: number): Pose
		return {
			RootJoint = { lean, yaw, 0, -0.2, -1 - strain, back },
			RightHand = grip,
			Blade = dug,
			LeftHand = { -1.4, 8.6 + strain * 0.4, -5.2 + back * 0.55 },
			Waist = { -lean * 0.9, -yaw * 0.4, 0 },
			Neck = { -lean * 0.4, 0, 0 },
			Stretch = { -0.4 + strain * 0.6 },
			JawJoint = { -4 - strain * 20, 0, 0 },
		}
	end
	poses.Stuck = {
		loop = true,
		life = 0.5,
		look = 0.35,
		planted = { RightHand = true, Blade = true },
		lag = { RootJoint = -0.03, Waist = 0.06 },
		keys = {
			{ at = 0, pose = haul(-6, -0.4, -20, 0) },
			{ at = 0.16, pose = haul(-12, -1, -16, 0.1) },
			{ at = 0.4, pose = haul(18, 1.4, -30, 0.8), ease = "Over" },
			{ at = 0.66, pose = haul(15, 1.2, -28, 0.7) },
			{ at = 0.95, pose = haul(-4, -0.2, -20, 0) },
			{ at = 1.15, pose = haul(-15, -1.4, -12, 0.1) },
			{ at = 1.38, pose = haul(27, 2.3, -36, 1.2), ease = "Over" },
			{ at = 1.52, pose = haul(24, 2.1, -33, 1.1) },
			{ at = 1.6, pose = haul(28, 2.4, -36, 1.2) },
			{ at = 1.7, pose = haul(24, 2.1, -34, 1) },
			{ at = 2, pose = haul(-6, -0.4, -20, 0) },
		},
	}
	-- It comes loose all at once, and he goes with it.
	poses.TearOut = {
		lag = { RootJoint = -0.02, Waist = 0.08, Blade = 0.05 },
		look = 0.2,
		keys = {
			{ at = 0, pose = haul(24, 2.1, -34, 1) },
			{
				at = 0.17,
				pose = {
					RootJoint = { 28, 48, 10, -0.6, 0.6, 3.6 },
					RightHand = { 5.6, 9, -1.6 },
					Blade = { 10, -40, 0 },
					LeftHand = { -5.6, 12.6, 3.4 },
					Waist = { -24, -24, 0 },
					Neck = { 10, 0, 0 },
					Stretch = { 0.8 },
					JawJoint = { -30, 0, 0 },
				},
				ease = "Settle",
			},
			{
				at = 0.46,
				pose = {
					RootJoint = { -16, 18, -4, 0.2, -2.2, 1.6 },
					RightHand = { 4.6, 5.6, -2.4 },
					Blade = { -38, -10, 0 },
					LeftHand = { -4.6, 6.4, -2 },
					Waist = { 16, -6, 0 },
					Stretch = { -0.8 },
					JawJoint = { -10, 0, 0 },
				},
			},
			{ at = 0.85, pose = STANCE },
		},
	}
end

-- Grave Slam: sinks, springs up with the cleaver swung back over his head,
-- hangs there, and comes down with all of it.
do
	local jump, land = slam.events.Jump, slam.events.Land
	poses.GraveSlam = {
		lag = { Waist = 0.05, Neck = 0.03, LeftHand = 0.01 },
		life = 0.05,
		look = 0.7,
		keys = {
			{ at = 0, pose = STANCE },
			{
				at = jump - 0.15,
				pose = {
					RootJoint = { -26, -10, 0, 0, -3.8, -0.8 },
					RightHand = { 5, 4.6, 2.4 },
					Blade = { -14, -152, 0 },
					LeftHand = { -4.8, 4.6, 2.6 },
					Waist = { 34, 0, 0 },
					Stretch = { -0.9 },
				},
			},
			{
				at = jump - 0.02,
				pose = {
					RootJoint = { -30, -10, 0, 0, -4.4, -1 },
					RightHand = { 5, 4.8, 3 },
					Blade = { -8, -160, 0 },
					LeftHand = { -4.8, 4.8, 3.2 },
					Waist = { 38, 0, 0 },
					Stretch = { -1.2 },
					JawJoint = { -6, 0, 0 },
				},
			},
			{
				at = jump + 0.12,
				pose = {
					RootJoint = { -4, 0, 0, 0, 0, 0 },
					RightHand = { 3.6, 13.4, -3.6 },
					Blade = { 50, -20, 0 },
					LeftHand = { -2.6, 13.2, -3.6 },
					Waist = { -12, 0, 0 },
					Stretch = { 1.4 },
					JawJoint = { -18, 0, 0 },
				},
			},
			{
				at = jump + 0.32,
				pose = {
					RootJoint = { 16, 0, 0, 0, 0.4, 0.8 },
					RightHand = { 1, 17, 0.4, 30 },
					Blade = { 116, 34, 0 },
					LeftHand = { -0.8, 16.2, 0.2, 30 },
					Waist = { -26, 0, 0 },
					Neck = { -6, 0, 0 },
					Stretch = { 0.7 },
					JawJoint = { -22, 0, 0 },
				},
			},
			{
				at = land - 0.14,
				pose = {
					RootJoint = { 24, 0, 0, 0, 0.6, 1.3 },
					RightHand = { 1, 16.8, 2, 30 },
					Blade = { 142, 22, 0 },
					LeftHand = { -0.8, 16.4, 1.6, 30 },
					Waist = { -34, 0, 0 },
					Neck = { -10, 0, 0 },
					Stretch = { 0.9 },
					JawJoint = { -30, 0, 0 },
				},
			},
			{
				at = land - 0.05,
				pose = {
					RootJoint = { -10, 0, 0, 0, -0.6, -0.4 },
					RightHand = { 0.9, 13.4, -4.6, 10 },
					Blade = { 58, 6, 0 },
					LeftHand = { -0.8, 12.8, -3.8, 10 },
					Waist = { -6, 0, 0 },
					Stretch = { 0.8 },
					JawJoint = { -34, 0, 0 },
				},
			},
			{
				at = land,
				pose = {
					RootJoint = { -40, 0, 0, 0, -4, -1.6 },
					RightHand = { 0.8, 3.5, -7 },
					Blade = { -26, 0, 0 },
					LeftHand = { -0.7, 4, -6 },
					Waist = { 24, 0, 0 },
					Neck = { 20, 0, 0 },
					Stretch = { -0.8 },
					JawJoint = { -30, 0, 0 },
				},
			},
			-- He sinks further into it, and drags it out.
			{
				at = land + 0.1,
				pose = {
					RootJoint = { -46, 0, 0, 0, -4.9, -1.8 },
					RightHand = { 0.8, 2.9, -7 },
					Blade = { -24, 0, 0 },
					LeftHand = { -0.7, 3.4, -6 },
					Waist = { 34, 0, 0 },
					Neck = { 24, 0, 0 },
					Stretch = { -1.4 },
					JawJoint = { -14, 0, 0 },
				},
			},
			{
				at = land + 0.3,
				pose = {
					RootJoint = { -38, -4, 0, 0, -3.8, -1.4 },
					RightHand = { 1.2, 3.6, -6.6 },
					Blade = { -26, 0, 0 },
					LeftHand = { -1.4, 4.4, -5.6 },
					Waist = { 26, 0, 0 },
					Neck = { 16, 0, 0 },
					Stretch = { -0.6 },
					JawJoint = { -8, 0, 0 },
				},
			},
			{ at = slam.length + 0.08, pose = STANCE },
		},
	}
end

-- A quick leap: to the middle, or away to make room.
poses.Leap = {
	lag = { Waist = 0.05, RightHand = 0.03, Blade = 0.06, LeftHand = 0.05 },
	life = 0.05,
	keys = {
		{ at = 0, pose = STANCE },
		{
			at = 0.17,
			pose = {
				RootJoint = { -22, -10, 0, 0, -3.4, 0 },
				RightHand = { 4.6, 4.8, 1.6 },
				Blade = { -20, -120, 0 },
				LeftHand = { -4.6, 4.8, 1.6 },
				Waist = { 26, 0, 0 },
				Stretch = { -1 },
			},
		},
		{
			at = 0.34,
			pose = {
				RootJoint = { -8, -8, 0, 0, 0.4, 0 },
				RightHand = { 6, 9.4, 1.6 },
				Blade = { -30, -100, 0 },
				LeftHand = { -6, 11, 0.6 },
				Waist = { -14, 0, 0 },
				Stretch = { 1.2 },
				JawJoint = { -10, 0, 0 },
			},
		},
		{
			at = 0.62,
			pose = {
				RootJoint = { 9, -12, 0, 0, 0.2, 0.4 },
				RightHand = { 6.4, 10.4, 0 },
				Blade = { -24, -80, 0 },
				LeftHand = { -6, 11.6, -1.4 },
				Waist = { 10, 0, 0 },
				Stretch = { 0.2 },
			},
		},
		{
			at = 0.84,
			pose = {
				RootJoint = { -20, -14, 0, 0, -3.2, -0.4 },
				RightHand = { 4.6, 5.2, -1.6 },
				Blade = { -30, -20, 0 },
				LeftHand = { -4, 4.6, -3.6 },
				Waist = { 22, 0, 0 },
				Stretch = { -1.2 },
			},
			ease = "Hit",
		},
		{ at = 1.2, pose = STANCE },
	},
}

-- On his knees over the planted cleaver, head bowed.
local KNEEL: Pose = {
	RootJoint = { -20, 0, 0, 0, -4.4, 0.6 },
	RightHand = { 0.5, 8, -4.2, 16 },
	Blade = { -88, 0, 0 },
	LeftHand = { -0.6, 8.6, -4, 16 },
	Neck = { -30, 0, 0 },
	Waist = { 46, 0, 0 },
	Stretch = { -0.5 },
}
local PLANTED = { RightHand = true, Blade = true, LeftHand = true }

poses.Dormant = {
	hold = true,
	life = 0.35,
	look = 0,
	planted = PLANTED,
	keys = { { at = 0, pose = KNEEL } },
}

-- Shackle Ward: draws himself up tall over the cleaver and drives it into
-- the floor with his whole weight. He stays down behind it.
do
	local down = ward.events.Kneel
	poses.ShackleWard = {
		hold = true,
		life = 0.35,
		look = 0,
		planted = PLANTED,
		lag = { Waist = 0.05, Neck = 0.04, RootJoint = 0.01 },
		keys = {
			{ at = 0, pose = STANCE },
			{
				at = 0.14,
				pose = with(STANCE, {
					RootJoint = { -12, -8, 0, 0, -1.8, 0 },
					RightHand = { 3, 5, -2.6 },
					Blade = { -50, -4, 0 },
					Stretch = { -0.6 },
				}),
			},
			{
				at = down - 0.28,
				pose = {
					RootJoint = { 12, 0, 0, 0, 1.6, 0.4 },
					RightHand = { 0.6, 16.6, -2.4, 24 },
					Blade = { -80, 0, 0 },
					LeftHand = { -0.7, 17.2, -2.2, 24 },
					Neck = { 12, 0, 0 },
					Waist = { -18, 0, 0 },
					Stretch = { 1 },
					JawJoint = { -20, 0, 0 },
				},
			},
			{
				at = down - 0.13,
				pose = {
					RootJoint = { 15, 0, 0, 0, 2, 0.7 },
					RightHand = { 0.6, 17.2, -2, 24 },
					Blade = { -78, 0, 0 },
					LeftHand = { -0.7, 17.8, -1.8, 24 },
					Neck = { 16, 0, 0 },
					Waist = { -22, 0, 0 },
					Stretch = { 1.2 },
					JawJoint = { -26, 0, 0 },
				},
			},
			{ at = down, pose = with(KNEEL, { Stretch = { -0.2 } }), ease = "Hit" },
			{
				at = down + 0.12,
				pose = with(KNEEL, {
					RootJoint = { -27, 0, 0, 0, -5.3, 0.4 },
					Neck = { -38, 0, 0 },
					Stretch = { -1.3 },
				}),
				ease = "Settle",
			},
			{ at = down + 0.5, pose = KNEEL },
		},
	}
end

-- The roar itself, from the moment it breaks out of him at `from`: thrown wide
-- open, then shaking with it, less and less.
local function roaring(from: number): { Key }
	local wide: Pose = {
		RootJoint = { 19, 0, 0, 0, 1.4, 0.8 },
		RightHand = { 7.8, 12, -1.6, -20 },
		Blade = { 30, -66, 0 },
		LeftHand = { -7.6, 13.4, -2, -30 },
		Neck = { 26, 0, 0 },
		Waist = { -24, 0, 0 },
		Stretch = { 1.1 },
		JawJoint = { -42, 0, 0 },
	}
	local keys: { Key } = { { at = from, pose = wide, ease = "Settle" } }
	for index = 1, 11 do
		local side = if index % 2 == 0 then 1 else -1
		local much = side * (1 - index / 14)
		table.insert(keys, {
			at = from + index * 0.075,
			pose = with(wide, {
				RootJoint = { 20 + much * 1.6, much * 1.2, much, 0, 1.6 + much * 0.12, 0.9 },
				Neck = { 27 + much * 2.5, much * 3, 0 },
				RightHand = { 7.9, 12.2 + much * 0.3, -1.6, -20 },
				LeftHand = { -7.7, 13.6 - much * 0.3, -2, -30 },
				JawJoint = { -43 + much * 4, 0, 0 },
			}),
		})
	end
	return keys
end

-- He wakes: sinks over the blade as if to breathe in, then up and wide open,
-- a roar that shakes him from his jaw to his hands.
do
	local keys: { Key } = {
		{ at = 0, pose = KNEEL },
		{
			at = 0.42,
			pose = with(KNEEL, {
				RootJoint = { -30, 0, 0, 0, -5.4, 0.4 },
				Neck = { -36, 0, 0 },
				Stretch = { -1.4 },
			}),
		},
		{
			at = 0.78,
			pose = {
				RootJoint = { -18, 0, 0, 0, -1.8, -0.4 },
				RightHand = { 2.6, 9, -5 },
				Blade = { -46, 4, 0 },
				LeftHand = { -2.6, 9, -5 },
				Neck = { -14, 0, 0 },
				Waist = { 14, 0, 0 },
				Stretch = { 0.4 },
				JawJoint = { -8, 0, 0 },
			},
		},
	}
	for _, key in roaring(1.05) do
		table.insert(keys, key)
	end
	table.insert(keys, {
		at = 2.08,
		pose = {
			RootJoint = { -17, -8, 0, 0, -1.8, -1.4 },
			RightHand = { 5.2, 6, -2.4 },
			Blade = { -30, -24, 0 },
			LeftHand = { -5, 7, -3.2 },
			Waist = { 16, 0, 0 },
			Stretch = { -0.5 },
			JawJoint = { -16, 0, 0 },
		},
	})
	table.insert(keys, { at = 2.5, pose = STANCE })
	poses.Roar = {
		lag = { Waist = 0.05, RightHand = 0.03, Blade = 0.07, LeftHand = 0.05 },
		life = 0.05,
		look = 0,
		keys = keys,
	}
end

-- The ward broke: he sways over the cleaver, holding his skull.
do
	local function daze(pitch: number, roll: number, x: number, drop: number): Pose
		return {
			RootJoint = { pitch, roll * 0.8, roll, x, drop, 0 },
			RightHand = { 4.4, 5.4, -3.6 },
			Blade = { -37, 6, 0 },
			LeftHand = { -1.7 + x, 11.6 + drop * 0.6, -3.6, 30 },
			Neck = { -20 + pitch * 0.3, 0, roll * 1.6 },
			Waist = { -pitch * 1.2, 0, -roll },
			Stretch = { -0.5 },
			JawJoint = { -14, 0, 0 },
		}
	end
	poses.Stunned = {
		loop = true,
		life = 0.6,
		look = 0,
		planted = { RightHand = true, Blade = true },
		lag = { Neck = 0.12, Waist = 0.1 },
		keys = {
			{ at = 0, pose = daze(-20, -8, 0.8, -2.8) },
			{ at = 0.6, pose = daze(-26, 0, 0, -3.5) },
			{ at = 1.2, pose = daze(-18, 9, -0.9, -2.6) },
			{ at = 1.75, pose = daze(-27, 2, -0.1, -3.6) },
			{ at = 2.4, pose = daze(-20, -8, 0.8, -2.8) },
		},
	}
	-- He comes round: sags once more, rattles his skull clear, and rises.
	local function shaken(yaw: number, up: number): Pose
		return {
			RootJoint = { -22 + 8 * up, yaw * -0.25, 0, 0, -3.2 + 1.3 * up, 0 },
			RightHand = { 4.4, 5.4, -3.6 },
			Blade = { -37, 6, 0 },
			LeftHand = { -3.4, 8 + up, -3.6 },
			Neck = { -16 + 10 * up, yaw, yaw * 0.35 },
			Waist = { 24 - 12 * up, yaw * 0.15, 0 },
			Stretch = { -0.4 + 0.4 * up },
			JawJoint = { -16, 0, 0 },
		}
	end
	poses.Recover = {
		look = 0,
		life = 0.3,
		planted = { RightHand = true, Blade = true },
		lag = { Neck = 0.02, Waist = 0.05, LeftHand = 0.05 },
		keys = {
			{ at = 0, pose = daze(-24, 0, 0, -3.2) },
			{ at = 0.2, pose = daze(-31, 0, 0, -4.2) },
			{ at = 0.32, pose = shaken(26, 0) },
			{ at = 0.42, pose = shaken(-24, 0.2) },
			{ at = 0.52, pose = shaken(18, 0.4) },
			{ at = 0.62, pose = shaken(-10, 0.7) },
			{
				at = 0.8,
				pose = with(STANCE, {
					RootJoint = { 6, -10, 0, 0, 0.6, 0.5 },
					Neck = { 8, 0, 0 },
					Stretch = { 0.6 },
				}),
			},
			{ at = 1.05, pose = STANCE },
		},
	}
end

-- Chain Whirl: winds up low, then spins behind the chain, leaning back
-- against its pull and rising and falling with every turn.
do
	local first = whirl.events.Sweep1
	local turn = whirl.events.Sweep2 - first
	local passes = Castellan.WHIRL.PASSES
	local function spun(turns: number, high: number): Pose
		return {
			RootJoint = { 9, 360 * turns, 4, 0, -1.5 + high, 0.8 },
			RightHand = { 6.8, 8.6 + high, 2 },
			Blade = { -4, -120, -70 },
			LeftHand = { -1.4, 7 + high * 0.6, -6 },
			Waist = { -8, -14, 0 },
			Stretch = { 0.3 },
			JawJoint = { -20, 0, 0 },
		}
	end
	local keys: { Key } = {
		{ at = 0, pose = STANCE },
		{
			at = 0.2,
			pose = with(STANCE, {
				RootJoint = { -9, 14, 0, 0, -1.4, 0 },
				LeftHand = { -5, 6.4, -1.6 },
				Stretch = { -0.4 },
			}),
		},
		{
			at = first - 0.5,
			pose = {
				RootJoint = { -4, -78, 0, 0, -1.8, 0.2 },
				RightHand = { 3, 7.6, 4.8 },
				Blade = { -10, 160, 0 },
				LeftHand = { 3.6, 6.6, -3.4 },
				Waist = { 6, 30, 0 },
				Stretch = { -0.4 },
			},
		},
		{
			at = first - 0.2,
			pose = {
				RootJoint = { -8, -106, 0, 0, -2.8, 0.2 },
				RightHand = { 0.4, 7.4, 5.4 },
				Blade = { -10, 130, 0 },
				LeftHand = { 4.6, 5.8, -1.4 },
				Waist = { 10, 36, 0 },
				Stretch = { -0.9 },
				JawJoint = { -10, 0, 0 },
			},
		},
	}
	for index = 0, passes do
		table.insert(keys, { at = first + turn * index, pose = spun(index, 0) })
		if index < passes then
			local half = spun(index + 0.5, 0.9)
			-- (Half way round: the same pose, seen from behind.)
			for _, name in { "RightHand", "LeftHand" } do
				local spot = half[name]
				half[name] = { -spot[1], spot[2], -spot[3] }
			end
			half.Blade = { -4, 60, -70 }
			table.insert(keys, { at = first + turn * (index + 0.5), pose = half })
		end
	end
	local done = 360 * passes
	table.insert(keys, {
		at = first + turn * passes + 0.2,
		pose = {
			RootJoint = { -8, done + 48, 4, 0, -2.4, 0 },
			RightHand = { 3, 6.2, -5 },
			Blade = { -20, 20, -40 },
			LeftHand = { -5.4, 7, 1 },
			Waist = { 14, -26, 0 },
			Stretch = { -0.6 },
			JawJoint = { -10, 0, 0 },
		},
	})
	table.insert(keys, {
		at = whirl.length + 0.15,
		pose = with(STANCE, { RootJoint = { -5, done - 16, 0, 0, -0.5, 0 } }),
	})
	poses.ChainWhirl = {
		lag = { Waist = 0.05, RightHand = 0.02 },
		life = 0.05,
		look = 0.25,
		keys = keys,
	}
end

-- Gravefire: gathers it out of the ground, lifts it overhead, rising with
-- the strain of it, and drives it back down.
do
	local ignite = fire.events.Ignite
	local function raised(share: number, shake: number): Pose
		return {
			RootJoint = { 8 + 9 * share + shake, shake, shake * 0.6, 0, 1 + 2.4 * share, 0.4 },
			RightHand = { 0.7 + shake * 0.1, 14.6 + 3.8 * share, -3 + 1.4 * share, 24 },
			Blade = { -84 + shake, 0, 0 },
			LeftHand = { -0.7 + shake * 0.1, 15.2 + 3.8 * share, -2.8 + 1.4 * share, 24 },
			Neck = { 6 + 12 * share, shake * 2, 0 },
			Waist = { -10 - 12 * share, 0, 0 },
			Stretch = { 0.5 + 0.7 * share },
			JawJoint = { -10 - 22 * share + shake * 2, 0, 0 },
		}
	end
	local keys: { Key } = {
		{ at = 0, pose = STANCE },
		{
			at = 0.36,
			pose = {
				RootJoint = { -28, 0, 0, 0, -4.4, -0.6 },
				RightHand = { 2.4, 4.6, -5 },
				Blade = { -34, 20, 0 },
				LeftHand = { -2.6, 3.4, -5 },
				Neck = { -10, 0, 0 },
				Waist = { 34, 0, 0 },
				Stretch = { -1 },
			},
		},
		{ at = 0.95, pose = raised(0, 0) },
	}
	for index = 1, 7 do
		local side = if index % 2 == 0 then 1 else -1
		table.insert(
			keys,
			{ at = 0.95 + index * 0.115, pose = raised(index / 8, side * index * 0.16) }
		)
	end
	for _, key in
		{
			{ at = ignite - 0.14, pose = raised(1.1, 0) },
			{
				at = ignite,
				pose = {
					RootJoint = { -32, 0, 0, 0, -4.4, -0.8 },
					RightHand = { 0.6, 7.6, -5.4, 16 },
					Blade = { -86, 0, 0 },
					LeftHand = { -0.6, 8.2, -5.2, 16 },
					Neck = { 14, 0, 0 },
					Waist = { 38, 0, 0 },
					Stretch = { -0.4 },
					JawJoint = { -36, 0, 0 },
				},
				ease = "Hit",
			},
			{
				at = ignite + 0.12,
				pose = {
					RootJoint = { -37, 0, 0, 0, -5.4, -1 },
					RightHand = { 0.6, 7, -5.4, 16 },
					Blade = { -86, 0, 0 },
					LeftHand = { -0.6, 7.6, -5.2, 16 },
					Neck = { 20, 0, 0 },
					Waist = { 44, 0, 0 },
					Stretch = { -1.4 },
					JawJoint = { -28, 0, 0 },
				},
				ease = "Settle",
			},
			{
				at = ignite + 0.34,
				pose = {
					RootJoint = { -30, 0, 0, 0, -4.4, -0.8 },
					RightHand = { 0.7, 7.4, -5.4, 16 },
					Blade = { -84, 0, 0 },
					LeftHand = { -0.8, 8, -5, 16 },
					Neck = { 16, 0, 0 },
					Waist = { 36, 0, 0 },
					Stretch = { -0.6 },
					JawJoint = { -10, 0, 0 },
				},
			},
			{ at = fire.length + 0.1, pose = STANCE },
		} :: { Key }
	do
		table.insert(keys, key)
	end
	poses.Gravefire = {
		planted = PLANTED,
		lag = { Waist = 0.05, Neck = 0.04 },
		life = 0.1,
		look = 0,
		keys = keys,
	}
end

-- The last blow: it rocks him back, his strength goes, he reaches out for his
-- throne, and then what's in him tears itself free.
poses.Death = {
	hold = true,
	life = 0.2,
	look = 0,
	lag = { Waist = 0.07, Neck = 0.05, RightHand = 0.05, Blade = 0.1, LeftHand = 0.04 },
	keys = {
		{ at = 0, pose = STANCE },
		{
			at = 0.14,
			pose = {
				RootJoint = { 26, 14, -8, 0.4, 0.2, 2 },
				RightHand = { 6.4, 8.6, 0 },
				Blade = { 6, -60, 0 },
				LeftHand = { -5.8, 9.6, -2 },
				Neck = { 26, 0, 10 },
				Waist = { -22, 0, 0 },
				Stretch = { 0.6 },
				JawJoint = { -34, 0, 0 },
			},
			ease = "Settle",
		},
		{
			at = 0.62,
			pose = {
				RootJoint = { -28, -6, 8, -0.3, -3.8, 0.4 },
				RightHand = { 4.6, 4.8, -3 },
				Blade = { -30, -20, 20 },
				LeftHand = { -2, 6.6, -3.4 },
				Neck = { -28, 0, -8 },
				Waist = { 34, 0, 0 },
				Stretch = { -1.1 },
				JawJoint = { -10, 0, 0 },
			},
		},
		{
			at = 1.15,
			pose = {
				RootJoint = { -18, 10, 4, 0, -4, 0 },
				RightHand = { 5, 4.4, -1.6 },
				Blade = { -28, -40, 50 },
				LeftHand = { -3, 11, -5.4 },
				Neck = { 14, 0, 6 },
				Waist = { 30, 0, 0 },
				Stretch = { -0.4 },
				JawJoint = { -16, 0, 0 },
			},
		},
		{
			at = 1.45,
			pose = {
				RootJoint = { -30, 4, 0, 0, -4.8, 0 },
				RightHand = { 4.4, 4, -1.8 },
				Blade = { -26, -50, 60 },
				LeftHand = { -3.4, 5.4, -3.4 },
				Neck = { -34, 0, 0 },
				Waist = { 38, 0, 0 },
				Stretch = { -1.4 },
				JawJoint = { -4, 0, 0 },
			},
		},
		{
			at = 2.2,
			pose = {
				RootJoint = { 26, 0, 0, 0, 4, 0.6 },
				RightHand = { 7, 14.6, 2 },
				Blade = { -60, -80, 60 },
				LeftHand = { -7, 15, 2 },
				Neck = { 34, 0, 0 },
				Waist = { -34, 0, 0 },
				Stretch = { 1.8 },
				JawJoint = { -44, 0, 0 },
			},
			ease = "Hit",
		},
	},
}

local CastellanPoses = {}
CastellanPoses.MOTIONS = poses
CastellanPoses.LASSO = LASSO
CastellanPoses.KNEEL = KNEEL
CastellanPoses.roaring = roaring

-- What he does all the time: breathing, riding the air, leaning into the way
-- he goes with the cleaver dragged behind, and leaning back to stop.
local function life(going: Performer.Going): Pose
	local now = going.now
	local breath = math.sin(now * 1.75)
	local after = math.sin(now * 1.75 - 0.7) -- his arms, a moment later
	local drift = math.sin(now * 0.83)
	local ahead = math.clamp(going.forward / 18, -1, 1.2)
	local glide = math.max(ahead, 0)
	-- He pulls himself along in surges, not evenly.
	local surge = math.sin(now * 7) * glide
	local follow = math.sin(now * 7 - 0.9) * glide
	local side = math.clamp(going.side / 18, -1, 1)
	local push = math.clamp(going.speedingUp / 70, -1, 1)
	local turning = math.clamp(going.turning / 240, -1, 1)
	return {
		RootJoint = {
			breath * 1.1 - 15 * ahead - 9 * push - 2.5 * surge,
			drift * 3 - 6 * glide,
			drift * 1.4 - 9 * side + 10 * turning,
			0,
			breath * 0.32 - 0.7 * glide + 0.25 * follow,
			-0.4 * surge,
		},
		Neck = { breath * -0.8 + 6 * glide, 0, drift * 2.5 },
		Waist = { breath * 1.5 - 10 * glide, 0, 0 },
		JawJoint = { -2.5 + 2.5 * after - 5 * glide, 0, 0 },
		Stretch = { breath * 0.14 + 0.15 * surge },
		-- (Hands move with his chest; these are on top.)
		RightHand = {
			0.12 * after + 0.7 * glide - 0.5 * turning,
			0.22 * after + 0.2 * follow,
			2.6 * glide - 1.8 * push + 0.12 * drift,
		},
		Blade = { -78 * glide + 3 * after - 8 * follow + 20 * push, -10 * turning, 0 },
		LeftHand = {
			-0.12 * after - 0.5 * turning,
			0.26 * after + 0.6 * glide + 0.3 * surge,
			-0.9 * glide - 2.2 * push - 0.5 * surge,
		},
	}
end

CastellanPoses.SPEC = {
	stance = STANCE,
	life = life,
	head = "Neck",
	height = 5.9 * 1.7,
	arms = {
		{
			shoulder = "RightShoulder",
			elbow = "RightElbow",
			grip = "WeaponGrip",
			hand = "RightHand",
			aim = "Blade",
			side = 1,
		},
		{
			shoulder = "LeftShoulder",
			elbow = "LeftElbow",
			grip = "HookGrip",
			hand = "LeftHand",
			side = -1,
		},
	},
	stretch = {
		Neck = { 0, 0, 0, 0, 0.35, 0 },
		RightShoulder = { 0, 0, 0, 0, 0.22, 0 },
		LeftShoulder = { 0, 0, 0, 0, 0.22, 0 },
		Waist = { 0, 0, 0, 0, -0.45, 0 },
		Tail2Joint = { 0, 0, 0, 0, -0.6, 0 },
		Tail3Joint = { 0, 0, 0, 0, -0.8, 0 },
	},
	hangs = {
		{
			joint = "CapeJoint",
			length = 4,
			pull = 34,
			drag = 1.3,
			heft = 0.12,
			quick = 9,
			damp = 0.42,
			trail = 5,
			sway = 2.5,
			pitch = { -96, 3 },
			roll = 34,
		},
		{
			joint = "Cape2Joint",
			length = 3,
			pull = 26,
			drag = 1.3,
			heft = 0.1,
			quick = 7,
			damp = 0.34,
			trail = 4,
			sway = 5,
			pitch = { -70, 34 },
			roll = 34,
		},
		{
			joint = "Tail2Joint",
			length = 2.4,
			pull = 26,
			drag = 1,
			heft = 0.06,
			quick = 8,
			damp = 0.5,
			trail = 4,
			sway = 4,
			pitch = { -64, 44 },
			roll = 40,
		},
		{
			joint = "Tail3Joint",
			length = 2,
			pull = 20,
			drag = 1.1,
			heft = 0.05,
			quick = 6.5,
			damp = 0.38,
			trail = 3,
			sway = 8,
			pitch = { -70, 60 },
			roll = 46,
		},
		{
			joint = "HookGrip",
			length = 2.2,
			pull = 60,
			drag = 0.5,
			heft = 0.5,
			quick = 6.2,
			damp = 0.14,
			pitch = { -110, 110 },
			roll = 80,
		},
	},
} :: Performer.Spec

return CastellanPoses
