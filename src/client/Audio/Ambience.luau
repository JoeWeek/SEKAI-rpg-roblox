--!strict
-- Ambience: the world's background sound, on this client.
--
--   outdoors   birdsong and a light wind everywhere
--   caves      a low hollow room tone and water dripping somewhere around
--              you; the outdoor beds fade out as you go in (CaveController
--              calls Ambience.setCave as the camera goes in and out)
--   places     loops pinned to spots in the world: the market crowd, the
--              plaza fountain and the stream at the old watermill. Each
--              starts when the camera comes within earshot and stops when
--              it leaves.
--
-- The sounds themselves are in SoundList (Ambience section).

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Sfx = require(script.Parent.Sfx)

type Spot = { sound: string, at: Vector3, hear: number }

-- Places with their own sound. `hear` is how close the camera must be for
-- it to play (a little past its range in SoundList).
local SPOTS: { Spot } = {
	{ sound = "MarketCrowd", at = Vector3.new(118, 9, 0), hear = 180 },
	{ sound = "MarketCrowd", at = Vector3.new(172, 9, 0), hear = 180 },
	{ sound = "Fountain", at = Vector3.new(0, 8, 0), hear = 90 },
	{ sound = "River", at = Vector3.new(-626, 20, 20), hear = 150 },
}
local CHECK_EVERY = 0.5 -- seconds between earshot checks
local FADE = 1.5 -- seconds to fade a place's loop in or out
local DRIP_EVERY = { 1.8, 5.5 } -- seconds between cave drips
local DRIP_DISTANCE = { 10, 35 } -- studs from the camera

local Ambience = {}

local outdoor: { Sfx.Loop } = {}
local caveTone: Sfx.Loop? = nil
local cave = 0 -- 0 outdoors .. 1 deep in a cave
local spotLoops: { [number]: Sfx.Loop } = {}
local points: { [number]: Attachment } = {}
local random = Random.new()
local nextDrip = 0
local lastCheck = 0
local started = false

local function pointFor(index: number, spot: Spot): Attachment
	local point = points[index]
	if not point or not point.Parent then
		local made = Instance.new("Attachment")
		made.Name = `Ambience_{spot.sound}`
		made.Parent = Workspace.Terrain
		made.WorldPosition = spot.at
		points[index] = made
		point = made
	end
	return point :: Attachment
end

local function checkSpots(eye: Vector3)
	for index, spot in SPOTS do
		local near = (spot.at - eye).Magnitude <= spot.hear
		local loop = spotLoops[index]
		if near and loop == nil then
			local made = Sfx.loop(spot.sound, pointFor(index, spot), { volume = 0 })
			made.setVolume(1, FADE)
			spotLoops[index] = made
		elseif not near and loop then
			loop.stop(FADE)
			spotLoops[index] = nil
		end
	end
end

local function drip(eye: Vector3)
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = random:NextNumber(DRIP_DISTANCE[1], DRIP_DISTANCE[2])
	local at = eye
		+ Vector3.new(
			math.cos(angle) * distance,
			random:NextNumber(-2, 8),
			math.sin(angle) * distance
		)
	Sfx.playAt("CaveDrip", at, { volume = random:NextNumber(0.5, 1) })
end

-- How far into a cave the camera is (0 outside .. 1 inside).
function Ambience.setCave(amount: number)
	cave = amount
	for _, loop in outdoor do
		loop.setVolume(1 - amount)
	end
	if amount > 0.001 then
		if caveTone == nil then
			caveTone = Sfx.loop("CaveTone", nil, { volume = 0 })
		end
		(caveTone :: Sfx.Loop).setVolume(amount)
	elseif caveTone then
		caveTone.stop(0.5)
		caveTone = nil
	end
	Sfx.setCave(amount)
end

function Ambience.start()
	if started then
		return
	end
	started = true
	table.insert(outdoor, Sfx.loop("Birds"))
	table.insert(outdoor, Sfx.loop("Wind"))
	RunService.Heartbeat:Connect(function()
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		local now = os.clock()
		if now - lastCheck >= CHECK_EVERY then
			lastCheck = now
			checkSpots(eye)
		end
		if cave > 0.5 and now >= nextDrip then
			nextDrip = now + random:NextNumber(DRIP_EVERY[1], DRIP_EVERY[2])
			drip(eye)
		end
	end)
end

return Ambience
