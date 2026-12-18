--!strict
-- MineCave: the cave system behind the mine entrance, carved into the
-- mountain north of the quarry. It lives in SEKAI as
-- ServerStorage.ItemKit.MineCave (this file is the master copy; it isn't
-- synced by Rojo).
--
--   local C = require(game.ServerStorage.ItemKit.MineCave)
--   C.build()        -- carves the terrain and builds everything in
--                    -- Workspace.MineCave (rerun it after the terrain is
--                    -- regenerated; it clears its own folder first)
--   C.redress()      -- rebuilds only the stylized dressing (rock shapes,
--                    -- stalactites, plants, timber, the light shaft)
--   C.restoreTerrain() -- puts back the mountain from before the cave
--                    -- (ServerStorage.MineCaveBackup.TerrainBefore)
--
-- Layout (top view, the mouth at the mine portal, x 60 z -600, going north
-- into the mountain). A few big open halls joined by wide, nearly straight
-- ways (Joseph wants room to move and look around in third person, not
-- long tight tunnels):
--   Adit         a short, straight timbered tunnel with lanterns and rails
--   Great Hollow the main cavern (x 60 z -706, ~130 by 100 studs, ~50 high):
--                the rails run on to a cart; rock pillars, a raised shelf
--                along the west side, and a ring river round a raised island
--                under a crack of daylight, with three wide bridges over it
--   West Gate    a wide way west to the West Hall (x -96), a ledge along
--                its north wall
--   East Ramp    a broad slope up to the East Hall (x 196), the highest, with
--                a seep pool
-- Iron only grows here now, as six veins, two to a hall.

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

-- The ring river in the Great Hollow: its middle, the floor round it, the
-- island's radius, the river's outer edge, and how high the island stands.
local RING = { x = 60, z = -720, floor = 20, island = 10, outer = 22, rise = 6 }
C.RING = RING

