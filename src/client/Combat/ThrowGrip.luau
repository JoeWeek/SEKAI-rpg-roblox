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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

type Watch = {
	character: Model,
	release: number?,
	catch: number?,
	flying: boolean,
}

local ThrowGrip = {}

local THROW_ASSET = SwordThrow.ANIMATION_ID:match("%d+$")

local watching: { [AnimationTrack]: Watch } = {}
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
	animator.AnimationPlayed:Connect(function(track)
		if isThrow(track) and watching[track] == nil then
			watching[track] = { character = character, flying = false }
		end
	end)
	for _, track in animator:GetPlayingAnimationTracks() do
		if isThrow(track) and watching[track] == nil then
			watching[track] = { character = character, flying = false }
		end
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
		if flying ~= entry.flying then
			entry.flying = flying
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
end

return ThrowGrip
