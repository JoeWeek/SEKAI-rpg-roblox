--!strict
-- The Warrior's moveset. Shared so the client can play moves instantly and
-- the server can check them with the exact same numbers. Damage per hit =
-- Damage stat x multiplier (then reduced by the target's Defense).
--
-- Times are in seconds from when the move starts.
--   hitTimes: when each hit lands (several entries = multi-hit)
--   duration: how long the move locks you out of other actions
--   cooldown: time from start until this action can be used again (the
--             Sword Throw counts it from when the sword is back in hand)
--   manaCost: a new character's 100 mana pays for one of each ability with
--             20 to spare. It refills at Config.VITALS.MANA_REGEN_PERCENT.
--
-- Moves with an `animation` play Joseph's Moon Animator 2 animation, used
-- exactly as uploaded. Their hit lands on the animation's `hitEvent`
-- marker: the server reads the marker's time from the animation at startup
-- (see Server/Systems/CombatService/MoveTimings), and the hitTimes here are
-- only used until then. `duration` is the animation's length.

local GroundSlam = require(script.Parent.GroundSlam)
local SwordThrow = require(script.Parent.SwordThrow)

export type ActionName = "Light" | "Throw" | "Skill" | "Ultimate" | "Dodge"
export type MoveId = "Light1" | "Light2" | "Light3" | "Throw" | "Skill" | "Ultimate" | "Dodge"
export type Shape = "Box" | "Sphere" | "Circle"
-- How a sword swing looks (Client/Combat/SwingFx): "Arc" (round swings: a
-- red trail off the point and a circle of wind round the arc) or "Thrust"
-- (stabs: a straight red trail and a spike of wind ahead of the point).
export type SwingLook = "Arc" | "Thrust"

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
	-- Circle: everything within `range` studs across the ground (at any
	-- height up to CombatMath.CIRCLE_REACH), centred `forwardOffset` ahead.
	shape: Shape,
	range: number,
	width: number,
	forwardOffset: number,
	knockback: number,
	ultCharge: number, -- ultimate charge gained per enemy hit
	manaCost: number, -- mana it takes (0 = free); not enough, and it does nothing
	animation: string?, -- "rbxassetid://..." (nil = code-made motion, see WhirlPose)
	hitEvent: string?, -- marker in the animation where the hit lands
	cancelable: boolean?, -- jumping or dodging stops the move
	-- Dodging cuts the rest of the move short once its (last) hit has landed.
	dodgeAfterHit: boolean?,
	swingLook: SwingLook?, -- sword swings only (default "Arc")
	-- Damage multiplier at each ability level, level 1 first (overrides
	-- `multiplier`, which is then level 1). See multiplierAt.
	multiplierByLevel: { number }?,
}

local function move(props: Move): Move
	return table.freeze(props)
end

-- Sword Throw damage at each ability level, level 1 first: 2.0 = 200% of
-- the Damage stat. Add a number per level once abilities level up.
local THROW_DAMAGE_BY_LEVEL = table.freeze({ 2.0 })

