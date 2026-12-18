--!strict
-- Plays the animated moves (Joseph's Moon Animator 2 animations, used
-- exactly as uploaded) on your own character: the Warrior's moves, and the
-- four dodges (keys from MoveTracks.dodgeKey). Roblox copies animations you
-- play on your own character to everyone else, so other players see them
-- without anything extra. One plays at a time: starting one stops the last.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dodge = require(ReplicatedStorage.Shared.Combat.Dodge)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)

type Move = WarriorKit.Move

local FADE_IN = 0.05
local FADE_OUT = 0.15

local MoveTracks = {}

local animations: { [string]: Animation } = {}
-- Dodges outrank the swings, so one cuts a swing off cleanly.
local priorities: { [string]: Enum.AnimationPriority } = {}

local function add(key: string, animationId: string, priority: Enum.AnimationPriority)
	local animation = Instance.new("Animation")
	animation.Name = key
	animation.AnimationId = animationId
	animations[key] = animation
	priorities[key] = priority
end

for id, move in WarriorKit.MOVES do
	if move.animation then
		add(id, move.animation, Enum.AnimationPriority.Action)
	end
end

-- The key a dodge animation plays under.
function MoveTracks.dodgeKey(kind: Dodge.Kind): string
	return "Dodge" .. kind
end

for _, kind: Dodge.Kind in Dodge.KINDS do
	add(MoveTracks.dodgeKey(kind), Dodge.ANIMATIONS[kind], Enum.AnimationPriority.Action2)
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

local function trackFor(character: Model, key: string): AnimationTrack?
	local animation: Animation? = animations[key]
	if animation == nil then
		return nil
	end
	local state = stateFor(character)
	local cached: AnimationTrack? = state.tracks[key]
	if cached then
		return cached
	end
	local animator = findAnimator(character)
	if animator == nil then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = priorities[key] or Enum.AnimationPriority.Action
	track.Looped = false
	state.tracks[key] = track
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
		for key in animations do
			trackFor(character, key)
		end
	end)
end

-- Starts the animation under `key` (a move id or a dodgeKey), stopping the
-- one before. Returns the track, or nil if there's none or it couldn't
-- load.
function MoveTracks.playKey(character: Model, key: string): AnimationTrack?
	local track = trackFor(character, key)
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
	-- Full speed: a swing held on its last frame (or a throw held at its
	-- wind-up) was left at speed 0.
	track:Play(FADE_IN, 1, 1)
	return track
end

-- Starts a move's animation (stopping the one before). Returns the track,
-- or nil if the move has no animation or it couldn't load.
function MoveTracks.play(character: Model, move: Move): AnimationTrack?
	return MoveTracks.playKey(character, move.id)
end

-- The track playing for a move right now, if any.
function MoveTracks.current(character: Model): AnimationTrack?
	local state = states[character]
	local track = if state then state.playing else nil
	return if track and track.IsPlaying then track else nil
end

-- Stops whatever move animation is playing (jump or dodge cancel, or a
-- held swing pose easing back to idle), blending out over `fade` seconds.
function MoveTracks.stop(character: Model, fade: number?)
	local state = states[character]
	local track = if state then state.playing else nil
	if state and track then
		state.playing = nil
		if track.IsPlaying then
			track:Stop(fade or FADE_OUT)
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
