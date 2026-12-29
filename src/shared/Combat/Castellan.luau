--!strict
-- Castellan Morvane, the summit dungeon's boss: every number of the fight,
-- shared so the server (which decides hits) and the clients (which draw the
-- warnings and effects) use the same shapes and times.
--
-- The fight:
--   100-65%  Twin Cleave, Chain Hook, Grave Slam
--   65%      Shackle Ward: he can't be hurt until three anchors are broken
--   65-30%   the same, plus Chain Whirl
--   30%      Gravefire: the outer floor burns until the end, he attacks 20%
--            faster and Grave Slams come three in a row
--
-- Animations: each attack is one animation with the named events listed in
-- EVENTS (Moon Animator events). Damage, effects, sounds and shake land on
-- them. An attack with no `animation` yet plays a code-made pose instead
-- (Client/Combat/CastellanPoses) and uses the times below; once an ID is
-- filled in, the server reads the times from the animation itself and the
-- ones here are only a fallback.

local Castellan = {}

export type AttackId =
	"TwinCleave"
	| "ChainHook"
	| "GraveSlam"
	| "ShackleWard"
	| "ChainWhirl"
	| "Gravefire"

export type Attack = {
	animation: string?, -- "rbxassetid://..." once Joseph's is uploaded
	length: number, -- seconds, the whole move
	events: { [string]: number }, -- event name -> seconds into the move
}

-- What the server tells clients (BossEvent), always for one boss model:
--   "Pose",    model, name, startedAt, speed     play a code-made pose
--   "Warn",    model, Warning                    a red shape, and what lands
--   "Hook",    model, HookThrow                  the chain flies out
--   "Hooked",  model, player, distance           it caught a player that far out
--   "Stuck",   model, pillar Vector3, until      the hook is stuck in a pillar
--   "Freed",   model, pillar Vector3             he tore it out: the pillar breaks
--   "Whirl",   model, WhirlSpin                  the chain spins round him
--   "Knocked", model, player, from Vector3       the slam threw them back from here
--   "Stunned", model, until                      the ward broke
--   "AnchorBroke", model, position               one of the ward's anchors is gone
--   "Blocked", model                             (to one player) your hit did nothing
--   "Clear",   model                             the fight stopped: drop every effect
--   "Died",    model
--   "Skips",   model, votes, needed              who wants to skip his opening
-- And back (BossRequest): "Skip", a vote to skip the opening.
-- Times are Workspace:GetServerTimeNow() times, so a warning ends for
-- everyone at the moment the server checks who's in it.
export type Warning = {
	shape: "Arc" | "Circle" | "Line" | "Ring",
	at: Vector3, -- on the floor
	facing: Vector3, -- flat unit vector
	reach: number, -- radius, or a line's length
	inner: number?, -- Ring: where it starts
	halfAngle: number?, -- Arc: degrees
	halfWidth: number?, -- Line
	from: number, -- when it appears
	hits: number, -- when it lands
	lasts: number?, -- stays on the floor, faint, until this
	effect: Effect, -- what the landing looks like
	speed: number, -- how fast this attack plays
}
export type Effect = "Cleave1" | "Cleave2" | "Hook" | "Slam" | "Ward" | "Whirl" | "Gravefire"
export type HookThrow = {
	from: Vector3,
	facing: Vector3,
	distance: number, -- where it stops
	at: number, -- when it leaves his hand
	pillar: boolean, -- it stops in a pillar
}
export type WhirlSpin = {
	at: Vector3,
	facing: Vector3,
	turns: { number }, -- when each turn starts, and when the last one ends
}

-- The mob type, model name and tag.
Castellan.MOB_TYPE = "CastellanMorvane"
Castellan.NAME = "Castellan Morvane"
Castellan.TAG = "Boss"
Castellan.ANCHOR_TYPE = "ShackleAnchor"
Castellan.SHADE_TYPE = "CastellanShade"

-- Attributes on his model, so a client that joins late sees the right thing.
Castellan.ATTRIBUTES = table.freeze({
	FIGHTING = "Fighting", -- true once the fight has started
	PHASE = "Phase", -- 1, 2 or 3
	WARDED = "Warded", -- true while he can't be hurt
	FIRE = "GravefireFrom", -- server time the outer floor started to burn
	CENTER = "ArenaCenter", -- Vector3, the middle of the arena's floor
	OPENING = "OpeningFrom", -- server time his opening started, while it plays
	RISEN = "Risen", -- true once he's out of the ground
})

