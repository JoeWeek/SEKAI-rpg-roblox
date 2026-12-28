--!strict
-- SwingStep: where your feet take you when you attack.
--
-- Each sword swing (and the Whirlwind) either
--   * lunges you at the nearest mob within LUNGE_RANGE studs (counted to
--     the edge of its body): a quick dash that stops just in front of it,
--     with you turned to face it, or
--   * with no mob that close, steps you forward as far as your feet travel
--     in that swing's animation, at the pace they travel. You step the way
--     the camera looks when it's locked (Shift Lock, first person), or the
--     way your character already faces when the mouse cursor is free.
--
-- The step comes from Joseph's animation itself. The foot in front when
-- the swing starts is the one you stand on, and the animation slides it
-- back under you while the other leg comes through. Moving the character
-- forward by exactly that much keeps that foot planted instead of skating
-- backwards (about 2.5, 2.8 and 3.4 studs for the three swings on a
-- standard body). It's read once per character from the swing's
-- KeyframeSequence and the character's own leg joints, so it follows
-- re-uploads to the same id and bigger or smaller bodies. Until the
-- animation has loaded (or if it can't), a swing steps FALLBACK_STEP studs
-- over FALLBACK_TIME.
--
-- The motion is a LinearVelocity on the HumanoidRootPart (like the dodge),
-- so walls stop you as they would when walking.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)

type Move = WarriorKit.Move

-- Lunge: a mob whose body comes within this many studs of you, across the
-- ground, pulls you to it (every attack; the Ground Slam leaps onto it
-- instead, see CombatController).
local LUNGE_RANGE = 16
-- A mob further above or below you than this doesn't count (a ledge).
local LUNGE_HEIGHT = 8
-- A mob with this attribute set can't be hurt right now (the Castellan
-- behind his ward), so attacks go for the next one: what keeps it up.
local WARDED_ATTRIBUTE = "Warded"
local LUNGE_SPEED = 80 -- studs per second (16 studs in about 0.2 s)
-- The dash stops with you this far from the mob's body, well inside the
-- swing's 10 x 10 hitbox.
local LUNGE_GAP = 2.5
-- Already about this close: just turn to face it.
local LUNGE_MIN = 0.5
-- Give up on a dash a wall or another mob has stopped.
local LUNGE_MAX_TIME = 0.3

-- The step when the animation can't be read.
local FALLBACK_STEP = 4
local FALLBACK_TIME = 0.25
-- The step never moves you faster than this (studs per second).
local STEP_MAX_SPEED = 60

local SAMPLE = 1 / 60 -- the step curve has a point every this many seconds
local MOVE_FORCE = 1e5 -- strength of the push (wins over a rooted Humanoid)

local LEGS = {
	"LowerTorso",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

-- How far forward you've stepped (studs), every SAMPLE seconds from the
-- start of the swing; never goes back down.
type Curve = { number }

type PoseKey = { time: number, cframe: CFrame }
type Sequence = {
	poses: { [string]: { PoseKey } }, -- by body part, in time order
	length: number,
}

type Joint = { parent: string, c0: CFrame, c1: CFrame }

type Motion = {
	kind: "Lunge" | "Step",
	root: BasePart,
	push: LinearVelocity,
	startedAt: number,
	-- Lunge: where the dash stops.
	target: Vector3,
	-- Step: which way, how far over time, and the swing's track (its time
	-- keeps the step in time with the legs).
	direction: Vector3,
	curve: Curve,
	track: AnimationTrack?,
	delivered: number,
}

local SwingStep = {}

-- Read animations by id, and the ids asked for (loading, read or failed).
local sequences: { [string]: Sequence } = {}
local requested: { [string]: true } = {}
-- Step curves for each character, by move id.
local curves: { [Model]: { [string]: Curve } } = setmetatable({}, { __mode = "k" }) :: any
local fallbackCurve: Curve = {}
do
	local count = math.ceil(FALLBACK_TIME / SAMPLE)
	for index = 0, count do
		local alpha = index / count
		-- Quick start, soft finish.
		fallbackCurve[index + 1] = FALLBACK_STEP * (1 - (1 - alpha) ^ 2)
	end
end

local motion: Motion? = nil

-- Reading the animations ------------------------------------------------------

