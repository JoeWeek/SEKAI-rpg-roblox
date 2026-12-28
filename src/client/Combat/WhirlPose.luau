--!strict
-- The Whirlwind's pose, made in code until it has a real animation: a low,
-- wide stance with the sword arm straight out to the side and the blade in
-- line with it, so the point leads outwards all the way round. (The spin
-- itself is CombatController turning the character.)
--
-- Every client runs this for every character it sees. The pose takes over
-- the joints listed in STANCE while the move plays, whatever the Animator is
-- playing (idle, running legs), and eases in and out of it. Works with
-- Motor6D joints and with the AnimationConstraint joints of the Avatar Joint
-- Upgrade.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)

-- Seconds to get into the pose, and out of it at the end of the move.
local EASE_IN = 0.12
local EASE_OUT = 0.2

-- One joint of the pose, by the part it moves. Degrees, in the space of the
-- part it hangs from: pitch raises a hanging limb forward, yaw turns it to
-- the left, roll lifts it out to the right.
type JointPose = {
	part: string,
	joint: string,
	pitch: number,
	yaw: number,
	roll: number,
	drop: number?, -- studs down
}

local STANCE: { JointPose } = {
	-- The sword arm: out to the right, a little behind the turn. The blade
	-- sticks out of the front of the fist, square to the arm, so the wrist
	-- and the grip share a quarter turn to bring it in line.
	{ part = "RightUpperArm", joint = "RightShoulder", pitch = 0, yaw = -10, roll = 84 },
	{ part = "RightLowerArm", joint = "RightElbow", pitch = 0, yaw = 0, roll = 4 },
	{ part = "RightHand", joint = "RightWrist", pitch = -42, yaw = 0, roll = 0 },
	{ part = Weapons.GRIP_PART, joint = Weapons.JOINT_NAME, pitch = -48, yaw = 0, roll = 0 },
	-- The other arm out for balance.
	{ part = "LeftUpperArm", joint = "LeftShoulder", pitch = -18, yaw = 0, roll = -58 },
	{ part = "LeftLowerArm", joint = "LeftElbow", pitch = 26, yaw = 0, roll = 0 },
	{ part = "LeftHand", joint = "LeftWrist", pitch = 0, yaw = 0, roll = 0 },
	-- Leaning into the turn, low on bent legs.
	{ part = "LowerTorso", joint = "Root", pitch = 0, yaw = 0, roll = 0, drop = 0.35 },
	{ part = "UpperTorso", joint = "Waist", pitch = -8, yaw = 14, roll = -5 },
	{ part = "Head", joint = "Neck", pitch = 4, yaw = -24, roll = 3 },
	{ part = "RightUpperLeg", joint = "RightHip", pitch = 6, yaw = 0, roll = 24 },
	{ part = "RightLowerLeg", joint = "RightKnee", pitch = -30, yaw = 0, roll = 0 },
	{ part = "RightFoot", joint = "RightAnkle", pitch = 24, yaw = 0, roll = -24 },
	{ part = "LeftUpperLeg", joint = "LeftHip", pitch = 34, yaw = 0, roll = -22 },
	{ part = "LeftLowerLeg", joint = "LeftKnee", pitch = -40, yaw = 0, roll = 0 },
	{ part = "LeftFoot", joint = "LeftAnkle", pitch = 6, yaw = 0, roll = 22 },
}

type Joint = Motor6D | AnimationConstraint

type Held = {
	joint: Joint,
	target: CFrame, -- the pose, as the joint's Transform
	-- The Transform the Animator last wrote, and the one written over it. If
	-- the joint still holds `written` next frame the Animator skipped it (far
	-- away, or nothing plays), so the pose goes on `raw` again.
	raw: CFrame,
	written: CFrame?,
}

type Playing = {
	humanoid: Humanoid,
	joints: { Held },
	startedAt: number,
	duration: number,
}

local WhirlPose = {}

local playing: { [Model]: Playing } = {}

local function findPart(character: Model, name: string): Instance?
	if name == Weapons.GRIP_PART then
		local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
		return if weapon then weapon:FindFirstChild(name) else nil
	end
	return character:FindFirstChild(name)
end

-- Both classes have Transform, but the type checker only allows writing it
-- once the union is narrowed to one of them, hence the twin branches.
-- selene: allow(if_same_then_else)
local function setTransform(joint: Joint, transform: CFrame)
	if joint:IsA("AnimationConstraint") then
		joint.Transform = transform
	elseif joint:IsA("Motor6D") then
		joint.Transform = transform
	end
end

local function hold(character: Model, pose: JointPose): Held?
	local part = findPart(character, pose.part)
	local joint = if part then part:FindFirstChild(pose.joint) else nil
	local frame: CFrame
	if joint and joint:IsA("Motor6D") then
		frame = joint.C0.Rotation
	elseif joint and joint:IsA("AnimationConstraint") then
		local attachment = joint.Attachment0
		frame = if attachment then attachment.CFrame.Rotation else CFrame.identity
	else
		return nil
	end
	local offset = CFrame.new(0, -(pose.drop or 0), 0)
		* CFrame.fromEulerAnglesYXZ(math.rad(pose.pitch), math.rad(pose.yaw), math.rad(pose.roll))
	return {
		joint = joint :: Joint,
		target = frame:Inverse() * offset * frame,
		raw = (joint :: Joint).Transform,
	}
end

local function finish(character: Model)
	local entry = playing[character]
	if entry == nil then
		return
	end
	playing[character] = nil
	-- Normally the Animator writes fresh poses next frame; put back the last
	-- ones for any joint it skips.
	for _, held in entry.joints do
		local written = held.written
		if written and held.joint.Transform:FuzzyEq(written) then
			setTransform(held.joint, held.raw)
		end
	end
end

-- Holds the pose on a character (yours or another player's) for `duration`
-- seconds.
function WhirlPose.play(character: Model, duration: number)
	finish(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	local joints: { Held } = {}
	for _, pose in STANCE do
		local held = hold(character, pose)
		if held then
			table.insert(joints, held)
		end
	end
	playing[character] = {
		humanoid = humanoid,
		joints = joints,
		startedAt = os.clock(),
		duration = duration,
	}
end

local function ease(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- PreSimulation runs after the Animator has written this frame's pose and
-- before the joints are applied.
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for character, entry in playing do
		local elapsed = now - entry.startedAt
		if character.Parent == nil or entry.humanoid.Health <= 0 or elapsed >= entry.duration then
			finish(character)
			continue
		end
		local weight = ease(elapsed / EASE_IN) * ease((entry.duration - elapsed) / EASE_OUT)
		for _, held in entry.joints do
			local current = held.joint.Transform
			local written = held.written
			if written == nil or not current:FuzzyEq(written) then
				held.raw = current
			end
			local transform = held.raw:Lerp(held.target, weight)
			setTransform(held.joint, transform)
			held.written = transform
		end
	end
end)

return WhirlPose
