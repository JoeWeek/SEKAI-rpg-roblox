--!strict
-- Locomotion: Joseph's running, sprinting and sword idle animations (made
-- in Moon Animator 2, used as uploaded) on your own character.
--
-- While you move on the ground the running animation plays, and it blends
-- into the sprinting one as a sprint speeds up (and back as it slows down);
-- MovementController says how far into a sprint you are. They fade out
-- when you stop, jump, fall, climb, swim or sit, so Roblox's own
-- animations for those show as before. Swings play over them (they're
-- Action priority, these are Movement).
--
-- Each plays at its normal speed at the walk speed it was made for, and
-- faster or slower to match how fast you're really going, within the
-- limits in Config.LOCOMOTION_ANIMATIONS.
--
-- Standing still on the ground with the sword drawn holds the sword idle
-- pose (Idle priority: over Roblox's idle, under the run and the swings).
-- It blends with the run as you start and stop, and fades out when you
-- jump, fall, climb, swim, sit or put the sword away.
--
-- The sprint doesn't key the forearms, shins or feet, so those follow
-- whatever plays underneath: the Animate script Roblox puts in every
-- character. So its walk and run play the running animation too, whose
-- forearms and shins stay almost straight. That keeps the sprint looking
-- the way it does in Moon Animator, and avatar animation packs can't leak
-- through.
--
-- Roblox copies animations you play on your own character to everyone
-- else, so other players see them too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
script.Parent.Parent:WaitForChild("Combat"):WaitForChild("SwordSheath")
local SwordSheath = require(script.Parent.Parent.Combat.SwordSheath)

local SETTINGS = Config.LOCOMOTION_ANIMATIONS
local MIN_SPEED = 0.75 -- studs per second; slower counts as standing (as in Roblox's Animate)
local MIN_INPUT = 0.1 -- MoveDirection length that counts as trying to move
-- Each weight or speed change is sent to the other players, so skip ones
-- smaller than these.
local WEIGHT_STEP = 0.02
local RATE_STEP = 0.02
-- The Animate script's animations that play the running animation instead.
local UNDERLAY = { "walk", "run" }
-- Humanoid states that count as on the ground.
local GROUNDED: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
}

local player = Players.LocalPlayer

local function newAnimation(name: string, id: string): Animation
	local animation = Instance.new("Animation")
	animation.Name = name
	animation.AnimationId = id
	return animation
end

local runAnimation = newAnimation("SekaiRun", SETTINGS.RUN_ID)
local sprintAnimation = newAnimation("SekaiSprint", SETTINGS.SPRINT_ID)
local swordIdleAnimation = newAnimation("SekaiSwordIdle", SETTINGS.SWORD_IDLE_ID)

type Layer = {
	track: AnimationTrack,
	weight: number, -- last weight sent
	rate: number, -- last playback speed sent
}

type State = {
	run: Layer?,
	sprint: Layer?,
	swordIdle: Layer?,
	underlay: boolean, -- the Animate script plays the running animation
	presence: number, -- 0..1: how much the run and sprint show over Roblox's own animations
	stance: number, -- 0..1: same for the sword idle pose
	speed: number, -- how fast you were last going while moving
}

local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

local Locomotion = {}

local function stateFor(character: Model): State
	local state = states[character]
	if state == nil then
		state = { underlay = false, presence = 0, stance = 0, speed = SETTINGS.RUN_SPEED }
		states[character] = state
	end
	return state
end

-- Makes the Animate script's walk and run play the running animation, and
-- keeps it that way if Roblox swaps in the avatar's own animations later.
-- Returns false until the character has its Animate script.
local function swapUnderlay(character: Model): boolean
	local animate = character:FindFirstChild("Animate")
	if animate == nil then
		return false
	end

	local function apply()
		for _, name in UNDERLAY do
			local folder = animate:FindFirstChild(name)
			if folder == nil then
				continue
			end
			for _, child in folder:GetChildren() do
				if child:IsA("Animation") and child.AnimationId ~= SETTINGS.RUN_ID then
					child.AnimationId = SETTINGS.RUN_ID
				end
			end
		end
	end

	local function watch(animation: Animation)
		animation:GetPropertyChangedSignal("AnimationId"):Connect(apply)
	end

	apply()
	for _, descendant in animate:GetDescendants() do
		if descendant:IsA("Animation") then
			watch(descendant)
		end
	end
	animate.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Animation") then
			watch(descendant)
			task.defer(apply)
		end
	end)
	return true
