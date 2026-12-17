--!strict
-- CaveController: how it feels inside the mine's caves.
--
-- The caves are marked by invisible boxes tagged "CaveZone" (built with the
-- cave, Workspace.MineCave.Zones). While the camera is inside one, the light
-- and haze ease over to cave values: the outdoor fog thins and turns dark so
-- far walls fade into black instead of a blue-grey haze, the ambient light
-- drops to a cool dim level, and sounds get a cave echo (Audio/Ambience:
-- the birds and wind fade, a hollow room tone and drips come in). Walking
-- back out eases everything back. Display only, on this client.
--
--   CaveController.inside()   true while the camera is in a cave

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Ambience")
local Ambience = require(script.Parent.Parent.Audio.Ambience)

local TAG = "CaveZone"
local BLEND_TIME = 1.2 -- seconds to ease in or out
local CHECK_EVERY = 0.2

-- Inside the caves.
local CAVE = {
	ambient = Color3.fromRGB(100, 100, 112),
	exposure = 0.2,
	density = 0.32,
	haze = 0,
	glare = 0,
	offset = 0,
	color = Color3.fromRGB(20, 20, 24),
	decay = Color3.fromRGB(14, 14, 18),
}

type Outdoor = {
	ambient: Color3,
	exposure: number,
	density: number,
	haze: number,
	glare: number,
	offset: number,
	color: Color3,
	decay: Color3,
}

local CaveController = {}

local zones: { BasePart } = {}
local outdoor: Outdoor? = nil
local atmosphere: Atmosphere? = nil
local isInside = false
local blend = 0 -- 0 outside, 1 inside
local applied = -1
local lastCheck = 0

local function addZone(instance: Instance)
	if instance:IsA("BasePart") and not table.find(zones, instance) then
		table.insert(zones, instance)
	end
end

local function removeZone(instance: Instance)
	local index = table.find(zones, instance :: any)
	if index then
		table.remove(zones, index)
	end
end

local function inZone(point: Vector3): boolean
	for _, zone in zones do
		local localPoint = zone.CFrame:PointToObjectSpace(point)
		local half = zone.Size / 2
		if
			math.abs(localPoint.X) <= half.X
			and math.abs(localPoint.Y) <= half.Y
			and math.abs(localPoint.Z) <= half.Z
		then
			return true
		end
	end
	return false
end

-- What the world looks like outside, read once (before anything changes).
local function readOutdoor(): Outdoor
	local found = Lighting:FindFirstChildOfClass("Atmosphere")
	atmosphere = found
	return {
		ambient = Lighting.Ambient,
		exposure = Lighting.ExposureCompensation,
		density = if found then found.Density else 0,
		haze = if found then found.Haze else 0,
		glare = if found then found.Glare else 0,
		offset = if found then found.Offset else 0,
		color = if found then found.Color else Color3.new(),
		decay = if found then found.Decay else Color3.new(),
	}
end

local function apply(t: number)
	local base = outdoor
	if base == nil then
		return
	end
	Lighting.Ambient = base.ambient:Lerp(CAVE.ambient, t)
	Lighting.ExposureCompensation = base.exposure + (CAVE.exposure - base.exposure) * t
	local found = atmosphere
	if found then
		found.Density = base.density + (CAVE.density - base.density) * t
		found.Haze = base.haze + (CAVE.haze - base.haze) * t
		found.Glare = base.glare + (CAVE.glare - base.glare) * t
		found.Offset = base.offset + (CAVE.offset - base.offset) * t
		found.Color = base.color:Lerp(CAVE.color, t)
		found.Decay = base.decay:Lerp(CAVE.decay, t)
	end
end

function CaveController.inside(): boolean
	return isInside
end

function CaveController.start()
	outdoor = readOutdoor()
	for _, zone in CollectionService:GetTagged(TAG) do
		addZone(zone)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addZone)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(removeZone)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		if now - lastCheck >= CHECK_EVERY then
			lastCheck = now
			local camera = Workspace.CurrentCamera
			local wasInside = isInside
			isInside = camera ~= nil and inZone(camera.CFrame.Position)
			if isInside ~= wasInside then
				SoundService.AmbientReverb = if isInside
					then Enum.ReverbType.Cave
					else Enum.ReverbType.NoReverb
			end
		end
		local target = if isInside then 1 else 0
		if blend ~= target then
			local step = dt / BLEND_TIME
			blend = if target > blend
				then math.min(target, blend + step)
				else math.max(target, blend - step)
		end
		if blend ~= applied then
			applied = blend
			-- eased, so the change doesn't start or stop with a jolt
			local eased = blend * blend * (3 - 2 * blend)
			apply(eased)
			-- the echo, the room tone and drips in; birds and wind out
			Ambience.setCave(eased)
		end
	end)
end

return CaveController
