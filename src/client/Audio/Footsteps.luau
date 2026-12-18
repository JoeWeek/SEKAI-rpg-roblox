--!strict
-- Footsteps: the sounds characters make getting about, for every player
-- near the camera (yours and everyone else's):
--
--   footsteps   one each time a foot lands in Joseph's run and sprint
--               animations, so they stay in time at any speed; the sound
--               matches what the foot lands on (grass, dirt, stone, wood...)
--   jumping     a cloth rustle and a push-off step
--   landing     both feet coming down, plus a thud after a long fall
--   water       a splash falling in, and a swimming loop
--   climbing    a climbing loop while on a ladder or truss
--
-- Roblox's own character sounds (its plastic footsteps, jump and landing
-- sounds on each HumanoidRootPart) are muted: they go into a SoundGroup
-- at volume 0. (An empty RbxCharacterSounds script in StarterPlayerScripts
-- used to turn them off; with the new PlayerScripts Roblox replaces it.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
script.Parent.Parent:WaitForChild("Combat"):WaitForChild("AnimationWatch")
local AnimationWatch = require(script.Parent.Parent.Combat.AnimationWatch)
local Sfx = require(script.Parent.Sfx)

local RUN_ASSET = AnimationWatch.assetNumber(Config.LOCOMOTION_ANIMATIONS.RUN_ID)
local SPRINT_ASSET = AnimationWatch.assetNumber(Config.LOCOMOTION_ANIMATIONS.SPRINT_ID)
-- Where in the run's cycle (0..1) each foot lands, measured from the feet
-- in the animation. The sprint's land at the same two points (its cycle is
-- offset by half, see SPRINT_PHASE_OFFSET), so one list serves both.
local FOOTFALLS = { 0.16, 0.66 }
local MIN_SPEED = 1.5 -- studs/s; slower counts as standing
local MIN_WEIGHT = 0.35 -- the run or sprint must be blended in at least this much
local MIN_GAP = 0.06 -- seconds: steps closer than this (swapping run and sprint) are one
-- Without a run animation playing (say it failed to load): a step every
-- this many studs while on the ground.
local FALLBACK_STRIDE = 5.5
local HEARING = 90 -- studs from the camera; further away, nothing is played
local HARD_LANDING = 55 -- studs/s of falling for the heavy landing thud
local SPLASH_SPEED = 20 -- studs/s of falling for a splash into water
local SPRINTING = 32 -- studs/s: counts as sprinting when no sprint animation plays
local WALKING = 12 -- studs/s: softer steps below this
local OTHERS = 0.85 -- other players' steps, a little under your own

-- Which footstep set each surface uses.
local SURFACES: { [Enum.Material]: string } = {
	[Enum.Material.Grass] = "StepGrass",
	[Enum.Material.LeafyGrass] = "StepGrass",
	[Enum.Material.Ground] = "StepDirt",
	[Enum.Material.Pebble] = "StepDirt",
	[Enum.Material.Fabric] = "StepDirt",
	[Enum.Material.Carpet] = "StepDirt",
	[Enum.Material.Mud] = "StepMud",
	[Enum.Material.Water] = "StepMud",
	[Enum.Material.Sand] = "StepSand",
	[Enum.Material.Salt] = "StepSand",
	[Enum.Material.Snow] = "StepSnow",
	[Enum.Material.Glacier] = "StepSnow",
	[Enum.Material.Ice] = "StepMarble",
	[Enum.Material.Glass] = "StepMarble",
	[Enum.Material.Marble] = "StepMarble",
	[Enum.Material.Slate] = "StepStone",
	[Enum.Material.Rock] = "StepStone",
	[Enum.Material.Cobblestone] = "StepStone",
	[Enum.Material.Basalt] = "StepStone",
	[Enum.Material.Granite] = "StepStone",
	[Enum.Material.Limestone] = "StepStone",
	[Enum.Material.Sandstone] = "StepStone",
	[Enum.Material.CrackedLava] = "StepStone",
	[Enum.Material.RoofShingles] = "StepStone",
	[Enum.Material.ClayRoofTiles] = "StepStone",
	[Enum.Material.Concrete] = "StepConcrete",
	[Enum.Material.Pavement] = "StepConcrete",
	[Enum.Material.Asphalt] = "StepConcrete",
	[Enum.Material.Brick] = "StepConcrete",
	[Enum.Material.Plaster] = "StepConcrete",
	[Enum.Material.Plastic] = "StepConcrete",
	[Enum.Material.SmoothPlastic] = "StepConcrete",
	[Enum.Material.Wood] = "StepWood",
	[Enum.Material.WoodPlanks] = "StepWood",
	[Enum.Material.Cardboard] = "StepWood",
	[Enum.Material.Metal] = "StepMetal",
	[Enum.Material.CorrodedMetal] = "StepMetal",
	[Enum.Material.DiamondPlate] = "StepMetal",
	[Enum.Material.Foil] = "StepMetal",
}
local DEFAULT_SURFACE = "StepDirt"
-- The sounds Roblox puts on every HumanoidRootPart.
local ROBLOX_SOUNDS = {
	Climbing = true,
	Died = true,
	FreeFalling = true,
	GettingUp = true,
	Jumping = true,
	Landing = true,
	Running = true,
	Splash = true,
	Swimming = true,
}