-- His opening: the first time someone comes in, he climbs out of a ravine
-- that opens in the floor (Client/Combat/CastellanIntro). Everyone sees it at
-- the same time and nobody can be hurt; it can be voted off. On later tries
-- he only gets up off his knees and roars.
Castellan.OPENING = table.freeze({
	LENGTH = 18.4, -- seconds
	SHORT = 2.4, -- the roar on its own
	HALL_TAG = "ThroneHall", -- the hall's folder, for its floor and fires
})

Castellan.HEALTH = 6000
Castellan.HEALTH_PER_EXTRA_PLAYER = 0.7
Castellan.DEFENSE = 10

-- Phases start when his health falls to these shares.
Castellan.WARD_AT = 0.65
Castellan.FIRE_AT = 0.3
-- How much faster his attacks play in the last phase.
Castellan.LAST_PHASE_SPEED = 1.2
-- No warning is ever shorter than this, sped up or not.
Castellan.SHORTEST_WARNING = 0.7

-- The arena (studs). Pillars stand inside the part that never burns.
Castellan.ARENA = table.freeze({
	RADIUS = 55,
	PILLARS = 6,
	PILLAR_RING = 30, -- how far out the pillars stand
	PILLAR_RADIUS = 2.75,
	FIRE_FROM = 37, -- Gravefire burns from here to the wall
	ANCHOR_RING = 21, -- the ward's anchors
})

Castellan.CLEAVE = table.freeze({
	DAMAGE = 22,
	REACH = 19,
	HALF_ANGLE = 75, -- degrees to each side of where he faces
	STEP = 5, -- studs he steps into each swing
})

Castellan.HOOK = table.freeze({
	DAMAGE = 15,
	LENGTH = 50,
	HALF_WIDTH = 2.5,
	SPEED = 110, -- studs a second
	PULL_TO = 10, -- studs in front of him you end up
	PULL_TIME = 0.35,
	STUCK_TIME = 4, -- seconds he's stuck with the hook in a pillar
	STUCK_DAMAGE = 1.5, -- times the damage he takes while stuck
})

Castellan.SLAM = table.freeze({
	DAMAGE = 35,
	RADIUS = 14,
	HEIGHT = 17, -- how high he leaps
	RING_DAMAGE = 15,
	RING_SPEED = 38, -- studs a second
	RING_REACH = 46, -- how far out the ring runs
	RING_HEIGHT = 1.4, -- feet higher than this and it passes under you
	KNOCK_TO = 13, -- whoever it hits is thrown this far from the middle
	KNOCK_TIME = 0.3,
	IN_A_ROW = 3, -- in the last phase
})

Castellan.WARD = table.freeze({
	ANCHORS = 3,
	ANCHOR_HEALTH = 200,
	STUN_TIME = 5,
})

Castellan.WHIRL = table.freeze({
	DAMAGE = 18,
	REACH = 22,
	HEIGHT = 1.4, -- like RING_HEIGHT
	PASSES = 3,
})

Castellan.FIRE = table.freeze({
	DAMAGE_PER_SECOND = 8,
})

