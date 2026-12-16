--!strict
-- The catch minigame's rules. Shared, so the client plays it and the
-- server replays the player's button presses to check the result.
--
-- The meter runs from 0 (bottom) to 1 (top). The fish swims toward targets
-- it picks with a seeded Random. The catch bar sinks unless the button is
-- held. While the fish is inside the bar the catch meter (progress) fills;
-- while it's out it drains. Full = caught, empty = it got away.
--
-- Everything moves in fixed ticks of TICK seconds, so the same seed, fish,
-- bar size and button presses always give the same result, on the client
-- and on the server.
--
--   local state = Minigame.new(seed, fish, barSize)
--   Minigame.step(state, holding)        one tick
--   Minigame.replay(seed, fish, barSize, toggles) -> won, ticks
--     toggles = the tick numbers (state.tick before the step) at which the
--     button changed, starting released.

local Config = require(script.Parent.Parent.Config)

export type Fish = {
	speed: number,
	dart: number,
	pull: number,
}

export type State = {
	tick: number,
	fishY: number,
	fishVel: number,
	target: number,
	barY: number,
	barVel: number,
	barSize: number,
	progress: number,
	finished: boolean,
	won: boolean,
	rng: Random,
	fish: Fish,
}

local Minigame = {}

Minigame.TICK = 1 / 60
Minigame.MAX_TICKS = 60 * 90 -- a fight can't last more than 90 seconds
Minigame.MAX_TOGGLES = 4000

local LIFT = 3.0 -- the bar's upward push while held (meters per second²)
local GRAVITY = 2.3 -- and its fall when let go
local BAR_MAX_SPEED = 1.4
local BOUNCE = 0.35 -- the bar bounces off the bottom with this share of its speed
local FISH_PULL = 16 -- how hard the fish steers toward its target
local FISH_DAMPING = 5.5
local WANDER = 1.4 -- small wiggles per second once it reaches its target
local EDGE = 0.04 -- the fish keeps this far from the ends

function Minigame.new(seed: number, fish: Fish, barSize: number): State
	return {
		tick = 0,
		fishY = 0.2,
		fishVel = 0,
		target = 0.5,
		barY = 0,
		barVel = 0,
		barSize = math.clamp(barSize, 0.05, 0.9),
		progress = Config.FISHING.PROGRESS_START,
		finished = false,
		won = false,
		rng = Random.new(seed),
		fish = fish,
	}
end

function Minigame.step(s: State, holding: boolean)
	if s.finished then
		return
	end
	local dt = Minigame.TICK
	local fish = s.fish
	s.tick += 1

	-- The fish: now and then it darts somewhere new; at its target it wiggles.
	local roll = s.rng:NextNumber()
	if roll < fish.dart * dt then
		s.target = s.rng:NextNumber(EDGE, 1 - EDGE)
	elseif math.abs(s.target - s.fishY) < 0.03 and roll < (fish.dart + WANDER) * dt then
		s.target = math.clamp(s.fishY + s.rng:NextNumber(-0.14, 0.14), EDGE, 1 - EDGE)
	end
	local accel = (s.target - s.fishY) * FISH_PULL - s.fishVel * FISH_DAMPING
	s.fishVel = math.clamp(s.fishVel + accel * dt, -fish.speed, fish.speed)
	s.fishY = math.clamp(s.fishY + s.fishVel * dt, 0, 1)

	-- The catch bar.
	s.barVel = math.clamp(
		s.barVel + (if holding then LIFT else -GRAVITY) * dt,
		-BAR_MAX_SPEED,
		BAR_MAX_SPEED
	)
	s.barY += s.barVel * dt
	local top = 1 - s.barSize
	if s.barY < 0 then
		s.barY = 0
		s.barVel = -s.barVel * BOUNCE
		if s.barVel < 0.05 then
			s.barVel = 0
		end
	elseif s.barY > top then
		s.barY = top
		s.barVel = 0
	end

	-- The catch meter.
	if s.fishY >= s.barY and s.fishY <= s.barY + s.barSize then
		s.progress += Config.FISHING.PROGRESS_GAIN * fish.pull * dt
	else
		s.progress -= Config.FISHING.PROGRESS_DRAIN * dt
	end
	if s.progress >= 1 then
		s.progress = 1
		s.finished = true
		s.won = true
	elseif s.progress <= 0 then
		s.progress = 0
		s.finished = true
	elseif s.tick >= Minigame.MAX_TICKS then
		s.finished = true
	end
end

-- Plays a whole fight from its button presses. Returns whether the fish
-- was caught and how many ticks the fight took.
function Minigame.replay(
	seed: number,
	fish: Fish,
	barSize: number,
	toggles: { number }
): (boolean, number)
	local s = Minigame.new(seed, fish, barSize)
	local holding = false
	local index = 1
	while not s.finished do
		local at = toggles[index]
		while at ~= nil and at <= s.tick do
			holding = not holding
			index += 1
			at = toggles[index]
		end
		Minigame.step(s, holding)
	end
	return s.won, s.tick
end

-- The catch bar's size for a Fishing level.
function Minigame.barSize(level: number): number
	return math.min(
		Config.FISHING.BAR_MAX,
		Config.FISHING.BAR_BASE + level * Config.FISHING.BAR_PER_LEVEL
	)
end

return Minigame
