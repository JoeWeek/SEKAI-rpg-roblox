--!strict
-- RootMotion: animations that carry the whole body somewhere. Joseph's
-- Ground Slam moves the body about 9.4 studs forward through its root joint
-- (HumanoidRootPart -> LowerTorso). Roblox never moves the HumanoidRootPart
-- for an animation, so without this the camera would stay behind and the
-- body would snap back to the start when the animation ends.
--
-- Every frame, after the Animator has posed the body, the forward part of
-- the root joint's offset is taken out of the pose and the character is
-- moved forward by the same amount instead, so the body ends up exactly
-- where the animation puts it, and stays there. Up and down stays in the
-- animation (the character's root stays on the ground); your camera rises
-- with you by GroundSlam.CAMERA_FOLLOW of the height.
--
-- The character only ever moves forward: where the animation sways back a
-- little (the dive), that sway stays in the pose. Walls stop you as they
-- would when walking.
--
-- Your own move can go further or less far than the animation's
-- (RootMotion.setNextReach, the Ground Slam's lunge onto a mob): the body is
-- still drawn over the root wherever it ends up.
--
-- Runs on every client for every character: your client moves you, and
-- each client takes the same offset out of the pose of everyone it sees.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GroundSlam = require(ReplicatedStorage.Shared.Combat.GroundSlam)
local AnimationWatch = require(script.Parent.AnimationWatch)

type Settings = {
	cameraFollow: number, -- share of the body's height the camera rises by
}

-- The animations that move the character, by asset number.
local ANIMATIONS: { [string]: Settings } = {
	[AnimationWatch.assetNumber(GroundSlam.ANIMATION_ID)] = {
		cameraFollow = GroundSlam.CAMERA_FOLLOW,
	},
}

-- After the animation ends, keep the body over the root a little longer
-- while it blends back into the idle pose.
local GRACE = 0.5
-- A frame hitch can't move you further than this at once (studs).
local MAX_STEP = 4
-- How quickly the camera catches up with the height (higher = tighter).
local CAMERA_RATE = 14
-- Strength of the push that moves your character along.
local MOVE_FORCE = 1e5

type Joint = AnimationConstraint | Motor6D

type Entry = {
	character: Model,
	track: AnimationTrack,
	settings: Settings,
	joint: Joint,
	-- Rotation of the joint's frame in the root part: the animation's
	-- offsets are in this frame.
	frame: CFrame,
	forward: number, -- furthest forward the animation has gone (studs)
	side: number, -- its sideways offset now
	written: CFrame?, -- the Transform written last frame
	endedAt: number?,
	-- Your own character only.
	reach: number, -- how far you go, as a share of how far the animation goes
	facing: CFrame?, -- which way you faced when it started
	push: LinearVelocity?,
	height: number, -- the body's height above the root, for the camera
}

local RootMotion = {}

local player = Players.LocalPlayer
local entries: { Entry } = {}
local cameraOffset = Vector3.zero
local nextReach = 1

-- The root joint: an AnimationConstraint on upgraded R15 avatars, a Motor6D
-- on older R15 rigs ("Root") and R6 ("RootJoint").
local function findRoot(character: Model): (Joint?, CFrame)
	local lowerTorso = character:FindFirstChild("LowerTorso")
	local joint = if lowerTorso then lowerTorso:FindFirstChild("Root") else nil
	if joint == nil then
		local root = character:FindFirstChild("HumanoidRootPart")
		joint = if root then root:FindFirstChild("RootJoint") else nil
	end
	if joint and joint:IsA("AnimationConstraint") then
		local attachment = joint.Attachment0
		return joint, if attachment then attachment.CFrame.Rotation else CFrame.identity
	elseif joint and joint:IsA("Motor6D") then
		return joint, joint.C0.Rotation
	end
	return nil, CFrame.identity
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

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function stopPushing(entry: Entry)
	local push = entry.push
	if push then
		entry.push = nil
		push:Destroy()
	end
end

-- Starts pushing your own character along with the animation.
local function startPushing(entry: Entry, root: BasePart)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	entry.facing = CFrame.lookAt(Vector3.zero, flat.Unit)

	local attachment = root:FindFirstChild("RootAttachment")
	if attachment == nil or not attachment:IsA("Attachment") then
		local created = Instance.new("Attachment")
		created.Name = "RootAttachment"
		created.Parent = root
		attachment = created
	end
	local push = Instance.new("LinearVelocity")
	push.Name = "RootMotion"
	push.Attachment0 = attachment :: Attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	-- Across the ground only: gravity and slopes still work as usual.
	push.MaxAxesForce = Vector3.new(MOVE_FORCE, 0, MOVE_FORCE)
	push.VectorVelocity = Vector3.zero
	push.Parent = root
	entry.push = push
end

local function onPlayed(character: Model, track: AnimationTrack)
	local animation: Animation? = track.Animation
	local settings = if animation
		then ANIMATIONS[AnimationWatch.assetNumber(animation.AnimationId)]
		else nil
	local joint, frame = findRoot(character)
	if settings == nil or joint == nil then
		return
	end
	-- Played again before the last one finished: that one is over.
	for index = #entries, 1, -1 do
		local old = entries[index]
		if old.character == character then
			stopPushing(old)
			table.remove(entries, index)
		end
	end
	local entry: Entry = {
		character = character,
		track = track,
		settings = settings,
		joint = joint,
		frame = frame,
		forward = 0,
		side = 0,
		height = 0,
		reach = 1,
	}
	local root = rootOf(character)
	if character == player.Character and root then
		entry.reach = nextReach
		nextReach = 1
		startPushing(entry, root)
	end
	table.insert(entries, entry)
end

-- One frame of one character. Returns false once it's finished.
local function step(entry: Entry, now: number, dt: number): boolean
	local character = entry.character
	if character.Parent == nil or entry.joint.Parent == nil then
		stopPushing(entry)
		return false
	end
	if entry.endedAt == nil and not entry.track.IsPlaying then
		entry.endedAt = now
		stopPushing(entry)
	end
	local endedAt = entry.endedAt
	if endedAt and now - endedAt > GRACE then
		entry.height = 0
		return false
	end

	local raw = entry.joint.Transform
	local written = entry.written
	if written and raw:FuzzyEq(written) then
		-- The Animator didn't pose this character this frame (far away or
		-- off screen): what's there is already ours.
		if entry.push then
			entry.push.VectorVelocity = Vector3.zero
		end
		return true
	end

	-- The animation's offset of the body, in the root part's space.
	local offset = entry.frame:VectorToWorldSpace(raw.Position)
	entry.height = math.max(offset.Y, 0)

	local moved: Vector3
	if endedAt then
		-- Blending back to idle: keep the body over the root.
		moved = Vector3.new(offset.X, 0, offset.Z)
	else
		local forward = math.max(entry.forward, -offset.Z)
		local stepForward = forward - entry.forward
		local stepSide = offset.X - entry.side
		entry.forward = forward
		entry.side = offset.X
		moved = Vector3.new(entry.side, 0, -entry.forward)

		local push, facing = entry.push, entry.facing
		if push and facing then
			local worldStep =
				facing:VectorToWorldSpace(Vector3.new(stepSide, 0, -stepForward * entry.reach))
			if worldStep.Magnitude > MAX_STEP then
				worldStep = worldStep.Unit * MAX_STEP
			end
			push.VectorVelocity = if dt > 0 then worldStep / dt else Vector3.zero
		end
	end

	local kept = entry.frame:VectorToObjectSpace(offset - moved)
	local transform = CFrame.new(kept) * raw.Rotation
	setTransform(entry.joint, transform)
	entry.written = transform
	return true
end

-- Your camera rises with your character while it's in the air.
local function updateCamera(dt: number)
	local target = Vector3.zero
	local character = player.Character
	for _, entry in entries do
		if entry.character == character then
			target = Vector3.new(0, entry.height * entry.settings.cameraFollow, 0)
		end
	end
	if target == Vector3.zero and cameraOffset == Vector3.zero then
		return
	end
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	cameraOffset = cameraOffset:Lerp(target, 1 - math.exp(-CAMERA_RATE * dt))
	if target == Vector3.zero and cameraOffset.Magnitude < 0.05 then
		cameraOffset = Vector3.zero
	end
	if humanoid then
		humanoid.CameraOffset = cameraOffset
	end
end

-- Your next animation with root motion carries you `reach` times as far
-- forward as the animation does (1 = as animated, 0 = stay on the spot).
function RootMotion.setNextReach(reach: number)
	nextReach = math.max(reach, 0)
end

function RootMotion.start()
	local ids = {}
	for id in ANIMATIONS do
		table.insert(ids, id)
	end
	AnimationWatch.onPlayed(ids, onPlayed)

	-- PreSimulation runs after the Animator has written this frame's pose
	-- and before physics moves the character, so the push and the pose
	-- change in the same frame.
	RunService.PreSimulation:Connect(function(dt: number)
		local now = os.clock()
		for index = #entries, 1, -1 do
			if not step(entries[index], now, dt) then
				table.remove(entries, index)
			end
		end
		updateCamera(dt)
	end)
	player.CharacterAdded:Connect(function()
		cameraOffset = Vector3.zero
	end)
end

return RootMotion
