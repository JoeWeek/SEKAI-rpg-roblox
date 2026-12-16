--!strict
-- Reading Joseph's uploaded animations on the server (their length and
-- marker times), so the server times things off the same animation the
-- players see, even after it's re-uploaded to the same ID.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")

local AnimSequences = {}

-- Fetches a KeyframeSequence, trying a few times. Yields. The caller
-- destroys it when done.
function AnimSequences.fetch(animationId: string): KeyframeSequence?
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return KeyframeSequenceProvider:GetKeyframeSequenceAsync(animationId)
		end)
		if ok and typeof(result) == "Instance" and result:IsA("KeyframeSequence") then
			return result
		end
		task.wait(2 * attempt)
	end
	warn(`[Anim] couldn't load animation {animationId}`)
	return nil
end

-- How long a sequence runs: its last keyframe's time.
function AnimSequences.length(sequence: KeyframeSequence): number
	local last = 0
	for _, keyframe in sequence:GetKeyframes() do
		if keyframe:IsA("Keyframe") then
			last = math.max(last, keyframe.Time)
		end
	end
	return last
end

return AnimSequences
