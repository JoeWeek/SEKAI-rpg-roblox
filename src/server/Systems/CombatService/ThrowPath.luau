--!strict
-- Where the thrown sword is, moment by moment, worked out on the server
-- from the throw animation itself.
--
-- The animation flies the sword part "Sword" out and back (see SwordThrow).
-- At startup this reads the animation's keyframes. For a throw it follows a
-- character's joints (hip, waist, shoulder, elbow, wrist, then the flying
-- grip) through those poses, the same maths the Animator uses, to get the
-- grip's position relative to the HumanoidRootPart from the moment the
-- sword leaves the hand until it's back. So it fits any body size, and the
-- server never trusts the client about where the sword went.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local MoveTimings = require(script.Parent.MoveTimings)

-- One point on the path: `time` seconds after the sword leaves the hand,
-- the grip part is at `cframe` relative to the HumanoidRootPart.
export type Sample = { time: number, cframe: CFrame }

type Frame = { time: number, poses: { [string]: CFrame } }
type Joint = { part0: BasePart, c0: CFrame, c1: CFrame, name: string }

-- Samples close enough that the sword moves at most this far between them.
local MAX_STEP = 1
local MAX_SUBSTEPS = 40
local MAX_JOINTS = 12 -- safety stop when walking up a strange rig
-- The sword counts as furthest out within this many studs of its furthest,
-- and the animation may turn this many seconds from SwordThrow.TURN_TIME
-- before it's worth a warning.
local TURN_REACH = 0.5
local TURN_SLACK = 0.05

local ThrowPath = {}

-- Keyframes from the sword leaving the hand to it coming back, each with
-- every body part's pose at that moment. Nil until loaded.
local frames: { Frame }? = nil
local releaseTime = SwordThrow.RELEASE_TIME
local catchTime = SwordThrow.CATCH_TIME

-- Seconds from the sword leaving the hand until it's back.
function ThrowPath.flightTime(): number
	return catchTime - releaseTime
end

-- Seconds from the start of the animation until the sword leaves the hand.
function ThrowPath.releaseTime(): number
	return releaseTime
end

-- Dodging out of a throw starts at SwordThrow.TURN_TIME, for the server and
-- the players alike. Says so if the animation's sword turns back elsewhere.
local function checkTurn(flight: { Frame })
	local furthest = 0
	for _, frame in flight do
		local pose = frame.poses[SwordThrow.GRIP_PART]
		furthest = math.max(furthest, if pose then pose.Position.Magnitude else 0)
	end
	for _, frame in flight do
		local pose = frame.poses[SwordThrow.GRIP_PART]
		if pose and pose.Position.Magnitude >= furthest - TURN_REACH then
			if math.abs(frame.time - SwordThrow.TURN_TIME) > TURN_SLACK then
				warn(
					string.format(
						"[SwordThrow] the sword is furthest out at %.3f s; set SwordThrow.TURN_TIME",
						frame.time
					)
				)
			end
			return
		end
	end
end

-- Reads the throw animation. Yields; call once at startup.
function ThrowPath.load()
	local sequence = MoveTimings.fetch(SwordThrow.ANIMATION_ID)
	if sequence == nil then
		return
	end
	releaseTime = AnimEvents.timeIn(sequence, SwordThrow.RELEASE_EVENT) or SwordThrow.RELEASE_TIME
	catchTime = AnimEvents.timeIn(sequence, SwordThrow.CATCH_EVENT) or SwordThrow.CATCH_TIME

	local keyframes: { Keyframe } = {}
	for _, keyframe in sequence:GetKeyframes() do
		if keyframe:IsA("Keyframe") then
			table.insert(keyframes, keyframe)
		end
	end
	table.sort(keyframes, function(a, b)
		return a.Time < b.Time
	end)

	-- Each keyframe only lists what changed; carry the rest forward.
	local current: { [string]: CFrame } = {}
	local result: { Frame } = {}
	for _, keyframe in keyframes do
		for _, pose in keyframe:GetDescendants() do
			if pose:IsA("Pose") and pose.Weight > 0 then
				current[pose.Name] = pose.CFrame
			end
		end
		if keyframe.Time >= releaseTime - 1e-4 and keyframe.Time <= catchTime + 1e-4 then
			table.insert(result, { time = keyframe.Time, poses = table.clone(current) })
		end
	end
	sequence:Destroy()
	if #result >= 2 then
		frames = result
		checkTurn(result)
	else
		warn("[SwordThrow] the throw animation has no flight between its keyframes")
	end