local function readSequence(sequence: KeyframeSequence): Sequence
	local poses: { [string]: { PoseKey } } = {}
	local length = 0
	for _, keyframe in sequence:GetKeyframes() do
		if not keyframe:IsA("Keyframe") then
			continue
		end
		length = math.max(length, keyframe.Time)
		for _, pose in keyframe:GetDescendants() do
			if pose:IsA("Pose") and pose.Weight > 0 then
				local list = poses[pose.Name]
				if list == nil then
					list = {}
					poses[pose.Name] = list
				end
				table.insert(list, { time = keyframe.Time, cframe = pose.CFrame })
			end
		end
	end
	for _, list in poses do
		table.sort(list, function(a, b)
			return a.time < b.time
		end)
	end
	return { poses = poses, length = length }
end

local function fetch(animationId: string)
	if requested[animationId] then
		return
	end
	requested[animationId] = true
	task.spawn(function()
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return KeyframeSequenceProvider:GetKeyframeSequenceAsync(animationId)
			end)
			if ok and typeof(result) == "Instance" and result:IsA("KeyframeSequence") then
				local read = readSequence(result)
				result:Destroy()
				if read.length > 0 then
					sequences[animationId] = read
				end
				return
			end
			task.wait(2 * attempt)
		end
		warn(`[SwingStep] couldn't read {animationId}; swings step {FALLBACK_STEP} studs`)
	end)
end

-- A body part's pose at `time` (straight-line blend between keys; Moon
-- saves a key every frame, so that's close to what plays).
local function poseAt(sequence: Sequence, part: string, time: number): CFrame
	local list = sequence.poses[part]
	if list == nil or #list == 0 then
		return CFrame.identity
	end
	if time <= list[1].time then
		return list[1].cframe
	end
	for index = 2, #list do
		local after = list[index]
		if time <= after.time then
			local before = list[index - 1]
			local span = after.time - before.time
			local alpha = if span > 1e-6 then (time - before.time) / span else 1
			return before.cframe:Lerp(after.cframe, alpha)
		end
	end
	return list[#list].cframe
end

-- The character's leg joints (Motor6Ds, or AnimationConstraints on
-- upgraded avatars), by the part each one moves. Nil if any is missing.
local function legJoints(character: Model): { [string]: Joint }?
	local joints: { [string]: Joint } = {}
	for _, item in character:GetDescendants() do
		if item:IsA("Motor6D") then
			local part0, part1 = item.Part0, item.Part1
			if part0 and part1 then
				joints[part1.Name] = { parent = part0.Name, c0 = item.C0, c1 = item.C1 }
			end
		elseif item:IsA("AnimationConstraint") then
			local a0, a1 = item.Attachment0, item.Attachment1
			local part0 = if a0 then a0.Parent else nil
			local part1 = if a1 then a1.Parent else nil
			if a0 and a1 and part0 and part1 then
				joints[part1.Name] = { parent = part0.Name, c0 = a0.CFrame, c1 = a1.CFrame }
			end
		end
	end
	for _, name in LEGS do
		if joints[name] == nil then
			return nil
		end
	end
	return joints
end

-- Where `foot` is at `time`, relative to the HumanoidRootPart.
local function footAt(
	sequence: Sequence,
	joints: { [string]: Joint },
	foot: string,
	time: number
): Vector3
	local chain: { string } = {}
	local part = foot
	while part ~= "HumanoidRootPart" and #chain < 8 do
		local joint = joints[part]
		if joint == nil then
			return Vector3.zero
		end
		table.insert(chain, 1, part)
		part = joint.parent
	end
	local cframe = CFrame.identity
	for _, link in chain do
		local joint = joints[link]
		cframe = cframe * joint.c0 * poseAt(sequence, link, time) * joint.c1:Inverse()
	end
	return cframe.Position
end

-- How far forward the swing steps, over time: the foot in front at the
-- start (the one you stand on) slides back under you by this much.
local function stepCurve(sequence: Sequence, joints: { [string]: Joint }): Curve
	local left = footAt(sequence, joints, "LeftFoot", 0)
	local right = footAt(sequence, joints, "RightFoot", 0)
	-- Forward is -Z.
	local stance = if left.Z <= right.Z then "LeftFoot" else "RightFoot"
	local start = math.min(left.Z, right.Z)
	local curve: Curve = {}
	local furthest = 0
	local count = math.ceil(sequence.length / SAMPLE)
	for index = 0, count do
		local time = math.min(index * SAMPLE, sequence.length)
		local z = footAt(sequence, joints, stance, time).Z
		furthest = math.max(furthest, z - start)
		curve[index + 1] = furthest
	end
	return curve
