--!strict
-- Plays the animated moves (Joseph's Moon Animator 2 animations, used
-- exactly as uploaded) on your own character. Roblox copies animations you
-- play on your own character to everyone else, so other players see them
-- without anything extra.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)

type Move = WarriorKit.Move

local FADE_IN = 0.05
local FADE_OUT = 0.15

local MoveTracks = {}

local animations: { [string]: Animation } = {}
for id, move in WarriorKit.MOVES do
	if move.animation then
		local animation = Instance.new("Animation")
		animation.Name = id
		animation.AnimationId = move.animation
		animations[id] = animation
	end
end

type State = {
	tracks: { [string]: AnimationTrack },
	playing: AnimationTrack?,
}

local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

local function stateFor(character: Model): State
	local state = states[character]
	if state == nil then
		state = { tracks = {} }
		states[character] = state
	end
	return state
end

local function findAnimator(character: Model): Animator?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
end

local function trackFor(character: Model, moveId: string): AnimationTrack?
	local animation: Animation? = animations[moveId]
	if animation == nil then
		return nil
	end
	local state = stateFor(character)
	local cached: AnimationTrack? = state.tracks[moveId]
	if cached then
		return cached
	end
	local animator = findAnimator(character)
	if animator == nil then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	state.tracks[moveId] = track
	return track
end

-- Loads a new character's move animations ahead of time, so the first
-- swing starts at once.
function MoveTracks.prepare(character: Model)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid:WaitForChild("Animator", 10)
		end
		for moveId in animations do
			trackFor(character, moveId)
		end
	end)
end

-- Starts a move's animation (stopping the one before). Returns the track,
-- or nil if the move has no animation or it couldn't load.
function MoveTracks.play(character: Model, move: Move): AnimationTrack?
	local track = trackFor(character, move.id)
	if track == nil then
		return nil
	end
	local state = stateFor(character)
	local previous = state.playing
	if previous and previous ~= track and previous.IsPlaying then
		previous:Stop(FADE_IN)
	end
	state.playing = track
	if track.IsPlaying then
		track:Stop(0)
	end
	track:Play(FADE_IN)
	return track
end

-- The track playing for a move right now, if any.
function MoveTracks.current(character: Model): AnimationTrack?
	local state = states[character]
	local track = if state then state.playing else nil
	return if track and track.IsPlaying then track else nil
end

-- Stops whatever move animation is playing (jump or dodge cancel).
function MoveTracks.stop(character: Model)
	local state = states[character]
	local track = if state then state.playing else nil
	if state and track then
		state.playing = nil
		if track.IsPlaying then
			track:Stop(FADE_OUT)
		end
	end
end

task.spawn(function()
	local list = {}
	for _, animation in animations do
		table.insert(list, animation)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

return MoveTracks