type Walker = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	tracks: { AnimationTrack },
	track: AnimationTrack?,
	phase: number?,
	travelled: number,
	fallSpeed: number,
	lastStep: number, -- os.clock() when the last step sounds
	swim: Sfx.Loop?,
	climb: Sfx.Loop?,
	params: RaycastParams,
	connections: { RBXScriptConnection },
}

local Footsteps = {}

local localPlayer = Players.LocalPlayer
local walkers: { [Model]: Walker } = {}
local muted: SoundGroup? = nil
local started = false

-- What's under the character's feet.
local function surfaceUnder(walker: Walker): string
	local result = Workspace:Raycast(walker.root.Position, Vector3.new(0, -8, 0), walker.params)
	if result == nil then
		return DEFAULT_SURFACE
	end
	return SURFACES[result.Material] or DEFAULT_SURFACE
end

local function isMine(walker: Walker): boolean
	return walker.character == localPlayer.Character
end

-- One step. `sprinting` picks a surface's sprint set where it has one
-- (SoundList "<set>Sprint", such as StepStoneSprint).
-- `lead` (seconds) times it to land that long from now.
local function footstep(walker: Walker, loudness: number, sprinting: boolean?, lead: number?)
	local volume = loudness * (if isMine(walker) then 1 else OTHERS)
	local name = surfaceUnder(walker)
	if sprinting and Sfx.has(name .. "Sprint") then
		name ..= "Sprint"
	end
	walker.lastStep = os.clock() + (lead or 0)
	Sfx.playAt(name, walker.root, { volume = volume, lead = lead })
end

-- Is the leg animation the sprint?
local function isSprint(track: AnimationTrack): boolean
	local animation: Animation? = track.Animation
	return animation ~= nil and AnimationWatch.assetNumber(animation.AnimationId) == SPRINT_ASSET
end

local function stepLoudness(speed: number, sprinting: boolean): number
	if sprinting then
		return 1.15
	elseif speed < WALKING then
		return 0.75
	end
	return 1
end

-- The run or sprint that's showing on the legs: the most blended-in one,
-- preferring Locomotion's (Movement priority) over the Animate script's
-- copy of the run underneath it.
local function legTrack(walker: Walker): AnimationTrack?
	local best: AnimationTrack? = nil
	local bestScore = -1
	for index = #walker.tracks, 1, -1 do
		local track = walker.tracks[index]
		if not track.IsPlaying then
			table.remove(walker.tracks, index)
			continue
		end
		local score = track.WeightCurrent
			+ (if track.Priority == Enum.AnimationPriority.Movement then 10 else 0)
		if score > bestScore then
			best, bestScore = track, score
		end
	end
	return best
end

local function crossed(from: number, to: number, mark: number): boolean
	if to >= from then
		return mark > from and mark <= to
	end
	return mark > from or mark <= to -- wrapped round to the next cycle
end

local function stopLoop(loop: Sfx.Loop?)
	if loop then
		loop.stop(0.25)
	end
end

