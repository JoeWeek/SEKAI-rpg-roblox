--!strict
-- Placeholder move animations, done in code (no animation assets yet).
-- Swings the right arm by rotating the shoulder joint through a few poses,
-- and switches the sword trail on while a move plays. Works on R15 and R6.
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
	Light1 = { { 0, 0, 0, 0 }, { 0.07, 55, -80, 0 }, { 0.18, 55, 60, 0 }, { 0.34, 0, 0, 0 } },
	Light2 = { { 0, 0, 0, 0 }, { 0.07, 65, 55, 0 }, { 0.18, 60, -75, 0 }, { 0.34, 0, 0, 0 } },
	Light3 = { { 0, 0, 0, 0 }, { 0.12, 160, -10, 0 }, { 0.25, 25, 0, 0 }, { 0.55, 0, 0, 0 } },
	Heavy = { { 0, 0, 0, 0 }, { 0.34, 150, -50, 15 }, { 0.48, 20, 45, 0 }, { 0.75, 0, 0, 0 } },
	Skill = { { 0, 0, 0, 0 }, { 0.38, 170, 0, 0 }, { 0.52, 10, 0, 0 }, { 0.85, 0, 0, 0 } },
	Ultimate = { { 0, 0, 0, 0 }, { 0.15, 50, -60, 10 }, { 1.55, 50, -60, 10 }, { 1.7, 0, 0, 0 } },
}

type Playing = {
	motor: Motor6D,
	poses: { Pose },
	startedAt: number,
	trail: Trail?,
}

local MoveAnimator = {}

local baseC0: { [Motor6D]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local playing: { [Model]: Playing } = {}

local function findShoulder(character: Model): Motor6D?
	local upperArm = character:FindFirstChild("RightUpperArm")
	local motor = if upperArm then upperArm:FindFirstChild("RightShoulder") else nil
	if motor == nil then
		local torso = character:FindFirstChild("Torso")
		motor = if torso then torso:FindFirstChild("Right Shoulder") else nil
	end
	return if motor and motor:IsA("Motor6D") then motor else nil
end

local function findTrail(character: Model): Trail?
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	local trail = if weapon then weapon:FindFirstChild(Weapons.TRAIL_NAME, true) else nil
	return if trail and trail:IsA("Trail") then trail else nil
end

local function poseCFrame(base: CFrame, pitch: number, yaw: number, roll: number): CFrame
	local rotation = CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch), 0, 0)
		* CFrame.Angles(0, 0, math.rad(roll))
	return CFrame.new(base.Position) * rotation * base.Rotation
end

local function finish(character: Model, entry: Playing)
	entry.motor.C0 = baseC0[entry.motor] or entry.motor.C0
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
	local motor = findShoulder(character)
	if poses == nil or motor == nil then
		return
	end
	local previous = playing[character]
	if previous then
		finish(character, previous)
	end
	if not baseC0[motor] then
		baseC0[motor] = motor.C0
	end
	local trail = findTrail(character)
	if trail then
		trail.Enabled = true
	end
	playing[character] = { motor = motor, poses = poses, startedAt = os.clock(), trail = trail }
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for character, entry in playing do
		local base: CFrame? = baseC0[entry.motor]
		local elapsed = now - entry.startedAt
		local poses = entry.poses
		local last = poses[#poses]
		if character.Parent == nil or base == nil or elapsed >= last[1] then
			finish(character, entry)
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
				entry.motor.C0 = poseCFrame(
					base,
					a[2] + (b[2] - a[2]) * alpha,
					a[3] + (b[3] - a[3]) * alpha,
					a[4] + (b[4] - a[4]) * alpha
				)
				break
			end
		end
	end
end)

return MoveAnimator
