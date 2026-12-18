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
-- into the mountain). A few big open halls joined by wide, nearly straight
-- ways (Joseph wants room to move and look around in third person, not
-- long tight tunnels):
--   Adit         a short, straight timbered tunnel with lanterns and rails
--   Great Hollow the main cavern (x 60 z -706, ~130 by 100 studs, ~50 high):
--                the rails run on to a cart in the middle; rock pillars, a
--                raised shelf along the west side, a pool with a boardwalk in
--                the north-east corner
--   West Gate    a wide way west to the West Hall (x -96), a ledge along
--                its north wall
--   East Ramp    a broad slope up to the East Hall (x 196), the highest, with
--                a seep pool
-- Iron only grows here now, as six veins, two to a hall.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local C = {}

local Terrain = Workspace.Terrain
local AIR = Enum.Material.Air
local WALL = Enum.Material.Slate
local FLOOR = Enum.Material.Ground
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
		-- the main cavern: the adit and its rails come in at the south, a
		-- raised shelf runs along the west side, a long pool (with a boardwalk
		-- over it) lies along the north wall
		name = "GreatHollow",
		x = 60,
		z = -706,
		floor = 20,
		rx = 66,
		rz = 50,
		h = 40,
		floorAt = function(x: number, z: number): number
			local shelf = 6 * (1 - smoothstep(2, 13, x))
			local d = math.sqrt(((x - 64) / 2) ^ 2 + (z + 739) ^ 2)
			local pool = -6 * (1 - smoothstep(4, 8, d))
			return shelf + pool
		end,
	},
	{
		-- west through a wide gate, a little higher, with a ledge along its
		-- north wall
		name = "WestHall",
		x = -96,
		z = -716,
		floor = 27,
		rx = 44,
		rz = 40,
		h = 30,
		floorAt = function(_x: number, z: number): number
			return 4 * smoothstep(737, 747, -z)
		end,
	},
	{
		-- east up a broad ramp: the highest hall, with a seep pool
		name = "EastHall",
		x = 196,
		z = -714,
		floor = 34,
		rx = 44,
		rz = 38,
		h = 30,
		floorAt = function(x: number, z: number): number
			local d = math.sqrt((x - 214) ^ 2 + (z + 694) ^ 2)
			return -6 * (1 - smoothstep(4, 8, d))
		end,
	},
} :: { Chamber }

C.PASSAGES = {
	{
		-- straight in from the portal; it widens as it meets the cavern and
		-- its rails run on to the middle
		name = "Adit",
		timbered = true,
		points = {
			P(60, -603, 24.3, 9, 14),
			P(60, -614, 24.2, 9.5, 15),
			P(60, -626, 23.6, 10, 16),
			P(61, -640, 22.6, 11, 18),
			P(62, -656, 21.4, 12, 20),
			P(62, -672, 20.6, 12, 22),
			P(62, -688, 20.3, 12, 22),
		},
	},
	{
		name = "WestGate",
		points = {
			P(4, -706, 26, 12, 20),
			P(-18, -709, 26.3, 12.5, 21),
			P(-40, -712, 26.7, 12, 20),
			P(-58, -714, 27, 12, 20),
		},
	},
	{
		name = "EastRamp",
		points = {
			P(114, -704, 20.4, 14, 22),
			P(132, -707, 24, 14, 22),
			P(150, -710, 29.5, 14, 22),
			P(168, -713, 33.8, 14, 22),
		},
	},
} :: { Passage }

-- Rock pillars, floor to roof. `floor`: about where the floor is there.
C.PILLARS = {
	{ x = 22, z = -684, r = 5.5, floor = 23 },
	{ x = 106, z = -688, r = 6, floor = 20 },
	{ x = 30, z = -734, r = 5, floor = 24 },
	{ x = 86, z = -722, r = 3.5, floor = 20 },
	{ x = -112, z = -700, r = 5, floor = 27 },
	{ x = -74, z = -736, r = 4, floor = 28 },
	{ x = 212, z = -732, r = 5, floor = 34 },
}

