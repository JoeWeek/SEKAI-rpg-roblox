--!strict
-- How the Castellan gets out of the ravine and onto his feet (his opening,
-- CastellanIntro): one long motion for Performer, and when everything in the
-- scene happens. Times are seconds into the scene.
--
-- He stays put as far as the server knows, in the middle of the hall facing
-- the door, so places here are from the floor there: x to his right, y up,
-- -z ahead of him. The ravine's near edge is at z = +4, behind him.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local CastellanPoses = require(script.Parent.CastellanPoses)
local Performer = require(script.Parent.Performer)

type Pose = Performer.Pose
type Key = Performer.Key

local CUES = table.freeze({
	-- The hall
	OUT = 0.5, -- the first fire goes out...
	OUT_LAST = 2.1, -- ...and the last
	GREEN = 2.75, -- they come back green
	-- The floor
	CRACK = 3.5,
	CRACKED = 5,
	TEAR = 5.35,
	-- Him
	EYES = 7.35, -- they open, far down
	THROW = 8.45, -- the hook leaves his hand
	BITE = 8.85, -- and catches on the floor
	CHOP = 10, -- the cleaver comes down over the edge
	FACE = 10.45, -- he looks over it
	SLIP = 11, -- the edge gives way
	CAUGHT = 11.32,
	GRAB = 11.78, -- his hand on the floor
	OVER = 12.35, -- he's out as far as his chest
	DRAG1 = 12.95, -- pulls himself along...
	DRAG2 = 13.6, -- ...twice
	KNEEL = 14.05, -- the cleaver planted, on his knees
	CLOSE = 13.7, -- the first stone comes back up
	CLOSED = 15.95, -- the last one locks
	STAND = 14.75, -- starts to get up
	TALL = 15.9,
	ROAR = 16.65,
	LENGTH = Castellan.OPENING.LENGTH,
})

-- Where the hook bites the floor, and where the chain bends over the edge.
local HOOK_AT = Vector3.new(-3.5, 1.3, -3.4) -- (its barb curls down into the stone)
local LIP = Vector3.new(-3.1, 0.2, 4)

local STANCE = CastellanPoses.SPEC.stance

local function with(pose: Pose, changes: Pose): Pose
	local changed = table.clone(pose)
	for name, turn in changes do
		changed[name] = turn
	end
	return changed
end

local keys: { Key } = {}
local function key(at: number, pose: Pose, ease: Performer.Ease?)
	table.insert(keys, { at = at, pose = pose, ease = ease })
end

-- Down in the dark: hand over hand up the wall, looking up.
local function clinging(y: number, side: number): Pose
	local left, right = if side < 0 then 1.7 else -1, if side < 0 then -1 else 1.7
	return {
		RootJoint = { 14, side * 9, side * 7, side * 0.5, y, 9 },
		RightHand = { 2.8, y + 15 + right * 1.3, 5.6 },
		Blade = { 74, 14, 0 },
		LeftHand = { -2.8, y + 15 + left * 1.3, 5.4 },
		Neck = { 42, side * -8, 0 },
		Waist = { -14, 0, side * -6 },
		Stretch = { 0.4 + math.abs(side) * 0.3 },
		JawJoint = { -10, 0, 0 },
	}
end
-- (Lower than the ravine's bottom, he can't be seen.)
key(CUES.EYES - 0.75, clinging(-76, 1))
key(CUES.EYES - 0.35, clinging(-68, -1))
key(CUES.EYES, clinging(-59, 1))
key(CUES.EYES + 0.34, clinging(-50.5, -1))
key(CUES.EYES + 0.66, clinging(-42.6, 1))

