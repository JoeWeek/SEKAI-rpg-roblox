--!strict
-- The Warrior's moveset. Shared so the client can play moves instantly and
-- the server can check them with the exact same numbers. Damage per hit =
-- Damage stat x multiplier (then reduced by the target's Defense).
--
-- Times are in seconds from when the move starts.
--   hitTimes: when each hit lands (several entries = multi-hit)
--   duration: how long the move locks you out of other actions
--   cooldown: time from start until this action can be used again

export type ActionName = "Light" | "Heavy" | "Skill" | "Ultimate" | "Dodge"
export type MoveId = "Light1" | "Light2" | "Light3" | "Heavy" | "Skill" | "Ultimate" | "Dodge"
export type Shape = "Box" | "Sphere"

export type Move = {
	id: MoveId,
	action: ActionName,
	displayName: string,
	multiplier: number,
	hitTimes: { number },
	duration: number,
	cooldown: number,
	-- Box: a box in front of you, `range` long and `width` wide.
	-- Sphere: a ball of radius `range`, centred `forwardOffset` studs ahead.
	shape: Shape,
	range: number,
	width: number,
	forwardOffset: number,
	knockback: number,
	ultCharge: number, -- ultimate charge gained per enemy hit
}

local function move(props: Move): Move
	return table.freeze(props)
end

local MOVES: { [MoveId]: Move } = {
	Light1 = move({
		id = "Light1",
		action = "Light",
		displayName = "Slash",
		multiplier = 1.0,
		hitTimes = { 0.14 },
		duration = 0.34,
		cooldown = 0,
		shape = "Box",
		range = 7,
		width = 7,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 5,
	}),
	Light2 = move({
		id = "Light2",
		action = "Light",
		displayName = "Backslash",
		multiplier = 1.0,
		hitTimes = { 0.14 },
		duration = 0.34,
		cooldown = 0,
		shape = "Box",
		range = 7,
		width = 7,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 5,
	}),
	Light3 = move({
		id = "Light3",
		action = "Light",
		displayName = "Chop",
		multiplier = 1.6,
		hitTimes = { 0.22 },
		duration = 0.55,
		cooldown = 0,
		shape = "Box",
		range = 8,
		width = 8,
		forwardOffset = 0,
		knockback = 25,
		ultCharge = 8,
	}),
	Heavy = move({
		id = "Heavy",
		action = "Heavy",
		displayName = "Cleave",
		multiplier = 2.6,
		hitTimes = { 0.42 },
		duration = 0.75,
		cooldown = 1.5,
		shape = "Box",
		range = 9,
		width = 11,
		forwardOffset = 0,
		knockback = 40,
		ultCharge = 10,
	}),
	Skill = move({
		id = "Skill",
		action = "Skill",
		displayName = "Ground Slam",
		multiplier = 3.5,
		hitTimes = { 0.5 },
		duration = 0.85,
		cooldown = 8,
		shape = "Sphere",
		range = 11,
		width = 0,
		forwardOffset = 3,
		knockback = 50,
		ultCharge = 12,
	}),
	Ultimate = move({
		id = "Ultimate",
		action = "Ultimate",
		displayName = "Whirlwind",
		multiplier = 1.4,
		hitTimes = { 0.25, 0.5, 0.75, 1.0, 1.25, 1.5 },
		duration = 1.7,
		cooldown = 2,
		shape = "Sphere",
		range = 11,
		width = 0,
		forwardOffset = 0,
		knockback = 15,
		ultCharge = 0,
	}),
	Dodge = move({
		id = "Dodge",
		action = "Dodge",
		displayName = "Dodge",
		multiplier = 0,
		hitTimes = {},
		duration = 0.28,
		cooldown = 1.1,
		shape = "Box",
		range = 0,
		width = 0,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 0,
	}),
}
table.freeze(MOVES)

local ACTIONS: { ActionName } = { "Light", "Heavy", "Skill", "Ultimate", "Dodge" }
table.freeze(ACTIONS)

local LIGHT_COMBO: { MoveId } = { "Light1", "Light2", "Light3" }
table.freeze(LIGHT_COMBO)

-- The move an action starts, given the light-combo step (1-3).
local function moveFor(action: ActionName, comboStep: number): Move
	if action == "Light" then
		local id: MoveId = LIGHT_COMBO[comboStep] or LIGHT_COMBO[1]
		return MOVES[id]
	end
	return MOVES[action :: any]
end

local WarriorKit = {
	MOVES = MOVES,
	ACTIONS = ACTIONS,
	LIGHT_COMBO = LIGHT_COMBO,
	moveFor = moveFor,
	-- After a light attack ends, the next one continues the combo if it
	-- starts within this many seconds; otherwise it starts over at Light1.
	COMBO_WINDOW = 0.6,
	ULT_MAX = 100,
	ULT_COST = 100,
	-- Dodge: invulnerable for DODGE_IFRAMES seconds, dashing at DODGE_SPEED.
	DODGE_IFRAMES = 0.35,
	DODGE_SPEED = 72,
}
table.freeze(WarriorKit)

return WarriorKit
