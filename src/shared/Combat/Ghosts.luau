--!strict
-- The castle ghosts' attacks: how long each one takes and where it reaches.
-- Shared so the server's hit and the client's poses, warning and effects
-- all follow the same numbers. Health, damage and drops are server only
-- (MobService/MobTypes).

export type Strike = {
	windup: number, -- seconds from the start until it lands
	length: number, -- seconds until the ghost can move again
	reach: number, -- studs from the ghost's middle
	halfAngle: number, -- degrees to each side of where it faces
	warn: boolean, -- shows the red warning on the ground
}

-- By mob type.
local STRIKES: { [string]: Strike } = {
	-- A swipe with the lantern.
	Ghost = {
		windup = 0.55,
		length = 1.05,
		reach = 6.5,
		halfAngle = 60,
		warn = false,
	},
	-- A wide sweep with the greatsword: step back or dodge through it.
	EliteGhost = {
		windup = 0.95,
		length = 1.7,
		reach = 10.5,
		halfAngle = 80,
		warn = true,
	},
}
for _, strike in STRIKES do
	table.freeze(strike)
end
table.freeze(STRIKES)

local Ghosts = {
	STRIKES = STRIKES,
	-- Seconds a new ghost takes to form out of the mist. It can't notice
	-- anyone until then.
	FORM_TIME = 1.4,
	-- Seconds the body takes to come apart once it's beaten.
	FADE_TIME = 1.6,
	-- Model attribute: Workspace:GetServerTimeNow() when it appeared.
	SPAWNED_AT = "SpawnedAt",
}
table.freeze(Ghosts)

return Ghosts
