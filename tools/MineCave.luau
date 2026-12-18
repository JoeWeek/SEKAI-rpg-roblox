--!strict
-- MineCave: the cave system behind the mine entrance, carved into the
-- mountain north of the quarry. It lives in SEKAI as
-- ServerStorage.ItemKit.MineCave (this file is the master copy; it isn't
-- synced by Rojo).
--
--   local C = require(game.ServerStorage.ItemKit.MineCave)
--   C.makeSpikes()   -- once: publishes the stalactite meshes into ItemKit.Meshes
--   C.build()        -- carves the terrain and builds everything in
--                    -- Workspace.MineCave (rerun it after the terrain is
--                    -- regenerated; it clears its own folder first)
--   C.restoreTerrain() -- puts back the mountain from before the cave
--                    -- (ServerStorage.MineCaveBackup.TerrainBefore)
--
-- Layout (top view, the mouth at the mine portal, x 60 z -600, going north
-- into the mountain):
--   Adit        timbered main tunnel with lanterns and rails, winding north
--   Great Hollow the big cavern (x 62 z -730): rock pillars, a raised west
--                ledge, hanging rock
--   Narrows     a tight passage west off the adit to the West Pocket, with a
--                crawl to a small dead-end pocket
--   Upper Drift climbs east out of the Hollow to the High Pocket, with a
--                side passage to the Seep (a pool fed by a trickle)
--   Deep Run    a ramp down out of the Hollow's north side to the lower level:
--                the Deep Grotto (a dark pool) and the Echo Run to the Echo
--                Pocket
-- Iron only grows here now, as six veins, one per far pocket.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local C = {}

local Terrain = Workspace.Terrain
local AIR = Enum.Material.Air
local WALL = Enum.Material.Slate
local FLOOR = Enum.Material.Ground
local WET = Enum.Material.Mud
local WATER = Enum.Material.Water

local SEED = 4127

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local TIMBER = rgb(86, 66, 46)
local TIMBER_DARK = rgb(66, 50, 36)
local IRON_DARK = rgb(40, 40, 44)
local LAMP_GLOW = rgb(196, 140, 74)
local LAMP_LIGHT = rgb(255, 176, 104)
local CRYSTAL = rgb(120, 158, 170)
local CRYSTAL_LIGHT = rgb(130, 180, 200)

-- Shapes ---------------------------------------------------------------------

-- A point on a passage: where the floor is (x, floor height, z), half its
-- width and its height.
type Point = { x: number, z: number, floor: number, w: number, h: number }
type Passage = { name: string, points: { Point }, floor: Enum.Material?, timbered: boolean? }
type Chamber = {
	name: string,
	x: number,
	z: number,
	floor: number,
	rx: number,
	rz: number,
	h: number,
	floorMat: Enum.Material?,
	-- extra floor height at a point (a ledge, a basin)
	floorAt: ((x: number, z: number) -> number)?,
}

local function P(x: number, z: number, floor: number, w: number, h: number): Point
	return { x = x, z = z, floor = floor, w = w, h = h }
end

local function smoothstep(a: number, b: number, t: number): number
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

C.CHAMBERS = {
	{
		name = "GreatHollow",
		x = 62,
		z = -730,
		floor = 20,
		rx = 40,
		rz = 30,
		h = 34,
		-- a raised ledge along the west wall
		floorAt = function(x: number, _z: number): number
			return 5 * (1 - smoothstep(30, 38, x))
		end,
	},
	{ name = "WestPocket", x = -66, z = -736, floor = 28.5, rx = 17, rz = 14, h = 18 },
	{ name = "CrawlPocket", x = -14, z = -642, floor = 26, rx = 10, rz = 10, h = 14 },
	{ name = "HighPocket", x = 192, z = -752, floor = 40.5, rx = 15, rz = 13, h = 17 },
	{
		name = "Seep",
		x = 186,
		z = -678,
		floor = 29,
		rx = 9,
		rz = 9,
		h = 12,
		floorMat = WET,
		floorAt = function(x: number, z: number): number
			local d = math.sqrt((x - 190) ^ 2 + (z - 676) ^ 2)
			return -6 * (1 - smoothstep(3, 5, d))
		end,
	},
	{
		name = "DeepGrotto",
		x = -50,
		z = -768,
		floor = 4.6,
		rx = 22,
		rz = 17,
		h = 26,
		floorMat = WET,
		-- a pool basin in the west half
		floorAt = function(x: number, z: number): number
			local d = math.sqrt(((x + 60) / 1.3) ^ 2 + (z + 768) ^ 2)
			return -8 * (1 - smoothstep(5, 8, d))
		end,
	},
	{ name = "EchoPocket", x = 108, z = -758, floor = 9, rx = 13, rz = 11, h = 16 },
} :: { Chamber }

C.PASSAGES = {
	{
		name = "Adit",
		timbered = true,
		points = {
			P(60, -603, 24.3, 9, 14),
			P(60, -612, 24.6, 8, 14),
			P(57, -626, 24.8, 7.5, 14),
			P(50, -642, 24.4, 7.5, 14),
			P(45, -658, 23.6, 8, 15),
			P(47, -672, 22.8, 8.5, 16),
			P(55, -686, 21.8, 9, 17),
			P(63, -700, 21, 10, 18),
			P(64, -712, 20.5, 11, 20),
		},
	},
	{
		name = "Narrows",
		points = {
			P(46, -660, 23.6, 5, 10),
			P(30, -666, 24.2, 4.5, 9),
			P(14, -662, 25, 4.5, 9),
			P(-2, -668, 25.6, 5, 10),
			P(-18, -680, 26.4, 5, 10),
			P(-30, -696, 27.2, 5.5, 11),
			P(-44, -710, 28, 5, 10),
			P(-56, -724, 28.5, 5.5, 11),
		},
	},
	{
		name = "Crawl",
		points = {
			P(14, -662, 25, 4, 8),
			P(4, -654, 25.5, 3.8, 8),
			P(-6, -646, 26, 4, 8),
		},
	},
	{
		name = "UpperDrift",
		points = {
			P(94, -726, 21, 6.5, 13),
			P(114, -720, 23.5, 5.5, 11),
			P(132, -710, 27, 5.5, 11),
			P(150, -706, 31, 5.5, 11),
			P(166, -714, 35, 6, 12),
			P(178, -728, 38.5, 6, 12),
			P(186, -742, 40, 6, 12),
		},
	},
	{
		name = "SeepPassage",
		points = {
			P(150, -706, 31, 5, 10),
			P(162, -692, 30, 4.5, 9),
			P(176, -684, 29.5, 4.5, 9),
		},
	},
	{
		name = "DeepRun",
		floor = WET,
		points = {
			P(50, -744, 20, 6, 13),
			P(40, -756, 16, 6, 13),
			P(26, -767, 11, 6.5, 13),
			P(10, -774, 7, 7, 13),
			P(-8, -772, 5, 7.5, 14),
			P(-28, -767, 4.6, 8, 15),
		},
	},
	{
		name = "EchoRun",
		floor = WET,
		points = {
			P(10, -774, 7, 6, 12),
			P(32, -779, 7.5, 5, 10),
			P(56, -777, 8, 5, 10),
			P(80, -770, 8.5, 5.5, 11),
			P(98, -762, 9, 5, 10),
		},
	},
} :: { Passage }

