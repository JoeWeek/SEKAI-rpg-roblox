--!strict
-- Plays code-made poses on a jointed model (Motor6Ds), for attacks whose
-- real animation doesn't exist yet. A motion is a list of keys: at each one,
-- some joints are turned (and moved) by so much; joints a key leaves out go
-- back to rest. Between motions the model idles: `ambient` says how.
--
-- Each client poses the model for itself, timed by the server's clock, so
-- everyone sees the swing land when it does.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Degrees: pitch (raises a hanging arm forward, tips a body back), yaw
-- (turns to its left), roll (lifts the right arm out to the side, tips a
-- body to its left). Then studs: x right, y up, z back. Trailing zeros can be
-- left off.
export type Turn = { number }

export type Key = {
	at: number, -- seconds into the motion
	joints: { [string]: Turn },
	-- How it gets here from the key before (Quad InOut if left out).
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
}

export type Motion = {
	keys: { Key },
	loop: boolean?,
	hold: boolean?, -- stays in the last key until another motion plays
}

-- Adds to a joint's pose while nothing else moves it: gets the time, returns
-- turns per joint.
export type Ambient = (now: number, model: Model) -> { [string]: Turn }

export type Poser = {
	play: (motion: Motion, startedAt: number, speed: number) -> (), -- os.clock time
	stop: () -> (),
	-- Leaves the joints to the model's Animator while it's playing something.
	release: () -> (),
	destroy: () -> (),
}

local BLEND = 0.14 -- seconds to ease from one motion into the next
local VALUES = 6
local RELEASE_WAIT = 0.6 -- seconds to wait for a released model's animation

local RigPoser = {}

local function valueOf(turn: Turn?, index: number): number
	return if turn then turn[index] or 0 else 0
end

-- The turn of `joint` in `motion` at `time` seconds, one value.
local function sample(motion: Motion, joint: string, index: number, time: number): number
	local keys = motion.keys
	local first = keys[1]
	if time <= first.at then
		return valueOf(first.joints[joint], index)
	end
	for i = 2, #keys do
		local key = keys[i]
		if time < key.at then
			local before = keys[i - 1]
			local alpha = TweenService:GetValue(
				(time - before.at) / (key.at - before.at),
				key.style or Enum.EasingStyle.Quad,
				key.direction or Enum.EasingDirection.InOut
			)
			local from = valueOf(before.joints[joint], index)
			return from + (valueOf(key.joints[joint], index) - from) * alpha
		end
	end
	return valueOf(keys[#keys].joints[joint], index)
end

local function toCFrame(values: { number }): CFrame
	return CFrame.new(values[4], values[5], values[6])
		* CFrame.fromEulerAnglesYXZ(math.rad(values[1]), math.rad(values[2]), math.rad(values[3]))
end

-- Poses `model` from now on. `ambient` is its idle.
function RigPoser.attach(model: Model, ambient: Ambient?): Poser
	local joints: { [string]: Motor6D } = {}
	local function adopt(instance: Instance)
		if instance:IsA("Motor6D") then
			joints[instance.Name] = instance
		end
	end
	for _, descendant in model:GetDescendants() do
		adopt(descendant)
	end
	-- Parts of it may still be on their way.
	local added = model.DescendantAdded:Connect(adopt)

	local motion: Motion? = nil
	local startedAt = 0
	local speed = 1
	-- The pose shown last frame and the one a new motion blends from.
	local current: { [string]: { number } } = {}
	local from: { [string]: { number } } = {}
	local blendFrom = 0
	-- Released since then (nil: posing). An Animator writes the same joints.
	local releasedAt: number? = nil

	local function animating(): boolean
		local animator = model:FindFirstChildWhichIsA("Animator", true)
		return animator ~= nil and #animator:GetPlayingAnimationTracks() > 0
	end

	local function setMotion(new: Motion?, at: number, rate: number)
		motion, startedAt, speed = new, at, rate
		releasedAt = nil
		blendFrom = os.clock()
		from = {}
		for name, values in current do
			local copy = table.clone(values)
			for i = 1, 3 do
				-- A full turn is no turn: don't spin back through it.
				copy[i] = (copy[i] + 180) % 360 - 180
			end
			from[name] = copy
		end
	end

	local connection = RunService.PreSimulation:Connect(function()
		if model.Parent == nil then
			return
		end
		local now = os.clock()
		if releasedAt then
			-- (It takes a moment for the animation to reach this client.)
			if now - releasedAt < RELEASE_WAIT or animating() then
				return
			end
			setMotion(nil, 0, 1)
		end
		local playing = motion
		local time = (now - startedAt) * speed
		if playing then
			local last = playing.keys[#playing.keys].at
			if time >= last then
				if playing.loop then
					time %= last
				elseif not playing.hold then
					setMotion(nil, 0, 1)
					playing = nil
				end
			end
		end
		local idle = if ambient then ambient(now, model) else {}
		local blend = math.clamp((now - blendFrom) / BLEND, 0, 1)
		for name, joint in joints do
			local values = table.create(VALUES, 0)
			for i = 1, VALUES do
				local value = if playing then sample(playing, name, i, time) else 0
				value += valueOf(idle[name], i)
				local before = from[name]
				if before and blend < 1 then
					value = before[i] + (value - before[i]) * blend
				end
				values[i] = value
			end
			current[name] = values
			joint.Transform = toCFrame(values)
		end
	end)

	return {
		play = function(new: Motion, at: number, rate: number)
			setMotion(new, at, rate)
		end,
		stop = function()
			setMotion(nil, 0, 1)
		end,
		release = function()
			setMotion(nil, 0, 1)
			releasedAt = os.clock()
		end,
		destroy = function()
			connection:Disconnect()
			added:Disconnect()
		end,
	}
end

return RigPoser
