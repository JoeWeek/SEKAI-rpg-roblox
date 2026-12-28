--!strict
-- MoodController: the light of a place.
--
-- The light set in Lighting (sun, ambient, haze, colour) is the open world's
-- look, tuned by hand in Studio. Some places have their own mood on top of it:
-- the mine's caves go dark and lamp-lit, the castle goes dim, hazy and red,
-- and the dungeon under it is firelight and cold moonlight.
-- Each mood has invisible boxes in the world, tagged with its `tag`. As the
-- camera goes into one, the light eases from the world's look to the mood's,
-- and back again on the way out. Display only, on this client.
--
-- A mood only lists what it changes; anything it leaves out stays as the
-- world has it. To retune one, edit its `look` below and check it in a
-- playtest (Edit doesn't run this).
--
--   MoodController.inside("Cave")         true while the camera is in a cave
--   MoodController.watch("Cave", onBlend, onInside)
--       onBlend(0..1) as the mood fades in or out, onInside(true/false) as
--       the camera crosses the edge. Both are also called once right away.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Settings")
local Settings = require(script.Parent.Parent.UI.Settings)

local CHECK_EVERY = 0.2
-- The Brightness slider (Menu -> Graphics) at either end adds or takes away
-- this much exposure.
local BRIGHTNESS_RANGE = 0.8
-- How much of the sun is left under a roof with shadows off.
local UNSHADOWED_SUN = 0.12

type Look = {
	brightness: number?, -- the sun
	sun: Color3?, -- the sun's tint (ColorShift_Top)
	ambient: Color3?, -- shade, indoors
	outdoor: Color3?, -- shade, under the sky
	exposure: number?,
	density: number?, -- the haze (Atmosphere)
	haze: number?,
	glare: number?,
	offset: number?,
	color: Color3?,
	decay: Color3?,
	saturation: number?, -- the picture (ColorCorrection)
	tint: Color3?,
}

type Mood = {
	tag: string,
	-- A roof all round: with shadows switched off (Menu -> Graphics) the sun
	-- would shine straight through it, so it's turned down in there instead.
	roofed: boolean?,
	seconds: number, -- the longest a full fade takes
	depth: number, -- studs in from a box's side where the mood is full (0 = at the edge)
	look: Look,
}

type State = {
	name: string,
	mood: Mood,
	zones: { BasePart },
	inside: boolean,
	target: number,
	blend: number, -- 0 the world, 1 the mood
	onBlend: { (number) -> () },
	onInside: { (boolean) -> () },
}

-- Later moods go on top of earlier ones where they overlap.
local MOODS: { { name: string, mood: Mood } } = {
	{
		name = "Castle",
		mood = {
			tag = "CastleZone",
			seconds = 2.5,
			depth = 70,
			look = {
				brightness = 1.6,
				sun = Color3.fromRGB(255, 140, 90),
				ambient = Color3.fromRGB(40, 38, 50),
				outdoor = Color3.fromRGB(74, 76, 98),
				density = 0.46,
				haze = 2.6,
				offset = 0.05,
				color = Color3.fromRGB(120, 104, 112),
				decay = Color3.fromRGB(92, 58, 54),
				saturation = -0.18,
			},
		},
	},
	{
		name = "Cave",
		mood = {
			tag = "CaveZone",
			roofed = true,
			seconds = 1.2,
			depth = 0,
			look = {
				ambient = Color3.fromRGB(64, 67, 84),
				exposure = 0.08,
				density = 0.32,
				haze = 0,
				glare = 0,
				offset = 0,
				color = Color3.fromRGB(20, 20, 24),
				decay = Color3.fromRGB(14, 14, 18),
			},
		},
	},
	{
		-- (DungeonController also makes it night in there.)
		name = "Dungeon",
		mood = {
			tag = "DungeonZone",
			roofed = true,
			seconds = 0.6,
			depth = 0,
			look = {
				brightness = 1.4,
				sun = Color3.fromRGB(120, 140, 200),
				ambient = Color3.fromRGB(104, 108, 136),
				outdoor = Color3.fromRGB(104, 108, 136),
				exposure = 0,
				density = 0.3,
				haze = 0.6,
				glare = 0,
				offset = 0,
				color = Color3.fromRGB(38, 40, 58),
				decay = Color3.fromRGB(20, 20, 32),
				saturation = -0.05,
			},
		},
	},
}

local MoodController = {}

local states: { State } = {}
local byName: { [string]: State } = {}
for _, entry in MOODS do
	local state: State = {
		name = entry.name,
		mood = entry.mood,
		zones = {},
		inside = false,
		target = 0,
		blend = 0,
		onBlend = {},
		onInside = {},
	}
	table.insert(states, state)
	byName[entry.name] = state
end

local world: Look = {}
local atmosphere: Atmosphere? = nil
local correction: ColorCorrectionEffect? = nil
local lastCheck = 0

-- Eased, so a fade doesn't start or stop with a jolt.
local function eased(blend: number): number
	return blend * blend * (3 - 2 * blend)
end

-- How far `point` is inside a box, in studs in from its nearest side (nil
-- when outside). Height doesn't count towards the depth, only to being in.
local function depthIn(zone: BasePart, point: Vector3): number?
	local offset = zone.CFrame:PointToObjectSpace(point)
	local half = zone.Size / 2
	if math.abs(offset.Y) > half.Y then
		return nil
	end
	local depth = math.min(half.X - math.abs(offset.X), half.Z - math.abs(offset.Z))
	return if depth >= 0 then depth else nil
end

local function look(state: State, point: Vector3)
	local best = 0
	local isInside = false
	for _, zone in state.zones do
		local depth = depthIn(zone, point)
		if depth then
			isInside = true
			local full = state.mood.depth
			best = math.max(best, if full > 0 then math.min(depth / full, 1) else 1)
		end
	end
	state.target = best
	if isInside ~= state.inside then
		state.inside = isInside
		for _, callback in state.onInside do
			callback(isInside)
		end
	end
end

-- What the world looks like, read once (before anything changes it).
local function readWorld()
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	local picture = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	atmosphere = air
	correction = picture
	world = {
		brightness = Lighting.Brightness,
		sun = Lighting.ColorShift_Top,
		ambient = Lighting.Ambient,
		outdoor = Lighting.OutdoorAmbient,
		exposure = Lighting.ExposureCompensation,
	}
	if air then
		world.density = air.Density
		world.haze = air.Haze
		world.glare = air.Glare
		world.offset = air.Offset
		world.color = air.Color
		world.decay = air.Decay
	end
	if picture then
		world.saturation = picture.Saturation
		world.tint = picture.TintColor
	end
end

local function apply()
	local now: { [string]: any } = table.clone(world) :: any
	for _, state in states do
		local amount = eased(state.blend)
		if amount > 0 then
			for key, to in state.mood.look :: { [string]: any } do
				local from = now[key]
				if typeof(from) == "Color3" then
					now[key] = from:Lerp(to, amount)
				elseif from ~= nil then
					now[key] = from + (to - from) * amount
				end
			end
		end
	end
	local settings = Settings.get()
	if settings.shadows == "Off" then
		for _, state in states do
			if state.mood.roofed then
				now.brightness *= 1 - (1 - UNSHADOWED_SUN) * eased(state.blend)
			end
		end
	end
	Lighting.Brightness = now.brightness
	Lighting.ColorShift_Top = now.sun
	Lighting.Ambient = now.ambient
	Lighting.OutdoorAmbient = now.outdoor
	Lighting.ExposureCompensation = now.exposure
		+ (settings.brightness - 0.5) * 2 * BRIGHTNESS_RANGE
	local air = atmosphere
	if air then
		air.Density = now.density
		air.Haze = now.haze
		air.Glare = now.glare
		air.Offset = now.offset
		air.Color = now.color
		air.Decay = now.decay
	end
	local picture = correction
	if picture then
		picture.Saturation = now.saturation
		picture.TintColor = now.tint
	end
end

local function trackZones(state: State)
	local function add(instance: Instance)
		if instance:IsA("BasePart") and not table.find(state.zones, instance) then
			table.insert(state.zones, instance)
		end
	end
	for _, zone in CollectionService:GetTagged(state.mood.tag) do
		add(zone)
	end
	CollectionService:GetInstanceAddedSignal(state.mood.tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(state.mood.tag):Connect(function(instance)
		local index = table.find(state.zones, instance :: any)
		if index then
			table.remove(state.zones, index)
		end
	end)
end

function MoodController.inside(name: string): boolean
	local state = byName[name]
	return state ~= nil and state.inside
end

function MoodController.watch(name: string, onBlend: (number) -> (), onInside: ((boolean) -> ())?)
	local state = byName[name]
	assert(state, `MoodController has no mood called {name}`)
	table.insert(state.onBlend, onBlend)
	onBlend(eased(state.blend))
	if onInside then
		table.insert(state.onInside, onInside)
		onInside(state.inside)
	end
end

function MoodController.start()
	readWorld()
	for _, state in states do
		trackZones(state)
	end
	apply()
	Settings.changed:connect(function(key)
		if key == "brightness" or key == "shadows" then
			apply()
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		if now - lastCheck >= CHECK_EVERY then
			lastCheck = now
			local camera = Workspace.CurrentCamera
			if camera then
				for _, state in states do
					look(state, camera.CFrame.Position)
				end
			end
		end
		local changed = false
		for _, state in states do
			if state.blend ~= state.target then
				local step = dt / state.mood.seconds
				state.blend = if state.target > state.blend
					then math.min(state.target, state.blend + step)
					else math.max(state.target, state.blend - step)
				changed = true
				for _, callback in state.onBlend do
					callback(eased(state.blend))
				end
			end
		end
		if changed then
			apply()
		end
	end)
end

return MoodController
