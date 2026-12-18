--!strict
-- Placeholder move animations, done in code, for the moves that have no
-- animation asset yet (see WarriorKit: moves with `animation` play the real
-- one through MoveTracks instead).
-- Swings the right arm by layering a rotation onto the shoulder joint's
-- Transform each frame, on top of whatever the Animator is playing, and
-- switches the sword trail on while a move plays. Works with the
-- AnimationConstraint joints of the Avatar Joint Upgrade (all R15 avatars
-- from February 2027) and with Motor6D joints (older R15 rigs and R6).
-- Every client runs this for every character it sees, so others' swings
-- show up too. Replace with real Animation assets later.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)

-- { time, pitch, yaw, roll } in degrees, in torso space:
--   pitch raises the arm forward, yaw swings it across the body (+ = to the
--   left), roll lifts it out to the side.
type Pose = { number }

local POSES: { [string]: { Pose } } = {
	Ultimate = { { 0, 0, 0, 0 }, { 0.15, 50, -60, 10 }, { 1.55, 50, -60, 10 }, { 1.7, 0, 0, 0 } },
	-- A held tool (pickaxe, sickle): up over the shoulder, then down onto the
	-- node in front (lands at Config.GATHERING.HIT_DELAY).
	ToolSwing = { { 0, 0, 0, 0 }, { 0.12, 155, 15, 5 }, { 0.2, 40, -5, 0 }, { 0.45, 0, 0, 0 } },
	-- The smith at his anvil (NpcAnimController): arm over the anvil, up,
	-- and down on it at 0.48 s. Starts and ends over the anvil so strikes
	-- can follow each other.
	SmithStrike = { { 0, 35, 8, 0 }, { 0.34, 125, 12, 6 }, { 0.48, 28, 4, 0 }, { 0.9, 35, 8, 0 } },
}

-- Moves that swing something other than the sword: no sword trail. Ground
-- Slam (Skill) has its own wind trails instead (SlamFx), and the three
-- sword swings their own red ribbon off the point of the blade (SwingFx).
local NO_TRAIL: { [string]: boolean } = {
	ToolSwing = true,
	SmithStrike = true,
	Skill = true,
	Light1 = true,
	Light2 = true,
	Light3 = true,
}

type Shoulder = {
	joint: Motor6D | AnimationConstraint,
	-- Rotation of the joint's frame in the torso (C0, or Attachment0 on an
	-- AnimationConstraint), to turn torso-space poses into joint space.
	frame: CFrame,
	-- The Transform before the swing, and the one written with it. If the
	-- joint still holds `written` next frame, the Animator skipped it (it is
	-- throttled when far away or off screen, or nothing is playing), so the
	-- swing goes on `raw` again instead of piling up.
	raw: CFrame?,
	written: CFrame?,
}

type Playing = {
	shoulder: Shoulder?,
	poses: { Pose },
	startedAt: number,
	trail: Trail?,
}

local MoveAnimator = {}

local playing: { [Model]: Playing } = {}

-- The right shoulder joint: an AnimationConstraint on upgraded R15 avatars,
-- a Motor6D on older R15 rigs ("RightShoulder") and R6 ("Right Shoulder").
local function findShoulder(character: Model): Shoulder?
	local upperArm = character:FindFirstChild("RightUpperArm")
	local joint = if upperArm then upperArm:FindFirstChild("RightShoulder") else nil
	if joint == nil then
		local torso = character:FindFirstChild("Torso")
		joint = if torso then torso:FindFirstChild("Right Shoulder") else nil
	end
	if joint and joint:IsA("AnimationConstraint") then
		local attachment = joint.Attachment0
		if attachment then
			return { joint = joint, frame = attachment.CFrame.Rotation }
		end
	elseif joint and joint:IsA("Motor6D") then
		return { joint = joint, frame = joint.C0.Rotation }
	end
	return nil
end

-- Both classes have Transform, but the type checker only allows writing it
-- once the union is narrowed to one of them, hence the twin branches.
-- selene: allow(if_same_then_else)
local function setTransform(joint: Motor6D | AnimationConstraint, transform: CFrame)
	if joint:IsA("AnimationConstraint") then
		joint.Transform = transform
	elseif joint:IsA("Motor6D") then
		joint.Transform = transform
	end
