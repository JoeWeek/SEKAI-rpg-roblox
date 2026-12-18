--!strict
-- PlantMesh: crop plants built from code as EditableMeshes with vertex
-- colours, then published as Mesh assets so the fields can use them like
-- any other mesh. Lives in SEKAI as ServerStorage.ItemKit.PlantMesh (this
-- file is the master copy; it isn't synced by Rojo).
--
--   local P = require(game.ServerStorage.ItemKit.PlantMesh)
--   local mesh = P.corn(seed)        -- ripe corn: stalk, leaves, ears, tassel
--   local mesh = P.cornYoung(seed)   -- young corn: stalk and leaves only
--   local mesh = P.cornClump(seed, young?)  -- two plants a step apart along
--                                    the mesh's Z (the fields' rows run
--                                    along Z, so place them unturned)
--   local part = P.preview(mesh)     -- a MeshPart to look at (not saveable)
--   local uri = P.publish(mesh, "CornPlant_A")  -- "rbxassetid://..."
--
-- Studs, +Y up, the plant's foot at the origin while building (publish
-- centres it). Front faces wind
-- counter-clockwise; leaves and husk flaps are two-sided (a front copy and
-- a back copy, each with its own normals).

local AssetService = game:GetService("AssetService")

local P = {}

type Builder = {
	em: EditableMesh,
	colors: { [number]: number },
	vcolor: { [number]: number },
	pos: { [number]: Vector3 },
	rng: Random,
	-- where the plant being built stands in the mesh, and its size
	offset: Vector3,
	scale: number,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Ripe corn
local STALK = rgb(122, 138, 72)
local STALK_FOOT = rgb(124, 110, 68)
local NODE = rgb(88, 102, 54)
local LEAF_BASE = rgb(76, 106, 50)
local LEAF_MID = rgb(102, 134, 64)
local LEAF_TIP = rgb(132, 146, 78)
local LEAF_DRY = rgb(156, 138, 88) -- the lowest leaves' tips
local MIDRIB = rgb(146, 156, 104)
local HUSK = rgb(146, 150, 90)
local HUSK_TIP = rgb(172, 162, 106)
local KERNEL = rgb(206, 166, 72)
local KERNEL_DARK = rgb(178, 136, 56)
local SILK = rgb(126, 78, 46)
local TASSEL = rgb(180, 162, 110)
local TASSEL_DARK = rgb(146, 124, 82)
local ROOT = rgb(150, 128, 86)
-- Young corn: fresher, no drying
local YOUNG_BASE = rgb(82, 120, 54)
local YOUNG_MID = rgb(106, 144, 64)
local YOUNG_TIP = rgb(130, 158, 76)

local function newBuilder(seed: number): Builder
	return {
		em = AssetService:CreateEditableMesh(),
		colors = {},
		vcolor = {},
		pos = {},
		rng = Random.new(seed),
		offset = Vector3.zero,
		scale = 1,
	}
end

local function colorId(b: Builder, c: Color3): number
	local key = math.floor(c.R * 255 + 0.5) * 65536
		+ math.floor(c.G * 255 + 0.5) * 256
		+ math.floor(c.B * 255 + 0.5)
	local id = b.colors[key]
	if id == nil then
		id = b.em:AddColor(c, 1)
		b.colors[key] = id
	end
	return id
end

local function vert(b: Builder, p: Vector3, c: Color3): number
	p = b.offset + p * b.scale
	local id = b.em:AddVertex(p)
	b.vcolor[id] = colorId(b, c)
	b.pos[id] = p
	return id
end

-- A triangle facing `want` (its winding is flipped if it faces away).
local function tri(b: Builder, x: number, y: number, z: number, want: Vector3)
	local px, py, pz = b.pos[x], b.pos[y], b.pos[z]
	local normal = (py - px):Cross(pz - px)
	if normal:Dot(want) < 0 then
		y, z = z, y
	end
	local face = b.em:AddTriangle(x, y, z)
	b.em:SetFaceColors(face, { b.vcolor[x], b.vcolor[y], b.vcolor[z] })
end

local function quad(b: Builder, a: number, c: number, d: number, e: number, want: Vector3)
	tri(b, a, c, d, want)
	tri(b, a, d, e, want)
end

-- A frame across a path: a side vector at right angles to `t`, carried on
-- from the last one so tubes don't twist.
local function sideFor(t: Vector3, previous: Vector3?): Vector3
	if previous then
		local carried = previous - t * previous:Dot(t)
		if carried.Magnitude > 1e-3 then
			return carried.Unit
		end
	end
	local ref = if math.abs(t.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	return t:Cross(ref).Unit
end

local function tangentAt(points: { Vector3 }, i: number): Vector3
	local n = #points
	local a = points[math.max(1, i - 1)]
	local c = points[math.min(n, i + 1)]
	local d = c - a
	return if d.Magnitude > 1e-4 then d.Unit else Vector3.yAxis
end

export type TubePoint = { p: Vector3, r: number, c: Color3 }

-- A round tube through `points`, `sides` round, closed at the far end.
local function tube(b: Builder, points: { TubePoint }, sides: number)
	local path = {}
	for i, point in points do
		path[i] = point.p
	end
	local rings: { { number } } = {}
	local dirs: { { Vector3 } } = {}
	local side: Vector3? = nil
	for i, point in points do
		local t = tangentAt(path, i)
		local s = sideFor(t, side)
		side = s
		local up = t:Cross(s).Unit
		local ring, dir = {}, {}
		for k = 0, sides - 1 do
			local angle = k / sides * math.pi * 2
			local offset = s * math.cos(angle) + up * math.sin(angle)
			table.insert(ring, vert(b, point.p + offset * point.r, point.c))
			table.insert(dir, offset)
		end
		rings[i] = ring
		dirs[i] = dir
	end
	for i = 1, #points - 1 do
		local r0, r1 = rings[i], rings[i + 1]
		for k = 1, sides do
			local k2 = k % sides + 1
			local want = dirs[i][k] + dirs[i][k2]
			quad(b, r0[k], r0[k2], r1[k2], r1[k], want)
		end
	end
	-- Close the far end with a point.
	local last = points[#points]
	local tip = vert(b, last.p + tangentAt(path, #points) * last.r * 0.6, last.c)
	local ring = rings[#points]
	for k = 1, sides do
		local k2 = k % sides + 1
		tri(b, ring[k], ring[k2], tip, tangentAt(path, #points))
	end
end

export type RibbonPoint = {
	p: Vector3,
	side: Vector3, -- across the ribbon (unit)
	width: number, -- half width
	fold: number, -- how far the edges rise above the midrib (a V channel)
	c: Color3, -- upper side
	back: Color3, -- under side
	rib: Color3?, -- the midrib's colour on the upper side
}

-- A two-sided ribbon (a leaf or a husk flap): three vertices across (edge,
-- midrib, edge), the edges lifted along the upper side's normal.
local function ribbon(b: Builder, points: { RibbonPoint })
	local path = {}
	for i, point in points do
		path[i] = point.p
	end
	for _, faceUp in { true, false } do
		local rows: { { number } } = {}
		local normals: { Vector3 } = {}
		for i, point in points do
			local t = tangentAt(path, i)
			local n = point.side:Cross(t)
			n = if n.Magnitude > 1e-4 then n.Unit else Vector3.yAxis
			normals[i] = n
			local lift = n * point.fold
			local color = if faceUp then point.c else point.back
			local rib = if faceUp and point.rib then point.rib else color
			-- the back copy sits a hair below, so the two never fight
			local shift = if faceUp then Vector3.zero else -n * 0.004
			rows[i] = {
				vert(b, point.p + point.side * point.width + lift + shift, color),
				vert(b, point.p + shift, rib),
				vert(b, point.p - point.side * point.width + lift + shift, color),
			}
		end
		for i = 1, #points - 1 do
			local a, c = rows[i], rows[i + 1]
			local want = (normals[i] + normals[i + 1]) * (if faceUp then 1 else -1)
			quad(b, a[1], a[2], c[2], c[1], want)
			quad(b, a[2], a[3], c[3], c[2], want)
		end
	end
end

local function lerpColor(a: Color3, c: Color3, t: number): Color3
	return a:Lerp(c, math.clamp(t, 0, 1))
end

local function greyer(c: Color3, amount: number): Color3
	return c:Lerp(Color3.fromRGB(170, 170, 150), amount)
end

export type LeafSpec = {
	base: Vector3,
	yaw: number,
	length: number,
	width: number,
	rise: number, -- radians from straight up where it leaves the stalk
	droop: number, -- radians from straight up at the tip (> pi/2 hangs down)
	bend: number, -- how late the arc happens (1 even, 2 late)
	twist: number, -- radians of twist along the leaf
	segments: number,
	baseColor: Color3,
	midColor: Color3,
	tipColor: Color3,
}

local function leaf(b: Builder, spec: LeafSpec)
	local out = Vector3.new(math.cos(spec.yaw), 0, math.sin(spec.yaw))
	local across = Vector3.new(-math.sin(spec.yaw), 0, math.cos(spec.yaw))
	local wander = b.rng:NextNumber(-0.25, 0.25)
	local points: { RibbonPoint } = {}
	local p = spec.base
	local step = spec.length / spec.segments
	for i = 0, spec.segments do
		local s = i / spec.segments
		local angle = spec.rise + (spec.droop - spec.rise) * s ^ spec.bend
		local dir = out * math.sin(angle) + Vector3.yAxis * math.cos(angle) + across * wander * s
		dir = dir.Unit
		local twist = spec.twist * s
		local side = (
			across * math.cos(twist)
			+ Vector3.new(0, 1, 0):Cross(across) * math.sin(twist) * 0.6
		)
		side = (side - dir * side:Dot(dir)).Unit
		local width = spec.width * math.min(1, 0.45 + s * 2.6) * (1 - s ^ 3) ^ 0.8
		local color = if s < 0.5
			then lerpColor(spec.baseColor, spec.midColor, s * 2)
			else lerpColor(spec.midColor, spec.tipColor, (s - 0.5) * 2)
		table.insert(points, {
			p = p,
			side = side,
			width = math.max(width, 0.004),
			fold = width * 0.32,
			c = color,
			back = greyer(color, 0.18),
			rib = lerpColor(color, MIDRIB, 0.55),
		})
		p += dir * step
	end
	ribbon(b, points)
end

-- The stalk: a slightly leaning, tapering tube with swollen nodes. Returns
-- its centre line (height -> point) and radius at a height.
local function stalk(
	b: Builder,
	height: number,
	footRadius: number,
	topRadius: number,
	nodes: { number },
	color: Color3
): ((number) -> Vector3, (number) -> number)
	local lean = Vector3.new(b.rng:NextNumber(-1, 1), 0, b.rng:NextNumber(-1, 1)) * 0.05
	local sway = b.rng:NextNumber(0, math.pi * 2)
	local function at(h: number): Vector3
		local s = h / height
		return Vector3.new(0, h, 0)
			+ lean * h
			+ Vector3.new(math.cos(sway), 0, math.sin(sway)) * (s * s * 0.12)
	end
	local function radius(h: number): number
		local s = math.clamp(h / height, 0, 1)
		local r = footRadius + (topRadius - footRadius) * s
		for _, node in nodes do
			local d = math.abs(h - node)
			if d < 0.09 then
				r *= 1 + 0.18 * (1 - d / 0.09)
			end
		end
		return r
	end
	local points: { TubePoint } = {}
	local count = math.ceil(height / 0.12)
	for i = 0, count do
		local h = height * i / count
		local nearNode = false
		for _, node in nodes do
			if math.abs(h - node) < 0.06 then
				nearNode = true
			end
		end
		local c = if h < 0.4 then lerpColor(STALK_FOOT, color, h / 0.4) else color
		table.insert(points, { p = at(h), r = radius(h), c = if nearNode then NODE else c })
	end
	tube(b, points, 7)
	return at, radius
end

-- Brace roots: short props from the foot of the stalk into the soil.
local function braceRoots(b: Builder, at: (number) -> Vector3, count: number)
	for i = 1, count do
		local yaw = (i / count) * math.pi * 2 + b.rng:NextNumber(-0.3, 0.3)
		local out = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local start = at(b.rng:NextNumber(0.12, 0.3))
		local points: { TubePoint } = {}
		for k = 0, 4 do
			local s = k / 4
			table.insert(points, {
				p = start + out * (0.06 + s * 0.3) + Vector3.new(0, -s * (start.Y + 0.05), 0),
				r = 0.028 * (1 - s * 0.5),
				c = ROOT,
			})
		end
		tube(b, points, 4)
	end
end

-- An ear of corn on a short shank, leaning out from the stalk: husk over
-- the lower part, the cob's kernels showing at the top, two husk flaps
-- peeling back, and silk.
local function ear(b: Builder, from: Vector3, yaw: number, length: number, radius: number)
	local out = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local lean = math.rad(b.rng:NextNumber(22, 32))
	local axis = (out * math.sin(lean) + Vector3.yAxis * math.cos(lean)).Unit
	-- shank
	local shankEnd = from + out * 0.12 + axis * 0.1
	tube(b, {
		{ p = from, r = radius * 0.4, c = STALK },
		{ p = shankEnd, r = radius * 0.45, c = HUSK },
	}, 5)
	local base = shankEnd
	local function profile(u: number): number
		-- fat near the base, tapering to a blunt point
		return radius * math.sin(math.pi * (0.12 + 0.88 * u)) ^ 0.55 * (1 - 0.25 * u)
	end
	-- cob with kernels (only the top shows)
	local cob: { TubePoint } = {}
	for k = 0, 8 do
		local u = k / 8
		table.insert(cob, {
			p = base + axis * (length * u),
			r = profile(u) * 0.92,
			c = if k % 2 == 0 then KERNEL else KERNEL_DARK,
		})
	end
	tube(b, cob, 8)
	-- husk wrapping the lower 70%
	local husk: { TubePoint } = {}
	for k = 0, 7 do
		local u = k / 7 * 0.72
		table.insert(husk, {
			p = base + axis * (length * u - 0.01),
			r = profile(u) + 0.022,
			c = lerpColor(HUSK, HUSK_TIP, u),
		})
	end
	tube(b, husk, 8)
	-- husk flaps peeling back from the top of the husk
	local sideways = axis:Cross(out).Unit
	for f = 1, 3 do
		local turn = (f / 3) * math.pi * 2 + b.rng:NextNumber(-0.3, 0.3)
		local radial = (out * math.cos(turn) + sideways * math.sin(turn))
		radial = (radial - axis * radial:Dot(axis)).Unit
		local across = axis:Cross(radial).Unit
		local start = base + axis * (length * 0.68) + radial * (profile(0.68) + 0.02)
		local points: { RibbonPoint } = {}
		for k = 0, 4 do
			local s = k / 4
			local dir = (axis * math.cos(s * 1.2) + radial * math.sin(s * 1.2)).Unit
			local width = 0.07 * (1 - s * 0.85)
			table.insert(points, {
				p = start + dir * (s * 0.32),
				side = across,
				width = width,
				fold = width * 0.2,
				c = lerpColor(HUSK, HUSK_TIP, 0.5 + s * 0.5),
				back = greyer(HUSK_TIP, 0.1),
			})
		end
		ribbon(b, points)
	end
	-- silk: a few thin strands from the tip, falling over
	local tip = base + axis * length
	for _ = 1, 5 do
		local turn = b.rng:NextNumber(0, math.pi * 2)
		local spread = (out * math.cos(turn) + sideways * math.sin(turn)) * 0.06
		local points: { TubePoint } = {}
		for k = 0, 3 do
			local u = k / 3
			table.insert(points, {
				p = tip
					+ axis * (u * 0.16)
					+ spread * (1 + u * 2)
					+ Vector3.new(0, -u * u * 0.18, 0),
				r = 0.014,
				c = SILK,
			})
		end
		tube(b, points, 3)
	end
end

-- The tassel: a central spike and drooping side branches of pale flowers.
local function tassel(b: Builder, top: Vector3, length: number)
	local spike: { TubePoint } = {}
	local lean = Vector3.new(b.rng:NextNumber(-1, 1), 0, b.rng:NextNumber(-1, 1)) * 0.08
	for k = 0, 6 do
		local u = k / 6
		table.insert(spike, {
			p = top + Vector3.new(0, length * u, 0) + lean * u * u,
			r = 0.032 * (1 - u * 0.7),
			c = lerpColor(TASSEL_DARK, TASSEL, u),
		})
	end
	tube(b, spike, 5)
	local branches = 8
	for i = 1, branches do
		local yaw = (i / branches) * math.pi * 2 + b.rng:NextNumber(-0.35, 0.35)
		local out = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local from = top + Vector3.new(0, length * b.rng:NextNumber(0.08, 0.38), 0)
		local reach = length * b.rng:NextNumber(0.55, 0.85)
		local rise = math.rad(b.rng:NextNumber(30, 48))
		local droop = math.rad(b.rng:NextNumber(95, 125))
		local points: { TubePoint } = {}
		local p = from
		for k = 0, 6 do
			local s = k / 6
			table.insert(points, {
				p = p,
				r = 0.02 * (1 - s * 0.6),
				c = lerpColor(TASSEL_DARK, TASSEL, 0.4 + s * 0.6),
			})
			local angle = rise + (droop - rise) * s * s
			p += (out * math.sin(angle) + Vector3.yAxis * math.cos(angle)) * (reach / 6)
		end
		tube(b, points, 4)
	end
end

-- Leaf `i` of `count` up a plant: how long, how wide and how it hangs.
local function leafSpecs(
	b: Builder,
	count: number,
	_stalkHeight: number,
	firstAt: number,
	lastAt: number,
	maxLength: number,
	maxWidth: number,
	young: boolean
): {
	{
		h: number,
		yaw: number,
		length: number,
		width: number,
		rise: number,
		droop: number,
	}
}
	local list = {}
	local yaw = b.rng:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local s = (i - 1) / math.max(1, count - 1)
		-- nodes closer together near the bottom
		local h = firstAt + (lastAt - firstAt) * s ^ 1.25
		local bell = math.sin(math.pi * (0.2 + 0.75 * s))
		local length = maxLength * (0.5 + 0.5 * bell) * b.rng:NextNumber(0.9, 1.08)
		if young then
			length = maxLength * (0.6 + 0.4 * math.sin(math.pi * (0.35 + 0.6 * s)))
		end
		local width = maxWidth * (0.7 + 0.3 * bell)
		local rise = math.rad(b.rng:NextNumber(18, 32) + (if young then -6 else 0))
		local droop = math.rad(
			(if young then 78 + (1 - s) * 30 else 92 + (1 - s) * 46) + b.rng:NextNumber(-10, 10)
		)
		yaw += math.pi + b.rng:NextNumber(-0.55, 0.55)
		table.insert(
			list,
			{ h = h, yaw = yaw, length = length, width = width, rise = rise, droop = droop }
		)
	end
	return list
end

-- A ripe corn plant about 7.3 studs tall (tassel included), into `b`.
local function cornInto(b: Builder)
	local height = 6.2
	local count = 13
	local specs = leafSpecs(b, count, height, 0.5, 5.75, 3.0, 0.23, false)
	local nodes = {}
	for _, spec in specs do
		table.insert(nodes, spec.h)
	end
	local at, radius = stalk(b, height, 0.12, 0.055, nodes, STALK)
	braceRoots(b, at, 6)
	for i, spec in specs do
		local s = (i - 1) / (count - 1)
		local dry = if i <= 2 then 0.85 else (if i <= 4 then 0.35 else 0)
		local out = Vector3.new(math.cos(spec.yaw), 0, math.sin(spec.yaw))
		leaf(b, {
			base = at(spec.h) + out * radius(spec.h) * 0.8,
			yaw = spec.yaw,
			length = spec.length,
			width = spec.width,
			rise = spec.rise,
			droop = spec.droop,
			bend = 1.6,
			twist = b.rng:NextNumber(-0.6, 0.6),
			segments = 9,
			baseColor = LEAF_BASE,
			midColor = lerpColor(LEAF_MID, LEAF_TIP, s * 0.3),
			tipColor = lerpColor(LEAF_TIP, LEAF_DRY, dry),
		})
	end
	-- One or two ears in the leaf axils about halfway up.
	local earNode = specs[6]
	ear(b, at(earNode.h + 0.05), earNode.yaw + 0.35, 1.25, 0.16)
	if b.rng:NextNumber() < 0.65 then
		local second = specs[7]
		ear(b, at(second.h + 0.05), second.yaw - 0.35, 1.0, 0.13)
	end
	tassel(b, at(height), 1.15)
end

function P.corn(seed: number): EditableMesh
	local b = newBuilder(seed)
	cornInto(b)
	return b.em
end

-- A young corn plant about 3.4 studs tall: stalk and leaves, a funnel of
-- new leaves at the top, no ears and no tassel yet. Into `b`.
local function cornYoungInto(b: Builder)
	local height = 2.4
	local count = 8
	local specs = leafSpecs(b, count, height, 0.3, 2.3, 1.9, 0.16, true)
	local nodes = {}
	for _, spec in specs do
		table.insert(nodes, spec.h)
	end
	local at, radius = stalk(b, height, 0.09, 0.06, nodes, rgb(100, 128, 60))
	for i, spec in specs do
		local s = (i - 1) / (count - 1)
		local out = Vector3.new(math.cos(spec.yaw), 0, math.sin(spec.yaw))
		leaf(b, {
			base = at(spec.h) + out * radius(spec.h) * 0.8,
			yaw = spec.yaw,
			length = spec.length,
			width = spec.width,
			rise = spec.rise,
			droop = spec.droop,
			bend = 1.4,
			twist = b.rng:NextNumber(-0.5, 0.5),
			segments = 8,
			baseColor = YOUNG_BASE,
			midColor = YOUNG_MID,
			tipColor = lerpColor(YOUNG_TIP, LEAF_TIP, (1 - s) * 0.3),
		})
	end
	-- the whorl: a few tightly rolled leaves standing up out of the top
	for k = 1, 3 do
		local yaw = b.rng:NextNumber(0, math.pi * 2)
		leaf(b, {
			base = at(height),
			yaw = yaw,
			length = 0.9 - k * 0.15,
			width = 0.08,
			rise = math.rad(4 + k * 5),
			droop = math.rad(28 + k * 10),
			bend = 1.5,
			twist = 0.4,
			segments = 5,
			baseColor = YOUNG_MID,
			midColor = YOUNG_TIP,
			tipColor = YOUNG_TIP,
		})
	end
end

function P.cornYoung(seed: number): EditableMesh
	local b = newBuilder(seed)
	cornYoungInto(b)
	return b.em
end

-- Two plants in one mesh, a step apart along Z (a bit of the row), the
-- second a little shorter or taller. The fields plant one every 3.3 studs
-- down each row, so a pair makes the rows read as dense as real corn.
function P.cornClump(seed: number, young: boolean?): EditableMesh
	local b = newBuilder(seed)
	local gap = if young then 0.75 else 0.85
	for i, z in { -gap, gap } do
		b.offset = Vector3.new(b.rng:NextNumber(-0.25, 0.25), 0, z + b.rng:NextNumber(-0.15, 0.15))
		b.scale = if i == 1 then 1 else b.rng:NextNumber(0.86, 0.97)
		if young then
			cornYoungInto(b)
		else
			cornInto(b)
		end
	end
	return b.em
end

-- A MeshPart showing `mesh` right away (EditableMesh-backed: fine to look
-- at, but it isn't saved with the place).
function P.preview(mesh: EditableMesh): MeshPart
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
	part.Anchored = true
	return part
end

-- Moves `mesh` so the middle of its bounds is at the origin. Studio now
-- draws a published mesh around its own origin rather than its middle, so
-- a plant built foot-at-origin would float half its height above its part.
function P.center(mesh: EditableMesh)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, v in mesh:GetVertices() do
		local p = mesh:GetPosition(v)
		low, high = low:Min(p), high:Max(p)
	end
	local middle = (low + high) / 2
	for _, v in mesh:GetVertices() do
		mesh:SetPosition(v, mesh:GetPosition(v) - middle)
	end
end

-- Uploads `mesh` as a Mesh asset owned by the signed-in Studio user and
-- returns its "rbxassetid://..." id. The mesh is centred first (P.center).
function P.publish(mesh: EditableMesh, name: string): string
	P.center(mesh)
	local content =
		AssetService:CreatePlatformContentAsync(mesh, Enum.AssetType.Mesh, { Name = name })
	local uri = content.Uri
	assert(uri ~= nil, "no asset id came back")
	return (string.match(uri, "^(rbxassetid://%d+)") or uri) :: string
end

return P