end

-- The joint that moves `part` (the one whose Part1 it is). Works for
-- Motor6Ds and for the AnimationConstraint joints newer R15 avatars use.
local function jointInto(part: BasePart): Joint?
	for _, child in part:GetChildren() do
		if child:IsA("Motor6D") then
			local part0 = child.Part0
			if child.Part1 == part and part0 then
				return { part0 = part0, c0 = child.C0, c1 = child.C1, name = part.Name }
			end
		elseif child:IsA("AnimationConstraint") then
			local a0, a1 = child.Attachment0, child.Attachment1
			local part0 = if a0 then a0.Parent else nil
			if a0 and a1 and a1.Parent == part and part0 and part0:IsA("BasePart") then
				return { part0 = part0, c0 = a0.CFrame, c1 = a1.CFrame, name = part.Name }
			end
		end
	end
	return nil
end

-- The joints from the HumanoidRootPart out to `grip`, root first.
local function chainTo(grip: BasePart, root: BasePart): { Joint }?
	local chain: { Joint } = {}
	local part = grip
	for _ = 1, MAX_JOINTS do
		if part == root then
			return chain
		end
		local joint = jointInto(part)
		if joint == nil then
			return nil
		end
		table.insert(chain, 1, joint)
		part = joint.part0
	end
	return nil
end

-- Grip relative to the root for one set of poses:
-- Part1 = Part0 * C0 * Transform * C1:Inverse() at every joint.
local function gripInRoot(chain: { Joint }, poses: { [string]: CFrame }): CFrame
	local offset = CFrame.identity
	for _, joint in chain do
		offset *= joint.c0 * (poses[joint.name] or CFrame.identity) * joint.c1:Inverse()
	end
	return offset
end

local function lerpPoses(
	a: { [string]: CFrame },
	b: { [string]: CFrame },
	alpha: number
): { [string]: CFrame }
	local result: { [string]: CFrame } = {}
	for name, from in a do
		local to = b[name]
		result[name] = if to then from:Lerp(to, alpha) else from
	end
	return result
end

-- The flying grip's path for this character, from the moment the sword
-- leaves the hand until it's back. Nil if the animation isn't loaded or the
-- character's joints don't reach the grip.
function ThrowPath.build(grip: BasePart, root: BasePart): { Sample }?
	local current = frames
	if current == nil then
		return nil
	end
	local chain = chainTo(grip, root)
	if chain == nil then
		return nil
	end
	local start = current[1].time
	local samples: { Sample } = { { time = 0, cframe = gripInRoot(chain, current[1].poses) } }
	for i = 1, #current - 1 do
		local a, b = current[i], current[i + 1]
		local from = samples[#samples].cframe
		local to = gripInRoot(chain, b.poses)
		local steps = math.clamp(
			math.ceil((to.Position - from.Position).Magnitude / MAX_STEP),
			1,
			MAX_SUBSTEPS
		)
		for step = 1, steps do
			local alpha = step / steps
			local cframe = if step == steps
				then to
				else gripInRoot(chain, lerpPoses(a.poses, b.poses, alpha))
			table.insert(samples, {
				time = a.time + (b.time - a.time) * alpha - start,
				cframe = cframe,
			})
		end
	end
	return samples
end

return ThrowPath