local ATTACKS: { [AttackId]: Attack } = {
	TwinCleave = {
		length = 2.45,
		-- (The second swing's warning starts as the first one lands.)
		events = { Hit1 = 0.9, Hit2 = 1.87 },
	},
	ChainHook = {
		length = 1.5,
		events = { Throw = 1 }, -- the hook leaves his hand
	},
	GraveSlam = {
		length = 1.75,
		events = { Jump = 0.45, Land = 1.2 },
	},
	ShackleWard = {
		length = 1.1,
		events = { Kneel = 0.8 }, -- the ward goes up
	},
	ChainWhirl = {
		length = 4,
		-- The chain starts from straight ahead of him at each of these and
		-- goes once round until the next (the last takes as long as the one
		-- before it).
		events = { Sweep1 = 1.2, Sweep2 = 2, Sweep3 = 2.8 },
	},
	Gravefire = {
		length = 2.6,
		events = { Ignite = 2 },
	},
}
Castellan.ATTACKS = ATTACKS

function Castellan.attack(id: AttackId): Attack
	return ATTACKS[id]
end

-- The uploaded animation for a pose the server names ("TwinCleave", "Roar"),
-- if it's an attack and has one.
function Castellan.animationOf(pose: string): string?
	for id, attack in ATTACKS :: { [any]: Attack } do
		if id == pose then
			return attack.animation
		end
	end
	return nil
end

-- 1, 2 or 3, from his health as a share of full.
function Castellan.phaseAt(healthShare: number): number
	if healthShare <= Castellan.FIRE_AT then
		return 3
	elseif healthShare <= Castellan.WARD_AT then
		return 2
	end
	return 1
end

-- How fast his attacks play in `phase`.
function Castellan.speedIn(phase: number): number
	return if phase >= 3 then Castellan.LAST_PHASE_SPEED else 1
end

-- His full health against `players`.
function Castellan.healthFor(players: number): number
	return math.floor(
		Castellan.HEALTH * (1 + Castellan.HEALTH_PER_EXTRA_PLAYER * (math.max(1, players) - 1))
			+ 0.5
	)
end

-- Where the pillars stand, from the middle of the arena (flat).
function Castellan.pillarOffsets(): { Vector3 }
	local arena = Castellan.ARENA
	local offsets: { Vector3 } = {}
	for i = 1, arena.PILLARS do
		local angle = (i - 0.5) / arena.PILLARS * math.pi * 2
		table.insert(offsets, Vector3.new(math.sin(angle), 0, math.cos(angle)) * arena.PILLAR_RING)
	end
	return offsets
end

-- Where the ward's anchors stand, from the middle of the arena (flat): in
-- line with the gaps between pillars.
function Castellan.anchorOffsets(): { Vector3 }
	local count = Castellan.WARD.ANCHORS
	local offsets: { Vector3 } = {}
	for i = 1, count do
		local angle = i / count * math.pi * 2
		table.insert(
			offsets,
			Vector3.new(math.sin(angle), 0, math.cos(angle)) * Castellan.ARENA.ANCHOR_RING
		)
	end
	return offsets
end

-- Shapes ------------------------------------------------------------------------
-- All of them look straight down: heights are ignored. `facing` is a flat
-- unit vector.

function Castellan.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The flat unit vector from `from` to `to`, or `fallback` if they're on top
-- of each other.
function Castellan.direction(from: Vector3, to: Vector3, fallback: Vector3): Vector3
	local offset = Castellan.flat(to - from)
	return if offset.Magnitude > 1e-3 then offset.Unit else fallback
end

-- Whether `point` is in the wedge a cleave covers.
function Castellan.inCleave(origin: Vector3, facing: Vector3, point: Vector3): boolean
	local offset = Castellan.flat(point - origin)
	local distance = offset.Magnitude
	if distance > Castellan.CLEAVE.REACH then
		return false
	end
	if distance < 1e-3 then
		return true
	end
	return offset.Unit:Dot(facing) >= math.cos(math.rad(Castellan.CLEAVE.HALF_ANGLE))
end

-- How far along a line `point` is, and how far to the side of it.
function Castellan.alongLine(origin: Vector3, facing: Vector3, point: Vector3): (number, number)
	local offset = Castellan.flat(point - origin)
	local along = offset:Dot(facing)
	return along, (offset - facing * along).Magnitude
end

-- Where the hook thrown along a line stops: the distance to the first
-- standing pillar it runs into and which one, or its full length and nil.
-- `pillars` maps a pillar's number to where it stands.
function Castellan.hookStop(
	origin: Vector3,
	facing: Vector3,
	pillars: { [number]: Vector3 }
): (number, number?)
	local radius = Castellan.ARENA.PILLAR_RADIUS
	local best, bestIndex = Castellan.HOOK.LENGTH, nil :: number?
	for index, position in pillars do
		local along, side = Castellan.alongLine(origin, facing, position)
		if along > 0 and side < radius then
			-- The near side of the round pillar.
			local distance = along - math.sqrt(radius * radius - side * side)
			if distance < best then
				best, bestIndex = math.max(0, distance), index
			end
		end
	end
	return best, bestIndex
end

-- Where he may stand or land: `spot`, moved inside the walls.
function Castellan.insideArena(center: Vector3, spot: Vector3, margin: number): Vector3
	local offset = Castellan.flat(spot - center)
	local limit = Castellan.ARENA.RADIUS - margin
	if offset.Magnitude > limit then
		offset = offset.Unit * limit
	end
	return Vector3.new(center.X + offset.X, center.Y, center.Z + offset.Z)
end

-- How far round (0 to 1) the whirling chain has to go from `facing` to reach
-- `point`. It turns to his left first (anticlockwise from above).
function Castellan.sweepShare(origin: Vector3, facing: Vector3, point: Vector3): number
	local offset = Castellan.flat(point - origin)
	if offset.Magnitude < 1e-3 then
		return 0
	end
	local from = math.atan2(-facing.X, -facing.Z)
	local to = math.atan2(-offset.X, -offset.Z)
	return ((to - from) / (math.pi * 2)) % 1
end

return Castellan
