--!strict
-- When each of the Castellan's attack events lands. An attack with an
-- animation takes them from the animation (the events Joseph marked in Moon
-- Animator), so moving an event and re-uploading needs no code change.
-- Attacks without one, and events the animation doesn't have, use the times
-- in Shared/Combat/Castellan.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local AnimSequences = require(script.Parent.Parent.Parent.Lib.AnimSequences)

type AttackId = Castellan.AttackId

local Timeline = {}

local lengths: { [AttackId]: number } = {}
local times: { [AttackId]: { [string]: number } } = {}

for id: AttackId, attack in Castellan.ATTACKS do
	lengths[id] = attack.length
	times[id] = table.clone(attack.events)
end

-- Seconds into `id` that `event` lands, at `speed` times normal.
function Timeline.at(id: AttackId, event: string, speed: number): number
	return (times[id][event] or 0) / speed
end

function Timeline.length(id: AttackId, speed: number): number
	return lengths[id] / speed
end

-- Reads the times out of the uploaded animations. Yields.
function Timeline.load()
	for id: AttackId, attack in Castellan.ATTACKS do
		local animation = attack.animation
		if animation == nil then
			continue
		end
		local sequence = AnimSequences.fetch(animation)
		if sequence == nil then
			continue -- it has warned; the fallback times stand
		end
		lengths[id] = math.max(AnimSequences.length(sequence), 0.1)
		for event in attack.events do
			local at = AnimEvents.timeIn(sequence, event)
			if at then
				times[id][event] = at
			else
				warn(`[Castellan] {id}'s animation has no "{event}" event; using the default time`)
			end
		end
		sequence:Destroy()
	end
end

return Timeline