local MOVES: { [MoveId]: Move } = {
	-- The three swings: 10 studs across and 10 deep in front of you.
	Light1 = move({
		id = "Light1",
		action = "Light",
		displayName = "Slash",
		multiplier = 1.0,
		hitTimes = { 10 / 60 },
		duration = 0.6,
		cooldown = 0,
		shape = "Box",
		range = 10,
		width = 10,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 5,
		manaCost = 0,
		animation = "rbxassetid://99366596484494",
		hitEvent = "hit",
		cancelable = true,
	}),
	Light2 = move({
		id = "Light2",
		action = "Light",
		displayName = "Backslash",
		multiplier = 1.0,
		hitTimes = { 8 / 60 },
		duration = 0.6,
		cooldown = 0,
		shape = "Box",
		range = 10,
		width = 10,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 5,
		manaCost = 0,
		animation = "rbxassetid://99264142973670",
		hitEvent = "hit",
		cancelable = true,
	}),
	Light3 = move({
		id = "Light3",
		action = "Light",
		displayName = "Thrust",
		multiplier = 1.6,
		hitTimes = { 7 / 60 },
		duration = 0.6,
		cooldown = 0,
		shape = "Box",
		range = 10,
		width = 10,
		forwardOffset = 0,
		knockback = 25,
		ultCharge = 8,
		manaCost = 0,
		animation = "rbxassetid://121565753754542",
		hitEvent = "hit",
		cancelable = true,
		swingLook = "Thrust",
	}),
	-- Hold to aim, let go to throw: the sword flies out and back, hitting
	-- anything that comes within SwordThrow.HIT_RANGE studs of it (each
	-- enemy once). Timing comes from the animation, see SwordThrow;
	-- `duration` is the whole animation. Jump or dodge cancels the aim, and
	-- from the moment the sword is furthest out (SwordThrow.TURN_TIME) a
	-- dodge gets you moving while the sword flies back to you.
	Throw = move({
		id = "Throw",
		action = "Throw",
		displayName = "Sword Throw",
		multiplier = THROW_DAMAGE_BY_LEVEL[1],
		hitTimes = {},
		duration = SwordThrow.LENGTH,
		cooldown = 10, -- from when the sword is back in hand
		shape = "Box",
		range = SwordThrow.HIT_RANGE,
		width = 0,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 10,
		manaCost = 15,
		animation = SwordThrow.ANIMATION_ID,
		multiplierByLevel = THROW_DAMAGE_BY_LEVEL,
	}),
	-- Jump up and slam straight down: hits everything within 16 studs of
	-- where you land, the moment you hit the ground. The animation carries
	-- you about 9.4 studs forward (see GroundSlam); you can't walk or jump
	-- until it ends, but from the impact on you can dodge out of it. (It
	-- takes so long that below about 500% plain swings would hurt a single
	-- enemy more.)
	Skill = move({
		id = "Skill",
		action = "Skill",
		displayName = "Ground Slam",
		multiplier = 5,
		hitTimes = { GroundSlam.IMPACT_TIME },
		duration = GroundSlam.LENGTH,
		cooldown = 8,
		shape = "Circle",
		range = GroundSlam.RADIUS,
		width = 0,
		forwardOffset = 0,
		knockback = 50,
		ultCharge = 12,
		manaCost = 25,
		animation = GroundSlam.ANIMATION_ID,
		hitEvent = GroundSlam.LAND_EVENT,
		dodgeAfterHit = true,
	}),
	-- Spinning with the sword held straight out: six hits on everything
	-- within 18 studs. The pose is Client/Combat/WhirlPose, the wind
	-- Client/Combat/WhirlFx (which sizes itself to `range`).
	Ultimate = move({
		id = "Ultimate",
		action = "Ultimate",
		displayName = "Whirlwind",
		multiplier = 2.0,
		hitTimes = { 0.25, 0.5, 0.75, 1.0, 1.25, 1.5 },
		duration = 1.7,
		cooldown = 2,
		shape = "Circle",
		range = 18,
		width = 0,
		forwardOffset = 0,
		knockback = 15,
		ultCharge = 0,
		manaCost = 40,
	}),
	-- The dash lasts `duration`: Joseph's dodge animations (Shared/Combat/
	-- Dodge) leap or roll for about 0.4 of their ~0.5 seconds.
	Dodge = move({
		id = "Dodge",
		action = "Dodge",
		displayName = "Dodge",
		multiplier = 0,
		hitTimes = {},
		duration = 0.4,
		cooldown = 1.1,
		shape = "Box",
		range = 0,
		width = 0,
		forwardOffset = 0,
		knockback = 0,
		ultCharge = 0,
		manaCost = 0,
	}),
}
table.freeze(MOVES)

local ACTIONS: { ActionName } = { "Light", "Throw", "Skill", "Ultimate", "Dodge" }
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

-- The damage multiplier of `it` at ability `level`. Moves without levels
-- always use `multiplier`; past the last level, the last one counts.
local function multiplierAt(it: Move, level: number): number
	local byLevel = it.multiplierByLevel
	if byLevel == nil or #byLevel == 0 then
		return it.multiplier
	end
	return byLevel[math.clamp(math.floor(level), 1, #byLevel)]
end

local WarriorKit = {
	MOVES = MOVES,
	ACTIONS = ACTIONS,
	LIGHT_COMBO = LIGHT_COMBO,
	moveFor = moveFor,
	multiplierAt = multiplierAt,
	-- Hits from a move with at least this multiplier are big hits (bigger
	-- damage numbers, screen shake).
	BIG_HIT = 2,
	-- After a light attack ends, the next one continues the combo if it
	-- starts within this many seconds; otherwise it starts over at Light1.
	-- The swing's last pose is held for this long, then eases back to idle.
	COMBO_WINDOW = 1.0,
	ULT_MAX = 100,
	ULT_COST = 100,
	-- Dodge: invulnerable for DODGE_IFRAMES seconds. The dash starts at
	-- DODGE_SPEED and eases off (Dodge.speedAt), about 19 studs in all.
	DODGE_IFRAMES = 0.35,
	DODGE_SPEED = 72,
}
table.freeze(WarriorKit)

return WarriorKit
