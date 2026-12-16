--!strict
-- Finding the moments Joseph marks in his Moon Animator 2 animations
-- ("hit", "drawsword", "SwordThrowStart"...), whichever way Moon saved them:
--   * a KeyframeMarker named "EventName" whose value is the event
--   * a KeyframeMarker named after the event
--   * a Keyframe named after the event
-- Case doesn't matter.

local AnimEvents = {}

-- Moon Animator 2 saves each event as a marker with this name.
AnimEvents.MOON_MARKER = "EventName"

-- True if a marker (or keyframe) called `name`, with `value`, is `event`.
function AnimEvents.isEvent(name: string, value: unknown, event: string): boolean
	local wanted = event:lower()
	if name:lower() == wanted then
		return true
	end
	return name == AnimEvents.MOON_MARKER and typeof(value) == "string" and value:lower() == wanted
end

-- Calls `callback` (at most once) when the playing track reaches `event`.
-- Returns the connections so the caller can disconnect them.
function AnimEvents.onEvent(
	track: AnimationTrack,
	event: string,
	callback: () -> ()
): { RBXScriptConnection }
	local fired = false
	local function fire()
		if not fired then
			fired = true
			callback()
		end
	end
	return {
		track:GetMarkerReachedSignal(AnimEvents.MOON_MARKER):Connect(function(value)
			if AnimEvents.isEvent(AnimEvents.MOON_MARKER, value, event) then
				fire()
			end
		end),
		track:GetMarkerReachedSignal(event):Connect(fire),
		track.KeyframeReached:Connect(function(keyframeName)
			if AnimEvents.isEvent(keyframeName, nil, event) then
				fire()
			end
		end),
	}
end

-- When `event` happens in a loaded track, if it's saved as a keyframe name
-- (exact case), or nil. Roblox can't look up a marker's time on a track:
-- for those, use onEvent or timeIn.
function AnimEvents.timeOnTrack(track: AnimationTrack, event: string): number?
	if track.Length <= 0 then
		return nil
	end
	local ok, time = pcall(function()
		return track:GetTimeOfKeyframe(event)
	end)
	return if ok and typeof(time) == "number" then time else nil
end

-- When `event` happens in a KeyframeSequence (the earliest time), or nil.
function AnimEvents.timeIn(sequence: KeyframeSequence, event: string): number?
	local best: number? = nil
	for _, keyframe in sequence:GetKeyframes() do
		if not keyframe:IsA("Keyframe") then
			continue
		end
		local found = AnimEvents.isEvent(keyframe.Name, nil, event)
		if not found then
			for _, marker in keyframe:GetMarkers() do
				if
					marker:IsA("KeyframeMarker")
					and AnimEvents.isEvent(marker.Name, marker.Value, event)
				then
					found = true
					break
				end
			end
		end
		if found and (best == nil or keyframe.Time < best) then
			best = keyframe.Time
		end
	end
	return best
end

return AnimEvents