end

-- True when the joint still holds the swing written last frame.
local function isStale(shoulder: Shoulder): boolean
	local written = shoulder.written
	return written ~= nil and shoulder.joint.Transform:FuzzyEq(written)
end

local function findTrail(character: Model): Trail?
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	local trail = if weapon then weapon:FindFirstChild(Weapons.TRAIL_NAME, true) else nil
	return if trail and trail:IsA("Trail") then trail else nil
end

-- The pose as a rotation about the shoulder, expressed in the joint's frame.
local function poseOffset(frame: CFrame, pitch: number, yaw: number, roll: number): CFrame
	local rotation = CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch), 0, 0)
		* CFrame.Angles(0, 0, math.rad(roll))
	return frame:Inverse() * rotation * frame
end

local function finish(character: Model, entry: Playing)
	-- Normally the Animator writes a fresh Transform next frame; if it
	-- isn't, put back the pose from before the swing.
	local shoulder = entry.shoulder
	local raw = if shoulder then shoulder.raw else nil
	if shoulder and raw and isStale(shoulder) then
		setTransform(shoulder.joint, raw)
	end
	if entry.trail then
		entry.trail.Enabled = false
	end
	if playing[character] == entry then
		playing[character] = nil
	end
end

-- Plays a move's arm motion on any character (yours or another player's).
function MoveAnimator.play(character: Model, moveId: string)
	local poses = POSES[moveId]
	if poses == nil then
		return
	end
	local previous = playing[character]
	if previous then
		finish(character, previous)
	end
	local trail = if NO_TRAIL[moveId] then nil else findTrail(character)
	if trail then
		trail.Enabled = true
	end
	playing[character] = {
		shoulder = findShoulder(character),
		poses = poses,
		startedAt = os.clock(),
		trail = trail,
	}
end

-- Switches the sword trail on for `seconds` (moves with a real animation:
-- the animation moves the sword, this only adds the trail).
local trailTokens: { [Model]: {} } = setmetatable({}, { __mode = "k" }) :: any

function MoveAnimator.showTrail(character: Model, seconds: number, moveId: string)
	if NO_TRAIL[moveId] then
		return
	end
	local trail = findTrail(character)
	if trail == nil then
		return
	end
	trail.Enabled = true
	local token = {}
	trailTokens[character] = token
	task.delay(seconds, function()
		if trailTokens[character] == token then
			trailTokens[character] = nil
			if playing[character] == nil then
				trail.Enabled = false
			end
		end
	end)
end

-- Stops the move's motion and trail now (jump or dodge cancel).
function MoveAnimator.stop(character: Model)
	local entry = playing[character]
	if entry then
		finish(character, entry)
	end
	trailTokens[character] = nil
	local trail = findTrail(character)
	if trail then
		trail.Enabled = false
	end
end

-- PreSimulation runs after the Animator has written this frame's pose and
-- before the joints are applied, so the swing stacks on the animation.
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for character, entry in playing do
		local elapsed = now - entry.startedAt
		local poses = entry.poses
		local last = poses[#poses]
		if character.Parent == nil or elapsed >= last[1] then
			finish(character, entry)
			continue
		end
		local shoulder = entry.shoulder
		if shoulder == nil then
			continue
		end
		for i = 1, #poses - 1 do
			local a, b = poses[i], poses[i + 1]
			if elapsed < b[1] then
				local alpha = TweenService:GetValue(
					(elapsed - a[1]) / (b[1] - a[1]),
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out
				)
				local offset = poseOffset(
					shoulder.frame,
					a[2] + (b[2] - a[2]) * alpha,
					a[3] + (b[3] - a[3]) * alpha,
					a[4] + (b[4] - a[4]) * alpha
				)
				local raw = shoulder.joint.Transform
				local previous = shoulder.raw
				if previous and isStale(shoulder) then
					raw = previous
				end
				local written = offset * raw
				setTransform(shoulder.joint, written)
				shoulder.raw = raw
				shoulder.written = written
				break
			end
		end
	end
end)

return MoveAnimator
