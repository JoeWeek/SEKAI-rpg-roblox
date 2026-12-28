--!strict
-- The castle ghosts' animations, made in code (RigPoser): how they hang in
-- the air, their swings, and how they flinch and come apart. The swings are
-- timed by Shared/Combat/Ghosts, so they land when the damage does.
--
-- They float, so a crouch or a lunge is the whole body moving (RootJoint).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)
local RigPoser = require(script.Parent.RigPoser)

type Turn = RigPoser.Turn
type Motion = RigPoser.Motion

export type Set = {
	strike: Motion,
	flinch: Motion,
	death: Motion,
}

local Back = Enum.EasingStyle.Back
local Quart = Enum.EasingStyle.Quart
local Out = Enum.EasingDirection.Out

local NONE: { [string]: Turn } = {}

local GhostPoses = {}

-- Seconds the lantern and the blade take to cross, half of it on each side
-- of the hit.
GhostPoses.SWEEP = table.freeze({ Ghost = 0.24, EliteGhost = 0.32 })

-- Ghost: draws the lantern back over its right shoulder, then swipes it
-- across you, body and all.
local function lanternSwipe(): Motion
	local strike = Ghosts.STRIKES.Ghost
	local hit = strike.windup
	local drawn: { [string]: Turn } = {
		RootJoint = { 8, -40, 0, 0, 0.35, 0.7 },
		Neck = { -6, 34, 0 },
		RightShoulder = { 72, -72, 0 },
		RightElbow = { 52, 0, 0 },
		LanternGrip = { -40, 0, 0 },
		LeftShoulder = { 66, -12, -8 },
		LeftElbow = { 26, 0, 0 },
		Waist = { 12, 10, 0 },
		Tail2Joint = { 10, 0, 0 },
	}
	local swept: { [string]: Turn } = {
		RootJoint = { -22, 46, 0, 0, -0.45, -2.2 },
		Neck = { 12, -36, 0 },
		RightShoulder = { 74, 50, 0 },
		RightElbow = { 8, 0, 0 },
		LanternGrip = { -26, 0, 0 },
		LeftShoulder = { -34, 0, -34 },
		LeftElbow = { 22, 0, 0 },
		Waist = { -18, -14, 0 },
		Tail2Joint = { -20, 0, 0 },
		Tail3Joint = { -18, 0, 0 },
	}
	return {
		keys = {
			{ at = 0, joints = NONE },
			{ at = hit * 0.55, joints = drawn, style = Back, direction = Out },
			-- (The lantern is right in front of it as it hits.)
			{ at = hit - GhostPoses.SWEEP.Ghost / 2, joints = drawn },
			{ at = hit + GhostPoses.SWEEP.Ghost / 2, joints = swept },
			{ at = hit + 0.24, joints = swept },
			{ at = strike.length + 0.1, joints = NONE },
		},
	}
end

-- Elite: hauls the greatsword round behind it and sweeps it all the way
-- across, low enough to catch a player.
local function greatsword(): Motion
	local strike = Ghosts.STRIKES.EliteGhost
	local hit = strike.windup
	local drawn: { [string]: Turn } = {
		RootJoint = { -4, -54, 0, 0, -0.3, 0.9 },
		Neck = { -4, 46, 0 },
		RightShoulder = { 48, -74, 0 },
		RightElbow = { 18, 0, 0 },
		WeaponGrip = { -36, 0, 0 },
		LeftShoulder = { 56, -26, -10 },
		LeftElbow = { 42, 0, 0 },
		Waist = { 8, 14, 0 },
		CapeJoint = { -10, 0, 8 },
	}
	-- A last bit of wind-up before it lets go.
	local coiled = table.clone(drawn)
	coiled.RootJoint = { -8, -64, 0, 0, -0.7, 1.2 }
	coiled.Neck = { -4, 54, 0 }
	coiled.RightShoulder = { 46, -78, 0 }
	local swept: { [string]: Turn } = {
		RootJoint = { -14, 56, 0, 0, -1.1, -2 },
		Neck = { 2, -46, 0 },
		RightShoulder = { 58, 62, 0 },
		RightElbow = { 4, 0, 0 },
		WeaponGrip = { -38, 0, 0 },
		LeftShoulder = { -34, 0, -46 },
		LeftElbow = { 30, 0, 0 },
		Waist = { -8, -18, 0 },
		CapeJoint = { -46, 0, -16 },
		Tail2Joint = { -18, 0, 0 },
		Tail3Joint = { -14, 0, 0 },
	}
	return {
		keys = {
			{ at = 0, joints = NONE },
			{ at = hit * 0.5, joints = drawn, style = Back, direction = Out },
			-- (The blade points straight ahead as it hits.)
			{ at = hit - GhostPoses.SWEEP.EliteGhost / 2, joints = coiled },
			{ at = hit + GhostPoses.SWEEP.EliteGhost / 2, joints = swept },
			{ at = hit + 0.36, joints = swept },
			{ at = strike.length + 0.15, joints = NONE },
		},
	}
end