-- He sinks against the wall, whips the hook up past his head...
key(CUES.THROW - 0.16, {
	RootJoint = { 6, -26, -8, 0.4, -40.6, 8.6 },
	RightHand = { 3, -26, 5.6 },
	Blade = { 72, 10, 0 },
	LeftHand = { -4, -34.5, 9 },
	Neck = { 38, 14, 0 },
	Waist = { 8, -10, 0 },
	Stretch = { -0.8 },
	JawJoint = { -6, 0, 0 },
})
key(CUES.THROW + 0.08, {
	RootJoint = { 20, 22, 8, -0.6, -36.4, 8.8 },
	RightHand = { 3, -23, 5.6 },
	Blade = { 60, 10, 0 },
	LeftHand = { -2.6, -20.4, 6.4 },
	Neck = { 40, -6, 0 },
	Waist = { -20, 10, 0 },
	Stretch = { 1.4 },
	JawJoint = { -34, 0, 0 },
})
-- ...it bites; he tests it, and drops his weight on it.
key(CUES.BITE + 0.1, {
	RootJoint = { 10, 10, 6, -0.6, -37.4, 9 },
	RightHand = { 3.4, -26, 6 },
	Blade = { 50, 10, 0 },
	LeftHand = { -2.8, -21.6, 6 },
	Neck = { 40, 0, 0 },
	Waist = { -8, 0, 0 },
	Stretch = { 0.6 },
	JawJoint = { -10, 0, 0 },
})
-- Up it goes, and he with it.
key(CUES.BITE + 0.4, {
	RootJoint = { 14, 4, 4, -0.4, -32.5, 8.6 },
	RightHand = { 4, -22.5, 7.6 },
	Blade = { 40, 0, 0 },
	LeftHand = { -2.8, -18.4, 5.6 },
	Neck = { 40, 0, 0 },
	Waist = { -10, 0, 0 },
	Stretch = { -0.6 },
	JawJoint = { -20, 0, 0 },
})
key(CUES.CHOP - 0.34, {
	RootJoint = { 14, -20, 2, -0.2, -17.4, 7.6 },
	RightHand = { 3.8, -1.4, 8.4 },
	Blade = { 118, -10, 0 },
	LeftHand = { -2.9, -3.4, 5.2 },
	Neck = { 34, 0, 0 },
	Waist = { -18, 0, 0 },
	Stretch = { 0.9 },
	JawJoint = { -24, 0, 0 },
})
key(CUES.CHOP - 0.14, {
	RootJoint = { 16, -24, 0, 0, -15.6, 7.8 },
	RightHand = { 3.8, 1.2, 8.2 },
	Blade = { 126, -8, 0 },
	LeftHand = { -2.9, -2.4, 5 },
	Neck = { 30, 0, 0 },
	Waist = { -22, 0, 0 },
	Stretch = { 1.2 },
	JawJoint = { -30, 0, 0 },
})
-- The cleaver, over the edge and into the floor.
local chopped: Pose = {
	RootJoint = { -4, 6, -4, 0.2, -15.4, 6.7 },
	RightHand = { 3.2, 1.1, 3.4 },
	Blade = { -7, 6, 0 },
	LeftHand = { -2.9, -1.8, 4.9 },
	Neck = { 14, 0, 0 },
	Waist = { 6, 0, 0 },
	Stretch = { 0.6 },
	JawJoint = { -26, 0, 0 },
}
key(CUES.CHOP, chopped, "Hit")
key(
	CUES.CHOP + 0.12,
	with(chopped, {
		RootJoint = { 2, 4, -3, 0.2, -16.3, 6.9 },
		Stretch = { 1.1 },
		JawJoint = { -12, 0, 0 },
	}),
	"Settle"
)
-- Horns, crown, eyes. He sees you.
local peering: Pose = {
	RootJoint = { -8, 0, 0, 0, -12.4, 6.1 },
	RightHand = { 3.2, 1.1, 3.3 },
	Blade = { -7, 6, 0 },
	LeftHand = { -2.9, 0.4, 4.2 },
	Neck = { 4, 0, 0 },
	Waist = { 4, 0, 0 },
	Stretch = { 0 },
	JawJoint = { -6, 0, 0 },
}
key(CUES.FACE, with(peering, { Neck = { -14, 0, 0 } }))
key(CUES.FACE + 0.3, with(peering, { RootJoint = { -8, 0, 2, 0, -11.6, 5.9 }, Neck = { 8, 6, 4 } }))
-- The edge breaks under the blade: he drops, and the chain holds him.
key(
	CUES.SLIP,
	with(peering, {
		RootJoint = { -8, 2, 0, 0, -11.7, 5.9 },
		Neck = { 6, 0, 0 },
		JawJoint = { -10, 0, 0 },
	})
)
key(CUES.CAUGHT, {
	RootJoint = { 16, -22, 17, -1.2, -17.2, 7.2 },
	RightHand = { 4.4, -0.4, 5 },
	Blade = { 24, 12, 0 },
	LeftHand = { -2.9, -2.2, 4.8 },
	Neck = { 22, 10, -10 },
	Waist = { -14, 0, -8 },
	Stretch = { 1.5 },
	JawJoint = { -38, 0, 0 },
}, "Hit")
key(CUES.CAUGHT + 0.16, {
	RootJoint = { 6, -8, 8, -0.8, -16.2, 6.9 },
	RightHand = { 4, 0.4, 4.4 },
	Blade = { 6, 10, 0 },
	LeftHand = { -2.9, -2, 4.8 },
	Neck = { 10, 4, -4 },
	Waist = { -4, 0, -4 },
	Stretch = { 0.4 },
	JawJoint = { -12, 0, 0 },
})
-- He gathers himself and heaves: a gauntlet slams down on the floor.
key(CUES.GRAB - 0.14, {
	RootJoint = { 10, 16, -4, 0, -12.6, 6 },
	RightHand = { 3.6, 1.1, 3.2 },
	Blade = { -7, 8, 0 },
	LeftHand = { -3.8, 4.2, 2.4 },
	Neck = { 12, 0, 0 },
	Waist = { -10, 0, 0 },
	Stretch = { 0.8 },
	JawJoint = { -28, 0, 0 },
})
key(CUES.GRAB, {
	RootJoint = { -12, 8, -3, 0, -11.4, 5.2 },
	RightHand = { 3.6, 1.1, 3 },
	Blade = { -7, 8, 0 },
	LeftHand = { -3.4, 0.9, 0.6, 26 },
	Neck = { 8, 0, 0 },
	Waist = { 8, 0, 0 },
	Stretch = { 0.4 },
	JawJoint = { -34, 0, 0 },
}, "Hit")
key(CUES.GRAB + 0.2, {
	RootJoint = { -20, 6, -2, 0, -10.6, 5 },
	RightHand = { 3.6, 1.1, 2.6 },
	Blade = { -7, 8, 0 },
	LeftHand = { -3.4, 0.8, 0.6, 30 },
	Neck = { 14, 0, 0 },
	Waist = { 14, 0, 0 },
	Stretch = { -0.5 },
	JawJoint = { -10, 0, 0 },
})
-- Over it, chest down on the stones.
key(CUES.OVER, {
	RootJoint = { -58, -4, 4, 0, -6.4, 3.4 },
	RightHand = { 3.6, 1.1, 0.6 },
	Blade = { -7, 8, 0 },
	LeftHand = { -3.4, 0.8, 0, 34 },
	Neck = { 34, 0, 0 },
	Waist = { -8, 0, 0 },
	Stretch = { 0.8 },
	JawJoint = { -30, 0, 0 },
})
key(CUES.OVER + 0.16, {
	RootJoint = { -64, -2, 3, 0, -7.2, 3 },
	RightHand = { 3.7, 1.1, 0.3 },
	Blade = { -7, 9, 0 },
	LeftHand = { -3.6, 0.8, -0.2, 34 },
	Neck = { 20, 0, 0 },
	Waist = { -4, 0, 0 },
	Stretch = { -0.6 },
	JawJoint = { -8, 0, 0 },
})
-- Drags himself along: a hand out, a pull; the cleaver out, a pull.
key(CUES.DRAG1 - 0.18, {
	RootJoint = { -60, 12, -4, 0, -6.6, 2.6 },
	RightHand = { 3.9, 1.1, 0.5 },
	Blade = { -7, 10, 0 },
	LeftHand = { -3, 0.9, -4, 20 },
	Neck = { 36, 0, 0 },
	Waist = { -10, 0, 0 },
	Stretch = { 0.9 },
	JawJoint = { -12, 0, 0 },
})
key(CUES.DRAG1 + 0.1, {
	RootJoint = { -52, -10, 4, -0.3, -6, 1.2 },
	RightHand = { 3.9, 1.3, -0.6 },
	Blade = { -9, 10, 0 },
	LeftHand = { -3, 0.8, -3.8, 34 },
	Neck = { 28, 0, 0 },
	Waist = { -4, 0, 0 },
	Stretch = { -0.5 },
	JawJoint = { -26, 0, 0 },
})
key(CUES.DRAG2 - 0.2, {
	RootJoint = { -44, -16, 5, 0, -5, 1.2 },
	RightHand = { 3, 2.6, -4.2 },
	Blade = { 4, 4, 0 },
	LeftHand = { -3.2, 0.9, -2.4, 34 },
	Neck = { 28, 6, 0 },
	Waist = { -6, 0, 0 },
	Stretch = { 0.6 },
	JawJoint = { -12, 0, 0 },
})
key(CUES.DRAG2, {
	RootJoint = { -40, 4, 0, 0, -4.8, 0.9 },
	RightHand = { 2.2, 3.4, -5 },
	Blade = { -40, 2, 0 },
	LeftHand = { -3.2, 1, -2.6, 34 },
	Neck = { 24, 0, 0 },
	Waist = { 6, 0, 0 },
	Stretch = { 0 },
	JawJoint = { -20, 0, 0 },
}, "Settle")
-- The cleaver stood on its point, both hands on it, head down: he breathes.
local KNEEL = CastellanPoses.KNEEL
key(CUES.KNEEL, with(KNEEL, { RootJoint = { -24, 0, 0, 0, -4.9, 0.6 }, Stretch = { -0.9 } }))
key(CUES.KNEEL + 0.3, with(KNEEL, { RootJoint = { -18, 0, 0, 0, -4.1, 0.6 }, Stretch = { 0 } }))
key(
	CUES.STAND,
	with(KNEEL, {
		RootJoint = { -30, 0, 0, 0, -5.4, 0.4 },
		Neck = { -38, 0, 0 },
		Stretch = { -1.3 },
	})
)
-- Up: his back first, the head last.
key(CUES.STAND + 0.5, {
	RootJoint = { -20, 0, 0, 0, -2.8, 0.5 },
	RightHand = { 0.5, 8.4, -4.2, 20 },
	Blade = { -88, 0, 0 },
	LeftHand = { -0.6, 9, -4, 20 },
	Neck = { -40, 0, 0 },
	Waist = { 26, 0, 0 },
	Stretch = { -0.2 },
	JawJoint = { -4, 0, 0 },
})
key(CUES.TALL - 0.22, {
	RootJoint = { 0, 0, 0, 0, 0.6, 0.4 },
	RightHand = { 1.4, 9.4, -4.2, 14 },
	Blade = { -80, 0, 0 },
	LeftHand = { -3.6, 7.6, -2.4 },
	Neck = { -26, 0, 0 },
	Waist = { -4, 0, 0 },
	Stretch = { 0.7 },
	JawJoint = { 0, 0, 0 },
})
key(CUES.TALL + 0.1, {
	RootJoint = { 7, 0, 0, 0, 1.4, 0.6 },
	RightHand = { 5.4, 8, -2 },
	Blade = { -40, -30, 0 },
	LeftHand = { -5.2, 7.6, -1.6 },
	Neck = { 6, 0, 0 },
	Waist = { -10, 0, 0 },
	Stretch = { 0.9 },
	JawJoint = { -2, 0, 0 },
})
-- Breath in...
key(CUES.ROAR - 0.24, {
	RootJoint = { -18, 0, 0, 0, -2.2, -0.4 },
	RightHand = { 3.4, 7.4, -4.6 },
	Blade = { -46, -4, 0 },
	LeftHand = { -3.4, 7.6, -4.6 },
	Neck = { -20, 0, 0 },
	Waist = { 18, 0, 0 },
	Stretch = { -1.1 },
	JawJoint = { -4, 0, 0 },
})
-- ...and out.
for _, roaring in CastellanPoses.roaring(CUES.ROAR) do
	table.insert(keys, roaring)
end
key(CUES.LENGTH - 0.45, {
	RootJoint = { -17, -8, 0, 0, -1.8, -1.4 },
	RightHand = { 5.2, 6, -2.4 },
	Blade = { -30, -24, 0 },
	LeftHand = { -5, 7, -3.2 },
	Waist = { 16, 0, 0 },
	Stretch = { -0.5 },
	JawJoint = { -16, 0, 0 },
})
key(CUES.LENGTH + 0.05, STANCE)

local MOTION: Performer.Motion = {
	planted = { RightHand = true, Blade = true, LeftHand = true },
	lag = { Neck = 0.04, Waist = 0.05, JawJoint = 0.02 },
	life = 0.12,
	look = 0,
	keys = keys,
}

-- Under the floor, before anyone has come in.
local BURIED: Performer.Motion = {
	planted = { RightHand = true, Blade = true, LeftHand = true },
	hold = true,
	life = 0,
	look = 0,
	keys = { { at = 0, pose = clinging(-76, 1) } },
}

return table.freeze({
	CUES = CUES,
	MOTION = MOTION,
	BURIED = BURIED,
	HOOK_AT = HOOK_AT,
	LIP = LIP,
})