end

local function load(
	animator: Animator,
	animation: Animation,
	priority: Enum.AnimationPriority
): Layer
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = true -- on your screen; others go by the uploaded animation
	return { track = track, weight = 0, rate = 1 }
end

-- How far through its cycle a layer is, 0..1.
local function phase(layer: Layer): number
	local length = layer.track.Length
	return if length > 0 then (layer.track.TimePosition / length) % 1 else 0
end

-- Plays a layer at this weight and speed: starts it at `startPhase` of its
-- cycle if it wasn't playing, and stops it at weight 0.
local function drive(layer: Layer, weight: number, rate: number, startPhase: number)
	local track = layer.track
	if weight <= 0 then
		if track.IsPlaying then
			track:Stop(0)
		end
		layer.weight = 0
		return
	end

	if not track.IsPlaying then
		track:Play(0, weight, rate)
		if track.Length > 0 then
			track.TimePosition = (startPhase % 1) * track.Length
		end
		layer.weight = weight
		layer.rate = rate
		return
	end

	-- Always land exactly on full weight; otherwise skip tiny changes.
	if
		weight ~= layer.weight and (math.abs(weight - layer.weight) >= WEIGHT_STEP or weight >= 1)
	then
		track:AdjustWeight(weight, 0)
		layer.weight = weight
	end
	if math.abs(rate - layer.rate) >= RATE_STEP then
		track:AdjustSpeed(rate)
		layer.rate = rate
	end
end

-- Called every frame. `sprint` is how far into a sprint you are, 0 (walking)
-- to 1 (full sprint).
function Locomotion.update(dt: number, sprint: number)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if humanoid then humanoid.RootPart else nil
	if character == nil or humanoid == nil or root == nil then
		return
	end

	local state = stateFor(character)
	if not state.underlay then
		state.underlay = swapUnderlay(character)
	end
	local run, sprintLayer, swordIdle = state.run, state.sprint, state.swordIdle
	if run == nil or sprintLayer == nil or swordIdle == nil then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator == nil then
			return
		end
		run = load(animator, runAnimation, Enum.AnimationPriority.Movement)
		sprintLayer = load(animator, sprintAnimation, Enum.AnimationPriority.Movement)
		swordIdle = load(animator, swordIdleAnimation, Enum.AnimationPriority.Idle)
		state.run = run
		state.sprint = sprintLayer
		state.swordIdle = swordIdle
	end
	assert(run and sprintLayer and swordIdle, "locomotion animations failed to load")

	-- Your real speed over the ground, but no more than you can walk (so a
	-- dodge's dash doesn't speed the legs up).
	local velocity = root.AssemblyLinearVelocity
	local speed = math.min(Vector3.new(velocity.X, 0, velocity.Z).Magnitude, humanoid.WalkSpeed)
	local onGround = humanoid.Health > 0 and GROUNDED[humanoid:GetState()] == true
	local moving = onGround and humanoid.MoveDirection.Magnitude > MIN_INPUT and speed > MIN_SPEED
	local holdingStill = onGround and not moving and SwordSheath.isDrawn(character)
	if moving then
		state.speed = speed -- fading out keeps the last pace
	end
	local step = dt / math.max(SETTINGS.FADE_TIME, 0.01)
	state.presence = math.clamp(state.presence + (if moving then step else -step), 0, 1)
	state.stance = math.clamp(state.stance + (if holdingStill then step else -step), 0, 1)
	drive(swordIdle, state.stance, 1, 0)

	local runRate =
		math.clamp(state.speed / SETTINGS.RUN_SPEED, SETTINGS.MIN_RATE, SETTINGS.MAX_RATE)
	local sprintRate =
		math.clamp(state.speed / SETTINGS.SPRINT_SPEED, SETTINGS.MIN_RATE, SETTINGS.MAX_RATE)
	local sprint01 = math.clamp(sprint, 0, 1)

	-- The one starting up picks up the legs where the other one has them.
	local offset = SETTINGS.SPRINT_PHASE_OFFSET
	local runWasPlaying = run.track.IsPlaying
	local sprintWasPlaying = sprintLayer.track.IsPlaying
	drive(
		run,
		state.presence * (1 - sprint01),
		runRate,
		if sprintWasPlaying then phase(sprintLayer) - offset else 0
	)
	drive(
		sprintLayer,
		state.presence * sprint01,
		sprintRate,
		if runWasPlaying then phase(run) + offset else offset
	)
end

return Locomotion