end

local function curveFor(character: Model, move: Move): Curve
	local animationId = move.animation
	if animationId == nil then
		return fallbackCurve
	end
	local cached = curves[character] or {}
	curves[character] = cached
	local known = cached[move.id]
	if known then
		return known
	end
	local sequence = sequences[animationId]
	if sequence == nil then
		fetch(animationId)
		return fallbackCurve
	end
	local joints = legJoints(character)
	if joints == nil then
		return fallbackCurve
	end
	local curve = stepCurve(sequence, joints)
	cached[move.id] = curve
	return curve
end

-- The step's distance `time` seconds into the swing.
local function travelAt(curve: Curve, time: number): number
	local position = math.max(time, 0) / SAMPLE + 1
	local index = math.floor(position)
	if index >= #curve then
		return curve[#curve] or 0
	end
	local alpha = position - index
	return curve[index] + (curve[index + 1] - curve[index]) * alpha
end

local function curveLength(curve: Curve): number
	return (#curve - 1) * SAMPLE
end

-- Choosing where to go --------------------------------------------------------

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- True when the camera turns your character (Shift Lock, first person):
-- you step the way it looks.
local function cameraLocked(): boolean
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return true
	end
	local ok, rotation = pcall(function()
		return UserSettings():GetService("UserGameSettings").RotationType
	end)
	return ok and rotation == Enum.RotationType.CameraRelative
end

-- How far a mob's body reaches out from its middle towards `from` (a flat
-- direction from the mob), going by its bounding box: a wide brute seen
-- from the side reaches further than seen from the front. A mob with long
-- weapons or a cape has a part named Hitbox round just its body instead, so
-- you don't stop short at the tip of its blade.
local function bodyRadius(mob: Model, from: Vector3): number
	local box, size = mob:GetBoundingBox()
	local hitbox = mob:FindFirstChild("Hitbox")
	if hitbox and hitbox:IsA("BasePart") then
		box, size = hitbox.CFrame, hitbox.Size
	end
	-- Where a line out of the middle along `from` leaves the box: at the
	-- first of its faces it reaches.
	local reach = math.huge
	local function face(axis: Vector3, half: number)
		local along = math.abs(from:Dot(axis))
		if along > 1e-3 then
			reach = math.min(reach, half / along)
		end
	end
	face(box.RightVector, size.X / 2)
	face(box.UpVector, size.Y / 2)
	face(box.LookVector, size.Z / 2)
	return if reach == math.huge then 0 else reach
end

-- The nearest living mob within lunge range: its body part, and how far
-- its body's edge is (across the ground).
local function nearestMob(root: BasePart, folder: Instance?): (BasePart?, number, number)
	if folder == nil then
		return nil, 0, 0
	end
	local best: BasePart? = nil
	local bestGap, bestRadius = math.huge, 0
	for _, mob in folder:GetChildren() do
		if not mob:IsA("Model") then
			continue
		end
		local humanoid = mob:FindFirstChildOfClass("Humanoid")
		local body = mob:FindFirstChild("HumanoidRootPart") or mob.PrimaryPart
		if humanoid == nil or humanoid.Health <= 0 or body == nil or not body:IsA("BasePart") then
			continue
		end
		if mob:GetAttribute(WARDED_ATTRIBUTE) == true then
			continue
		end
		local offset = body.Position - root.Position
		if math.abs(offset.Y) > LUNGE_HEIGHT then
			continue
		end
		local across = flat(offset)
		local radius = if across.Magnitude > 1e-3 then bodyRadius(mob, -across.Unit) else 0
		local gap = across.Magnitude - radius
		if gap <= LUNGE_RANGE and gap < bestGap then
			best, bestGap, bestRadius = body, gap, radius
		end
	end
	return best, bestGap, bestRadius
end

-- The mob an attack would lunge at: its body part, the flat direction to
-- it, and how far its body's edge is (across the ground). Nil if none is
-- within LUNGE_RANGE.
function SwingStep.findTarget(root: BasePart, mobs: Instance?): (BasePart?, Vector3, number)
	local body, gap = nearestMob(root, mobs)
	if body == nil then
		return nil, Vector3.zero, 0
	end
	local toward = flat(body.Position - root.Position)
	local direction = if toward.Magnitude > 1e-3
		then toward.Unit
		else flat(root.CFrame.LookVector).Unit
	return body, direction, gap
end

-- Moving ----------------------------------------------------------------------

local function makePush(root: BasePart): LinearVelocity
	local attachment = root:FindFirstChild("RootAttachment")
	if attachment == nil or not attachment:IsA("Attachment") then
		local created = Instance.new("Attachment")
		created.Name = "RootAttachment"
		created.Parent = root
		attachment = created
	end
	local push = Instance.new("LinearVelocity")
	push.Name = "SwingStep"
	push.Attachment0 = attachment :: Attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	-- Across the ground only: gravity and slopes still work as usual.
	push.MaxAxesForce = Vector3.new(MOVE_FORCE, 0, MOVE_FORCE)
	push.VectorVelocity = Vector3.zero
	push.Parent = root
	return push
end

-- Stops the lunge or step in progress (the swing was cancelled, or a new
-- one starts).
function SwingStep.stop()
	local current = motion
	if current then
		motion = nil
		current.push:Destroy()
	end
end

local function face(root: BasePart, direction: Vector3)
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
end

-- Starts this swing's lunge or step. `track` is the swing's animation (nil
-- if it didn't load). Turns the character the way it will go; the caller
-- keeps it facing that way (Humanoid.AutoRotate off) for the swing.
function SwingStep.start(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	move: Move,
	track: AnimationTrack?,
	mobs: Instance?
)
	SwingStep.stop()
	humanoid.AutoRotate = false

	local now = os.clock()
	local body, gap, radius = nearestMob(root, mobs)
	if body then
		local toward = flat(body.Position - root.Position)
		local direction = if toward.Magnitude > 1e-3
			then toward.Unit
			else flat(root.CFrame.LookVector).Unit
		face(root, direction)
		if gap - LUNGE_GAP <= LUNGE_MIN then
			return -- already there
		end
		local stopAt = body.Position - direction * (radius + LUNGE_GAP)
		motion = {
			kind = "Lunge",
			root = root,
			push = makePush(root),
			startedAt = now,
			target = Vector3.new(stopAt.X, root.Position.Y, stopAt.Z),
			direction = direction,
			curve = fallbackCurve,
			track = nil,
			delivered = 0,
		}
		return
	end

	local direction: Vector3
	local camera = Workspace.CurrentCamera
	local look = if cameraLocked() and camera then flat(camera.CFrame.LookVector) else Vector3.zero
	if look.Magnitude > 1e-3 then
		direction = look.Unit
	else
		local facing = flat(root.CFrame.LookVector)
		direction = if facing.Magnitude > 1e-3 then facing.Unit else Vector3.new(0, 0, -1)
	end
	face(root, direction)
	motion = {
		kind = "Step",
		root = root,
		push = makePush(root),
		startedAt = now,
		target = root.Position,
		direction = direction,
		curve = curveFor(character, move),
		track = if track and track.Length > 0 then track else nil,
		delivered = 0,
	}
end

-- One physics step of the lunge or step.
local function update(dt: number)
	local current = motion
	if current == nil then
		return
	end
	if current.root.Parent == nil or current.push.Parent == nil then
		SwingStep.stop()
		return
	end
	local now = os.clock()
	if current.kind == "Lunge" then
		local left = flat(current.target - current.root.Position)
		local distance = left.Magnitude
		if distance < 0.2 or now - current.startedAt > LUNGE_MAX_TIME then
			SwingStep.stop()
			return
		end
		-- Full speed, then exactly onto the spot on the last step.
		local speed = math.min(LUNGE_SPEED, distance / math.max(dt, 1 / 240))
		current.push.VectorVelocity = left.Unit * speed
		return
	end

	-- Step: keep pace with the swing's animation.
	local track = current.track
	local time = if track and track.IsPlaying then track.TimePosition else now - current.startedAt
	if time >= curveLength(current.curve) + SAMPLE then
		SwingStep.stop()
		return
	end
	-- Physics this frame moves the root to where the pose shown after it
	-- expects it.
	local target = travelAt(current.curve, time + dt)
	local speed = if dt > 0 then (target - current.delivered) / dt else 0
	current.delivered = target
	current.push.VectorVelocity = current.direction * math.clamp(speed, 0, STEP_MAX_SPEED)
end

-- Starts reading the swing animations, and moves you each physics step.
function SwingStep.init()
	for _, move in WarriorKit.MOVES do
		if move.action == "Light" and move.animation then
			fetch(move.animation)
		end
	end
	RunService.PreSimulation:Connect(update)
end

return SwingStep
