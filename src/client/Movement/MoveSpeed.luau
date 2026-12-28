--!strict
-- MoveSpeed: the one place the client sets Humanoid.WalkSpeed.
--
--   WalkSpeed = Config.WALK_SPEED * (100% + Speed) * every multiplier set here
--
-- The Speed stat comes from the server (StatsService publishes it as the
-- Stat_Speed attribute, so Foraging and Agility raise it). Sprint
-- and combat each set a multiplier under their own name instead of writing
-- WalkSpeed themselves, so they stack: sprinting into Light3's slow gives
-- Speed * sprint * 0.6, and the Sword Throw's 0 keeps you planted whatever
-- else is going on.
--
-- MovementController calls apply() every frame, which also wins over the
-- server's own WalkSpeed writes (stat changes, respawns).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StatMath = require(ReplicatedStorage.Shared.Progression.StatMath)

local player = Players.LocalPlayer
local multipliers: { [string]: number } = {}

local MoveSpeed = {}

-- Walking speed from the Speed stat alone.
function MoveSpeed.base(): number
	local speed = player:GetAttribute("Stat_Speed")
	return StatMath.walkSpeed(if typeof(speed) == "number" then speed else 0)
end

-- Walking speed with every multiplier applied.
function MoveSpeed.target(): number
	local speed = MoveSpeed.base()
	for _, multiplier in multipliers do
		speed *= multiplier
	end
	return speed
end

-- True while something holds you in place (a multiplier of 0).
function MoveSpeed.isRooted(): boolean
	for _, multiplier in multipliers do
		if multiplier == 0 then
			return true
		end
	end
	return false
end

-- Writes the target speed to your character's Humanoid.
function MoveSpeed.apply()
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local speed = MoveSpeed.target()
	if math.abs(humanoid.WalkSpeed - speed) > 1e-3 then
		humanoid.WalkSpeed = speed
	end
end

-- Sets the multiplier `source` puts on walking speed (0 roots you); nil or 1
-- removes it. Takes effect right away.
function MoveSpeed.set(source: string, multiplier: number?)
	if multiplier == nil or multiplier == 1 then
		multipliers[source] = nil
	else
		multipliers[source] = multiplier
	end
	MoveSpeed.apply()
end

return MoveSpeed
