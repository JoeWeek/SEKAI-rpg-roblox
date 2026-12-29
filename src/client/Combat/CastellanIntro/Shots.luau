--!strict
-- The cameras of his opening: where each one stands and looks, from the
-- middle of the hall's floor (x to the right as you come in, y up, +z to the
-- door), and when the scene cuts to the next. Clear of the pillars, which are
-- 30 studs out.

local CastellanRise = require(script.Parent.Parent.CastellanRise)

local CUES = CastellanRise.CUES
local v = Vector3.new

type Ease = "Even" | "Out" | "InOut"
type Shot = {
	at: number, -- scene time it cuts in; it runs until the next one
	eye: { Vector3 }, -- from, to
	look: { Vector3 },
	fov: { number },
	up: Vector3?,
	roll: { number }?, -- degrees
	ease: Ease?,
	sway: number?, -- how much it drifts by hand, 0 to 1 (0.5)
	follow: string?, -- "Crack": it looks at the crack's head
}

local SHOTS: { Shot } = {
	-- The hall, as its fires die.
	{
		at = 0,
		eye = { v(0, 12, 41), v(0, 8.5, 30) },
		look = { v(0, 9, -20), v(0, 7.5, -24) },
		fov = { 62, 54 },
		ease = "InOut",
	},
	-- Down on the stones: a crack comes racing in.
	{
		at = CUES.CRACK - 0.2,
		eye = { v(-15, 1.5, -2.6), v(-17.5, 1.9, -1.4) },
		look = { v(6, 0.6, -14), v(-8, 0.4, -15) },
		fov = { 52, 58 },
		sway = 1,
		follow = "Crack",
	},
	-- From above, the floor goes.
	{
		at = CUES.CRACKED + 0.02,
		eye = { v(23, 24, 20), v(13, 30, 14) },
		look = { v(1, 0, -12), v(0, -6, -13) },
		fov = { 60, 64 },
		roll = { -3, 2 },
		sway = 1,
	},
	-- Straight down into it. Something's climbing.
	{
		at = CUES.TEAR + 1.62,
		eye = { v(0.6, 13, -13.4), v(0, 6.5, -12.6) },
		look = { v(0.3, -50, -11.4), v(0, -50, -10.4) },
		fov = { 58, 50 },
		up = v(0, 0, -1),
		roll = { 5, -3 },
		ease = "InOut",
	},
	-- At the edge: the hook, then the cleaver.
	{
		at = CUES.THROW + 0.27,
		eye = { v(10.4, 1.9, 11.6), v(8.2, 1.5, 9.8) },
		look = { v(1.2, 1.6, 0.4), v(-0.8, 2.2, 0) },
		fov = { 50, 44 },
		roll = { 2, 0 },
		ease = "Out",
	},
	-- Face to face.
	{
		at = CUES.FACE - 0.18,
		eye = { v(1.2, 2.5, 12.6), v(0.3, 2.1, 8.6) },
		look = { v(0, 2.2, -4), v(0, 2.9, -4) },
		fov = { 44, 38 },
		ease = "Out",
	},
	-- Out of it, along the floor.
	{
		at = CUES.GRAB + 0.3,
		eye = { v(-15.5, 2.6, 10.5), v(-15, 5.2, 14.5) },
		look = { v(0.5, 4.2, -3), v(0, 7, -1) },
		fov = { 48, 52 },
		ease = "InOut",
	},
	-- Over his shoulder the floor comes back, stone by stone; the camera comes
	-- down to his knees as he gets up.
	{
		at = CUES.KNEEL + 0.32,
		eye = { v(14.5, 17, 15), v(5, 1.8, 17) },
		look = { v(-1.5, 1.5, -9), v(0, 10.4, 0) },
		fov = { 60, 58 },
		roll = { -4, 0 },
		ease = "InOut",
	},
	-- The roar.
	{
		at = CUES.ROAR - 0.3,
		eye = { v(0, 9.5, 16.5), v(0, 7.4, 23) },
		look = { v(0, 13, 0), v(0, 12.6, 0) },
		fov = { 46, 60 },
		ease = "Out",
		sway = 1,
	},
}

-- On later tries: only this, as he gets up off his knees.
local SHORT: { Shot } = {
	{
		at = 0,
		eye = { v(4, 1.6, 17), v(1, 4.6, 23) },
		look = { v(0, 6, 0), v(0, 12.4, 0) },
		fov = { 48, 60 },
		roll = { -3, 0 },
		ease = "InOut",
		sway = 1,
	},
}

local Shots = {}

local function eased(share: number, ease: Ease?): number
	if ease == "Out" then
		return 1 - (1 - share) ^ 3
	elseif ease == "InOut" then
		return share * share * (3 - 2 * share)
	end
	return share
end

-- The camera at `time`, from the hall's middle, and how wide it sees.
-- `crack`: where the crack's head is, for the shot that follows it.
local function view(shots: { Shot }, ends: number, time: number, crack: Vector3?): (CFrame, number)
	local index = 1
	for number, shot in shots do
		if time >= shot.at then
			index = number
		end
	end
	local shot = shots[index]
	local after = shots[index + 1]
	local till = if after then after.at else ends
	local share = eased(math.clamp((time - shot.at) / (till - shot.at), 0, 1), shot.ease)
	local eye = shot.eye[1]:Lerp(shot.eye[2], share)
	local look = shot.look[1]:Lerp(shot.look[2], share)
	if shot.follow == "Crack" and crack then
		look = look:Lerp(crack + Vector3.new(0, 0.8, 0), 0.7)
	end
	-- Held by hand: it never stands quite still.
	local sway = 0.5 * (shot.sway or 0.5)
	eye += Vector3.new(
		math.noise(time * 0.9, index, 1),
		math.noise(time * 0.8, index, 2) * 0.7,
		math.noise(time * 0.7, index, 3)
	) * sway
	look += Vector3.new(math.noise(time * 1.1, index, 4), math.noise(time * 1.2, index, 5), 0) * sway * 0.7
	local roll = shot.roll or { 0, 0 }
	local tilt = math.rad(roll[1] + (roll[2] - roll[1]) * share)
	local frame = CFrame.lookAt(eye, look, shot.up or Vector3.yAxis) * CFrame.Angles(0, 0, tilt)
	return frame, shot.fov[1] + (shot.fov[2] - shot.fov[1]) * share
end

function Shots.full(time: number, crack: Vector3?): (CFrame, number)
	return view(SHOTS, CUES.LENGTH - 0.75, time, crack)
end

function Shots.short(time: number, length: number): (CFrame, number)
	return view(SHORT, length, time)
end

return Shots
