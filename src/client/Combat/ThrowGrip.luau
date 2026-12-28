--!strict
-- Makes a thrown sword fly. Runs on every client for every character it
-- sees (yours and other players').
--
-- The throw animation carries the weapon's second grip part ("Sword") out
-- and back. While the animation is between its SwordThrowStart and
-- SwordThrowHandEnd keyframes, the weapon is held by that grip (ThrowWeld)
-- instead of the hand grip (HandWeld), so it follows the flight, and its
-- trail is on. Animations other players play reach every client on their
-- own, so this just watches each character's Animator.
--
-- Dodging out of the throw (from the moment the sword is furthest out) stops
-- the animation with the sword still in the air. A copy of the sword then
-- flies home by itself, to the hand wherever the player has gone, while the
-- real one waits in the hand unseen (SwordThrow.homeward, the same way back
-- the server checks for hits).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local Fx = require(script.Parent.Fx)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

type Watch = {
	character: Model,
	release: number?,
	catch: number?,
	flying: boolean,
	-- While it flies: how far into the animation, and where the Handle is.
	time: number,
	at: CFrame?,
}

-- A sword flying home after a dodge.
type Homing = {
	character: Model,
	weapon: Model, -- the real one, in the hand
	handle: BasePart,
	copy: Model,
	from: CFrame,
	leftAt: number, -- seconds into the animation when the dodge came
	startedAt: number,
}

local ThrowGrip = {}

local THROW_ASSET = SwordThrow.ANIMATION_ID:match("%d+$")

local watching: { [AnimationTrack]: Watch } = {}
local homing: { [Model]: Homing } = {}
local started = false

local function findWelds(character: Model): (Weld?, Weld?, Trail?)
	local model = character:FindFirstChild(Weapons.MODEL_NAME)
	local handle = if model then model:FindFirstChild(Weapons.ROOT_PART) else nil
	if handle == nil then
		return nil, nil, nil
	end
	local hand = handle:FindFirstChild(Weapons.HAND_WELD)
	local thrown = handle:FindFirstChild(SwordThrow.WELD)
	local trail = if model then model:FindFirstChild(Weapons.TRAIL_NAME, true) else nil
	return if hand and hand:IsA("Weld") then hand else nil,
		if thrown and thrown:IsA("Weld") then thrown else nil,
		if trail and trail:IsA("Trail") then trail else nil
end

-- Moves the weapon onto the flying grip (true) or back into the hand.
-- Only touches a weapon that's in the hand (or in the air), never one in
-- its sheath.
local function setFlying(character: Model, flying: boolean)
	local hand, thrown, trail = findWelds(character)
	if hand == nil or thrown == nil then
		return
	end
	if flying and hand.Enabled then
		hand.Enabled = false
		thrown.Enabled = true
	elseif not flying and thrown.Enabled then
		thrown.Enabled = false
		hand.Enabled = true
	else
		return
	end
	if trail then
		trail.Enabled = flying
	end
end

-- Shows or hides the real weapon on this screen.
local function setHidden(weapon: Model, hidden: boolean)
	for _, part in weapon:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- The sword's copy is done: it stays where it is, unseen, until its trail has
-- run out.
local function endHoming(entry: Homing, caught: boolean)
	if homing[entry.character] == entry then
		homing[entry.character] = nil
	end
	setHidden(entry.weapon, false)
	local lasts = 0
	for _, item in entry.copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Transparency = 1
		elseif item:IsA("Trail") then
			lasts = math.max(lasts, item.Lifetime)
		end
	end
	task.delay(lasts, function()
		entry.copy:Destroy()
	end)
	if caught then
		Sfx.playAt("Catch", entry.weapon)
	end
end

-- The player dodged with the sword in the air at `from`: it flies home.
local function startHoming(character: Model, from: CFrame, leftAt: number)
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	local handle = if weapon then weapon:FindFirstChild(Weapons.ROOT_PART) else nil
	if weapon == nil or not weapon:IsA("Model") or handle == nil or not handle:IsA("BasePart") then
		return
	end
	local previous = homing[character]
	if previous then
		endHoming(previous, false)
	end

	local copy = weapon:Clone()
	copy.Name = "ThrownSword"
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
		elseif
			item:IsA("JointInstance")
			or item:IsA("WeldConstraint")
			or item:IsA("AudioEmitter")
		then
			item:Destroy()
		elseif item:IsA("Trail") then
			item.Enabled = item.Name == Weapons.TRAIL_NAME
		end
	end
	copy:PivotTo(from * handle.PivotOffset)
	copy.Parent = Fx.folder()
	setHidden(weapon, true)
	homing[character] = {
		character = character,
		weapon = weapon,
		handle = handle,
		copy = copy,
		from = from,
		leftAt = leftAt,
		startedAt = os.clock(),
	}
end

-- Each frame: the swords on their way home.
local function updateHoming()
	local now = os.clock()
	for character, entry in homing do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if
			character.Parent == nil
			or humanoid == nil
			or humanoid.Health <= 0
			or entry.weapon.Parent ~= character
			or entry.copy.Parent == nil
		then
			endHoming(entry, false)
			continue
		end
		local time = entry.leftAt + (now - entry.startedAt)
		local handle = entry.handle
		if time >= SwordThrow.CATCH_TIME then
			-- It covers the last stretch in one frame: take the trail there.
			entry.copy:PivotTo(handle.CFrame * handle.PivotOffset)
			endHoming(entry, true)
			continue
		end
		entry.copy:PivotTo(
			SwordThrow.homeward(entry.from, entry.leftAt, handle.CFrame, time) * handle.PivotOffset
		)
		-- (Again each frame: zooming the camera shows and hides your body.)
		setHidden(entry.weapon, true)
	end
end

local function keyframeTime(track: AnimationTrack, name: string): number?
	local ok, time = pcall(function()
		return track:GetTimeOfKeyframe(name)
	end)
	return if ok and typeof(time) == "number" then time else nil
end

local function isThrow(track: AnimationTrack): boolean
	local animation: Animation? = track.Animation
	return animation ~= nil and animation.AnimationId:match("%d+$") == THROW_ASSET
end

local function watchAnimator(character: Model, animator: Animator)
	local function watch(track: AnimationTrack)
		if isThrow(track) and watching[track] == nil then
			watching[track] = { character = character, flying = false, time = 0 }
		end
	end
	animator.AnimationPlayed:Connect(watch)
	for _, track in animator:GetPlayingAnimationTracks() do
		watch(track)
	end
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = if humanoid then humanoid:WaitForChild("Animator", 10) else nil
	if animator and animator:IsA("Animator") then
		watchAnimator(character, animator)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

-- Each frame, after the Animator has posed everyone: is the sword in the air?
local function update()
	for track, entry in watching do
		local playing = track.IsPlaying and entry.character.Parent ~= nil
		if playing and entry.release == nil and track.Length > 0 then
			entry.release = keyframeTime(track, SwordThrow.RELEASE_EVENT) or SwordThrow.RELEASE_TIME
			entry.catch = keyframeTime(track, SwordThrow.CATCH_EVENT) or SwordThrow.CATCH_TIME
		end
		local release = entry.release or SwordThrow.RELEASE_TIME
		local catch = entry.catch or SwordThrow.CATCH_TIME
		local time = track.TimePosition
		local flying = playing and time >= release and time < catch
		if flying and entry.flying then
			local _, thrown = findWelds(entry.character)
			local handle = if thrown then thrown.Parent else nil
			if handle and handle:IsA("BasePart") then
				entry.time, entry.at = time, handle.CFrame
			end
		end
		if flying ~= entry.flying then
			entry.flying = flying
			local from = entry.at
			if not playing and from and entry.character.Parent ~= nil then
				startHoming(entry.character, from, entry.time)
			end
			setFlying(entry.character, flying)
			-- The spin whooshes along with the sword; back in the hand, a catch.
			local weapon = entry.character:FindFirstChild(Weapons.MODEL_NAME)
			local at = weapon or entry.character:FindFirstChild("HumanoidRootPart")
			if at then
				if flying then
					Sfx.playAt("ThrowSpin", at)
				elseif playing then
					Sfx.playAt("Catch", at)
				end
			end
		end
		if not playing then
			watching[track] = nil
		end
	end
end

-- The sword `character` has in the air right now, and its Handle.
function ThrowGrip.inAir(character: Model): (Model?, BasePart?)
	local entry = homing[character]
	if entry then
		return entry.copy, entry.copy.PrimaryPart
	end
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	local _, thrown = findWelds(character)
	if weapon and weapon:IsA("Model") and thrown and thrown.Enabled then
		return weapon, weapon.PrimaryPart
	end
	return nil, nil
end

function ThrowGrip.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	RunService.PreSimulation:Connect(update)
	-- PreRender: the body is posed for this frame, so the sword heads for the
	-- hand where it's drawn.
	RunService.PreRender:Connect(updateHoming)
end

return ThrowGrip
