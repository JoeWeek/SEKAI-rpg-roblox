--!strict
-- Drawing and putting away your own sword.
--
-- Drawing plays the draw animation (made in Moon Animator 2, used as is).
-- At its "drawsword" marker, when the hand is on the hilt, the sword moves
-- from the sheath into the hand right away on your screen, and the server
-- is told so it does the same for everyone else. Putting it away is
-- instant for now, since there's no sheathe animation yet.
--
-- The server has the final say (the character's WeaponDrawn attribute). If
-- it doesn't agree shortly after, the sword goes back to what it says.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SwordDraw = require(ReplicatedStorage.Shared.Combat.SwordDraw)
local WeaponHold = require(ReplicatedStorage.Shared.Items.WeaponHold)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local RECONCILE_AFTER = 1.5 -- seconds to wait for the server to agree

type State = {
	track: AnimationTrack?,
	drawing: boolean,
	predicted: boolean?, -- what we're showing until the server confirms
	token: {}?, -- latest prediction, so older checks can tell they're stale
}

local SwordSheath = {}

local animation = Instance.new("Animation")
animation.AnimationId = SwordDraw.ANIMATION_ID

local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

local function stateFor(character: Model): State
	local state = states[character]
	if state == nil then
		state = { drawing = false }
		states[character] = state
	end
	return state
end

local function findAnimator(character: Model): Animator?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
end

local function loadTrack(character: Model, state: State): AnimationTrack?
	if state.track then
		return state.track
	end
	local animator = findAnimator(character)
	if animator == nil then
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	state.track = track
	return track
end

-- Shows the sword drawn or put away now, tells the server, and checks back
-- later that the server agreed.
local function predict(character: Model, drawn: boolean, remote: RemoteEvent)
	local state = stateFor(character)
	local token = {}
	state.predicted = drawn
	state.token = token
	WeaponHold.place(character, drawn)
	Sfx.playAt(
		if drawn then "SwordDraw" else "SwordSheath",
		character:FindFirstChild("HumanoidRootPart") or character
	)
	remote:FireServer(if drawn then "Draw" else "Sheathe")
	task.delay(RECONCILE_AFTER, function()
		if state.token ~= token then
			return
		end
		state.predicted = nil
		state.token = nil
		local actual = WeaponHold.isDrawn(character)
		if actual ~= drawn and character.Parent then
			WeaponHold.place(character, actual)
		end
	end)
end

-- Loads the draw animation for a new character ahead of time, so the first
-- draw starts at once.
function SwordSheath.prepare(character: Model)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid:WaitForChild("Animator", 10)
		end
		loadTrack(character, stateFor(character))
	end)
end

function SwordSheath.isDrawn(character: Model): boolean
	local state = states[character]
	if state and state.predicted ~= nil then
		return state.predicted
	end
	return WeaponHold.isDrawn(character)
end

function SwordSheath.isDrawing(character: Model): boolean
	local state = states[character]
	return state ~= nil and state.drawing
end

-- Starts drawing the sword. Returns how long the animation runs (treat the
-- player as busy for that long), or nil if it's already out or coming out.
function SwordSheath.draw(character: Model, remote: RemoteEvent): number?
	local state = stateFor(character)
	if state.drawing or SwordSheath.isDrawn(character) then
		return nil
	end
	local track = loadTrack(character, state)
	if track == nil then
		predict(character, true, remote)
		return 0
	end

	state.drawing = true
	local connections: { RBXScriptConnection } = {}
	local done = false
	local function grabHilt()
		if done then
			return
		end
		done = true
		state.drawing = false
		for _, connection in connections do
			connection:Disconnect()
		end
		if character.Parent then
			predict(character, true, remote)
		end
	end
	connections = SwordDraw.onEvent(track, SwordDraw.DRAW_EVENT, grabHilt)
	track:Play(SwordDraw.FADE_IN)

	local length = if track.Length > 0 then track.Length else SwordDraw.LENGTH
	-- If the marker never comes (say the animation failed to load), still
	-- draw once the animation would have ended.
	task.delay(length, grabHilt)
	return length
end

-- Puts the sword back in its sheath. Returns false if it isn't out.
function SwordSheath.sheathe(character: Model, remote: RemoteEvent): boolean
	local state = stateFor(character)
	if state.drawing or not SwordSheath.isDrawn(character) then
		return false
	end
	predict(character, false, remote)
	return true
end

task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync({ animation })
	end)
end)

return SwordSheath
