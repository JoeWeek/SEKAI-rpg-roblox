--!strict
-- Where the sword hangs in its sheath, worked out from the draw animation.
--
-- The sheath has to hold the hilt exactly where the right hand closes on it
-- at the draw animation's "drawsword" marker, so the sword can switch from
-- the sheath to the hand on that frame without jumping. This reads the body
-- pose at that marker from the animation itself, then follows the joints of
-- a given character (shoulder, elbow, wrist...) to find where its grip part
-- will be, relative to the LowerTorso the sheath hangs from. So it fits any
-- body size, and the sheath moves along if the animation is re-uploaded.
--
-- Until the animation has loaded (or if loading fails) it uses a position
-- measured on a standard R15 body.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SwordDraw = require(ReplicatedStorage.Shared.Combat.SwordDraw)

-- Grip part relative to LowerTorso at the marker, on a standard R15 body,
-- measured from the animation as of 2026-12-12.
local FALLBACK = CFrame.new(
	-0.2934,
	0.8357,
	-1.8933,
	-0.4739,
	0.7247,
	0.5003,
	0.8671,
	0.4831,
	0.1217,
	-0.1535,
	0.4914,
	-0.8573
)
local MAX_JOINTS = 12 -- safety stop when walking up a strange rig

type Joint = { part0: BasePart, c0: CFrame, c1: CFrame }

local DrawPose = {}

-- Pose of each body part (by name) at the marker, once loaded.
local poses: { [string]: CFrame }? = nil

local function findMarkerTime(sequence: KeyframeSequence): number?
	for _, keyframe in sequence:GetKeyframes() do
		if not keyframe:IsA("Keyframe") then
			continue
		end
		for _, marker in keyframe:GetMarkers() do
			if
				marker:IsA("KeyframeMarker")
				and SwordDraw.isEvent(marker.Name, marker.Value, SwordDraw.DRAW_EVENT)
			then
				return keyframe.Time
			end
		end
	end
	return nil
end

-- Each part's pose at `time`: its value in the last keyframe at or before
-- then. (Moon Animator bakes a keyframe every frame, so that's exact.)
local function posesAt(sequence: KeyframeSequence, time: number): { [string]: CFrame }
	local keyframes: { Keyframe } = {}
	for _, keyframe in sequence:GetKeyframes() do
		if keyframe:IsA("Keyframe") and keyframe.Time <= time + 1e-4 then
			table.insert(keyframes, keyframe)
		end
	end
	table.sort(keyframes, function(a, b)
		return a.Time < b.Time
	end)
	local result: { [string]: CFrame } = {}
	for _, keyframe in keyframes do
		for _, pose in keyframe:GetDescendants() do
			if pose:IsA("Pose") and pose.Weight > 0 then
				result[pose.Name] = pose.CFrame
			end
		end
	end
	return result
end

-- Reads the pose at the marker from the animation. Yields (web request);
-- call once at startup. Returns true if it worked.
function DrawPose.load(): boolean
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return KeyframeSequenceProvider:GetKeyframeSequenceAsync(SwordDraw.ANIMATION_ID)
		end)
		if ok and typeof(result) == "Instance" and result:IsA("KeyframeSequence") then
			local markerTime = findMarkerTime(result)
			if markerTime then
				poses = posesAt(result, markerTime)
			else
				warn(`[SwordDraw] no "{SwordDraw.DRAW_EVENT}" marker in the draw animation`)
			end
			result:Destroy()
			return markerTime ~= nil
		end
		task.wait(2 * attempt)
	end
	warn("[SwordDraw] couldn't load the draw animation; using the standard sheath position")
	return false
end

-- The joint that moves `part` (the one whose Part1 it is). Works for
-- Motor6Ds and for the AnimationConstraint joints newer R15 avatars use.
local function jointInto(part: BasePart): Joint?
	for _, child in part:GetChildren() do
		if child:IsA("Motor6D") then
			local part0 = child.Part0
			if child.Part1 == part and part0 then
				return { part0 = part0, c0 = child.C0, c1 = child.C1 }
			end
		elseif child:IsA("AnimationConstraint") then
			local a0, a1 = child.Attachment0, child.Attachment1
			local part0 = if a0 then a0.Parent else nil
			if a0 and a1 and a1.Parent == part and part0 and part0:IsA("BasePart") then
				return { part0 = part0, c0 = a0.CFrame, c1 = a1.CFrame }
			end
		end
	end
	return nil
end

-- Where `gripPart` will be relative to `anchor` when the draw animation
-- reaches the marker, for this character's body.
function DrawPose.gripInAnchor(gripPart: BasePart, anchor: BasePart): CFrame
	local current = poses
	if current == nil then
		return FALLBACK
	end
	local offset = CFrame.identity
	local part = gripPart
	for _ = 1, MAX_JOINTS do
		if part == anchor then
			return offset
		end
		local joint = jointInto(part)
		if joint == nil then
			break
		end
		-- Same maths the joint uses: Part1 = Part0 * C0 * Transform * C1:Inverse()
		offset = joint.c0 * (current[part.Name] or CFrame.identity) * joint.c1:Inverse() * offset
		part = joint.part0
	end
	return FALLBACK
end

return DrawPose