C.PILLARS = {
	{ x = 44, z = -722, r = 4.5 },
	{ x = 84, z = -738, r = 5.5 },
	{ x = 72, z = -754, r = 3.5 },
	{ x = -70, z = -778, r = 3 },
}

-- Iron veins: a chamber, and the way from its middle to the wall the vein
-- sits in.
C.VEINS = {
	{ chamber = "WestPocket", dir = Vector3.new(-1, 0, -0.5) },
	{ chamber = "CrawlPocket", dir = Vector3.new(-1, 0, 0.4) },
	{ chamber = "HighPocket", dir = Vector3.new(0.6, 0, -1) },
	{ chamber = "Seep", dir = Vector3.new(0.3, 0, 1) },
	{ chamber = "DeepGrotto", dir = Vector3.new(0.25, 0, -1) },
	{ chamber = "EchoPocket", dir = Vector3.new(1, 0, 0.2) },
}

C.WATER = {
	{ name = "DeepGrotto", x = -60, z = -768, rx = 13, rz = 10, level = 4 },
	{ name = "Seep", x = 190, z = -676, rx = 6, rz = 6, level = 28 },
}

-- Helpers --------------------------------------------------------------------

local rng = Random.new(SEED)

local function noise(x: number, y: number, z: number, scale: number, salt: number): number
	return math.noise(x / scale + salt * 13.1, y / scale + salt * 7.7, z / scale + salt * 3.3)
end

local function chamberNamed(name: string): Chamber
	for _, c in C.CHAMBERS do
		if c.name == name then
			return c
		end
	end
	error("no chamber " .. name)
end

local function catmull(a: number, b: number, c: number, d: number, t: number): number
	local t2, t3 = t * t, t * t * t
	return 0.5
		* (
			(2 * b)
			+ (-a + c) * t
			+ (2 * a - 5 * b + 4 * c - d) * t2
			+ (-a + 3 * b - 3 * c + d) * t3
		)
end

-- Samples along a passage every `step` studs (roughly), smoothed through its
-- points.
type Sample = { p: Vector3, w: number, h: number, dir: Vector3 }

