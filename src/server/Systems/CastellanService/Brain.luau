--!strict
-- Castellan Morvane's choice of attack. Pure: it only looks at the numbers
-- it's given, so it can be tested without a fight running.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)

type AttackId = Castellan.AttackId

export type View = {
	health: number, -- his health as a share of full
	distance: number, -- studs to the player he's after
	close: number, -- players within the whirl's reach
}

export type Memory = {
	last: AttackId?,
	repeats: number, -- how many times in a row `last` has been used
	warded: boolean, -- the Shackle Ward has happened
	burning: boolean, -- Gravefire has happened
	next: AttackId?, -- what he does next, whatever the odds (a combo)
	sinceHook: number, -- attacks since he last threw it
}

-- How often he may do the same thing in a row (once, if it isn't here).
local MAX_REPEATS: { [string]: number } = { TwinCleave = 2, GraveSlam = 2 }

-- Within this he cleaves; from further off he has to walk up first.
local CLEAVE_WITHIN = 22
-- Closer than this the hook has no room, so he saves it...
local HOOK_BEYOND = 14
-- ...until this many other attacks have passed: then he leaps away and throws
-- it anyway. Pulling it into a pillar is the players' best opening, so it has
-- to come up even if they never leave his side.
local HOOK_OVERDUE = 3
local SLAM_BEYOND = 10

local Brain = {}

function Brain.new(): Memory
	return {
		last = nil,
		repeats = 0,
		warded = false,
		burning = false,
		next = nil,
		sinceHook = 0,
	}
end

-- How much he feels like each attack right now (0 or missing: not at all).
function Brain.weights(memory: Memory, view: View): { [string]: number }
	local weights: { [string]: number } = {}
	if view.distance <= CLEAVE_WITHIN then
		weights.TwinCleave = 3
	end
	if view.distance > HOOK_BEYOND then
		weights.ChainHook = 3
	elseif memory.sinceHook >= HOOK_OVERDUE then
		weights.ChainHook = 6
	end
	weights.GraveSlam = if view.distance > SLAM_BEYOND then 2 else 1
	if Castellan.phaseAt(view.health) >= 2 and view.close > 0 then
		weights.ChainWhirl = 1.5 + view.close * 0.5
	end
	local last = memory.last
	if last and memory.repeats >= (MAX_REPEATS[last] or 1) then
		weights[last] = nil
	end
	return weights
end

-- His next attack. `roll` is a random number in [0, 1).
function Brain.choose(memory: Memory, view: View, roll: number): AttackId
	-- The two that open a phase come first, in order, even if a big hit
	-- skipped straight past one.
	if not memory.warded and view.health <= Castellan.WARD_AT then
		return "ShackleWard"
	end
	if not memory.burning and view.health <= Castellan.FIRE_AT then
		return "Gravefire"
	end
	if memory.next then
		return memory.next :: AttackId
	end

	local weights = Brain.weights(memory, view)
	-- Fixed order, so the same roll always gives the same attack.
	local order: { AttackId } = { "TwinCleave", "ChainHook", "GraveSlam", "ChainWhirl" }
	local total = 0
	for _, id: AttackId in order do
		total += weights[id] or 0
	end
	local left = roll * total
	for _, id: AttackId in order do
		local weight = weights[id] or 0
		if weight > 0 then
			if left < weight then
				return id
			end
			left -= weight
		end
	end
	return "GraveSlam"
end

-- Remembers that he used `id`.
function Brain.used(memory: Memory, id: AttackId)
	memory.next = nil
	if id == "ShackleWard" then
		memory.warded = true
		return
	elseif id == "Gravefire" then
		memory.burning = true
		return
	end
	memory.sinceHook = if id == "ChainHook" then 0 else memory.sinceHook + 1
	if memory.last == id then
		memory.repeats += 1
	else
		memory.last = id
		memory.repeats = 1
	end
end

return Brain