-- Knocked back by a hit. `scale` is how much it gives.
local function flinch(scale: number): Motion
	return {
		keys = {
			{ at = 0, joints = NONE },
			{
				at = 0.07,
				joints = {
					RootJoint = { 16 * scale, 8 * scale, 0, 0, 0.15 * scale, 0.7 * scale },
					Neck = { -14 * scale, 0, 6 * scale },
					RightShoulder = { 18 * scale, 0, 20 * scale },
					LeftShoulder = { 18 * scale, 0, -20 * scale },
					Waist = { -18 * scale, 0, 0 },
				},
				direction = Out,
			},
			{ at = 0.34, joints = NONE },
		},
	}
end

-- Beaten: it jolts back, then hangs with its arms open and its head thrown
-- back while it comes apart.
local function death(rise: number): Motion
	return {
		hold = true,
		keys = {
			{ at = 0, joints = NONE },
			{
				at = 0.12,
				joints = {
					RootJoint = { -20, 0, 0, 0, -0.5, 0.6 },
					Neck = { -26, 0, 0 },
					RightShoulder = { 40, 0, 12 },
					LeftShoulder = { 40, 0, -12 },
					Waist = { 26, 0, 0 },
				},
				style = Quart,
				direction = Out,
			},
			{
				at = Ghosts.FADE_TIME * 0.75,
				joints = {
					RootJoint = { 18, 0, 0, 0, rise, 0.4 },
					Neck = { 34, 0, 0 },
					RightShoulder = { 26, 0, 72 },
					RightElbow = { 20, 0, 0 },
					LeftShoulder = { 26, 0, -72 },
					LeftElbow = { 20, 0, 0 },
					Waist = { -18, 0, 0 },
					Tail2Joint = { -10, 0, 0 },
				},
				direction = Out,
			},
		},
	}
end

local SETS: { [string]: Set } = {
	Ghost = { strike = lanternSwipe(), flinch = flinch(1), death = death(1.1) },
	EliteGhost = { strike = greatsword(), flinch = flinch(0.45), death = death(1.5) },
}

GhostPoses.SETS = SETS

-- How a ghost hangs in the air: a slow bob, its tail and cape drifting
-- behind, leaning into the way it moves. The plain ghost holds its lantern
-- out to see by. Each gets its own rhythm, so a group never bobs as one.
function GhostPoses.ambient(typeName: string): RigPoser.Ambient
	local phase = math.random() * 20
	local elite = typeName == "EliteGhost"
	local fullSpeed = if elite then 15 else 17
	local bobHeight = if elite then 0.26 else 0.22
	local forward, side, last = 0, 0, os.clock()
	return function(now: number, model: Model): { [string]: Turn }
		local root = model.PrimaryPart
		local along = if root
			then root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
			else Vector3.zero
		-- Eased: it's the server moving it, in steps.
		local ease = 1 - math.exp(-6 * math.clamp(now - last, 0, 0.1))
		last = now
		forward += (math.clamp(-along.Z / fullSpeed, -1, 1) - forward) * ease
		side += (math.clamp(along.X / fullSpeed, -1, 1) - side) * ease

		local t = now + phase
		local bob = math.sin(t * 1.9)
		local drift = math.sin(t * 1.9 - 0.9)
		local sway = math.sin(t * 1.1)
		local pose: { [string]: Turn } = {
			RootJoint = { -14 * forward + sway * 1.5, sway * 4, -9 * side, 0, bob * bobHeight, 0 },
			Neck = { 9 * forward + drift * 2, sway * -5, sway * 3 },
			Waist = { -5 - 18 * forward + bob * 3, 0, -8 * side + sway * 2 },
			Tail2Joint = { -8 - 18 * forward + drift * 6, 0, math.sin(t * 1.3) * 5 },
			Tail3Joint = { -10 - 18 * forward + drift * 9, 0, math.sin(t * 1.3 - 0.8) * 8 },
		}
		if elite then
			pose.RightShoulder = { 10 - 8 * forward + drift * 2, 0, 8 }
			pose.RightElbow = { 10, 0, 0 }
			pose.WeaponGrip = { 6 + drift * 2, 0, 0 }
			pose.LeftShoulder = { 14 - drift * 3 + 10 * forward, 0, -9 }
			pose.LeftElbow = { 20, 0, 0 }
			pose.CapeJoint = { -6 - 30 * math.max(forward, 0) + drift * 4, 0, 6 * side }
		else
			-- The lantern arm reaches out; the lantern hangs straight down
			-- from it, swinging a little.
			local reach = 42 + 14 * forward
			pose.RightShoulder = { reach + drift * 3, 12, 6 }
			pose.RightElbow = { 24, 0, 0 }
			pose.LanternGrip = { -(reach + 24) + 14 * forward + math.sin(t * 2.6) * 7, 0, sway * 6 }
			pose.LeftShoulder = { 26 + 34 * forward - drift * 4, -6, -8 }
			pose.LeftElbow = { 30 - 10 * forward, 0, 0 }
		end
		return pose
	end
end

return GhostPoses