local function onState(walker: Walker, old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
	local root = walker.root
	if new == Enum.HumanoidStateType.Jumping then
		Sfx.playAt("Jump", root, { volume = if isMine(walker) then 1 else OTHERS })
		footstep(walker, 0.6)
	elseif new == Enum.HumanoidStateType.Freefall then
		walker.fallSpeed = 0
	elseif new == Enum.HumanoidStateType.Landed then
		if walker.fallSpeed >= HARD_LANDING then
			Sfx.playAt("LandHeavy", root)
			footstep(walker, 1.2)
		else
			footstep(walker, 0.9)
			task.delay(0.07, function()
				if walker.root.Parent then
					footstep(walker, 0.65)
				end
			end)
		end
	end

	if new == Enum.HumanoidStateType.Swimming then
		if old == Enum.HumanoidStateType.Freefall and walker.fallSpeed >= SPLASH_SPEED then
			Sfx.playAt("Splash", root)
		end
		if walker.swim == nil then
			walker.swim = Sfx.loop("SwimLoop", root, { volume = 0 })
		end
	elseif old == Enum.HumanoidStateType.Swimming then
		stopLoop(walker.swim)
		walker.swim = nil
	end

	if new == Enum.HumanoidStateType.Climbing then
		if walker.climb == nil then
			walker.climb = Sfx.loop("ClimbLoop", root, { volume = 0 })
		end
	elseif old == Enum.HumanoidStateType.Climbing then
		stopLoop(walker.climb)
		walker.climb = nil
	end
end

-- Silences one of Roblox's own character sounds.
local function mute(sound: Instance)
	if not ROBLOX_SOUNDS[sound.Name] then
		return
	end
	if sound:IsA("Sound") then
		local group = muted
		if group == nil then
			local made = Instance.new("SoundGroup")
			made.Name = "MutedRobloxCharacterSounds"
			made.Volume = 0
			made.Parent = SoundService
			muted = made
			group = made
		end
		sound.SoundGroup = group
	elseif sound:IsA("AudioPlayer") then
		sound.Volume = 0
	end
end

local function forget(character: Model)
	local walker = walkers[character]
	if walker == nil then
		return
	end
	walkers[character] = nil
	for _, connection in walker.connections do
		connection:Disconnect()
	end
	stopLoop(walker.swim)
	stopLoop(walker.climb)
end

local function watch(character: Model)
	if walkers[character] then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if
		humanoid == nil
		or not humanoid:IsA("Humanoid")
		or root == nil
		or not root:IsA("BasePart")
	then
		return
	end
	if character.Parent == nil or walkers[character] then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = false
	local walker: Walker = {
		character = character,
		humanoid = humanoid,
		root = root,
		tracks = {},
		track = nil,
		phase = nil,
		travelled = 0,
		fallSpeed = 0,
		lastStep = 0,
		swim = nil,
		climb = nil,
		params = params,
		connections = {},
	}
	walkers[character] = walker
	for _, child in root:GetChildren() do
		mute(child)
	end
	table.insert(walker.connections, root.ChildAdded:Connect(mute))
	table.insert(
		walker.connections,
		humanoid.StateChanged:Connect(function(old, new)
			onState(walker, old, new)
		end)
	)
	table.insert(
		walker.connections,
		character.AncestryChanged:Connect(function()
			if not character.Parent then
				forget(character)
			end
		end)
	)
	table.insert(
		walker.connections,
		humanoid.Died:Connect(function()
			forget(character)
		end)
	)
end

local function update(dt: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eye = camera.CFrame.Position
	for _, walker in walkers do
		local root = walker.root
		if (root.Position - eye).Magnitude > HEARING then
			walker.track, walker.phase = nil, nil
			continue
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if velocity.Y < 0 then
			walker.fallSpeed = math.max(walker.fallSpeed, -velocity.Y)
		end
		if walker.swim then
			walker.swim.setVolume(math.clamp(speed / 14, 0.15, 1), 0.15)
		end
		if walker.climb then
			walker.climb.setVolume(math.clamp(math.abs(velocity.Y) / 10, 0, 1), 0.15)
		end

		local track = legTrack(walker)
		if
			track
			and track.Length > 0
			and track.WeightCurrent >= MIN_WEIGHT
			and speed > MIN_SPEED
		then
			-- Steps are found a frame ahead and started early by just enough
			-- to land on the footfall, so they keep an even beat at any frame
			-- rate (the sprint lands 8 a second: a frame late is a stumble).
			-- walker.phase is how far through the cycle steps are covered.
			local phase = (track.TimePosition / track.Length) % 1
			local rate = math.abs(track.Speed) / track.Length -- cycles a second
			local ahead = math.min(rate * dt, 0.45)
			local reach = (phase + ahead) % 1
			local last = walker.phase
			if walker.track ~= track then
				last = phase
				if walker.track and rate > 0 then
					-- Just swapped between run and sprint: a footfall the new
					-- one passed since the last step (bar the first half-step
					-- after it) still sounds, so the swap doesn't drop a step.
					local halfStep = 0.5 / (rate * #FOOTFALLS)
					local back = math.max(0, os.clock() - walker.lastStep - halfStep) * rate
					last = (phase - math.clamp(back, 0, 0.5 - ahead)) % 1
				end
			end
			if last and rate > 0 then
				for _, mark in FOOTFALLS do
					if crossed(last, reach, mark) then
						local untilMark = (mark - phase) % 1
						local lead = if untilMark <= ahead then untilMark / rate else 0
						if os.clock() + lead - walker.lastStep >= MIN_GAP then
							local sprinting = isSprint(track)
							footstep(walker, stepLoudness(speed, sprinting), sprinting, lead)
						end
					end
				end
			end
			walker.track, walker.phase = track, reach
			walker.travelled = 0
		elseif
			track == nil
			and speed > MIN_SPEED
			and walker.humanoid.FloorMaterial ~= Enum.Material.Air
			and walker.humanoid:GetState() == Enum.HumanoidStateType.Running
		then
			walker.track, walker.phase = nil, nil
			walker.travelled += speed * dt
			if walker.travelled >= FALLBACK_STRIDE then
				walker.travelled -= FALLBACK_STRIDE
				local sprinting = speed >= SPRINTING
				footstep(walker, stepLoudness(speed, sprinting), sprinting)
			end
		else
			walker.track, walker.phase = nil, nil
		end
	end
end

function Footsteps.start()
	if started then
		return
	end
	started = true
	AnimationWatch.onPlayed({ RUN_ASSET, SPRINT_ASSET }, function(character, track)
		local walker = walkers[character]
		if walker == nil then
			watch(character)
			walker = walkers[character]
		end
		if walker and not table.find(walker.tracks, track) then
			table.insert(walker.tracks, track)
		end
	end)
	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(watch)
		player.CharacterRemoving:Connect(forget)
		if player.Character then
			task.spawn(watch, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	RunService.Heartbeat:Connect(update)
end

return Footsteps