local function samples(points: { Point }, step: number): { Sample }
	local out: { Sample } = {}
	local n = #points
	for i = 1, n - 1 do
		local a = points[math.max(1, i - 1)]
		local b = points[i]
		local c = points[i + 1]
		local d = points[math.min(n, i + 2)]
		local length = math.sqrt((c.x - b.x) ^ 2 + (c.z - b.z) ^ 2)
		local count = math.max(1, math.ceil(length / step))
		for k = 0, count - 1 do
			local t = k / count
			table.insert(out, {
				p = Vector3.new(
					catmull(a.x, b.x, c.x, d.x, t),
					catmull(a.floor, b.floor, c.floor, d.floor, t),
					catmull(a.z, b.z, c.z, d.z, t)
				),
				w = catmull(a.w, b.w, c.w, d.w, t),
				h = catmull(a.h, b.h, c.h, d.h, t),
				dir = Vector3.zero,
			})
		end
	end
	local last = points[n]
	table.insert(
		out,
		{ p = Vector3.new(last.x, last.floor, last.z), w = last.w, h = last.h, dir = Vector3.zero }
	)
	for i, s in out do
		local a = out[math.max(1, i - 1)].p
		local b = out[math.min(#out, i + 1)].p
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		s.dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
	end
	return out
end

local function terrainParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Terrain }
	params.IgnoreWater = true
	return params
end

local function castTerrain(from: Vector3, delta: Vector3): RaycastResult?
	return Workspace:Raycast(from, delta, terrainParams())
end

-- Carving ----------------------------------------------------------------------
--
-- The rock is cut cell by cell (4-stud voxels) from a field that says how
-- open each point is (0 rock, 1 open), so walls come out round and lumpy
-- instead of being built from balls and boxes. Cutting only ever removes
-- rock, so passages and chambers overlap cleanly.

type OpenField = (p: Vector3) -> (number, number?, Enum.Material?)

-- Cuts `field` into the rock inside [min, max]. The field gives the open
-- amount at a point, and, near a floor, the floor's height and material.
local function cut(min: Vector3, max: Vector3, field: OpenField)
	local region = Region3.new(min, max):ExpandToGrid(4)
	local materials, occupancies = Terrain:ReadVoxels(region, 4)
	local size = materials.Size
	local corner = region.CFrame.Position - region.Size / 2
	for ix = 1, size.X do
		local x = corner.X + (ix - 0.5) * 4
		for iy = 1, size.Y do
			local y = corner.Y + (iy - 0.5) * 4
			for iz = 1, size.Z do
				local z = corner.Z + (iz - 0.5) * 4
				local open, floorY, floorMat = field(Vector3.new(x, y, z))
				if open > 0 then
					local occupancy = math.min(occupancies[ix][iy][iz], 1 - open)
					if occupancy <= 0.02 then
						materials[ix][iy][iz] = AIR
						occupancies[ix][iy][iz] = 0
					else
						occupancies[ix][iy][iz] = occupancy
						if floorY and floorMat and y < floorY + 2 and y > floorY - 5 then
							materials[ix][iy][iz] = floorMat
						end
					end
				elseif floorY and floorMat and y < floorY + 2 and y > floorY - 5 then
					if materials[ix][iy][iz] ~= AIR then
						materials[ix][iy][iz] = floorMat
					end
				end
			end
		end
		if ix % 6 == 0 then
			task.wait()
		end
	end
	Terrain:WriteVoxels(region, 4, materials, occupancies)
end

-- How open a cell is above a floor at `floorY`: closed below it, open
-- above, the surface landing on the floor line.
local function aboveFloor(y: number, floorY: number): number
	return math.clamp((y + 3.5 - floorY) / 4, 0, 1)
end

local function chamberRadius(c: Chamber, angle: number): number
	return 1 + 0.16 * math.noise(math.cos(angle) * 1.7 + #c.name, math.sin(angle) * 1.7, 0.5)
end

local function inChamber(c: Chamber, x: number, z: number): number
	local dx, dz = x - c.x, z - c.z
	local angle = math.atan2(dz, dx)
	local scale = chamberRadius(c, angle)
	return (dx / (c.rx * scale)) ^ 2 + (dz / (c.rz * scale)) ^ 2
end

local function floorOf(c: Chamber, x: number, z: number): number
	local extra = if c.floorAt then c.floorAt(x, z) else 0
	return c.floor + extra + noise(x, 0, z, 8, 5) * 0.8
end

-- A chamber: a lumpy dome over its floor.
local function carveChamber(c: Chamber)
	local salt = #c.name
	local field: OpenField = function(p: Vector3)
		local flat = inChamber(c, p.X, p.Z)
		if flat > 1.6 then
			return 0, nil, nil
		end
		local floorY = floorOf(c, p.X, p.Z)
		-- the roof: higher in the middle, with vaults and hanging lumps
		local roof = c.h * 1.25 * (1 + noise(p.X, 0, p.Z, 14, salt + 1) * 0.22)
		local e = flat + ((p.Y - floorY) / roof) ^ 2
		e += noise(p.X, p.Y, p.Z, 10, salt + 2) * 0.22 + noise(p.X, p.Y, p.Z, 4.5, salt + 3) * 0.07
		local open = math.clamp((1.12 - e) * 3.5, 0, 1)
		open = math.min(open, aboveFloor(p.Y, floorY))
		if flat > 1.05 then
			return open, nil, nil
		end
		return open, floorY, c.floorMat or FLOOR
	end
	local pad = Vector3.new(c.rx * 1.4, 0, c.rz * 1.4)
	cut(
		Vector3.new(c.x, c.floor - 12, c.z) - pad,
		Vector3.new(c.x, c.floor + c.h * 1.6 + 4, c.z) + pad,
		field
	)
end

-- A passage: an arched tunnel along its smoothed path, with a flat-ish floor.
local function carvePassage(passage: Passage)
	local list = samples(passage.points, 2)
	local salt = #passage.name + 20
	local min = Vector3.new(math.huge, math.huge, math.huge)
	local max = -min
	for _, s in list do
		local reach = Vector3.new(s.w * 1.3 + 6, 0, s.w * 1.3 + 6)
		min = min:Min(s.p - reach - Vector3.new(0, 6, 0))
		max = max:Max(s.p + reach + Vector3.new(0, s.h * 1.7 + 6, 0))
	end
	local field: OpenField = function(p: Vector3)
		-- the nearest point on the path (flat distance), and how far along
		local best, bestD = 1, math.huge
		for i, s in list do
			local dx, dz = p.X - s.p.X, p.Z - s.p.Z
			local d = dx * dx + dz * dz
			if d < bestD then
				best, bestD = i, d
			end
		end
		local s = list[best]
		if bestD > (s.w * 1.3 + 5) ^ 2 then
			return 0, nil, nil
		end
		-- between this sample and the neighbour on the point's side
		local other = list[math.min(#list, best + 1)]
		local flatTo = Vector3.new(p.X - s.p.X, 0, p.Z - s.p.Z)
		if flatTo:Dot(s.dir) < 0 then
			other = list[math.max(1, best - 1)]
		end
		local seg = Vector3.new(other.p.X - s.p.X, 0, other.p.Z - s.p.Z)
		local t = if seg.Magnitude > 1e-3
			then math.clamp(flatTo:Dot(seg) / seg:Dot(seg), 0, 1)
			else 0
		local floorY = s.p.Y + (other.p.Y - s.p.Y) * t + noise(p.X, 0, p.Z, 6, salt) * 0.4
		local w = s.w + (other.w - s.w) * t
		local h = (s.h + (other.h - s.h) * t) * 1.5 -- headroom: smooth terrain closes in about a voxel
		local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
		local u = flatTo:Dot(side)
		-- past either end: round it off
		local along = 0
		if best == 1 or best == #list then
			local outward = if best == 1 then -s.dir else s.dir
			along = math.max(0, flatTo:Dot(outward))
		end
		local width = w * 1.2 * (1 + noise(p.X, p.Y, p.Z, 9, salt + 1) * 0.18)
		local middle = floorY + h * 0.4
		local e = (u / width) ^ 2 + ((p.Y - middle) / (h * 0.6)) ^ 2 + (along / width) ^ 2
		e += noise(p.X, p.Y, p.Z, 5, salt + 2) * 0.1
		local open = math.clamp((1.12 - e) * 3, 0, 1)
		open = math.min(open, aboveFloor(p.Y, floorY))
		local onFloor = math.abs(u) < w and along < 2
		return open,
			if onFloor then floorY else nil,
			if onFloor then passage.floor or FLOOR else nil
	end
	cut(min, max, field)
end

local function ceilingAt(x: number, floor: number, z: number): number?
	local hit = castTerrain(Vector3.new(x, floor + 2, z), Vector3.new(0, 80, 0))
	return if hit then hit.Position.Y else nil
end

local function floorAt(x: number, y: number, z: number): number?
	local hit = castTerrain(Vector3.new(x, y, z), Vector3.new(0, -40, 0))
	return if hit then hit.Position.Y else nil
end

-- Rock pillars from floor to roof, flared at both ends.
local function raisePillars()
	for _, pillar in C.PILLARS do
		local floor = floorAt(pillar.x, 28, pillar.z) or 20
		local ceiling = ceilingAt(pillar.x, floor, pillar.z) or floor + 30
		local region = Region3.new(
			Vector3.new(pillar.x - pillar.r * 3, floor - 6, pillar.z - pillar.r * 3),
			Vector3.new(pillar.x + pillar.r * 3, ceiling + 8, pillar.z + pillar.r * 3)
		):ExpandToGrid(4)
		local materials, occupancies = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local corner = region.CFrame.Position - region.Size / 2
		for ix = 1, size.X do
			for iy = 1, size.Y do
				for iz = 1, size.Z do
					local p = corner + Vector3.new(ix - 0.5, iy - 0.5, iz - 0.5) * 4
					local d = math.sqrt((p.X - pillar.x) ^ 2 + (p.Z - pillar.z) ^ 2)
					local r = pillar.r
						* (
							1
							+ 0.8 * (1 - smoothstep(floor, floor + 7, p.Y))
							+ 1 * smoothstep(ceiling - 9, ceiling, p.Y)
						)
					r += noise(p.X, p.Y, p.Z, 5, 40) * 1.2
					local solid = math.clamp((r - d) / 3 + 0.5, 0, 1)
					if solid > occupancies[ix][iy][iz] then
						occupancies[ix][iy][iz] = solid
						materials[ix][iy][iz] = WALL
					end
				end
			end
		end
		Terrain:WriteVoxels(region, 4, materials, occupancies)
	end
end

local function fillWater()
	for _, pool in C.WATER do
		local min = Vector3.new(pool.x - pool.rx - 4, pool.level - 8, pool.z - pool.rz - 4)
		local max = Vector3.new(pool.x + pool.rx + 4, pool.level, pool.z + pool.rz + 4)
		local region = Region3.new(min, max):ExpandToGrid(4)
		local materials, occupancies = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local corner = region.CFrame.Position - region.Size / 2
		for ix = 1, size.X do
			for iy = 1, size.Y do
				for iz = 1, size.Z do
					local cellTop = corner.Y + iy * 4
					local wx = corner.X + (ix - 0.5) * 4
					local wz = corner.Z + (iz - 0.5) * 4
					local inside = ((wx - pool.x) / pool.rx) ^ 2 + ((wz - pool.z) / pool.rz) ^ 2
						<= 1
					if inside and cellTop <= pool.level + 0.01 and materials[ix][iy][iz] == AIR then
						materials[ix][iy][iz] = WATER
						occupancies[ix][iy][iz] = 1
					end
				end
			end
		end
		Terrain:WriteVoxels(region, 4, materials, occupancies)
	end
end

-- The old straight tunnel, filled back in (past the portal) so the adit
-- can wind.
local function fillOldTunnel()
	Terrain:FillBlock(CFrame.new(60, 34, -646), Vector3.new(34, 24, 80), WALL)
end

-- Building -------------------------------------------------------------------

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function lantern(parent: Instance, at: CFrame, chain: number, shadows: boolean)
	local model = Instance.new("Model")
	model.Name = "Lantern"
	if chain > 0 then
		part(model, {
			Name = "Chain",
			Size = Vector3.new(0.12, chain, 0.12),
			CFrame = at * CFrame.new(0, -chain / 2, 0),
			Material = Enum.Material.Metal,
			Color = IRON_DARK,
			CanCollide = false,
			CastShadow = false,
		})
	end
	local body = at * CFrame.new(0, -chain - 0.75, 0)
	part(model, {
		Name = "Cap",
		Size = Vector3.new(0.75, 0.18, 0.75),
		CFrame = body * CFrame.new(0, 0.62, 0),
		Material = Enum.Material.Metal,
		Color = IRON_DARK,
		CanCollide = false,
	})
	part(model, {
		Name = "Base",
		Size = Vector3.new(0.7, 0.14, 0.7),
		CFrame = body * CFrame.new(0, -0.6, 0),
		Material = Enum.Material.Metal,
		Color = IRON_DARK,
		CanCollide = false,
	})
	for k = 0, 3 do
		local a = k * math.pi / 2 + math.pi / 4
		part(model, {
			Name = "Bar",
			Size = Vector3.new(0.07, 1.1, 0.07),
			CFrame = body * CFrame.new(math.cos(a) * 0.3, 0, math.sin(a) * 0.3),
			Material = Enum.Material.Metal,
			Color = IRON_DARK,
			CanCollide = false,
			CastShadow = false,
		})
	end
	local glow = part(model, {
		Name = "Glow",
		Size = Vector3.new(0.4, 0.8, 0.4),
		CFrame = body,
		Material = Enum.Material.Neon,
		Color = LAMP_GLOW,
		CanCollide = false,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Color = LAMP_LIGHT
	light.Range = 18
	light.Brightness = 1
	light.Shadows = shadows
	light.Parent = glow
	model.Parent = parent
end

local function sideDistance(origin: Vector3, dir: Vector3): number
	local hit = castTerrain(origin, dir * 30)
	return if hit then (hit.Position - origin).Magnitude else 30
end

-- A timber set across the tunnel: two posts, a cap, and corner braces.
local function timberSet(parent: Instance, s: Sample, withLamp: boolean, lampSide: number)
	local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
	local mid = s.p + Vector3.new(0, 4, 0)
	local left = sideDistance(mid, -side)
	local right = sideDistance(mid, side)
	local ceiling = ceilingAt(s.p.X, s.p.Y, s.p.Z) or s.p.Y + 12
	local height = math.clamp(ceiling - s.p.Y - 1, 7, 11)
	local halfL = math.clamp(left - 0.9, 3, 9)
	local halfR = math.clamp(right - 0.9, 3, 9)
	local model = Instance.new("Model")
	model.Name = "TimberSet"
	local facing = CFrame.lookAt(s.p, s.p + s.dir)
	local lean = rng:NextNumber(-0.03, 0.03)
	for _, offset in { -halfL, halfR } do
		part(model, {
			Name = "Post",
			Size = Vector3.new(1.1, height + 1, 1.1),
			CFrame = facing
				* CFrame.new(offset, (height + 1) / 2 - 1, 0)
				* CFrame.Angles(0, 0, lean),
			Material = Enum.Material.Wood,
			Color = TIMBER,
		})
	end
	local span = halfL + halfR + 1.6
	part(model, {
		Name = "Cap",
		Size = Vector3.new(span, 1.1, 1.3),
		CFrame = facing
			* CFrame.new((halfR - halfL) / 2, height + 0.4, 0)
			* CFrame.Angles(0, 0, lean * 0.5),
		Material = Enum.Material.Wood,
		Color = TIMBER_DARK,
	})
	for _, sign in { -1, 1 } do
		local x = if sign < 0 then -halfL + 1.2 else halfR - 1.2
		part(model, {
			Name = "Brace",
			Size = Vector3.new(0.5, 2.6, 0.6),
			CFrame = facing
				* CFrame.new(x, height - 1, 0)
				* CFrame.Angles(0, 0, sign * math.rad(45)),
			Material = Enum.Material.Wood,
			Color = TIMBER,
			CanCollide = false,
		})
	end
	if withLamp then
		local x = if lampSide < 0 then -halfL + 2 else halfR - 2
		lantern(model, facing * CFrame.new(x, height - 0.15, 0), 0.6, true)
	end
	model.Parent = parent
end

-- Rails down the middle of the adit, from the portal's track.
local function rails(parent: Instance, list: { Sample })
	local model = Instance.new("Model")
	model.Name = "Rails"
	local gauge = 2
	local last: { Vector3 }? = nil
	local sleeperGap = 0
	for i, s in list do
		if i < 2 then
			continue
		end
		local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
		local y = (floorAt(s.p.X, s.p.Y + 3, s.p.Z) or s.p.Y) + 0.25
		local here = {
			Vector3.new(s.p.X, y, s.p.Z) - side * gauge,
			Vector3.new(s.p.X, y, s.p.Z) + side * gauge,
		}
		if last then
			for k = 1, 2 do
				local a, b = last[k], here[k]
				local length = (b - a).Magnitude
				part(model, {
					Name = "Rail",
					Size = Vector3.new(0.3, 0.35, length + 0.1),
					CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 0.2, 0),
					Material = Enum.Material.Metal,
					Color = rgb(58, 56, 56),
					CanCollide = false,
				})
			end
		end
		sleeperGap += 2
		if sleeperGap >= 2.5 or last == nil then
			sleeperGap = 0
			part(model, {
				Name = "Sleeper",
				Size = Vector3.new(gauge * 2 + 1.4, 0.3, 0.8),
				CFrame = CFrame.lookAt(
					Vector3.new(s.p.X, y - 0.05, s.p.Z),
					Vector3.new(s.p.X, y - 0.05, s.p.Z) + s.dir
				) * CFrame.Angles(0, rng:NextNumber(-0.06, 0.06), 0),
				Material = Enum.Material.Wood,
				Color = TIMBER_DARK,
				CanCollide = false,
			})
		end
		last = here
	end
	model.Parent = parent
end

-- Stalactites and stalagmites ------------------------------------------------

-- A rough cone, base at the top (y 0.5), tip at the bottom (y -0.5), base
-- radius 0.5, so a MeshPart sized (w, length, w) fits it exactly.
local function spikeMesh(seed: number): EditableMesh
	local em = AssetService:CreateEditableMesh()
	local r = Random.new(seed)
	local sides = 10
	local rings = 12
	local colors: { [number]: number } = {}
	local function colorId(c: Color3): number
		local key = math.floor(c.R * 255) * 65536
			+ math.floor(c.G * 255) * 256
			+ math.floor(c.B * 255)
		local id = colors[key]
		if id == nil then
			id = em:AddColor(c, 1)
			colors[key] = id
		end
		return id
	end
	local vcolor: { [number]: number } = {}
	local bendX, bendZ = r:NextNumber(-0.12, 0.12), r:NextNumber(-0.12, 0.12)
	local grid: { { number } } = {}
	for i = 0, rings do
		local t = i / rings -- 0 at the base, 1 at the tip
		local radius = 0.5 * (1 - t) ^ 1.25
		-- drip lumps
		radius *= 1 + 0.12 * math.sin(t * 17 + seed) + 0.05 * math.sin(t * 41 + seed * 2)
		local y = 0.5 - t
		local cx, cz = bendX * t * t, bendZ * t * t
		local shade = 0.85 + 0.3 * t
		local ring = {}
		for k = 0, sides - 1 do
			local a = k / sides * math.pi * 2
			local wobble = 1 + r:NextNumber(-0.08, 0.08)
			local p = Vector3.new(
				cx + math.cos(a) * radius * wobble,
				y,
				cz + math.sin(a) * radius * wobble
			)
			local id = em:AddVertex(p)
			local c = Color3.fromRGB(
				math.clamp(math.floor((128 + r:NextInteger(-6, 6)) * shade), 0, 255),
				math.clamp(math.floor((122 + r:NextInteger(-6, 6)) * shade), 0, 255),
				math.clamp(math.floor((112 + r:NextInteger(-6, 6)) * shade), 0, 255)
			)
			vcolor[id] = colorId(c)
			table.insert(ring, id)
		end
		grid[i] = ring
	end
	local function addTri(a: number, b: number, c: number)
		local face = em:AddTriangle(a, b, c)
		em:SetFaceColors(face, { vcolor[a], vcolor[b], vcolor[c] })
	end
	-- sides: outward faces wind counter-clockwise seen from outside
	for i = 0, rings - 1 do
		local top, bottom = grid[i], grid[i + 1]
		for k = 1, sides do
			local k2 = k % sides + 1
			addTri(top[k], top[k2], bottom[k2])
			addTri(top[k], bottom[k2], bottom[k])
		end
	end
	-- the tip
	local tip = em:AddVertex(Vector3.new(bendX, -0.5, bendZ))
	vcolor[tip] = colorId(rgb(156, 148, 134))
	local last = grid[rings]
	for k = 1, sides do
		local k2 = k % sides + 1
		addTri(last[k], last[k2], tip)
	end
	-- a cap on the base (hidden in the rock, but closed)
	local centre = em:AddVertex(Vector3.new(0, 0.5, 0))
	vcolor[centre] = colorId(rgb(96, 92, 86))
	local first = grid[0]
	for k = 1, sides do
		local k2 = k % sides + 1
		addTri(first[k2], first[k], centre)
	end
	return em
end

function C.makeSpikes()
	local meshes = ServerStorage:WaitForChild("ItemKit"):WaitForChild("Meshes")
	for i, name in { "CaveSpike_A", "CaveSpike_B", "CaveSpike_C" } do
		if meshes:FindFirstChild(name) then
			continue
		end
		local em = spikeMesh(SEED + i * 31)
		local content =
			AssetService:CreatePlatformContentAsync(em, Enum.AssetType.Mesh, { Name = name })
		local uri = content.Uri
		assert(uri, "no asset id came back")
		local id = string.match(uri, "^(rbxassetid://%d+)") or uri
		local meshPart = AssetService:CreateMeshPartAsync(Content.fromUri(id), {
			CollisionFidelity = Enum.CollisionFidelity.Hull,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		meshPart.Name = "Body"
		meshPart.Anchored = true
		local model = Instance.new("Model")
		model.Name = name
		model:SetAttribute("AssetId", id)
		model:SetAttribute("Builder", "MineCave.makeSpikes")
		meshPart.Parent = model
		model.PrimaryPart = meshPart
		model.Parent = meshes
	end
end

local function spikeTemplates(): { MeshPart }
	local meshes = ServerStorage:WaitForChild("ItemKit"):WaitForChild("Meshes")
	local list = {}
	for _, name in { "CaveSpike_A", "CaveSpike_B", "CaveSpike_C" } do
		local model = meshes:FindFirstChild(name)
		local body = model and model:FindFirstChild("Body")
		if body and body:IsA("MeshPart") then
			table.insert(list, body)
		end
	end
	return list
end

local function placeSpike(
	parent: Instance,
	templates: { MeshPart },
	at: Vector3,
	down: boolean,
	w: number,
	length: number
)
	local template = templates[rng:NextInteger(1, #templates)]
	local spike = template:Clone()
	spike.Name = if down then "Stalactite" else "Stalagmite"
	spike.Size = Vector3.new(w, length, w)
	spike.Anchored = true
	spike.CanCollide = not down
	spike.CanQuery = not down
	spike.CanTouch = false
	spike.CastShadow = true
	-- sunk a little into the rock it grows from
	local yaw = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	if down then
		spike.CFrame = CFrame.new(at - Vector3.new(0, length / 2 - 0.8, 0)) * yaw
	else
		spike.CFrame = CFrame.new(at + Vector3.new(0, length / 2 - 0.8, 0))
			* yaw
			* CFrame.Angles(math.pi, 0, 0)
	end
	spike.Parent = parent
end

-- Hanging rock in a chamber: cast up from points on its floor.
local function spikesIn(
	parent: Instance,
	templates: { MeshPart },
	c: Chamber,
	count: number,
	mites: number
)
	for _ = 1, count * 3 do
		if count <= 0 then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local d = math.sqrt(rng:NextNumber(0.05, 0.85))
		local x = c.x + math.cos(a) * c.rx * d
		local z = c.z + math.sin(a) * c.rz * d
		local floor = floorAt(x, c.floor + 7, z)
		local ceiling = floor and ceilingAt(x, floor, z)
		if floor and ceiling and ceiling - floor > 9 then
			local clear = ceiling - floor
			local length = math.min(rng:NextNumber(3, 9), clear * 0.35)
			placeSpike(
				parent,
				templates,
				Vector3.new(x, ceiling, z),
				true,
				rng:NextNumber(1.2, 2.6) * length / 6 + 0.6,
				length
			)
			-- a few cluster around a big one
			if rng:NextNumber() < 0.5 then
				for _ = 1, rng:NextInteger(1, 3) do
					local ox, oz = rng:NextNumber(-2.2, 2.2), rng:NextNumber(-2.2, 2.2)
					local c2 = ceilingAt(x + ox, floor, z + oz)
					if c2 then
						local l2 = length * rng:NextNumber(0.3, 0.6)
						placeSpike(
							parent,
							templates,
							Vector3.new(x + ox, c2, z + oz),
							true,
							0.5 + l2 * 0.2,
							l2
						)
					end
				end
			end
			count -= 1
		end
	end
	for _ = 1, mites * 3 do
		if mites <= 0 then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local d = math.sqrt(rng:NextNumber(0.55, 0.95))
		local x = c.x + math.cos(a) * c.rx * d
		local z = c.z + math.sin(a) * c.rz * d
		local floor = floorAt(x, c.floor + 7, z)
		if floor and math.abs(floor - c.floor) < 6 then
			local length = rng:NextNumber(1.5, 5)
			placeSpike(
				parent,
				templates,
				Vector3.new(x, floor, z),
				false,
				0.9 + length * 0.3,
				length
			)
			mites -= 1
		end
	end
end

-- Spikes along a passage's roof, here and there.
local function spikesAlong(
	parent: Instance,
	templates: { MeshPart },
	list: { Sample },
	every: number
)
	for i = every, #list, every do
		local s = list[i]
		local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
		local o = side * rng:NextNumber(-s.w * 0.5, s.w * 0.5)
		local x, z = s.p.X + o.X, s.p.Z + o.Z
		local ceiling = ceilingAt(x, s.p.Y, z)
		if ceiling and ceiling - s.p.Y > 8 then
			local length = rng:NextNumber(1.5, math.min(4.5, (ceiling - s.p.Y) * 0.3))
			placeSpike(
				parent,
				templates,
				Vector3.new(x, ceiling, z),
				true,
				0.6 + length * 0.25,
				length
			)
		end
	end
end

-- Rubble ---------------------------------------------------------------------

local function stoneTemplates(): { MeshPart }
	local found: { [string]: MeshPart } = {}
	for _, d in Workspace:GetDescendants() do
		if d:IsA("MeshPart") and string.match(d.Name, "^Stone_%d_Low$") and not found[d.Name] then
			found[d.Name] = d
		end
	end
	local list = {}
	for _, p in found do
		table.insert(list, p)
	end
	return list
end

local function rubbleAlong(parent: Instance, stones: { MeshPart }, list: { Sample }, every: number)
	if #stones == 0 then
		return
	end
	for i = every, #list, every do
		local s = list[i]
		local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
		local sign = if rng:NextNumber() < 0.5 then -1 else 1
		local mid = s.p + Vector3.new(0, 2, 0)
		local wall = sideDistance(mid, side * sign)
		local at = mid + side * sign * math.max(1, wall - 1.2)
		local floor = floorAt(at.X, at.Y + 2, at.Z)
		if floor then
			for _ = 1, rng:NextInteger(1, 3) do
				local stone = stones[rng:NextInteger(1, #stones)]:Clone()
				local size = rng:NextNumber(0.8, 2.6)
				local base = stone.Size
				local biggest = math.max(base.X, base.Y, base.Z)
				stone.Size = base * (size / biggest)
				stone.Name = "Rubble"
				stone.Anchored = true
				stone.CanCollide = size > 1.8
				stone.CanTouch = false
				stone.Color = rgb(86, 82, 78)
				local jitter = Vector3.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5))
				stone.CFrame = CFrame.new(
					at.X + jitter.X,
					floor + stone.Size.Y * 0.3,
					at.Z + jitter.Z
				) * CFrame.Angles(
					rng:NextNumber(0, 6.28),
					rng:NextNumber(0, 6.28),
					rng:NextNumber(0, 6.28)
				)
				stone.Parent = parent
			end
		end
	end
end

-- Crystals: a faint cold glow deeper in -------------------------------------

local function crystals(parent: Instance, at: Vector3, normal: Vector3)
	local model = Instance.new("Model")
	model.Name = "Crystals"
	local base = CFrame.lookAt(at, at + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	for _ = 1, rng:NextInteger(4, 7) do
		local length = rng:NextNumber(0.8, 2.6)
		local w = rng:NextNumber(0.25, 0.55)
		part(model, {
			Name = "Crystal",
			Size = Vector3.new(w, length, w),
			CFrame = base
				* CFrame.new(rng:NextNumber(-0.7, 0.7), 0, rng:NextNumber(-0.7, 0.7))
				* CFrame.Angles(
					rng:NextNumber(-0.6, 0.6),
					rng:NextNumber(0, 3.14),
					rng:NextNumber(-0.6, 0.6)
				)
				* CFrame.new(0, length / 2 - 0.2, 0),
			Material = Enum.Material.Glass,
			Color = CRYSTAL,
			Transparency = 0.15,
			Reflectance = 0.1,
			CanCollide = false,
			CastShadow = false,
		})
	end
	local glow = part(model, {
		Name = "GlowSource",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = base * CFrame.new(0, 1, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Color = CRYSTAL_LIGHT
	light.Range = 11
	light.Brightness = 0.45
	light.Shadows = false
	light.Parent = glow
	model.Parent = parent
end

-- A spot on a chamber's wall: cast from its middle toward `dir`.
local function wallSpot(c: Chamber, dir: Vector3, up: number): (Vector3?, Vector3?)
	local origin = Vector3.new(c.x, (floorAt(c.x, c.floor + 7, c.z) or c.floor) + up, c.z)
	local hit = castTerrain(origin, dir.Unit * 60)
	if hit then
		return hit.Position, hit.Normal
	end
	return nil, nil
end

-- Iron veins -----------------------------------------------------------------

local function ironTemplate(): Model
	local backup = ServerStorage:WaitForChild("MineCaveBackup")
	local source = backup:FindFirstChild("OreNode_01")
	assert(source and source:IsA("Model"), "MineCaveBackup.OreNode_01 is missing")
	return source
end

local function placeVeins(parent: Instance)
	local template = ironTemplate()
	for i, vein in C.VEINS do
		local c = chamberNamed(vein.chamber)
		local dir = vein.dir.Unit
		local spot = wallSpot(c, dir, 2.5)
		if spot == nil then
			warn("[MineCave] no wall for vein " .. i)
			continue
		end
		-- stand it on the floor, pushed a little into the wall
		local at = spot - dir * 2.2
		local floor = floorAt(at.X, at.Y + 4, at.Z) or c.floor
		local model = template:Clone()
		model.Name = string.format("IronVein_%02d", i)
		for _, key in { "Pad", "PadSize", "Lot", "Placement", "RestoreTags" } do
			model:SetAttribute(key, nil)
		end
		model:SetAttribute("NodeType", "IronRock")
		model:SetAttribute("Cave", vein.chamber)
		local facing =
			CFrame.lookAt(Vector3.new(at.X, floor, at.Z), Vector3.new(at.X, floor, at.Z) - dir)
		model:PivotTo(facing * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0))
		-- the pivot is the rock's foot (as on the quarry pads)
		local cframe, size = model:GetBoundingBox()
		local bottom = cframe.Position.Y - size.Y / 2
		model:PivotTo(model:GetPivot() + Vector3.new(0, floor - bottom - 0.6, 0))
		model.Parent = parent
		CollectionService:AddTag(model, "GatherNode")
	end
end

-- Zones for the client (cave ambience, reverb) -------------------------------

local function zones(parent: Instance)
	-- a Model kept on every client (streaming would drop far-off empty parts)
	local folder = Instance.new("Model")
	folder.Name = "Zones"
	folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local function box(name: string, centre: Vector3, size: Vector3)
		part(folder, {
			Name = name,
			Size = size,
			CFrame = CFrame.new(centre),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
	end
	-- the whole system, in a few boxes (from just inside the portal)
	box("Front", Vector3.new(30, 40, -652.5), Vector3.new(130, 50, 85))
	box("Middle", Vector3.new(60, 35, -730), Vector3.new(330, 70, 70))
	box("Back", Vector3.new(30, 20, -775), Vector3.new(220, 50, 30))
	box("Seep", Vector3.new(172, 35, -688), Vector3.new(60, 30, 50))
	for _, z in folder:GetChildren() do
		CollectionService:AddTag(z, "CaveZone")
	end
	folder.Parent = parent
end

-- Build ------------------------------------------------------------------------

function C.build()
	rng = Random.new(SEED)
	local old = Workspace:FindFirstChild("MineCave")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "MineCave"

	fillOldTunnel()
	task.wait()
	for _, c in C.CHAMBERS do
		carveChamber(c)
	end
	for _, passage in C.PASSAGES do
		carvePassage(passage)
	end
	raisePillars()
	fillWater()
	task.wait()

	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = root
	local spikes = Instance.new("Folder")
	spikes.Name = "Spikes"
	spikes.Parent = root
	local templates = spikeTemplates()
	local stones = stoneTemplates()

	for _, passage in C.PASSAGES do
		local list = samples(passage.points, 2)
		if passage.timbered then
			-- a timber set every ~10 studs past the portal, every other one lit
			local count = 0
			for i = 5, #list - 2, 5 do
				count += 1
				timberSet(props, list[i], count % 2 == 1, if count % 4 == 1 then -1 else 1)
			end
			rails(props, list)
		end
		if #templates > 0 then
			spikesAlong(spikes, templates, list, if passage.timbered then 9 else 6)
		end
		rubbleAlong(props, stones, list, if passage.timbered then 7 else 5)
		task.wait()
	end
	if #templates > 0 then
		for _, c in C.CHAMBERS do
			local big = c.rx * c.rz > 600
			spikesIn(spikes, templates, c, if big then 22 else 6, if big then 10 else 3)
		end
	end

	-- lanterns the miners left deeper in (fewer, the further you go)
	local function postLamp(x: number, z: number, near: number)
		local floor = floorAt(x, near + 6, z)
		if floor == nil then
			return
		end
		local model = Instance.new("Model")
		model.Name = "LampPost"
		part(model, {
			Name = "Post",
			Size = Vector3.new(0.7, 7, 0.7),
			CFrame = CFrame.new(x, floor + 3.2, z)
				* CFrame.Angles(rng:NextNumber(-0.04, 0.04), 0, rng:NextNumber(-0.04, 0.04)),
			Material = Enum.Material.Wood,
			Color = TIMBER,
		})
		part(model, {
			Name = "Arm",
			Size = Vector3.new(1.8, 0.4, 0.4),
			CFrame = CFrame.new(x + 0.7, floor + 6.4, z),
			Material = Enum.Material.Wood,
			Color = TIMBER_DARK,
		})
		lantern(model, CFrame.new(x + 1.3, floor + 6.2, z), 0.5, true)
		model.Parent = props
	end
	postLamp(56, -708, 21) -- where the adit opens into the Hollow
	postLamp(74, -716, 20)
	postLamp(38, -664, 24) -- the Narrows' mouth
	postLamp(104, -722, 22) -- the Upper Drift's foot
	postLamp(48, -742, 20) -- the top of the Deep Run
	postLamp(-36, -766, 5) -- the Deep Grotto's shore
	postLamp(40, -736, 25) -- up on the Hollow's west ledge
	postLamp(80, -748, 20) -- the Hollow's north side
	postLamp(22, -768, 10) -- halfway down the Deep Run
	postLamp(-56, -727, 28.5) -- the West Pocket's mouth
	postLamp(184, -738, 40) -- the High Pocket's mouth
	postLamp(174, -684, 29.5) -- the Seep
	postLamp(96, -760, 9) -- the Echo Pocket's mouth
	postLamp(-2, -668, 25.6) -- the Narrows, where the Crawl turns off

	-- cold crystal glints in the dark parts
	local glints: { { chamber: string, dir: Vector3, up: number } } = {
		{ chamber = "GreatHollow", dir = Vector3.new(-0.2, 0.9, -1), up = 14 },
		{ chamber = "GreatHollow", dir = Vector3.new(1, 0.6, 0.3), up = 12 },
		{ chamber = "DeepGrotto", dir = Vector3.new(-0.6, 0.3, -1), up = 4 },
		{ chamber = "DeepGrotto", dir = Vector3.new(0.3, 0.8, 1), up = 6 },
		{ chamber = "EchoPocket", dir = Vector3.new(0.4, 0.5, -1), up = 3 },
		{ chamber = "WestPocket", dir = Vector3.new(0.3, 0.6, 1), up = 3 },
		{ chamber = "HighPocket", dir = Vector3.new(-1, 0.5, 0.2), up = 3 },
	}
	for _, spec in glints do
		local c = chamberNamed(spec.chamber)
		local spot, normal = wallSpot(c, spec.dir, spec.up)
		if spot and normal then
			crystals(props, spot, normal)
		end
	end

	-- a soft fill in each chamber, so the dark parts still read (no shadows)
	for _, c in C.CHAMBERS do
		local deep = c.floor < 15
		local fill = part(props, {
			Name = "FillLight",
			Size = Vector3.new(0.2, 0.2, 0.2),
			CFrame = CFrame.new(c.x, c.floor + c.h * 0.55, c.z),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
		local light = Instance.new("PointLight")
		light.Range = math.min(60, math.max(c.rx, c.rz) * 1.5)
		light.Brightness = if deep then 0.35 else 0.3
		light.Color = if deep then rgb(150, 172, 196) else rgb(255, 214, 172)
		light.Shadows = false
		light.Parent = fill
	end

	local veins = Instance.new("Folder")
	veins.Name = "IronVeins"
	veins.Parent = root
	placeVeins(veins)
	zones(root)
	root.Parent = Workspace
	return root
end

function C.restoreTerrain()
	local backup = ServerStorage:WaitForChild("MineCaveBackup")
	local region = backup:FindFirstChild("TerrainBefore")
	assert(region and region:IsA("TerrainRegion"), "no terrain backup")
	local corner = region:GetAttribute("Corner") :: Vector3
	Terrain:PasteRegion(region, Vector3int16.new(corner.X, corner.Y, corner.Z), true)
end

return C