C.CHAMBERS = {
	{
		-- the main cavern: the adit and its rails come in at the south, a
		-- raised shelf runs along the west side, and a river runs in a ring
		-- round a raised island in the middle
		name = "GreatHollow",
		x = 60,
		z = -706,
		floor = 20,
		rx = 66,
		rz = 50,
		h = 40,
		floorAt = function(x: number, z: number): number
			local shelf = 6 * (1 - smoothstep(2, 13, x))
			local d = math.sqrt((x - RING.x) ^ 2 + (z - RING.z) ^ 2)
			local island = RING.rise * (1 - smoothstep(RING.island - 3, RING.island + 0.5, d))
			local river = -6
				* smoothstep(RING.island, RING.island + 2.5, d)
				* (1 - smoothstep(RING.outer - 3, RING.outer, d))
			return shelf + island + river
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
	{ x = 90, z = -738, r = 3.5, floor = 20 },
	{ x = -112, z = -700, r = 5, floor = 27 },
	{ x = -74, z = -736, r = 4, floor = 28 },
	{ x = 212, z = -732, r = 5, floor = 34 },
}

-- Rock outcrops on the floors (radius, height).
C.BOULDERS = {
	{ x = 32, z = -662, r = 6, h = 4, floor = 21 },
	{ x = 90, z = -660, r = 5, h = 3.5, floor = 20 },
	{ x = 114, z = -676, r = 5, h = 4.5, floor = 20 },
	{ x = -122, z = -690, r = 6, h = 4.5, floor = 27 },
	{ x = -92, z = -728, r = 5, h = 3, floor = 27 },
	{ x = -58, z = -690, r = 4, h = 3, floor = 27 },
	{ x = 230, z = -706, r = 6, h = 4.5, floor = 34 },
	{ x = 176, z = -738, r = 5, h = 3.5, floor = 34 },
	{ x = 196, z = -688, r = 4, h = 3, floor = 34 },
}

-- Iron veins: a chamber, and the way from its middle to the wall the vein
-- sits in. Two to a hall, far apart. `from`: where to look from instead of
-- the middle (the Great Hollow's middle is in the river).
C.VEINS = {
	{ chamber = "GreatHollow", dir = Vector3.new(-0.55, 0, -1), from = Vector3.new(43, 0, -738) },
	{ chamber = "GreatHollow", dir = Vector3.new(1, 0, 0.75), from = Vector3.new(70, 0, -699) },
	{ chamber = "WestHall", dir = Vector3.new(-1, 0, 0.25) },
	{ chamber = "WestHall", dir = Vector3.new(0.35, 0, 1) },
	{ chamber = "EastHall", dir = Vector3.new(1, 0, -0.3) },
	{ chamber = "EastHall", dir = Vector3.new(-0.2, 0, -1) },
} :: { { chamber: string, dir: Vector3, from: Vector3? } }

C.WATER = {
	{
		name = "HollowRiver",
		x = RING.x,
		z = RING.z,
		rx = RING.outer + 1,
		rz = RING.outer + 1,
		level = 19,
	},
	{ name = "Seep", x = 214, z = -694, rx = 10, rz = 10, level = 32 },
}

-- The bridges over the ring river: the way from the island out to each
-- bank (x, z). One toward the cart, one to the shelf, one to the ramp.
C.BRIDGES = {
	{ dir = { 0.05, 1 } },
	{ dir = { -0.97, 0.24 } },
	{ dir = { 0.97, 0.26 } },
}

-- Lines kept free of rock and plants (x1, z1, x2, z2, radius): the rails
-- where they run out into the Great Hollow. The bridges are kept clear too
-- (see clearOfWays).
C.KEEP_CLEAR = {
	{ 60, -640, 62, -694, 5 },
}

-- Lamp posts along the ways through each hall (x, z, floor hint).
C.LAMPS = {
	-- the Great Hollow
	{ 48, -662, 21 }, -- either side of the adit's mouth
	{ 76, -664, 21 },
	{ 54, -694, 20 }, -- by the cart
	{ 12, -700, 26 }, -- up on the shelf
	{ 10, -728, 26 },
	{ 42, -746, 21 }, -- beyond the river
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

-- Moss patches besides the ones round the pillars, the island and the
-- river banks (x, z, radius, floor hint).
C.MOSS = {
	{ 214, -694, 13, 32 }, -- round the seep
	{ 64, -746, 8, 20 }, -- beyond the river
	{ 8, -714, 6, 26 }, -- on the shelf
	{ -100, -746, 8, 31 }, -- on the West Hall ledge
	{ -128, -712, 6, 27 },
}

-- Fern patches where there is moss and some light (x, z, floor hint).
C.FERN_PATCHES = {
	{ 56, -747, 20 },
	{ 76, -744, 20 },
	{ 6, -716, 26 },
	{ -104, -746, 31 },
	{ -128, -714, 27 },
	{ 226, -686, 34 },
	{ 204, -684, 34 },
}

-- Signposts where the ways part, an arrow board for each way (x, z).
C.SIGNS = {
	{ x = 8, z = -714, floor = 26, arrows = { { -1, -0.1 }, { 0.42, 0.91 } } }, -- West Hall, the way out
	{ x = 112, z = -716, floor = 20, arrows = { { 1, 0.05 }, { -0.5, 1 } } }, -- East Hall, the way out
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

-- The way across each bridge, from the island to the bank (flat).
local function bridgeWay(b: { dir: { number } }): Vector3
	return Vector3.new(b.dir[1], 0, b.dir[2]).Unit
end

-- A lamp post beside the foot of each bridge, on alternate sides (x, z,
-- floor hint, as C.LAMPS).
local function bridgeLamps(): { { number } }
	local list = {}
	for i, b in C.BRIDGES do
		local dir = bridgeWay(b)
		local side = Vector3.new(-dir.Z, 0, dir.X) * (if i % 2 == 0 then 1 else -1)
		local at = Vector3.new(RING.x, 0, RING.z) + dir * (RING.outer + 3) + side * 7.5
		table.insert(list, { at.X, at.Z, RING.floor })
	end
	return list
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
	for _, b in C.BRIDGES do
		local dir = bridgeWay(b)
		local rel = Vector3.new(x - RING.x, 0, z - RING.z)
		local along = rel:Dot(dir)
		if
			along > RING.island - 3
			and along < RING.outer + 9
			and (rel - dir * along).Magnitude < 5.5
		then
			return false
		end
	end
	for _, list in { C.LAMPS, bridgeLamps() } do
		for _, spot in list do
			if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 < 16 then
				return false
			end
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

-- Water in each pool up to its level: whole cells below it, and the cell the
-- level falls in filled part way, so the surface sits under the banks.
local function fillWater()
	for _, pool in C.WATER do
		local min = Vector3.new(pool.x - pool.rx - 4, pool.level - 10, pool.z - pool.rz - 4)
		local max = Vector3.new(pool.x + pool.rx + 4, pool.level + 2, pool.z + pool.rz + 4)
		local region = Region3.new(min, max):ExpandToGrid(4)
		local materials, occupancies = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local corner = region.CFrame.Position - region.Size / 2
		for ix = 1, size.X do
			for iy = 1, size.Y do
				for iz = 1, size.Z do
					local cellBottom = corner.Y + (iy - 1) * 4
					local wx = corner.X + (ix - 0.5) * 4
					local wz = corner.Z + (iz - 0.5) * 4
					local inside = ((wx - pool.x) / pool.rx) ^ 2 + ((wz - pool.z) / pool.rz) ^ 2
						<= 1
					local fill = math.clamp((pool.level - cellBottom) / 4, 0, 1)
					if inside and fill > 0.05 and materials[ix][iy][iz] == AIR then
						materials[ix][iy][iz] = WATER
						occupancies[ix][iy][iz] = fill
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

-- A spot on a chamber's wall: cast from its middle (or `from`, x and z)
-- toward `dir`.
local function wallSpot(c: Chamber, dir: Vector3, up: number, from: Vector3?): (Vector3?, Vector3?)
	local x, z = if from then from.X else c.x, if from then from.Z else c.z
	local origin = Vector3.new(x, (floorAt(x, c.floor + 7, z) or c.floor) + up, z)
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
		local spot = wallSpot(c, dir, 2.5, vein.from)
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

-- Stylized dressing --------------------------------------------------------------
--
-- Joseph's second pass (Dec 2026): big faceted rock shapes built from parts
-- (so the Slate texture tiles evenly at any size), fewer and bigger
-- stalactites, blocky rock along the walls and round the pillars, moss and
-- plants where there is water or light, a ring river round a raised island
-- under a shaft of light from a crack in the roof, wide bridges, and timber
-- lamp posts, gate frames and signposts. Everything is placed by rule (a
-- steady step along each wall, evenly round the pillars, the island and the
-- river, at the bridge ends), not scattered, so it reads as built on purpose.

local MOSS = Enum.Material.LeafyGrass
local ROCK_TONES = { rgb(74, 73, 78), rgb(84, 82, 86), rgb(66, 66, 72), rgb(92, 89, 90) }
local VINE_STEM = rgb(58, 78, 44)
local SHAFT_LIGHT = rgb(214, 228, 255)
local CRACK_GLOW = rgb(240, 246, 255)
-- a glint for the dust in the light (as on the Forest Shrine's motes)
local MOTE = "rbxasset://textures/particles/sparkles_main.dds"
-- a soft puff (as on the village chimneys) for the light beams
local SOFT = "rbxasset://textures/particles/smoke_main.dds"

-- The stylized plant pack already in the place
-- (ServerStorage.VillageLayoutTools.FloraTemplates.Plants), by mesh id.
local PLANT_IDS: { [string]: string } = {
	Fern = "17750471574",
	FeatherFern = "17750471762",
	Frond = "17750471788",
	Fiddlehead = "17750471601",
	Ivy = "17750471707",
	Cover = "17750471778",
	Reeds = "17750471581",
	Cattails = "17750471761",
	Eelgrass = "17750471658",
	Blades = "17750471629",
	LilyPad = "17750471667",
	Duckweed = "17750471668",
	Lotus = "17750471730",
	Bush = "17750471829",
}

type Plants = { [string]: MeshPart? }

local drng = Random.new(SEED + 77)

local function rockTone(): Color3
	return ROCK_TONES[drng:NextInteger(1, #ROCK_TONES)]
end

-- One rock piece: a Part, WedgePart or CornerWedgePart in Slate.
local function rock(
	parent: Instance,
	class: string,
	cf: CFrame,
	size: Vector3,
	tone: Color3?,
	solid: boolean?
): BasePart
	local p = (Instance.new(class) :: any) :: BasePart
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Material = WALL
	p.Color = tone or rockTone()
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = solid ~= false
	p.CanQuery = solid ~= false
	p.CanTouch = false
	p.Parent = parent
	return p
end

-- A CFrame at `pos` whose +Y points along `up`.
local function uprightAt(pos: Vector3, up: Vector3): CFrame
	-- the axis to turn about: straight up crossed with `up`
	local axis = Vector3.new(up.Z, 0, -up.X)
	if axis.Magnitude < 1e-4 then
		return CFrame.new(pos)
	end
	local angle = math.acos(math.clamp(up.Unit.Y, -1, 1))
	return CFrame.new(pos) * CFrame.fromAxisAngle(axis.Unit, angle)
end

-- A CFrame at `pos` looking along the flat direction `dir` (-Z along it).
local function facingFlat(pos: Vector3, dir: Vector3): CFrame
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.xAxis
	end
	return CFrame.lookAt(pos, pos + flat.Unit)
end

-- A four-sided point from corner wedges: its base centred on `cf`, the apex
-- `h` along cf's +Y, half-widths `ax` and `az`.
local function pyramid(
	parent: Instance,
	cf: CFrame,
	ax: number,
	az: number,
	h: number,
	tone: Color3,
	solid: boolean
)
	for i = 0, 3 do
		local sx = if i % 2 == 0 then ax else az
		local sz = if i % 2 == 0 then az else ax
		rock(
			parent,
			"CornerWedgePart",
			cf * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(-sx / 2, h / 2, sz / 2),
			Vector3.new(sx, h, sz),
			tone,
			solid
		)
	end
end

-- A stalactite hanging from `at` on the roof (or, with `up`, a stalagmite
-- standing on the floor): two four-sided points turned against each other
-- for eight facets, sometimes with a smaller twin. `len` long, `w` wide.
local function spire(parent: Instance, at: Vector3, len: number, w: number, up: boolean)
	local model = Instance.new("Model")
	model.Name = if up then "Stalagmite" else "Stalactite"
	local tone = rockTone()
	local lean = CFrame.Angles(drng:NextNumber(-0.14, 0.14), 0, drng:NextNumber(-0.14, 0.14))
	local flip = if up then CFrame.identity else CFrame.Angles(math.pi, 0, 0)
	-- start inside the rock so the flat base never shows
	local sink = if up then -2 else 2 + w * 0.22
	local root = CFrame.new(at + Vector3.new(0, sink, 0))
		* lean
		* CFrame.Angles(0, drng:NextNumber(0, math.pi * 2), 0)
		* flip
	local a = w / 2
	local body = len + math.abs(sink)
	pyramid(
		model,
		root,
		a * drng:NextNumber(0.9, 1.05),
		a * drng:NextNumber(0.8, 0.95),
		body,
		tone,
		up
	)
	pyramid(
		model,
		root
			* CFrame.Angles(0, math.rad(45 + drng:NextNumber(-8, 8)), 0)
			* CFrame.Angles(drng:NextNumber(-0.05, 0.05), 0, drng:NextNumber(-0.05, 0.05)),
		a * 0.85,
		a * 0.75,
		body * drng:NextNumber(0.7, 0.8),
		rockTone(),
		up
	)
	if drng:NextNumber() < 0.6 then
		local off = CFrame.new(a * drng:NextNumber(0.8, 1.1), 0, a * drng:NextNumber(-0.5, 0.5))
		pyramid(
			model,
			root
				* off
				* CFrame.Angles(0, math.rad(drng:NextNumber(10, 35)), drng:NextNumber(-0.25, -0.1)),
			a * 0.5,
			a * 0.45,
			body * drng:NextNumber(0.35, 0.5),
			tone,
			up
		)
	end
	model.Parent = parent
end

-- A cut-off four-sided point (the low-poly rock shape): its base centred on
-- `cf` with half-widths `ba` and `bb`, its flat top `h` up with half-widths
-- `ta` and `tb`. A block in the middle, a wedge down each side, and a
-- corner wedge at each corner.
local function frustum(
	parent: Instance,
	cf: CFrame,
	ba: number,
	bb: number,
	ta: number,
	tb: number,
	h: number,
	tone: Color3
)
	local mx, mz = (ta + ba) / 2, (tb + bb) / 2
	local sx, sz = ba - ta, bb - tb
	local turn = math.pi / 2
	local mid = cf * CFrame.new(0, h / 2, 0)
	rock(parent, "Part", mid, Vector3.new(ta * 2, h, tb * 2), tone)
	rock(
		parent,
		"WedgePart",
		mid * CFrame.new(0, 0, mz) * CFrame.Angles(0, math.pi, 0),
		Vector3.new(ta * 2, h, sz),
		tone
	)
	rock(parent, "WedgePart", mid * CFrame.new(0, 0, -mz), Vector3.new(ta * 2, h, sz), tone)
	rock(
		parent,
		"WedgePart",
		mid * CFrame.new(mx, 0, 0) * CFrame.Angles(0, -turn, 0),
		Vector3.new(tb * 2, h, sx),
		tone
	)
	rock(
		parent,
		"WedgePart",
		mid * CFrame.new(-mx, 0, 0) * CFrame.Angles(0, turn, 0),
		Vector3.new(tb * 2, h, sx),
		tone
	)
	rock(
		parent,
		"CornerWedgePart",
		mid * CFrame.new(mx, 0, mz) * CFrame.Angles(0, turn, 0),
		Vector3.new(sz, h, sx),
		tone
	)
	rock(parent, "CornerWedgePart", mid * CFrame.new(-mx, 0, mz), Vector3.new(sx, h, sz), tone)
	rock(
		parent,
		"CornerWedgePart",
		mid * CFrame.new(-mx, 0, -mz) * CFrame.Angles(0, -turn, 0),
		Vector3.new(sz, h, sx),
		tone
	)
	rock(
		parent,
		"CornerWedgePart",
		mid * CFrame.new(mx, 0, -mz) * CFrame.Angles(0, math.pi, 0),
		Vector3.new(sx, h, sz),
		tone
	)
end

-- A boulder `w` across and `h` high standing on `at`: a cut-off point,
-- leaning a little, its foot sunk in the floor, and sometimes a smaller one
-- tipped against it.
local function boulder(parent: Instance, at: Vector3, w: number, h: number)
	local model = Instance.new("Model")
	model.Name = "Boulder"
	local sink = 1.2
	local cf = CFrame.new(at - Vector3.new(0, sink, 0))
		* CFrame.Angles(
			drng:NextNumber(-0.12, 0.12),
			drng:NextNumber(0, math.pi * 2),
			drng:NextNumber(-0.12, 0.12)
		)
	local ba, bb = w / 2, w / 2 * drng:NextNumber(0.7, 0.95)
	local k = drng:NextNumber(0.42, 0.6)
	frustum(model, cf, ba, bb, ba * k, bb * k * drng:NextNumber(0.8, 1.05), h + sink, rockTone())
	if drng:NextNumber() < 0.5 then
		local s = drng:NextNumber(0.45, 0.6)
		local beside = cf
			* CFrame.new(ba * drng:NextNumber(0.75, 0.95), 0, bb * drng:NextNumber(-0.4, 0.4))
			* CFrame.Angles(0, drng:NextNumber(0.3, 1.2), drng:NextNumber(-0.3, -0.12))
		frustum(
			model,
			beside,
			ba * s,
			bb * s,
			ba * s * k,
			bb * s * k,
			(h + sink) * s * 1.15,
			rockTone()
		)
	end
	model.Parent = parent
end

-- Rock against a wall: a big slab leaning back into it, a faceted boulder
-- at its foot to one side, and a smaller one in front on the other. `out`
-- points from the wall into the hall; `base` is on the floor at the wall's
-- foot.
local function slabCluster(parent: Instance, base: Vector3, out: Vector3, scale: number)
	local model = Instance.new("Model")
	model.Name = "RockCluster"
	local side = Vector3.new(-out.Z, 0, out.X)
	local face = facingFlat(base, out)
	local w = drng:NextNumber(6, 9) * scale
	local h = drng:NextNumber(5, 8) * scale
	local d = drng:NextNumber(2.5, 3.5) * scale
	rock(
		model,
		"Part",
		face
			* CFrame.new(0, -1, d * 0.3)
			* CFrame.Angles(
				drng:NextNumber(0.18, 0.32),
				drng:NextNumber(-0.2, 0.2),
				drng:NextNumber(-0.12, 0.12)
			)
			* CFrame.new(0, h / 2, 0),
		Vector3.new(w, h, d)
	)
	local flip = if drng:NextNumber() < 0.5 then 1 else -1
	local at2 = base + out * (d * 0.5 + 1.6) + side * flip * w * drng:NextNumber(0.25, 0.4)
	local f2 = floorAt(at2.X, at2.Y + 4, at2.Z) or base.Y
	local bw = drng:NextNumber(4.5, 6.5) * scale
	boulder(model, Vector3.new(at2.X, f2, at2.Z), bw, bw * drng:NextNumber(0.4, 0.55))
	local at3 = base + out * (d + 3.4) - side * flip * w * drng:NextNumber(0.05, 0.25)
	local f3 = floorAt(at3.X, at3.Y + 4, at3.Z) or base.Y
	local sw = drng:NextNumber(2.4, 3.4) * scale
	boulder(model, Vector3.new(at3.X, f3, at3.Z), sw, sw * drng:NextNumber(0.4, 0.55))
	model.Parent = parent
end

-- A flat rock plate on a wall, most of it sunk in, and a smaller one
-- stepped beside it: the layered look of split slate.
local function wallPlates(parent: Instance, at: Vector3, normal: Vector3, scale: number)
	if math.abs(normal.Y) > 0.75 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "WallPlates"
	local along = Vector3.new(-normal.Z, 0, normal.X).Unit
	for i = 1, 2 do
		local w = drng:NextNumber(7, 11) * scale * (if i == 1 then 1 else 0.6)
		local h = drng:NextNumber(5, 8) * scale * (if i == 1 then 1 else 0.7)
		local t = drng:NextNumber(1.8, 2.6)
		local spot = at
		if i == 2 then
			spot = at
				+ along * (w * 0.9 * (if drng:NextNumber() < 0.5 then -1 else 1))
				- Vector3.new(0, h * 0.4, 0)
			local hit = castTerrain(spot + normal * 6, -normal * 10)
			if hit == nil then
				break
			end
			spot = hit.Position
		end
		local cf = CFrame.lookAt(spot, spot + normal, Vector3.yAxis)
			* CFrame.Angles(0, 0, drng:NextNumber(-0.3, 0.3))
			* CFrame.Angles(drng:NextNumber(-0.12, 0.12), drng:NextNumber(-0.12, 0.12), 0)
			* CFrame.new(0, 0, -(t / 2 - 1.0 + (i - 1) * 0.5))
		rock(model, "Part", cf, Vector3.new(w, h, t))
	end
	model.Parent = parent
end

-- A lone faceted boulder a little out from a wall.
local function rockStep(parent: Instance, base: Vector3, out: Vector3, scale: number)
	local at = base + out * drng:NextNumber(3, 4.5)
	local floor = floorAt(at.X, at.Y + 4, at.Z) or base.Y
	local w = drng:NextNumber(6, 8) * scale
	boulder(parent, Vector3.new(at.X, floor, at.Z), w, w * drng:NextNumber(0.4, 0.55))
end

-- Blocks leaning on a pillar's foot all the way round, like buttresses.
local function pillarSkirt(
	parent: Instance,
	pillar: { x: number, z: number, r: number, floor: number }
)
	local model = Instance.new("Model")
	model.Name = "PillarSkirt"
	local count = if pillar.r >= 5 then 6 else 5
	local phase = drng:NextNumber(0, math.pi * 2)
	for i = 0, count - 1 do
		local a = phase + i / count * math.pi * 2 + drng:NextNumber(-0.18, 0.18)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local outside = Vector3.new(pillar.x, pillar.floor + 2, pillar.z) + dir * (pillar.r * 3)
		local hit = castTerrain(outside, -dir * pillar.r * 3)
		local surface = if hit then hit.Position else outside - dir * pillar.r * 2
		local foot = surface + dir * 0.8
		local floor = floorAt(foot.X, foot.Y + 6, foot.Z)
		if floor == nil or not clearOfWays(foot.X, foot.Z) then
			continue
		end
		local w = drng:NextNumber(3.4, 5)
		local h = drng:NextNumber(4, 6.5)
		local d = drng:NextNumber(2.4, 3.4)
		local k = drng:NextNumber(0.45, 0.65)
		-- a tapering chunk leaning back on the pillar
		frustum(
			model,
			facingFlat(Vector3.new(foot.X, floor - 1.2, foot.Z), dir)
				* CFrame.Angles(-drng:NextNumber(0.3, 0.45), drng:NextNumber(-0.25, 0.25), 0),
			w / 2,
			d / 2,
			w / 2 * k,
			d / 2 * k,
			h,
			rockTone()
		)
	end
	model.Parent = parent
end

-- Paint moss (LeafyGrass) on the floor and the feet of the rock in round,
-- ragged patches. Each spot: centre, radius, and about where the floor is.
local function paintMoss(spots: { { x: number, z: number, r: number, y: number } })
	for i, s in spots do
		local region = Region3.new(
			Vector3.new(s.x - s.r - 4, s.y - 6, s.z - s.r - 4),
			Vector3.new(s.x + s.r + 4, s.y + 8, s.z + s.r + 4)
		):ExpandToGrid(4)
		local materials, occupancies = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local corner = region.CFrame.Position - region.Size / 2
		for ix = 1, size.X do
			local x = corner.X + (ix - 0.5) * 4
			for iz = 1, size.Z do
				local z = corner.Z + (iz - 0.5) * 4
				local d = math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2)
				if d > s.r * (0.75 + 0.45 * (noise(x, 0, z, 7, 40 + i) + 0.5)) then
					continue
				end
				for iy = 1, size.Y do
					local m = materials[ix][iy][iz]
					if m == AIR or m == WATER or occupancies[ix][iy][iz] <= 0 then
						continue
					end
					local above = if iy < size.Y then occupancies[ix][iy + 1][iz] else 1
					local open = above < 0.99
					if not open then
						-- the foot of a pillar or a bank: open beside it, low down
						local y = corner.Y + (iy - 0.5) * 4
						if y < s.y + 6 then
							for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
								local jx, jz = ix + o[1], iz + o[2]
								if jx >= 1 and jx <= size.X and jz >= 1 and jz <= size.Z then
									if
										occupancies[jx][iy][jz] < 0.5
										and materials[jx][iy][jz] ~= WATER
									then
										open = true
									end
								end
							end
						end
					end
					if open then
						materials[ix][iy][iz] = MOSS
					end
				end
			end
		end
		Terrain:WriteVoxels(region, 4, materials, occupancies)
	end
end

-- Plants ------------------------------------------------------------------------

local function plantTemplates(): Plants
	local found: Plants = {}
	local tools = ServerStorage:FindFirstChild("VillageLayoutTools")
	local flora = tools and tools:FindFirstChild("FloraTemplates")
	local folder = flora and flora:FindFirstChild("Plants")
	if folder == nil then
		warn("[MineCave] no FloraTemplates.Plants: the cave gets no plants")
		return found
	end
	for _, p in folder:GetChildren() do
		if p:IsA("MeshPart") then
			local id = string.match(p.MeshId, "%d+$")
			for name, want in PLANT_IDS do
				if id == want then
					found[name] = p
				end
			end
		end
	end
	return found
end

-- A plant `size` studs tall (or, `centred`, that big across its longest side
-- and centred on cf), standing on cf.
local function plant(
	parent: Instance,
	plants: Plants,
	name: string,
	cf: CFrame,
	size: number,
	centred: boolean?
): MeshPart?
	local template = plants[name]
	if template == nil then
		return nil
	end
	local p = template:Clone()
	for _, c in p:GetChildren() do
		c:Destroy()
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = size > 2.5 and not centred
	local s = template.Size
	if centred then
		p.Size = s * (size / math.max(s.X, s.Y, s.Z))
		p.CFrame = cf
	else
		p.Size = s * (size / s.Y)
		p.CFrame = cf * CFrame.new(0, p.Size.Y / 2 - 0.15, 0)
	end
	p.Parent = parent
	return p
end

-- A plant on the floor at (x, z), leaning half way to the slope.
local function plantAt(
	parent: Instance,
	plants: Plants,
	name: string,
	x: number,
	z: number,
	near: number,
	height: number
)
	local hit = castTerrain(Vector3.new(x, near + 6, z), Vector3.new(0, -16, 0))
	if hit == nil or hit.Material == WATER then
		return
	end
	local up = hit.Normal:Lerp(Vector3.yAxis, 0.5).Unit
	plant(
		parent,
		plants,
		name,
		uprightAt(hit.Position, up) * CFrame.Angles(0, drng:NextNumber(0, math.pi * 2), 0),
		height
	)
end

-- A patch: one big plant in the middle and smaller ones round it.
local function plantPatch(
	parent: Instance,
	plants: Plants,
	x: number,
	z: number,
	near: number,
	big: string,
	small: { string },
	radius: number,
	count: number
)
	plantAt(parent, plants, big, x, z, near, drng:NextNumber(3.2, 4.2))
	local phase = drng:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local a = phase + i / count * math.pi * 2 + drng:NextNumber(-0.3, 0.3)
		local d = radius * drng:NextNumber(0.55, 1)
		plantAt(
			parent,
			plants,
			small[(i - 1) % #small + 1],
			x + math.cos(a) * d,
			z + math.sin(a) * d,
			near,
			drng:NextNumber(1.4, 2.4)
		)
	end
end

-- A thin vine stem from `a` to `b`.
local function stem(parent: Instance, a: Vector3, b: Vector3)
	local length = (b - a).Magnitude
	if length < 0.05 then
		return
	end
	local dir = (b - a).Unit
	local upHint = if math.abs(dir.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	part(parent, {
		Name = "Vine",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(length + 0.1, 0.18, 0.18),
		CFrame = CFrame.lookAt((a + b) / 2, b, upHint) * CFrame.Angles(0, math.pi / 2, 0),
		Material = Enum.Material.SmoothPlastic,
		Color = VINE_STEM,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
end

-- Ivy hanging down a wall from `top`: two or three strands side by side,
-- each a chain of leafy pieces on a thin stem that hugs the rock, the middle
-- one longest.
local function ivyCascade(
	parent: Instance,
	plants: Plants,
	top: Vector3,
	normal: Vector3,
	length: number
)
	local n = Vector3.new(normal.X, 0, normal.Z)
	if n.Magnitude < 0.2 then
		return
	end
	n = n.Unit
	local model = Instance.new("Model")
	model.Name = "Ivy"
	local side = Vector3.new(-n.Z, 0, n.X)
	local strands = drng:NextInteger(2, 3)
	for s = 1, strands do
		local offset = (s - (strands + 1) / 2) * 1.8
		local len = length * (1 - math.abs(offset) * 0.18) * drng:NextNumber(0.8, 1)
		local count = math.max(2, math.floor(len / 1.8))
		local leaf = if s % 2 == 0 then "Frond" else "Ivy"
		local prev: Vector3? = nil
		for i = 0, count - 1 do
			local guess = top
				+ side * (offset + math.sin(i * 1.3 + s) * 0.5)
				- Vector3.new(0, i * 1.8 + math.abs(offset) * 0.6, 0)
			local hit = castTerrain(guess + n * 6, -n * 12)
			if hit == nil then
				break
			end
			local pos = hit.Position + hit.Normal * 0.45
			local size = 3.2 - 1.5 * (i / math.max(count - 1, 1))
			plant(
				model,
				plants,
				leaf,
				uprightAt(pos, hit.Normal) * CFrame.Angles(0, drng:NextNumber(0, math.pi * 2), 0),
				size,
				true
			)
			local onStem = pos - hit.Normal * 0.15
			if prev then
				stem(model, prev, onStem)
			end
			prev = onStem
		end
	end
	model.Parent = parent
end

-- A vine hanging free from the roof at `top`, leafy all the way down.
local function hangingVine(parent: Instance, plants: Plants, top: Vector3, length: number)
	local model = Instance.new("Model")
	model.Name = "HangingVine"
	local phase = drng:NextNumber(0, 6.28)
	local prev = top
	local count = math.max(3, math.floor(length / 1.5))
	for i = 1, count do
		local pos = top
			+ Vector3.new(
				math.sin(i * 0.9 + phase) * 0.5,
				-i * 1.5,
				math.cos(i * 0.7 + phase) * 0.4
			)
		stem(model, prev, pos)
		prev = pos
		local size = 2.2 - 0.8 * (i / count)
		plant(
			model,
			plants,
			if i % 3 == 0 then "Frond" else "Ivy",
			CFrame.new(pos)
				* CFrame.Angles(
					drng:NextNumber(-0.6, 0.6),
					drng:NextNumber(0, 6.28),
					drng:NextNumber(2.4, 3.6)
				),
			size,
			true
		)
	end
	model.Parent = parent
end

-- Timber --------------------------------------------------------------------------

-- A lamp post: a stone footing, a squared post, an arm with a brace under
-- it, and a lantern hanging from the arm's end over `facing`.
local function lampPost(parent: Instance, x: number, z: number, near: number, facing: Vector3)
	local floor = floorAt(x, near + 6, z)
	if floor == nil then
		return
	end
	local frame = facingFlat(Vector3.new(x, floor, z), facing)
	local model = Instance.new("Model")
	model.Name = "LampPost"
	local tall = 9.5
	rock(
		model,
		"Part",
		frame * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0.35, 0),
		Vector3.new(2.1, 1.2, 2.1)
	)
	part(model, {
		Name = "Post",
		Size = Vector3.new(1, tall, 1),
		CFrame = frame * CFrame.new(0, tall / 2, 0),
		Material = Enum.Material.Wood,
		Color = TIMBER,
	})
	part(model, {
		Name = "Cap",
		Size = Vector3.new(1.3, 0.35, 1.3),
		CFrame = frame * CFrame.new(0, tall + 0.15, 0),
		Material = Enum.Material.Wood,
		Color = TIMBER_DARK,
	})
	local arm = 3.4
	part(model, {
		Name = "Arm",
		Size = Vector3.new(0.75, 0.75, arm),
		CFrame = frame * CFrame.new(0, tall - 0.6, -arm / 2 + 0.3),
		Material = Enum.Material.Wood,
		Color = TIMBER_DARK,
	})
	local p1 = (frame * CFrame.new(0, tall - 3.3, -0.4)).Position
	local p2 = (frame * CFrame.new(0, tall - 0.95, -2.5)).Position
	part(model, {
		Name = "Brace",
		Size = Vector3.new(0.45, 0.45, (p2 - p1).Magnitude),
		CFrame = CFrame.lookAt((p1 + p2) / 2, p2),
		Material = Enum.Material.Wood,
		Color = TIMBER,
	})
	lantern(model, frame * CFrame.new(0, tall - 0.95, -arm + 0.55), 0.9, true)
	model.Parent = parent
end

-- A signpost with an arrow board for each direction in `arrows`.
local function signPost(parent: Instance, x: number, z: number, near: number, arrows: { Vector3 })
	local floor = floorAt(x, near + 6, z)
	if floor == nil then
		return
	end
	local model = Instance.new("Model")
	model.Name = "SignPost"
	local base = Vector3.new(x, floor, z)
	part(model, {
		Name = "Post",
		Size = Vector3.new(0.8, 7, 0.8),
		CFrame = CFrame.new(base + Vector3.new(0, 3.3, 0)),
		Material = Enum.Material.Wood,
		Color = TIMBER,
	})
	for i, dir in arrows do
		local frame = facingFlat(base + Vector3.new(0, 6 - (i - 1) * 1.05, 0), dir)
			* CFrame.Angles(0, 0, drng:NextNumber(-0.06, 0.06))
		part(model, {
			Name = "Board",
			Size = Vector3.new(0.22, 0.8, 3),
			CFrame = frame * CFrame.new(0, 0, -1.75),
			Material = Enum.Material.WoodPlanks,
			Color = TIMBER,
		})
		part(model, {
			Name = "Point",
			Size = Vector3.new(0.22, 0.57, 0.57),
			CFrame = frame * CFrame.new(0, 0, -3.25) * CFrame.Angles(math.pi / 4, 0, 0),
			Material = Enum.Material.WoodPlanks,
			Color = TIMBER,
		})
	end
	model.Parent = parent
end

-- A big timber frame across a way between halls: two posts, a beam, corner
-- braces, and a lantern hanging inside each post.
local function gateFrame(parent: Instance, s: Sample)
	local side = Vector3.new(-s.dir.Z, 0, s.dir.X)
	local mid = s.p + Vector3.new(0, 5, 0)
	local half =
		math.clamp(math.min(sideDistance(mid, side), sideDistance(mid, -side)) - 1.5, 5, 13)
	local ceiling = ceilingAt(s.p.X, s.p.Y, s.p.Z) or (s.p.Y + 18)
	local height = math.clamp(ceiling - s.p.Y - 2.5, 9, 15)
	local frame = facingFlat(s.p, s.dir)
	local model = Instance.new("Model")
	model.Name = "GateFrame"
	for _, k in { -1, 1 } do
		local foot = s.p + side * k * half
		local fy = floorAt(foot.X, foot.Y + 6, foot.Z) or s.p.Y
		local tall = s.p.Y + height - fy + 0.5
		part(model, {
			Name = "Post",
			Size = Vector3.new(1.6, tall, 1.6),
			CFrame = CFrame.new(foot.X, fy - 0.5 + tall / 2, foot.Z) * frame.Rotation,
			Material = Enum.Material.Wood,
			Color = TIMBER,
		})
		local p1 = (frame * CFrame.new(k * half, height - 3.6, 0)).Position
		local p2 = (frame * CFrame.new(k * (half - 3), height - 0.6, 0)).Position
		part(model, {
			Name = "Brace",
			Size = Vector3.new(0.7, 0.7, (p2 - p1).Magnitude),
			CFrame = CFrame.lookAt((p1 + p2) / 2, p2),
			Material = Enum.Material.Wood,
			Color = TIMBER_DARK,
		})
		lantern(model, frame * CFrame.new(k * (half - 1.9), height - 0.6, 0), 1.2, false)
	end
	part(model, {
		Name = "Beam",
		Size = Vector3.new(half * 2 + 3, 1.6, 1.8),
		CFrame = frame * CFrame.new(0, height + 0.2, 0),
		Material = Enum.Material.Wood,
		Color = TIMBER_DARK,
	})
	model.Parent = parent
end

-- Planks shoring up a wall behind a pile of stores: posts with boards behind.
local function plankWall(parent: Instance, x: number, z: number, near: number, away: Vector3)
	local origin = Vector3.new(x, near + 3, z)
	local hit = castTerrain(origin, away.Unit * 12)
	if hit == nil then
		return
	end
	local out = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
	if out.Magnitude < 0.3 then
		return
	end
	out = out.Unit
	local spot = hit.Position + out * 1.3
	local floor = floorAt(spot.X, spot.Y + 4, spot.Z) or near
	local frame = facingFlat(Vector3.new(spot.X, floor, spot.Z), out)
	local model = Instance.new("Model")
	model.Name = "PlankWall"
	local width, height = 10, 7
	for _, k in { -1, 0, 1 } do
		part(model, {
			Name = "Post",
			Size = Vector3.new(0.9, height + 0.6, 0.9),
			CFrame = frame * CFrame.new(k * width / 2, height / 2 - 0.3, -0.3),
			Material = Enum.Material.Wood,
			Color = TIMBER,
		})
	end
	for j = 0, math.floor(height / 1.1) - 1 do
		part(model, {
			Name = "Board",
			Size = Vector3.new(width + 0.8, 1, 0.3),
			CFrame = frame
				* CFrame.new(drng:NextNumber(-0.2, 0.2), 0.6 + j * 1.1, 0.4)
				* CFrame.Angles(0, 0, drng:NextNumber(-0.02, 0.02)),
			Material = Enum.Material.WoodPlanks,
			Color = if drng:NextNumber() < 0.35 then TIMBER_DARK else TIMBER,
		})
	end
	model.Parent = parent
end

-- A wide plank bridge from the bank (`from`) up to the island (`to`), with
-- a gentle arch, piles down to the river bed, and hand rails.
local function bridge(parent: Instance, from: Vector3, to: Vector3, width: number)
	local model = Instance.new("Model")
	model.Name = "Bridge"
	local yA = (floorAt(from.X, from.Y + 8, from.Z) or from.Y) + 0.5
	local yB = (floorAt(to.X, to.Y + 8, to.Z) or to.Y) + 0.5
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local length = flat.Magnitude
	local fwd = flat.Unit
	local side = Vector3.new(-fwd.Z, 0, fwd.X)
	local function deckAt(t: number): Vector3
		local y = yA + (yB - yA) * t + 0.9 * math.sin(math.pi * t)
		return Vector3.new(from.X, y, from.Z) + fwd * (length * t)
	end
	local count = math.floor(length / 1.3)
	for i = 0, count - 1 do
		local a, b = deckAt(i / count), deckAt((i + 1) / count)
		part(model, {
			Name = "Plank",
			Size = Vector3.new(width + drng:NextNumber(-0.25, 0.25), 0.4, (b - a).Magnitude - 0.1),
			CFrame = CFrame.lookAt((a + b) / 2, b)
				* CFrame.new(drng:NextNumber(-0.12, 0.12), -0.2, 0)
				* CFrame.Angles(0, drng:NextNumber(-0.025, 0.025), 0),
			Material = Enum.Material.WoodPlanks,
			Color = if drng:NextNumber() < 0.3 then TIMBER_DARK else TIMBER,
		})
	end
	for k = 0, 3 do
		local a, b = deckAt(k / 4), deckAt((k + 1) / 4)
		for _, s in { -1, 1 } do
			local off = side * s * (width / 2 - 0.5) - Vector3.new(0, 0.75, 0)
			part(model, {
				Name = "Stringer",
				Size = Vector3.new(0.6, 0.7, (b - a).Magnitude + 0.3),
				CFrame = CFrame.lookAt((a + b) / 2 + off, b + off),
				Material = Enum.Material.Wood,
				Color = TIMBER_DARK,
			})
		end
	end
	for _, t in { 0.3, 0.55, 0.8 } do
		local c = deckAt(t)
		for _, s in { -1, 1 } do
			local top = c + side * s * (width / 2 - 0.5) - Vector3.new(0, 0.8, 0)
			local bed = floorAt(top.X, top.Y, top.Z) or (top.Y - 8)
			local tall = top.Y - bed + 1.5
			part(model, {
				Name = "Pile",
				Size = Vector3.new(0.9, tall, 0.9),
				CFrame = CFrame.new(top - Vector3.new(0, tall / 2, 0)),
				Material = Enum.Material.Wood,
				Color = TIMBER,
			})
		end
		part(model, {
			Name = "CrossBeam",
			Size = Vector3.new(width + 0.6, 0.6, 0.7),
			CFrame = facingFlat(c, fwd) * CFrame.new(0, -1.35, 0),
			Material = Enum.Material.Wood,
			Color = TIMBER_DARK,
		})
	end
	local posts = math.max(2, math.floor(length / 3.5))
	for _, s in { -1, 1 } do
		local prev: Vector3? = nil
		for i = 0, posts do
			local base = deckAt(i / posts) + side * s * (width / 2 - 0.35)
			part(model, {
				Name = "RailPost",
				Size = Vector3.new(0.45, 3.2, 0.45),
				CFrame = CFrame.new(base + Vector3.new(0, 1.4, 0)),
				Material = Enum.Material.Wood,
				Color = TIMBER,
			})
			local railTop = base + Vector3.new(0, 2.85, 0)
			if prev then
				part(model, {
					Name = "Rail",
					Size = Vector3.new(0.35, 0.35, (railTop - prev).Magnitude + 0.3),
					CFrame = CFrame.lookAt((railTop + prev) / 2, railTop),
					Material = Enum.Material.Wood,
					Color = TIMBER_DARK,
				})
			end
			prev = railTop
		end
	end
	model.Parent = parent
end

-- The light: a crack of bright slivers across the roof over the island, a
-- spot light down through it, soft beams, and dust drifting in the light.
local function lightShaft(parent: Instance, centre: Vector3)
	local roof = ceilingAt(centre.X, centre.Y, centre.Z) or (centre.Y + 34)
	local model = Instance.new("Model")
	model.Name = "LightShaft"
	local dir = Vector3.new(math.cos(0.55), 0, math.sin(0.55))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	-- a zigzag along the roof, widest in the middle, and two short forks off it
	local function roofAt(p: Vector3): Vector3?
		local hit = castTerrain(Vector3.new(p.X, centre.Y + 6, p.Z), Vector3.new(0, 80, 0))
		return if hit then hit.Position else nil
	end
	local lines: { { Vector3 } } = { {} }
	for i = -4, 4 do
		local p = roofAt(centre + dir * (i * 2.4) + side * (if i % 2 == 0 then 0.8 else -0.8))
		if p then
			table.insert(lines[1], p)
		end
	end
	for _, fork in { { -2, 1 }, { 2, -1 } } do
		local start = centre + dir * (fork[1] * 2.4) + side * (fork[2] * 0.8)
		local line = {}
		for k = 0, 2 do
			local p = roofAt(start + side * (fork[2] * k * 2.2) + dir * (k * 1.1))
			if p then
				table.insert(line, p)
			end
		end
		table.insert(lines, line)
	end
	for n, points in lines do
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local width = if n == 1 then 2 - math.abs(i - #points / 2) * 0.3 else 0.9 - i * 0.2
			part(model, {
				Name = "Crack",
				Size = Vector3.new(math.max(width, 0.45), 1.6, (b - a).Magnitude + 0.5),
				CFrame = CFrame.lookAt((a + b) / 2, b),
				Material = Enum.Material.Neon,
				Color = CRACK_GLOW,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			})
		end
	end
	local top = Vector3.new(centre.X, roof - 1.5, centre.Z)
	local source = part(model, {
		Name = "ShaftSource",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(top),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 38
	spot.Range = 60
	spot.Brightness = 2.5
	spot.Color = SHAFT_LIGHT
	spot.Shadows = true
	spot.Parent = source
	local glow = Instance.new("PointLight")
	glow.Range = 16
	glow.Brightness = 1.2
	glow.Color = SHAFT_LIGHT
	glow.Shadows = false
	glow.Parent = source
	local ground = part(model, {
		Name = "ShaftGround",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(centre + Vector3.new(0, 1, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	for i = 1, 4 do
		local a0 = Instance.new("Attachment")
		local along = (i - 2.5) * 2.4
		a0.Position = Vector3.new(dir.X * along, -0.5, dir.Z * along)
		a0.Parent = source
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(
			dir.X * along * 1.6 + drng:NextNumber(-1.5, 1.5),
			0,
			dir.Z * along * 1.6 + drng:NextNumber(-1.5, 1.5)
		)
		a1.Parent = ground
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0 = drng:NextNumber(3.5, 5)
		beam.Width1 = drng:NextNumber(10, 14)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		-- a soft puff stretched down the beam, so its edges fade
		beam.Texture = SOFT
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureLength = 1
		beam.Color = ColorSequence.new(SHAFT_LIGHT)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.6, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = source
	end
	local dust = part(model, {
		Name = "ShaftDust",
		Size = Vector3.new(9, math.max(roof - centre.Y - 6, 4), 9),
		CFrame = CFrame.new((top + centre) / 2),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = MOTE
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Rate = 7
	motes.Lifetime = NumberRange.new(6, 10)
	motes.Speed = NumberRange.new(0.15, 0.5)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = Vector3.new(0, -0.04, 0)
	motes.Size = NumberSequence.new(0.16)
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.35),
		NumberSequenceKeypoint.new(0.75, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Color = ColorSequence.new(SHAFT_LIGHT)
	motes.Parent = dust
	model.Parent = parent
end

-- The dressing --------------------------------------------------------------------

-- Is (x, z) within `r` of an iron vein?
local function nearVein(veins: { Vector3 }, x: number, z: number, r: number): boolean
	for _, v in veins do
		if (v.X - x) ^ 2 + (v.Z - z) ^ 2 < r * r then
			return true
		end
	end
	return false
end

-- How far a chamber's wall is from its middle at `angle` (before the lumps).
local function wallRadius(c: Chamber, angle: number): number
	local cs, sn = math.cos(angle), math.sin(angle)
	return chamberRadius(c, angle) / math.sqrt((cs / c.rx) ^ 2 + (sn / c.rz) ^ 2)
end

-- Is (x, z) out in a way between halls (more than `margin` in from its
-- walls)? Wall rock from a hall must not land there.
local function inPassage(x: number, z: number, margin: number): boolean
	for _, passage in C.PASSAGES do
		for _, s in samples(passage.points, 4) do
			if (s.p.X - x) ^ 2 + (s.p.Z - z) ^ 2 < (s.w - margin) ^ 2 then
				return true
			end
		end
	end
	return false
end

-- The chamber whose middle is nearest (x, z).
local function nearestChamber(x: number, z: number): Chamber
	local best, found = math.huge, C.CHAMBERS[1]
	for _, c in C.CHAMBERS do
		local d = (c.x - x) ^ 2 + (c.z - z) ^ 2
		if d < best then
			best, found = d, c
		end
	end
	return found
end

-- Small rock at the foot of a passage wall every `every` samples, side to
-- side.
local function passageRocks(parent: Instance, list: { Sample }, every: number)
	for i = every, #list - 2, every do
		local s = list[i]
		local side = Vector3.new(-s.dir.Z, 0, s.dir.X) * (if (i // every) % 2 == 0 then 1 else -1)
		local mid = s.p + Vector3.new(0, 2.5, 0)
		local hit = castTerrain(mid, side * 30)
		if hit == nil then
			continue
		end
		local out = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
		if out.Magnitude < 0.3 then
			continue
		end
		out = out.Unit
		local foot = hit.Position + out * 1.5
		local floor = floorAt(foot.X, foot.Y + 3, foot.Z)
		if floor and clearOfWays(foot.X, foot.Z) then
			slabCluster(parent, Vector3.new(foot.X, floor, foot.Z), out, drng:NextNumber(0.5, 0.7))
		end
	end
end

-- The middle of the ring river, on the island's top.
local function islandTop(): Vector3
	local ring = C.RING
	local y = floorAt(ring.x, 60, ring.z) or 24
	return Vector3.new(ring.x, y, ring.z)
end

-- Rock, ivy and ferns round a chamber's walls, at a steady step: a big
-- leaning cluster, then plates on the wall, then a low step of rock, and
-- again. Ivy on every fourth step, a fern tuft on every third.
local function dressWalls(
	rocks: Instance,
	green: Instance,
	plants: Plants,
	c: Chamber,
	veins: { Vector3 }
)
	local perimeter = 2 * math.pi * math.sqrt((c.rx ^ 2 + c.rz ^ 2) / 2)
	local steps = math.floor(perimeter / 14)
	local originY = c.floor + 8
	for k = 0, steps - 1 do
		local angle = (k + drng:NextNumber(-0.18, 0.18)) / steps * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local origin = Vector3.new(c.x, originY, c.z)
		local hit = castTerrain(origin, dir * 160)
		if hit == nil then
			continue
		end
		local expect = wallRadius(c, angle)
		local dist = (hit.Position - origin).Magnitude
		-- a pillar in the way, or an opening into a passage
		if dist < expect * 0.7 or dist > expect * 1.35 then
			continue
		end
		local flatNormal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
		if flatNormal.Magnitude < 0.3 then
			continue
		end
		local out = flatNormal.Unit
		local foot = hit.Position + out * 2.5
		local floor = floorAt(foot.X, foot.Y + 4, foot.Z)
		if floor == nil or math.abs(floor - c.floor) > 9 then
			continue
		end
		local base = Vector3.new(foot.X, floor, foot.Z)
		if
			not clearOfWays(base.X, base.Z)
			or nearVein(veins, base.X, base.Z, 8)
			or inPassage(base.X, base.Z, 4)
		then
			continue
		end
		local kind = k % 3
		if kind == 0 then
			slabCluster(rocks, base, out, drng:NextNumber(0.9, 1.25))
		elseif kind == 1 then
			local high = castTerrain(origin + Vector3.new(0, drng:NextNumber(-3, 1), 0), dir * 160)
			if high then
				wallPlates(rocks, high.Position, high.Normal, drng:NextNumber(0.9, 1.2))
			end
			slabCluster(rocks, base, out, drng:NextNumber(0.5, 0.7))
		else
			rockStep(rocks, base, out, drng:NextNumber(0.8, 1.1))
		end
		if k % 4 == 1 then
			local up = castTerrain(origin + Vector3.new(0, drng:NextNumber(3, 7), 0), dir * 160)
			if up then
				ivyCascade(green, plants, up.Position, up.Normal, drng:NextNumber(9, 13))
			end
		end
		if k % 3 == 2 then
			local tuft = base + out * 2.5
			plantPatch(
				green,
				plants,
				tuft.X,
				tuft.Z,
				floor,
				"Fern",
				{ "Fiddlehead", "Frond" },
				2.2,
				2
			)
		end
	end
end

-- Fewer, bigger stalactites: spread evenly over a chamber's roof, the
-- biggest in the middle, none in the light shaft.
local function stalactitesIn(parent: Instance, c: Chamber, count: number)
	local placed: { Vector3 } = {}
	local gap = math.sqrt(c.rx * c.rz * 1.6 / count)
	local ring = C.RING
	for _ = 1, count * 14 do
		if #placed >= count then
			break
		end
		local a = drng:NextNumber(0, math.pi * 2)
		local d = math.sqrt(drng:NextNumber(0.02, 0.75))
		local x = c.x + math.cos(a) * c.rx * d
		local z = c.z + math.sin(a) * c.rz * d
		if (x - ring.x) ^ 2 + (z - ring.z) ^ 2 < 12 ^ 2 then
			continue
		end
		local floor = floorAt(x, c.floor + 9, z)
		local ceiling = floor and ceilingAt(x, floor, z)
		if floor == nil or ceiling == nil or ceiling - floor < 18 then
			continue
		end
		local ok = true
		for _, p in placed do
			if (p.X - x) ^ 2 + (p.Z - z) ^ 2 < gap * gap then
				ok = false
				break
			end
		end
		if ok then
			table.insert(placed, Vector3.new(x, ceiling, z))
			local len =
				math.min(drng:NextNumber(11, 22) * (1.15 - d * 0.5), (ceiling - floor) * 0.42)
			spire(parent, Vector3.new(x, ceiling, z), len, len * drng:NextNumber(0.42, 0.58), false)
		end
	end
end

-- A few stalagmites near the walls.
local function stalagmitesIn(parent: Instance, c: Chamber, count: number, veins: { Vector3 })
	local done = 0
	for _ = 1, count * 12 do
		if done >= count then
			break
		end
		local a = drng:NextNumber(0, math.pi * 2)
		local d = drng:NextNumber(0.72, 0.88)
		local x = c.x + math.cos(a) * wallRadius(c, a) * d
		local z = c.z + math.sin(a) * wallRadius(c, a) * d
		local floor = floorAt(x, c.floor + 7, z)
		if
			floor
			and math.abs(floor - c.floor) < 5
			and clearOfWays(x, z)
			and not inPassage(x, z, 4)
			and not nearVein(veins, x, z, 9)
		then
			local len = drng:NextNumber(5, 9)
			spire(parent, Vector3.new(x, floor, z), len, len * drng:NextNumber(0.55, 0.7), true)
			done += 1
		end
	end
end

-- The ring river: rock round the island's rim, flat slabs on the far bank,
-- reeds and ferns on the banks, eelgrass on the bed, lily pads and duckweed
-- on the water, and the bridges.
local function dressRiver(rocks: Instance, green: Instance, wood: Instance, plants: Plants)
	local ring = C.RING
	local centre = islandTop()
	local water = 0
	for _, w in C.WATER do
		if w.name == "HollowRiver" then
			water = w.level
		end
	end
	local function onBridge(angle: number, spread: number): boolean
		for _, b in C.BRIDGES do
			local ba = math.atan2(b.dir[2], b.dir[1])
			local diff = math.abs((angle - ba + math.pi) % (math.pi * 2) - math.pi)
			if diff < spread then
				return true
			end
		end
		return false
	end
	-- the bridges
	for _, b in C.BRIDGES do
		local dir = bridgeWay(b)
		local from = Vector3.new(ring.x, ring.floor, ring.z) + dir * (ring.outer + 3)
		local to = Vector3.new(ring.x, ring.floor, ring.z) + dir * (ring.island - 2.5)
		bridge(wood, from, to, 7)
		-- stepping slabs either side of the bridge's foot
		for _, s in { -1, 1 } do
			local sideDir = Vector3.new(-dir.Z, 0, dir.X) * s
			local at = from + dir * 1.5 + sideDir * 5.5
			local floor = floorAt(at.X, at.Y + 6, at.Z)
			if floor then
				rock(
					rocks,
					"Part",
					facingFlat(Vector3.new(at.X, floor, at.Z), dir)
						* CFrame.Angles(
							drng:NextNumber(-0.05, 0.05),
							drng:NextNumber(-0.4, 0.4),
							0.06 * s
						)
						* CFrame.new(0, -0.15, 0),
					Vector3.new(drng:NextNumber(3.5, 5), 1.2, drng:NextNumber(4, 5.5))
				)
			end
		end
	end
	-- rock clusters on the island's rim, spread evenly through each gap
	-- between the bridges (a gap gets one for every 70 degrees of it)
	local angles: { number } = {}
	for _, b in C.BRIDGES do
		table.insert(angles, math.atan2(b.dir[2], b.dir[1]) % (math.pi * 2))
	end
	table.sort(angles)
	for i, a in angles do
		local nextA = if i < #angles then angles[i + 1] else angles[1] + math.pi * 2
		local gap = nextA - a - math.rad(50)
		local count = math.floor(gap / math.rad(70))
		for k = 1, count do
			local at = a + math.rad(25) + gap * (k - 0.5) / count + drng:NextNumber(-0.08, 0.08)
			local dir = Vector3.new(math.cos(at), 0, math.sin(at))
			local foot = Vector3.new(ring.x, centre.Y + 4, ring.z) + dir * (ring.island - 1.5)
			local floor = floorAt(foot.X, foot.Y, foot.Z)
			if floor then
				slabCluster(
					rocks,
					Vector3.new(foot.X, floor, foot.Z),
					dir,
					drng:NextNumber(0.6, 0.8)
				)
			end
		end
	end
	-- flat slabs along the far bank, tilted a little to the water
	local slabs = 14
	for i = 0, slabs - 1 do
		local a = (i + 0.5) / slabs * math.pi * 2
		if onBridge(a, math.rad(18)) then
			continue
		end
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = Vector3.new(ring.x, ring.floor + 6, ring.z) + dir * (ring.outer + 1.2)
		local floor = floorAt(at.X, at.Y, at.Z)
		if floor == nil or not clearOfWays(at.X + dir.X * 3, at.Z + dir.Z * 3) then
			continue
		end
		local tangent = Vector3.new(-dir.Z, 0, dir.X)
		rock(
			rocks,
			"Part",
			facingFlat(Vector3.new(at.X, math.max(floor, water), at.Z), tangent)
				* CFrame.Angles(0, drng:NextNumber(-0.15, 0.15), drng:NextNumber(0.05, 0.12))
				* CFrame.new(0, -0.1, 0),
			Vector3.new(drng:NextNumber(3, 4.5), 1.3, drng:NextNumber(5, 7))
		)
	end
	-- the island: a thick bush in the light, ferns round it
	plantAt(green, plants, "Bush", centre.X + 0.5, centre.Z - 0.5, centre.Y, 5)
	plantPatch(
		green,
		plants,
		centre.X + 2.5,
		centre.Z + 2.5,
		centre.Y,
		"FeatherFern",
		{ "Fern", "Fiddlehead", "Fern", "Frond", "Fern" },
		4,
		6
	)
	for _, a in { 0.9, 2.6, 4.4 } do
		plantAt(
			green,
			plants,
			"Cover",
			centre.X + math.cos(a) * 4.5,
			centre.Z + math.sin(a) * 4.5,
			centre.Y,
			drng:NextNumber(0.9, 1.3)
		)
	end
	-- the banks between the bridges: reeds at the water, a fern patch behind
	local gaps: { number } = {}
	for i = 0, 15 do
		local a = (i + 0.5) / 16 * math.pi * 2
		if not onBridge(a, math.rad(40)) then
			table.insert(gaps, a)
		end
	end
	for i, a in gaps do
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		if i % 2 == 1 then
			for j = 1, 3 do
				local at = Vector3.new(ring.x, 0, ring.z) + dir * (ring.outer - 0.5 + j * 0.4)
				local jitter = Vector3.new(-dir.Z, 0, dir.X) * (j - 2) * 1.3
				plantAt(
					green,
					plants,
					if j == 2 then "Cattails" else "Reeds",
					at.X + jitter.X,
					at.Z + jitter.Z,
					ring.floor,
					drng:NextNumber(3.2, 4.6)
				)
			end
		else
			local at = Vector3.new(ring.x, 0, ring.z) + dir * (ring.outer + 5)
			if clearOfWays(at.X, at.Z) then
				plantPatch(
					green,
					plants,
					at.X,
					at.Z,
					ring.floor,
					"Fern",
					{ "Fiddlehead", "Cover", "Frond" },
					2.4,
					3
				)
			end
		end
	end
	-- eelgrass in a ring down the middle of the river, swaying with it
	for i = 0, 23 do
		local a = (i + 0.5) / 24 * math.pi * 2
		if onBridge(a, math.rad(12)) then
			continue
		end
		local r = (ring.island + ring.outer) / 2 + drng:NextNumber(-1.5, 1.5)
		local x = ring.x + math.cos(a) * r
		local z = ring.z + math.sin(a) * r
		local bed = castTerrain(Vector3.new(x, water + 2, z), Vector3.new(0, -14, 0))
		if bed then
			local depth = water - bed.Position.Y
			plant(
				green,
				plants,
				if i % 3 == 0 then "Blades" else "Eelgrass",
				CFrame.new(bed.Position) * CFrame.Angles(0, drng:NextNumber(0, 6.28), 0),
				math.clamp(depth - 0.6, 1.5, 5)
			)
		end
	end
	-- lily pads and duckweed near the banks, in a few patches
	for i, a in gaps do
		if i % 3 ~= 0 then
			continue
		end
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local r = if i % 2 == 0 then ring.outer - 3 else ring.island + 3
		for j = 1, 4 do
			local spot = Vector3.new(ring.x, water + 0.06, ring.z)
				+ dir * (r + drng:NextNumber(-1.2, 1.2))
				+ Vector3.new(-dir.Z, 0, dir.X) * ((j - 2.5) * 2.1)
			plant(
				green,
				plants,
				"LilyPad",
				CFrame.new(spot) * CFrame.Angles(0, drng:NextNumber(0, 6.28), 0),
				drng:NextNumber(2, 3.2),
				true
			)
		end
		local weed = Vector3.new(ring.x, water + 0.05, ring.z) + dir * (r + 1.5)
		plant(
			green,
			plants,
			"Duckweed",
			CFrame.new(weed) * CFrame.Angles(0, drng:NextNumber(0, 6.28), 0),
			drng:NextNumber(5, 7),
			true
		)
	end
	-- ivy hanging from the roof round the light
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2 + 0.3
		local r = drng:NextNumber(8, 13)
		local x, z = ring.x + math.cos(a) * r, ring.z + math.sin(a) * r
		local roof = ceilingAt(x, centre.Y, z)
		if roof then
			hangingVine(green, plants, Vector3.new(x, roof + 0.5, z), drng:NextNumber(6, 15))
		end
	end
end

-- Dresses the cave in `root` (Workspace.MineCave): see the section notes.
function C.dress(root: Instance)
	drng = Random.new(SEED + 77)
	local old = root:FindFirstChild("Dressing")
	if old then
		old:Destroy()
	end
	local dressing = Instance.new("Folder")
	dressing.Name = "Dressing"
	local function folder(name: string): Folder
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = dressing
		return f
	end
	local rocks = folder("Rock")
	local hanging = folder("Stalactites")
	local green = folder("Plants")
	local wood = folder("Timber")
	local plants = plantTemplates()
	local veins: { Vector3 } = {}
	local veinFolder = root:FindFirstChild("IronVeins")
	if veinFolder then
		for _, v in veinFolder:GetChildren() do
			if v:IsA("Model") then
				table.insert(veins, v:GetPivot().Position)
			end
		end
	end

	-- moss first, so the plants stand on it
	local moss: { { x: number, z: number, r: number, y: number } } = {}
	for _, p in C.PILLARS do
		table.insert(moss, { x = p.x, z = p.z, r = p.r + 6, y = p.floor })
	end
	local ring = C.RING
	table.insert(moss, { x = ring.x, z = ring.z, r = ring.island + 1, y = ring.floor + ring.rise })
	-- and the river banks between the bridges
	for i = 0, 11 do
		local a = (i + 0.5) / 12 * math.pi * 2
		local near = false
		for _, b in C.BRIDGES do
			local diff =
				math.abs((a - math.atan2(b.dir[2], b.dir[1]) + math.pi) % (math.pi * 2) - math.pi)
			near = near or diff < math.rad(28)
		end
		if not near and i % 2 == 0 then
			local r = ring.outer + 2.5
			table.insert(moss, {
				x = ring.x + math.cos(a) * r,
				z = ring.z + math.sin(a) * r,
				r = 6,
				y = ring.floor,
			})
		end
	end
	for _, spot in C.MOSS do
		table.insert(moss, { x = spot[1], z = spot[2], r = spot[3], y = spot[4] })
	end
	paintMoss(moss)
	task.wait()

	for _, c in C.CHAMBERS do
		local area = c.rx * c.rz
		stalactitesIn(hanging, c, math.clamp(math.floor(area / 380), 4, 9))
		stalagmitesIn(hanging, c, math.clamp(math.floor(area / 1100), 2, 3), veins)
		dressWalls(rocks, green, plants, c, veins)
		task.wait()
	end
	for _, passage in C.PASSAGES do
		local list = samples(passage.points, 2)
		passageRocks(rocks, list, if passage.timbered then 7 else 5)
		if passage.timbered then
			continue
		end
		gateFrame(wood, list[math.min(4, #list)])
		gateFrame(wood, list[math.max(1, #list - 3)])
		-- one stalactite in the middle of the way
		local s = list[math.floor(#list / 2)]
		local roof = ceilingAt(s.p.X, s.p.Y, s.p.Z)
		if roof and roof - s.p.Y > 16 then
			spire(hanging, Vector3.new(s.p.X, roof, s.p.Z), drng:NextNumber(7, 10), 5, false)
		end
	end
	for _, p in C.PILLARS do
		pillarSkirt(rocks, p)
	end
	for _, spot in C.FERN_PATCHES do
		plantPatch(
			green,
			plants,
			spot[1],
			spot[2],
			spot[3],
			"FeatherFern",
			{ "Fern", "Fiddlehead", "Cover", "Frond" },
			3,
			4
		)
	end
	dressRiver(rocks, green, wood, plants)
	task.wait()

	-- timber: lamp posts facing into their hall, signposts, plank walls
	local lamps = table.clone(C.LAMPS)
	for _, spot in bridgeLamps() do
		table.insert(lamps, spot)
	end
	for _, spot in lamps do
		local x, z = spot[1], spot[2]
		local c = nearestChamber(x, z)
		local focus = if c.name == "GreatHollow"
			then Vector3.new(ring.x, 0, ring.z)
			else Vector3.new(c.x, 0, c.z)
		lampPost(wood, x, z, spot[3], focus - Vector3.new(x, 0, z))
	end
	for _, sign in C.SIGNS do
		local arrows: { Vector3 } = {}
		for _, d in sign.arrows do
			table.insert(arrows, Vector3.new(d[1], 0, d[2]))
		end
		signPost(wood, sign.x, sign.z, sign.floor, arrows)
	end
	for _, spot in C.STORES do
		local c = nearestChamber(spot[1], spot[2])
		plankWall(wood, spot[1], spot[2], spot[3], Vector3.new(spot[1] - c.x, 0, spot[2] - c.z))
	end
	lightShaft(folder("Light"), islandTop())
	dressing.Parent = root
end

-- Rebuilds only the dressing in Workspace.MineCave (for tuning it).
function C.redress()
	local root = Workspace:FindFirstChild("MineCave")
	assert(root, "build the cave first")
	C.dress(root)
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
	end

	-- crates and barrels left by the miners
	for _, spot in C.STORES do
		stores(props, spot[1], spot[2], spot[3])
	end

	-- cold crystal glints in the dark parts
	local glints: { { chamber: string, dir: Vector3, up: number, from: Vector3? } } = {
		{ chamber = "GreatHollow", dir = Vector3.new(-1, 0.7, 0.3), up = 14 },
		{ chamber = "GreatHollow", dir = Vector3.new(1, 0.6, -0.3), up = 12 },
		{
			chamber = "GreatHollow",
			dir = Vector3.new(0.6, 0.15, -1),
			up = 3,
			from = Vector3.new(84, 0, -716),
		},
		{ chamber = "WestHall", dir = Vector3.new(0.3, 0.6, 1), up = 3 },
		{ chamber = "WestHall", dir = Vector3.new(-1, 0.4, -0.6), up = 6 },
		{ chamber = "EastHall", dir = Vector3.new(-0.4, 0.5, 1), up = 3 },
		{ chamber = "EastHall", dir = Vector3.new(0.7, 0.7, -0.8), up = 8 },
	}
	for _, spec in glints do
		local c = chamberNamed(spec.chamber)
		local spot, normal = wallSpot(c, spec.dir, spec.up, spec.from)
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
	-- rock shapes, stalactites, moss and plants, timber, the light shaft
	C.dress(root)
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