-- Rock outcrops on the floors (radius, height).
C.BOULDERS = {
	{ x = 32, z = -662, r = 6, h = 4, floor = 21 },
	{ x = 90, z = -660, r = 5, h = 3.5, floor = 20 },
	{ x = 114, z = -676, r = 5, h = 4.5, floor = 20 },
	{ x = 94, z = -742, r = 5, h = 3.5, floor = 20 },
	{ x = -122, z = -690, r = 6, h = 4.5, floor = 27 },
	{ x = -92, z = -728, r = 5, h = 3, floor = 27 },
	{ x = -58, z = -690, r = 4, h = 3, floor = 27 },
	{ x = 230, z = -706, r = 6, h = 4.5, floor = 34 },
	{ x = 176, z = -738, r = 5, h = 3.5, floor = 34 },
	{ x = 196, z = -688, r = 4, h = 3, floor = 34 },
}

-- Iron veins: a chamber, and the way from its middle to the wall the vein
-- sits in. Two to a hall, far apart.
C.VEINS = {
	{ chamber = "GreatHollow", dir = Vector3.new(-0.55, 0, -1) },
	{ chamber = "GreatHollow", dir = Vector3.new(1, 0, 0.75) },
	{ chamber = "WestHall", dir = Vector3.new(-1, 0, 0.25) },
	{ chamber = "WestHall", dir = Vector3.new(0.35, 0, 1) },
	{ chamber = "EastHall", dir = Vector3.new(1, 0, -0.3) },
	{ chamber = "EastHall", dir = Vector3.new(-0.2, 0, -1) },
}

C.WATER = {
	{ name = "HollowPool", x = 64, z = -739, rx = 17, rz = 9, level = 20 },
	{ name = "Seep", x = 214, z = -694, rx = 10, rz = 10, level = 32 },
}

-- Lines kept free of stalagmites and loose rock: the boardwalk, and the
-- rails where they run out into the Great Hollow (x1, z1, x2, z2, radius).
C.KEEP_CLEAR = {
	{ 44, -739, 86, -739, 4 },
	{ 60, -640, 62, -694, 5 },
}

-- Lamp posts along the ways through each hall (x, z, floor hint).
C.LAMPS = {
	-- the Great Hollow
	{ 48, -662, 21 }, -- either side of the adit's mouth
	{ 76, -664, 21 },
	{ 54, -694, 20 }, -- by the cart
	{ 90, -706, 20 },
	{ 12, -700, 26 }, -- up on the shelf
	{ 10, -728, 26 },
	{ 40, -716, 20 }, -- the foot of the shelf
	{ 42, -746, 21 }, -- either end of the boardwalk
	{ 88, -745, 20 },
	{ 96, -672, 21 },
	-- the West Gate and the West Hall
	{ -20, -700, 26 },
	{ -50, -722, 27 },
	{ -80, -702, 27 },
	{ -118, -722, 27 },
	{ -96, -746, 31 }, -- on the ledge
	-- the East Ramp and the East Hall
	{ 128, -698, 22 },
	{ 152, -718, 30 },
	{ 178, -702, 34 },
	{ 206, -704, 34 }, -- by the seep
	{ 222, -728, 34 },
}

