--!strict
-- When each animated move's hit lands, read from the animation itself.
--
-- Joseph marks the hit frame in Moon Animator 2 ("hit"). At startup the
-- server reads every move animation and uses that marker's time, so the
-- damage lands on the marked frame even after the animation is changed and
-- re-uploaded to the same ID. Until it has loaded (or if the marker is
-- missing) the move's hitTimes from WarriorKit are used.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)

type Move = WarriorKit.Move

local MoveTimings = {}

local hitTimes: { [string]: { number } } = {}

-- Fetches a KeyframeSequence, trying a few times. Yields.
function MoveTimings.fetch(animationId: string): KeyframeSequence?
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return KeyframeSequenceProvider:GetKeyframeSequenceAsync(animationId)
		end)
		if ok and typeof(result) == "Instance" and result:IsA("KeyframeSequence") then
			return result
		end
		task.wait(2 * attempt)
	end
	warn(`[Combat] couldn't load animation {animationId}`)
	return nil
end

-- The hit times to use for `move`.
function MoveTimings.hitTimes(move: Move): { number }
	return hitTimes[move.id] or move.hitTimes
end

-- Reads every move animation. Yields; call once at startup.
function MoveTimings.load()
	for id, move in WarriorKit.MOVES do
		local animation, event = move.animation, move.hitEvent
		if animation == nil or event == nil then
			continue
		end
		task.spawn(function()
			local sequence = MoveTimings.fetch(animation)
			if sequence == nil then
				return
			end
			local time = AnimEvents.timeIn(sequence, event)
			sequence:Destroy()
			if time then
				hitTimes[id] = { time }
			else
				warn(
					`[Combat] no "{event}" marker in the {id} animation; using {move.hitTimes[1]}s`
				)
			end
		end)
	end
end

return MoveTimings
