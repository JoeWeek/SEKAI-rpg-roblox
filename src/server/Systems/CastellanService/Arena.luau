--!strict
-- The boss arena, in plain grey for now: a round floor 110 studs across with
-- a wall round it and six pillars. Only the pillars matter to the fight: a
-- hook that hits one sticks, and pulling it out breaks the pillar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)

export type Arena = {
	center: Vector3, -- the middle of the floor
	entrance: CFrame, -- where players come in, facing the middle
	folder: Folder,
	standing: () -> { [number]: Vector3 }, -- pillar number -> where it stands
	breakPillar: (index: number) -> (),
	restore: () -> (), -- puts every pillar back
	destroy: () -> (),
}

local WALL_SIDES = 28
local WALL_HEIGHT = 28
local WALL_THICKNESS = 3
local FLOOR_THICKNESS = 6
local PILLAR_HEIGHT = 30

local FLOOR = Color3.fromRGB(104, 104, 108)
local FLOOR_INNER = Color3.fromRGB(122, 122, 126)
local WALL = Color3.fromRGB(82, 82, 88)
local PILLAR = Color3.fromRGB(146, 146, 150)
local PILLAR_TRIM = Color3.fromRGB(112, 112, 118)

local Arena = {}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored = true
	new.Size = size
	new.CFrame = cframe
	new.Color = color
	new.Material = Enum.Material.Concrete
	new.TopSurface = Enum.SurfaceType.Smooth
	new.BottomSurface = Enum.SurfaceType.Smooth
	new.Parent = parent
	return new
end

-- An upright round part (a Cylinder's axis runs along its X).
local function drum(
	parent: Instance,
	name: string,
	radius: number,
	height: number,
	middle: Vector3,
	color: Color3
): Part
	local new = part(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(middle) * CFrame.Angles(0, 0, math.rad(90)),
		color
	)
	new.Shape = Enum.PartType.Cylinder
	return new
end

local function buildPillar(parent: Instance, index: number, at: Vector3): Model
	local radius = Castellan.ARENA.PILLAR_RADIUS
	local model = Instance.new("Model")
	model.Name = `Pillar{index}`
	drum(model, "Shaft", radius, PILLAR_HEIGHT, at + Vector3.new(0, PILLAR_HEIGHT / 2, 0), PILLAR)
	drum(model, "Foot", radius + 0.7, 1.2, at + Vector3.new(0, 0.6, 0), PILLAR_TRIM)
	drum(
		model,
		"Crown",
		radius + 0.9,
		1.6,
		at + Vector3.new(0, PILLAR_HEIGHT - 0.8, 0),
		PILLAR_TRIM
	)
	model.Parent = parent
	return model
end

-- Builds an arena whose floor's middle is at `center`.
function Arena.build(center: Vector3): Arena
	local numbers = Castellan.ARENA
	local folder = Instance.new("Folder")
	folder.Name = "BossArena"

	local down = Vector3.new(0, -FLOOR_THICKNESS / 2, 0)
	drum(folder, "Floor", numbers.RADIUS + 4, FLOOR_THICKNESS, center + down, FLOOR)
	-- A lighter middle: the part that never burns.
	local inner = drum(folder, "FloorMiddle", numbers.FIRE_FROM, 0.1, center, FLOOR_INNER)
	inner.CanCollide = false
	inner.CanQuery = false
	inner.CanTouch = false

	local ring = numbers.RADIUS + WALL_THICKNESS / 2
	local width = 2 * (ring + WALL_THICKNESS / 2) * math.tan(math.pi / WALL_SIDES) + 0.2
	for i = 1, WALL_SIDES do
		local turn = CFrame.Angles(0, (i - 0.5) / WALL_SIDES * math.pi * 2, 0)
		part(
			folder,
			"Wall",
			Vector3.new(width, WALL_HEIGHT, WALL_THICKNESS),
			CFrame.new(center) * turn * CFrame.new(0, WALL_HEIGHT / 2, -ring),
			WALL
		)
	end

	local offsets = Castellan.pillarOffsets()
	local pillars: { [number]: Model } = {}
	local function restore()
		for index, offset in offsets do
			if not pillars[index] then
				pillars[index] = buildPillar(folder, index, center + offset)
			end
		end
	end
	restore()
	folder.Parent = Workspace

	local entry = center + Vector3.new(0, 0, numbers.RADIUS - 8)
	return {
		center = center,
		entrance = CFrame.lookAt(entry, center),
		folder = folder,
		standing = function()
			local standing: { [number]: Vector3 } = {}
			for index in pillars do
				standing[index] = center + offsets[index]
			end
			return standing
		end,
		breakPillar = function(index: number)
			local pillar = pillars[index]
			if pillar then
				pillars[index] = nil
				pillar:Destroy()
			end
		end,
		restore = restore,
		destroy = function()
			folder:Destroy()
		end,
	}
end

return Arena