-- Where the miners left crates and barrels (x, z, floor hint).
C.STORES = {
	{ 80, -680, 20 }, -- past the cart
	{ 6, -690, 26 }, -- up on the shelf
	{ -70, -698, 27 },
	{ 180, -728, 34 },
	{ 124, -722, 20 }, -- the foot of the ramp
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

-- False on the water (with a margin), near a C.KEEP_CLEAR line, or by a
-- lamp post or a pile of stores.
local function clearOfWays(x: number, z: number): boolean
	for _, pool in C.WATER do
		if ((x - pool.x) / (pool.rx + 3)) ^ 2 + ((z - pool.z) / (pool.rz + 3)) ^ 2 <= 1 then
			return false
		end
	end
	for _, line in C.KEEP_CLEAR do
		local ax, az, bx, bz, r = line[1], line[2], line[3], line[4], line[5]
		local dx, dz = bx - ax, bz - az
		local t = math.clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
		if (x - (ax + dx * t)) ^ 2 + (z - (az + dz * t)) ^ 2 < r * r then
			return false
		end
	end
	for _, spot in C.LAMPS do
		if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 < 16 then
			return false
		end
	end
	for _, spot in C.STORES do
		if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 < 36 then
			return false
		end
	end
	return true
end

-- Rock pillars from floor to roof, flared at both ends.
local function raisePillars()
	for _, pillar in C.PILLARS do
		local floor = floorAt(pillar.x, pillar.floor + 7, pillar.z) or pillar.floor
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

-- Rock outcrops on the floors: low lumpy mounds to walk round or climb.
local function raiseBoulders()
	for i, b in C.BOULDERS do
		local floor = floorAt(b.x, b.floor + 7, b.z) or b.floor
		local region = Region3.new(
			Vector3.new(b.x - b.r * 1.6, floor - 6, b.z - b.r * 1.6),
			Vector3.new(b.x + b.r * 1.6, floor + b.h * 1.5 + 4, b.z + b.r * 1.6)
		):ExpandToGrid(4)
		local materials, occupancies = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local corner = region.CFrame.Position - region.Size / 2
		for ix = 1, size.X do
			for iy = 1, size.Y do
				for iz = 1, size.Z do
					local p = corner + Vector3.new(ix - 0.5, iy - 0.5, iz - 0.5) * 4
					local e = ((p.X - b.x) / b.r) ^ 2
						+ ((p.Z - b.z) / b.r) ^ 2
						+ (math.max(0, p.Y - floor) / b.h) ^ 2
					e += noise(p.X, p.Y, p.Z, 4, 60 + i) * 0.35
					local solid = math.clamp((1 - e) * 2.5, 0, 1)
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
	-- the bigger the hall, the bigger its hanging rock
	local grow = math.clamp(c.h / 22, 1, 1.8)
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
			local length = math.min(rng:NextNumber(3, 9) * grow, clear * 0.3)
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
		if floor and math.abs(floor - c.floor) < 6 and clearOfWays(x, z) then
			local length = rng:NextNumber(1.5, 5) * grow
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
		if floor and clearOfWays(at.X, at.Z) then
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
	local hit = castTerrain(origin, dir.Unit * 140)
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
	local function box(name: string, min: Vector3, max: Vector3)
		part(folder, {
			Name = name,
			Size = max - min,
			CFrame = CFrame.new((min + max) / 2),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
	end
	-- a box round each hall, and one along each way between them (the
	-- adit's from just inside the portal)
	for _, c in C.CHAMBERS do
		local reach = Vector3.new(c.rx * 1.3, 0, c.rz * 1.3)
		box(
			c.name,
			Vector3.new(c.x, c.floor - 12, c.z) - reach,
			Vector3.new(c.x, c.floor + c.h * 1.6, c.z) + reach
		)
	end
	for _, passage in C.PASSAGES do
		local min = Vector3.new(math.huge, math.huge, math.huge)
		local max = -min
		for _, p in passage.points do
			local reach = Vector3.new(p.w * 1.3, 0, p.w * 1.3)
			min = min:Min(Vector3.new(p.x, p.floor - 6, p.z) - reach)
			max = max:Max(Vector3.new(p.x, p.floor + p.h * 1.6, p.z) + reach)
		end
		if passage.name == "Adit" then
			max = Vector3.new(max.X, max.Y, math.min(max.Z, -606))
		end
		box(passage.name, min, max)
	end
	for _, z in folder:GetChildren() do
		CollectionService:AddTag(z, "CaveZone")
	end
	folder.Parent = parent
end

-- Props -----------------------------------------------------------------------

-- A boardwalk on posts across the pool, from `a` to `b` (deck height from
-- the floor at the ends).
local function boardwalk(parent: Instance, a: Vector3, b: Vector3, width: number)
	local model = Instance.new("Model")
	model.Name = "Boardwalk"
	local floorA = floorAt(a.X, a.Y + 6, a.Z) or a.Y
	local floorB = floorAt(b.X, b.Y + 6, b.Z) or b.Y
	local deck = math.max(floorA, floorB) + 0.9
	local flatA, flatB = Vector3.new(a.X, deck, a.Z), Vector3.new(b.X, deck, b.Z)
	local length = (flatB - flatA).Magnitude
	local along = CFrame.lookAt(flatA, flatB)
	local plank = 1.25
	for i = 0, math.floor(length / plank) do
		local here = along * CFrame.new(rng:NextNumber(-0.1, 0.1), 0, -(i * plank + plank / 2))
		part(model, {
			Name = "Plank",
			Size = Vector3.new(width + rng:NextNumber(-0.2, 0.2), 0.35, plank - 0.12),
			CFrame = here * CFrame.Angles(0, rng:NextNumber(-0.02, 0.02), 0),
			Material = Enum.Material.WoodPlanks,
			Color = if rng:NextNumber() < 0.3 then TIMBER_DARK else TIMBER,
		})
	end
	for _, side in { -1, 1 } do
		part(model, {
			Name = "Stringer",
			Size = Vector3.new(0.5, 0.6, length),
			CFrame = along * CFrame.new(side * (width / 2 - 0.4), -0.45, -length / 2),
			Material = Enum.Material.Wood,
			Color = TIMBER_DARK,
		})
	end
	-- posts down to the pool bed, every few studs
	for i = 0, math.floor(length / 5) do
		for _, side in { -1, 1 } do
			local top = (along * CFrame.new(
				side * (width / 2 - 0.4),
				-0.6,
				-math.min(i * 5 + 1, length - 1)
			)).Position
			local bed = floorAt(top.X, top.Y, top.Z) or (top.Y - 6)
			local tall = top.Y - bed + 1
			part(model, {
				Name = "Post",
				Size = Vector3.new(0.8, tall, 0.8),
				CFrame = CFrame.new(top.X, top.Y - tall / 2, top.Z),
				Material = Enum.Material.Wood,
				Color = TIMBER,
			})
		end
	end
	model.Parent = parent
end

-- An old ore cart standing at the end of the rails, and the stop behind it.
local function railEnd(parent: Instance, s: Sample)
	local model = Instance.new("Model")
	model.Name = "OreCart"
	local y = (floorAt(s.p.X, s.p.Y + 3, s.p.Z) or s.p.Y) + 0.25
	local at = CFrame.lookAt(Vector3.new(s.p.X, y, s.p.Z), Vector3.new(s.p.X, y, s.p.Z) + s.dir)
	local cart = at * CFrame.new(0, 0, 3)
	part(model, {
		Name = "Tub",
		Size = Vector3.new(3.4, 2.2, 4.6),
		CFrame = cart * CFrame.new(0, 2.05, 0),
		Material = Enum.Material.WoodPlanks,
		Color = TIMBER_DARK,
	})
	for _, x in { -1.75, 1.75 } do
		part(model, {
			Name = "Band",
			Size = Vector3.new(0.12, 2.3, 4.7),
			CFrame = cart * CFrame.new(x, 2.05, 0),
			Material = Enum.Material.Metal,
			Color = IRON_DARK,
		})
	end
	part(model, {
		Name = "Load",
		Size = Vector3.new(3, 0.6, 4.2),
		CFrame = cart * CFrame.new(0, 3.05, 0),
		Material = Enum.Material.Slate,
		Color = rgb(70, 66, 64),
		CanCollide = false,
	})
	for _, x in { -1.35, 1.35 } do
		for _, z in { -1.4, 1.4 } do
			part(model, {
				Shape = Enum.PartType.Cylinder,
				Name = "Wheel",
				Size = Vector3.new(0.35, 1.3, 1.3),
				CFrame = cart * CFrame.new(x * 1.45, 0.65, z),
				Material = Enum.Material.Metal,
				Color = IRON_DARK,
			})
		end
	end
	-- the stop: two posts and a beam across the rails
	local stop = at * CFrame.new(0, 0, 7)
	for _, x in { -2.4, 2.4 } do
		part(model, {
			Name = "StopPost",
			Size = Vector3.new(0.9, 2.6, 0.9),
			CFrame = stop * CFrame.new(x, 1.1, 0),
			Material = Enum.Material.Wood,
			Color = TIMBER,
		})
	end
	part(model, {
		Name = "StopBeam",
		Size = Vector3.new(6, 0.8, 0.9),
		CFrame = stop * CFrame.new(0, 2.1, 0),
		Material = Enum.Material.Wood,
		Color = TIMBER_DARK,
	})
	model.Parent = parent
end

-- A plank crate, `s` studs a side, its foot at `at`.
local function crate(parent: Instance, at: CFrame, s: number)
	local model = Instance.new("Model")
	model.Name = "Crate"
	local middle = at * CFrame.new(0, s / 2, 0)
	part(model, {
		Name = "Box",
		Size = Vector3.new(s, s, s),
		CFrame = middle,
		Material = Enum.Material.WoodPlanks,
		Color = TIMBER,
	})
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			part(model, {
				Name = "Corner",
				Size = Vector3.new(0.32, s + 0.04, 0.32),
				CFrame = middle * CFrame.new(x * (s / 2 - 0.1), 0, z * (s / 2 - 0.1)),
				Material = Enum.Material.Wood,
				Color = TIMBER_DARK,
				CanCollide = false,
			})
		end
	end
	for _, z in { -1, 1 } do
		part(model, {
			Name = "Slat",
			Size = Vector3.new(s + 0.04, 0.3, 0.4),
			CFrame = middle * CFrame.new(0, s / 2 - 0.1, z * s * 0.25),
			Material = Enum.Material.Wood,
			Color = TIMBER_DARK,
			CanCollide = false,
		})
	end
	model.Parent = parent
end

-- A banded barrel, `h` studs tall, its foot at `at`.
local function barrel(parent: Instance, at: CFrame, h: number)
	local model = Instance.new("Model")
	model.Name = "Barrel"
	local d = h * 0.72
	local upright = at * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	part(model, {
		Name = "Body",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, d, d),
		CFrame = upright,
		Material = Enum.Material.WoodPlanks,
		Color = TIMBER,
	})
	for _, y in { -0.3, 0.3 } do
		part(model, {
			Name = "Band",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.22, d + 0.08, d + 0.08),
			CFrame = upright * CFrame.new(y * h, 0, 0),
			Material = Enum.Material.Metal,
			Color = IRON_DARK,
			CanCollide = false,
		})
	end
	model.Parent = parent
end

-- A few crates and barrels by a wall, some crates stacked.
local function stores(parent: Instance, x: number, z: number, near: number)
	local model = Instance.new("Model")
	model.Name = "Stores"
	for _ = 1, rng:NextInteger(3, 5) do
		local px = x + rng:NextNumber(-3, 3)
		local pz = z + rng:NextNumber(-3, 3)
		local floor = floorAt(px, near + 6, pz)
		if floor == nil then
			continue
		end
		local at = CFrame.new(px, floor - 0.1, pz)
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		if rng:NextNumber() < 0.35 then
			barrel(model, at, rng:NextNumber(2.8, 3.3))
		else
			local s = rng:NextNumber(2.4, 3.2)
			crate(model, at, s)
			if rng:NextNumber() < 0.35 then
				crate(
					model,
					at * CFrame.new(0, s, 0) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
					s * 0.8
				)
			end
		end
	end
	model.Parent = parent
end

-- Loose rock along a hall's walls.
local function rubbleIn(parent: Instance, stones: { MeshPart }, c: Chamber, count: number)
	if #stones == 0 then
		return
	end
	for _ = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local origin = Vector3.new(c.x, (floorAt(c.x, c.floor + 7, c.z) or c.floor) + 2, c.z)
		local wall = sideDistance(origin, dir)
		local hit = castTerrain(origin, dir * 140)
		local reach = if hit then (hit.Position - origin).Magnitude else wall
		local at = origin + dir * math.max(2, reach - rng:NextNumber(1.5, 4))
		local floor = floorAt(at.X, at.Y + 3, at.Z)
		if floor == nil or not clearOfWays(at.X, at.Z) then
			continue
		end
		for _ = 1, rng:NextInteger(2, 4) do
			local stone = stones[rng:NextInteger(1, #stones)]:Clone()
			local size = rng:NextNumber(1, 3.6)
			local base = stone.Size
			stone.Size = base * (size / math.max(base.X, base.Y, base.Z))
			stone.Name = "Rubble"
			stone.Anchored = true
			stone.CanCollide = size > 1.8
			stone.CanTouch = false
			stone.Color = rgb(86, 82, 78)
			local jitter = Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
			stone.CFrame = CFrame.new(at.X + jitter.X, floor + stone.Size.Y * 0.3, at.Z + jitter.Z)
				* CFrame.Angles(
					rng:NextNumber(0, 6.28),
					rng:NextNumber(0, 6.28),
					rng:NextNumber(0, 6.28)
				)
			stone.Parent = parent
		end
	end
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
	raiseBoulders()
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
			-- a timber set every ~10 studs while there are walls to hold up,
			-- every other one lit; the rails run on to the end
			local count = 0
			for i = 5, #list - 2, 5 do
				local s = list[i]
				local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
				local mid = s.p + Vector3.new(0, 4, 0)
				if sideDistance(mid, side) < 16 and sideDistance(mid, -side) < 16 then
					count += 1
					timberSet(props, s, count % 2 == 1, if count % 4 == 1 then -1 else 1)
				end
			end
			rails(props, list)
			railEnd(props, list[#list])
		end
		if #templates > 0 then
			spikesAlong(spikes, templates, list, if passage.timbered then 9 else 6)
		end
		rubbleAlong(props, stones, list, if passage.timbered then 7 else 5)
		task.wait()
	end
	if #templates > 0 then
		for _, c in C.CHAMBERS do
			local area = c.rx * c.rz
			spikesIn(
				spikes,
				templates,
				c,
				math.clamp(math.floor(area / 110), 6, 32),
				math.clamp(math.floor(area / 260), 3, 14)
			)
			rubbleIn(props, stones, c, math.clamp(math.floor(area / 180), 5, 20))
		end
	end

	-- lanterns on posts along the ways through each hall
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
	for _, spot in C.LAMPS do
		postLamp(spot[1], spot[2], spot[3])
	end

	-- crates and barrels left by the miners
	for _, spot in C.STORES do
		stores(props, spot[1], spot[2], spot[3])
	end

	-- the boardwalk over the pool
	boardwalk(props, Vector3.new(44, 20, -739), Vector3.new(86, 20, -739), 4.5)

	-- cold crystal glints in the dark parts
	local glints: { { chamber: string, dir: Vector3, up: number } } = {
		{ chamber = "GreatHollow", dir = Vector3.new(-0.2, 0.9, -1), up = 14 },
		{ chamber = "GreatHollow", dir = Vector3.new(1, 0.6, -0.3), up = 12 },
		{ chamber = "GreatHollow", dir = Vector3.new(0.6, 0.15, -1), up = 3 },
		{ chamber = "WestHall", dir = Vector3.new(0.3, 0.6, 1), up = 3 },
		{ chamber = "WestHall", dir = Vector3.new(-1, 0.4, -0.6), up = 6 },
		{ chamber = "EastHall", dir = Vector3.new(-0.4, 0.5, 1), up = 3 },
		{ chamber = "EastHall", dir = Vector3.new(0.7, 0.7, -0.8), up = 8 },
	}
	for _, spec in glints do
		local c = chamberNamed(spec.chamber)
		local spot, normal = wallSpot(c, spec.dir, spec.up)
		if spot and normal then
			crystals(props, spot, normal)
		end
	end

	-- a soft fill spread over each hall, so the dark parts still read (no
	-- shadows)
	for _, c in C.CHAMBERS do
		local spots = { Vector3.new(0, 0, 0) }
		for k = 0, 3 do
			local a = k * math.pi / 2 + math.pi / 4
			table.insert(
				spots,
				Vector3.new(math.cos(a) * c.rx * 0.55, 0, math.sin(a) * c.rz * 0.55)
			)
		end
		for _, offset in spots do
			local fill = part(props, {
				Name = "FillLight",
				Size = Vector3.new(0.2, 0.2, 0.2),
				CFrame = CFrame.new(c.x + offset.X, c.floor + c.h * 0.5, c.z + offset.Z),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			})
			local light = Instance.new("PointLight")
			light.Range = 50
			light.Brightness = 0.28
			light.Color = rgb(255, 214, 172)
			light.Shadows = false
			light.Parent = fill
		end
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
