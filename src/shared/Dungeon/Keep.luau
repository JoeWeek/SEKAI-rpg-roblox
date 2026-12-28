--!strict
-- The castle dungeon's numbers that the server and the clients both follow:
-- how the blades swing and the gates lift, and the tags and attributes that
-- mark them. The rooms themselves are built by DungeonService.

export type Blade = {
	period: number, -- seconds for a full swing, there and back
	offset: number, -- where in the swing it starts, 0 to 1
}

local Keep = {}

Keep.NAME = "Castle Dungeon"
Keep.LEVEL = 8 -- recommended, not required; its XP pays as level 8 content
Keep.SEATS = 4 -- players who can go in together

Keep.ROOMS = table.freeze({ "Stair", "Shackles", "Span", "Court", "Throne" })

Keep.TAGS = table.freeze({
	GATE = "DungeonGate", -- a portcullis (Model)
	BLADE = "DungeonBlade", -- a swinging blade (Model; its pivot is what it hangs from)
	ZONE = "DungeonZone", -- boxes where the dungeon's light and echo apply
	CHEST = "DungeonChest", -- the reward chest (Model, with its Lid in it)
})

Keep.ATTRIBUTES = table.freeze({
	OPENED_AT = "OpenedAt", -- on a gate: Workspace:GetServerTimeNow() when it began to lift
	LIFT = "Lift", -- how far a gate goes up, in studs
	PERIOD = "Period", -- on a blade
	OFFSET = "Offset",
	CAME_AT = "CameAt", -- on a chest: server time when it began to rise
})

-- A portcullis: a jerk of the chain, then it climbs.
Keep.GATE = table.freeze({
	WAIT = 0.35, -- seconds before it moves
	TIME = 2.6, -- seconds to lift all the way
	PASS_AT = 1.5, -- seconds until you can walk under it
})

-- The reward chest comes up through the floor.
Keep.CHEST = table.freeze({
	RISE = 1.5, -- seconds
	DEPTH = 6.4, -- studs under the floor that it starts
})

-- The Broken Span's blades hang over the bridge and swing across it.
Keep.BLADE = table.freeze({
	LENGTH = 33, -- from what it hangs on to the middle of the blade
	SWING = math.rad(42), -- to each side
	RADIUS = 6, -- of the blade
	REACH = 7.4, -- it cuts a player whose middle is this close to its middle
	THICK = 2.2, -- and this close to the path it swings along
	DAMAGE = 15,
	AGAIN = 1.2, -- seconds before it can cut the same player again
	SHOVE = 20, -- studs it throws you
	SHOVE_TIME = 0.35,
})

-- Falling into the chasm costs this share of your health (it never kills),
-- and you're back at the start of the bridge.
Keep.FALL_SHARE = 0.2

-- How far a blade is from hanging straight, in radians, at a server time.
function Keep.bladeAngle(period: number, offset: number, serverTime: number): number
	return Keep.BLADE.SWING * math.sin((serverTime / period + offset) * math.pi * 2)
end

-- Which way it's moving then: 1 towards +x of its frame, -1 back.
function Keep.bladeHeading(period: number, offset: number, serverTime: number): number
	return if math.cos((serverTime / period + offset) * math.pi * 2) >= 0 then 1 else -1
end

-- How far up a gate is, 0 to 1, `since` seconds after it began.
function Keep.gateLift(since: number): number
	local gate = Keep.GATE
	local t = math.clamp((since - gate.WAIT) / gate.TIME, 0, 1)
	-- Hauled up link by link: it eases, with a small catch at every step.
	local steps = 7
	local along = t * steps
	local whole = math.floor(along)
	local part = along - whole
	local caught = (whole + part * part * (3 - 2 * part)) / steps
	return math.clamp(caught * 0.6 + t * 0.4, 0, 1)
end

return table.freeze(Keep)
