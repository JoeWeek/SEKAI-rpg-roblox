--!nocheck
-- BuildingKit.Interiors: a Studio build tool, not game code (Rojo doesn't
-- sync this folder). This file is the master copy. Paste it into
-- ServerStorage.BuildingKit.Interiors in ModelBank, or ServerStorage.Interiors
-- in SEKAI, as a ModuleScript.
-- Warm, lived-in ground floors for the buildings players walk into, with the
-- front doors standing open. Self-contained: it needs no other module, so the
-- same script runs in ModelBank and in SEKAI.
--
-- Lot space, as in Kit: the origin is the pad centre at ground level and the
-- door side faces -Z, so a design works on its model wherever it stands.
--
-- From the command bar (in SEKAI the module is ServerStorage.Interiors):
--   local I = require(game.ServerStorage.BuildingKit.Interiors:Clone())
--   I.build(workspace.Buildings.Inn)     -- one building (rebuilds if it has one)
--   I.buildAll(workspace.Buildings)      -- every building in I.DESIGNS
--   I.remove(workspace.Buildings.Inn)    -- take it out and close the doors again
--
-- Each interior is a sub-model "Interior". The counter is a model named
-- "ServiceCounter"; the spot behind it is an invisible part "NpcSpot" (facing
-- the room, attributes Role and Building) for the shopkeeper NPC. Door and wall
-- pieces cut away for doorways wait in ServerStorage.InteriorBackup.<model>.

local ServerStorage = game:GetService("ServerStorage")

local I = {}
local M = Enum.Material
local C = Color3.fromRGB

local P = {
	timber = C(56, 42, 33),
	planks = C(84, 64, 47),
	planksDark = C(60, 46, 35),
	planksWarm = C(104, 76, 52),
	door = C(66, 47, 34),
	iron = C(40, 40, 44),
	brass = C(150, 118, 64),
	stone = C(110, 106, 98),
	stoneDark = C(82, 80, 76),
	dark = C(22, 20, 19),
	soot = C(30, 27, 25),
	parchment = C(196, 178, 140),
	cloth = { C(106, 50, 45), C(68, 80, 86), C(136, 112, 68), C(90, 96, 70), C(120, 84, 60) },
	rug = { C(112, 52, 44), C(74, 62, 92), C(110, 82, 50), C(58, 76, 70) },
	book = { C(96, 42, 38), C(52, 64, 82), C(72, 86, 58), C(118, 92, 52), C(70, 50, 72), C(60, 44, 34), C(128, 116, 92) },
	glass = { C(78, 108, 72), C(122, 50, 48), C(150, 106, 50), C(66, 84, 112), C(100, 74, 112), C(160, 150, 120) },
	flame = C(255, 168, 82),
	ember = C(222, 98, 40),
	gold = C(196, 160, 72),
	steel = C(140, 142, 148),
	leaf = C(66, 84, 52),
	bread = C(160, 110, 62),
	cheese = C(196, 160, 80),
	apple = C(140, 46, 40),
	sack = C(150, 132, 100),
	wax = C(214, 204, 176),
	leather = C(86, 58, 40),
	terracotta = C(120, 72, 54),
}
I.PAL = P
local WARM = C(255, 178, 112)
local EMBER = C(255, 132, 64)
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local EPS = 0.02

---------------------------------------------------------------- builder

local B = {}
B.__index = B

function B:rand()
	self.seed = (self.seed * 16807) % 2147483647
	return self.seed / 2147483647
end

-- switch the sub-model new parts go into (nil = the Interior model itself)
function B:into(name)
	if not name then
		self.cur = self.root
		return self.root
	end
	local g = self.root:FindFirstChild(name)
	if not g then
		g = Instance.new("Model")
		g.Name = name
		g.Parent = self.root
	end
	self.cur = g
	return g
end

local function mk(self, class, size, cf, color, mat, deco)
	local p = Instance.new(class)
	p.Anchored = true
	p.Size = size
	p.CFrame = self.O * cf
	p.Color = color or P.planks
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if deco then
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
	end
	p.Parent = self.cur
	self.n += 1
	return p
end

function B:box(size, cf, color, mat, deco)
	return mk(self, "Part", size, cf, color, mat, deco)
end

function B:wedge(size, cf, color, mat, deco)
	return mk(self, "WedgePart", size, cf, color, mat, deco)
end

-- cylinder with its axis along cf's X
function B:cyl(len, dia, cf, color, mat, deco)
	local p = mk(self, "Part", Vector3.new(len, dia, dia), cf, color, mat, deco)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- upright cylinder; pos = its centre
function B:vcyl(h, dia, pos, color, mat, deco)
	return self:cyl(h, dia, CFrame.new(pos) * UPRIGHT, color, mat, deco)
end

function B:ball(dia, pos, color, mat, deco)
	local p = mk(self, "Part", Vector3.one * dia, CFrame.new(pos), color, mat, deco)
	p.Shape = Enum.PartType.Ball
	return p
end

function B:light(p, range, brightness, shadows, color)
	local l = Instance.new("PointLight")
	l.Color = color or WARM
	l.Range = range or 16
	l.Brightness = brightness or 1
	l.Shadows = shadows == true
	l.Parent = p
	return l
end

-- a point on the floor
function B:at(x, z)
	return Vector3.new(x, self.F, z)
end

-- floor-level CFrame at (x, z) turned by yaw degrees (0 = facing -Z)
function B:cf(x, z, yaw)
	return CFrame.new(x, self.F, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- a CFrame on the inner face of a wall at floor level, LookVector into the room,
-- local X running along the wall; `along` is x for front/back walls, z for side walls
function B:wall(side, along)
	local R, F = self.R, self.F
	if side == "back" then
		return CFrame.new(along, F, R.z1)
	elseif side == "front" then
		return CFrame.new(along, F, R.z0) * CFrame.Angles(0, math.pi, 0)
	elseif side == "left" then
		return CFrame.new(R.x0, F, along) * CFrame.Angles(0, -math.pi / 2, 0)
	else
		return CFrame.new(R.x1, F, along) * CFrame.Angles(0, math.pi / 2, 0)
	end
end

---------------------------------------------------------------- the room

function B:floor(color, mat)
	local R = self.R
	self:box(Vector3.new(R.x1 - R.x0, 0.2, R.z1 - R.z0), CFrame.new((R.x0 + R.x1) / 2, R.y + 0.1, (R.z0 + R.z1) / 2),
		color or P.planks, mat or M.WoodPlanks)
end

-- boarded ceiling at the top of the ground storey, with beams across the short span
function B:ceiling(o)
	o = o or {}
	local R = self.R
	local w, d = R.x1 - R.x0, R.z1 - R.z0
	local cx, cz = (R.x0 + R.x1) / 2, (R.z0 + R.z1) / 2
	self:box(Vector3.new(w, 0.3, d), CFrame.new(cx, R.top - 0.15, cz), o.color or P.planksDark, o.mat or M.WoodPlanks)
	local spacing = o.spacing or 6
	local by = R.top - 0.3 - 0.45
	if w >= d then
		local n = math.max(1, math.floor(w / spacing))
		for i = 1, n do
			self:box(Vector3.new(0.9, 0.9, d), CFrame.new(R.x0 + w * i / (n + 1), by, cz), o.beam or P.timber, M.Wood, true)
		end
	else
		local n = math.max(1, math.floor(d / spacing))
		for i = 1, n do
			self:box(Vector3.new(w, 0.9, 0.9), CFrame.new(cx, by, R.z0 + d * i / (n + 1)), o.beam or P.timber, M.Wood, true)
		end
	end
end

-- a level slab, top at the interior floor (vestibules with no floor under them)
function B:slab(x0, x1, z0, z1, color, mat)
	local top = self.F
	self:box(Vector3.new(x1 - x0, top + 1, z1 - z0), CFrame.new((x0 + x1) / 2, (top - 1) / 2, (z0 + z1) / 2), color or P.stoneDark, mat or M.Slate)
end

function B:rug(x, z, w, d, color, yaw)
	local cf = CFrame.new(x, self.F + 0.03, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	self:box(Vector3.new(w, 0.06, d), cf, color:Lerp(P.dark, 0.4), M.Fabric, true)
	self:box(Vector3.new(w - 0.9, 0.06, d - 0.9), cf * CFrame.new(0, 0.015, 0), color, M.Fabric, true)
end

-- the front door standing open into the room (hinged at the jambs)
function B:openDoor(d)
	local t = d.t or 1
	local zi = d.z + t / 2
	local ang = math.rad(d.angle or 76)
	local lw = d.double and (d.w / 2 - 0.1) or (d.w - 0.15)
	local leaves = d.double and { { d.x - d.w / 2, 1 }, { d.x + d.w / 2, -1 } } or { { d.x - d.w / 2, 1 } }
	local h = d.h - 0.15
	for _, lf in ipairs(leaves) do
		local s = lf[2]
		local dir = Vector3.new(s * math.cos(ang), 0, math.sin(ang))
		local hinge = Vector3.new(lf[1] + s * 0.25, self.R.y, zi + 0.2)
		local cf = CFrame.fromMatrix(hinge + dir * (lw / 2) + Vector3.new(0, h / 2 + 0.05, 0), dir, Vector3.yAxis)
		self:box(Vector3.new(lw, h, 0.32), cf, d.color or P.door, M.Wood)
		for _, f in ipairs({ 0.2, 0.78 }) do
			self:box(Vector3.new(lw - 0.5, 0.28, 0.42), cf * CFrame.new(0, (f - 0.5) * h, 0), P.iron, M.Metal, true)
		end
	end
end

---------------------------------------------------------------- furniture

-- trestle table; cf at the floor centre
function B:table(cf, w, d, h, o)
	o = o or {}
	h = h or 3
	self:box(Vector3.new(w, 0.3, d), cf * CFrame.new(0, h - 0.15, 0), o.color or P.planksWarm, M.Wood)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.4, h - 0.3, d - 0.7), cf * CFrame.new(s * (w / 2 - 0.8), (h - 0.3) / 2, 0), o.leg or P.timber, M.Wood)
	end
	return h
end

function B:roundTable(pos, dia, h)
	h = h or 3
	self:vcyl(0.3, dia, pos + Vector3.new(0, h - 0.15, 0), P.planksWarm, M.Wood)
	self:vcyl(h - 0.3, 0.5, pos + Vector3.new(0, (h - 0.3) / 2, 0), P.timber, M.Wood)
	self:vcyl(0.25, dia * 0.5, pos + Vector3.new(0, 0.125, 0), P.timber, M.Wood)
	return h
end

function B:stool(pos)
	self:vcyl(0.25, 1.3, pos + Vector3.new(0, 1.95, 0), P.planksWarm, M.Wood)
	self:vcyl(1.85, 0.35, pos + Vector3.new(0, 0.92, 0), P.timber, M.Wood)
end

-- stools around a round table at angles (degrees)
function B:stoolsAround(pos, r, angles)
	for _, a in ipairs(angles) do
		local t = math.rad(a)
		self:stool(pos + Vector3.new(math.cos(t) * r, 0, math.sin(t) * r))
	end
end

-- bench along cf's X
function B:bench(cf, len)
	self:box(Vector3.new(len, 0.3, 1.1), cf * CFrame.new(0, 1.75, 0), P.planksWarm, M.Wood)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.3, 1.6, 0.9), cf * CFrame.new(s * (len / 2 - 0.6), 0.8, 0), P.timber, M.Wood)
	end
end

-- chair; cf LookVector = the way the sitter faces
function B:chair(cf, color)
	self:box(Vector3.new(1.6, 0.25, 1.6), cf * CFrame.new(0, 1.8, 0), color or P.planksWarm, M.Wood)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.22, 1.7, 1.4), cf * CFrame.new(s * 0.68, 0.85, 0), P.timber, M.Wood)
	end
	self:box(Vector3.new(1.6, 2.3, 0.22), cf * CFrame.new(0, 3.0, 0.72), color or P.planksWarm, M.Wood)
end

function B:armchair(cf, color)
	self:box(Vector3.new(2.4, 1.7, 2.3), cf * CFrame.new(0, 0.85, 0), color, M.Fabric)
	self:box(Vector3.new(2.4, 2.4, 0.6), cf * CFrame.new(0, 2.7, 0.85), color, M.Fabric)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.5, 0.9, 2.3), cf * CFrame.new(s * 1.0, 2.1, 0), color:Lerp(P.dark, 0.2), M.Fabric)
	end
end

-- the shop counter; cf at the floor centre, LookVector = the customers' side
function B:counter(cf, len, depth, o)
	o = o or {}
	local keep = self.cur
	local m = Instance.new("Model")
	m.Name = "ServiceCounter"
	m.Parent = self.cur
	self.cur = m
	local h = o.h or 3.4
	self:box(Vector3.new(len, h - 0.7, depth), cf * CFrame.new(0, 0.45 + (h - 0.7) / 2, 0), o.color or P.planks, M.WoodPlanks)
	self:box(Vector3.new(len + 0.3, 0.25, depth + 0.5), cf * CFrame.new(0, h - 0.125, -0.15), o.top or P.planksWarm, M.Wood)
	self:box(Vector3.new(len + 0.1, 0.45, depth + 0.1), cf * CFrame.new(0, 0.225, 0), P.planksDark, M.Wood)
	local n = math.max(2, math.floor(len / 3))
	for i = 1, n - 1 do
		self:box(Vector3.new(0.3, h - 1.0, 0.16), cf * CFrame.new(-len / 2 + len * i / n, 0.45 + (h - 1.0) / 2, -depth / 2 - 0.06), P.timber, M.Wood, true)
	end
	self.cur = keep
	return h
end

-- invisible marker where the shopkeeper NPC stands, facing `look`
function B:npcSpot(pos, look, role)
	local p = self:box(Vector3.new(2, 0.2, 2), CFrame.lookAt(pos + Vector3.new(0, 0.1, 0), Vector3.new(look.X, pos.Y + 0.1, look.Z)),
		C(80, 160, 120), M.SmoothPlastic, true)
	p.Name = "NpcSpot"
	p.Transparency = 1
	p.CastShadow = false
	p:SetAttribute("Role", role)
	p:SetAttribute("Building", self.name)
	return p
end

function B:barrel(pos, o)
	o = o or {}
	local h, dia = o.h or 3, o.dia or 2.2
	self:vcyl(h, dia, pos + Vector3.new(0, h / 2, 0), o.color or C(96, 70, 48), M.Wood)
	for _, f in ipairs({ 0.2, 0.8 }) do
		self:vcyl(0.18, dia + 0.08, pos + Vector3.new(0, h * f, 0), P.iron, M.Metal, true)
	end
	if o.fill then
		self:vcyl(0.1, dia - 0.3, pos + Vector3.new(0, h - 0.15, 0), o.fill, o.fillMat or M.SmoothPlastic, true)
	end
end

-- keg on its side; cf = its centre, axis along cf's Z
function B:keg(cf, len, dia)
	local axis = cf * CFrame.Angles(0, math.pi / 2, 0)
	self:cyl(len, dia, axis, C(104, 76, 50), M.Wood)
	for _, s in ipairs({ -1, 1 }) do
		self:cyl(0.16, dia + 0.08, axis * CFrame.new(s * len * 0.3, 0, 0), P.iron, M.Metal, true)
	end
	self:box(Vector3.new(0.2, 0.2, 0.5), cf * CFrame.new(0, -dia * 0.25, -len / 2 - 0.2), P.brass, M.Metal, true)
end

function B:crate(cf, size, color)
	size = typeof(size) == "Vector3" and size or Vector3.one * (size or 2)
	local c = color or C(112, 86, 60)
	self:box(size, cf * CFrame.new(0, size.Y / 2, 0), c, M.WoodPlanks)
	self:box(Vector3.new(size.X + 0.06, 0.24, size.Z + 0.06), cf * CFrame.new(0, size.Y * 0.62, 0), c:Lerp(P.dark, 0.35), M.Wood, true)
end

function B:sack(pos, color)
	local p = self:vcyl(1.5, 1.3, pos + Vector3.new(0, 0.75, 0), color or P.sack, M.Fabric)
	p.CFrame = p.CFrame * CFrame.Angles(self:rand() * 0.2, 0, 0)
	self:vcyl(0.3, 0.55, pos + Vector3.new(0, 1.6, 0), (color or P.sack):Lerp(P.dark, 0.25), M.Fabric, true)
end

function B:chest(cf, o)
	o = o or {}
	local w = o.w or 3
	self:box(Vector3.new(w, 1.5, 1.8), cf * CFrame.new(0, 0.75, 0), o.color or C(92, 62, 40), M.Wood)
	self:box(Vector3.new(w + 0.1, 0.5, 1.9), cf * CFrame.new(0, 1.75, 0), (o.color or C(92, 62, 40)):Lerp(P.dark, 0.2), M.Wood)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.26, 2.06, 1.96), cf * CFrame.new(s * (w / 2 - 0.5), 1.0, 0), P.iron, M.Metal, true)
	end
	self:box(Vector3.new(0.45, 0.55, 0.12), cf * CFrame.new(0, 1.5, -0.98), P.brass, M.Metal, true)
end

function B:plant(pos)
	self:vcyl(1.3, 1.5, pos + Vector3.new(0, 0.65, 0), P.terracotta, M.Slate)
	self:ball(2.2, pos + Vector3.new(0, 2.1, 0), P.leaf, M.Grass, true)
end

function B:candle(pos, o)
	o = o or {}
	local h = o.h or 0.6
	self:vcyl(h, 0.24, pos + Vector3.new(0, h / 2, 0), P.wax, M.SmoothPlastic, true)
	local f = self:ball(0.2, pos + Vector3.new(0, h + 0.1, 0), P.flame, M.Neon, true)
	f.CastShadow = false
	if o.light then
		self:light(f, o.light, o.brightness or 0.5)
	end
	return f
end

function B:mug(pos)
	self:vcyl(0.55, 0.45, pos + Vector3.new(0, 0.275, 0), C(120, 96, 70), M.Wood, true)
end

function B:bottle(pos, color, h)
	h = h or 1.0
	local p = self:vcyl(h, 0.36, pos + Vector3.new(0, h / 2, 0), color, M.Glass, true)
	p.Transparency = 0.12
end

function B:book(cf, color)
	self:box(Vector3.new(1.0, 0.25, 1.4), cf * CFrame.new(0, 0.125, 0), color, M.Fabric, true)
end

function B:coins(pos, n)
	for i = 1, n do
		local a = i * 2.1
		self:vcyl(0.15 + 0.1 * (i % 3), 0.5, pos + Vector3.new(math.cos(a) * 0.35 * i / n, 0.1 + 0.05 * (i % 3), math.sin(a) * 0.35 * i / n), P.gold, M.Metal, true)
	end
end

-- hanging lantern; top = the ceiling point it hangs from
function B:hangLantern(top, drop, o)
	o = o or {}
	local y = top.Y - drop
	local glow = self:box(Vector3.new(0.72, 1.05, 0.72), CFrame.new(top.X, y - 0.78, top.Z), C(205, 112, 44), M.Neon, true)
	for _, p in ipairs({
		self:box(Vector3.new(0.12, drop, 0.12), CFrame.new(top - Vector3.new(0, drop / 2, 0)), P.iron, M.Metal, true),
		self:box(Vector3.new(1.0, 0.25, 1.0), CFrame.new(top.X, y - 0.12, top.Z), P.iron, M.Metal, true),
		self:box(Vector3.new(0.95, 0.2, 0.95), CFrame.new(top.X, y - 1.4, top.Z), P.iron, M.Metal, true),
		glow,
	}) do
		p.CastShadow = false -- the cap and base would black out the floor under it
	end
	self:light(glow, o.range or 22, o.brightness or 1.4, o.shadows)
end

-- wagon-wheel candle ring; top = the ceiling point above its centre
function B:chandelier(top, dia, n, o)
	o = o or {}
	local drop = o.drop or 2.6
	self:box(Vector3.new(0.14, drop, 0.14), CFrame.new(top - Vector3.new(0, drop / 2, 0)), P.iron, M.Metal, true)
	local cy = top.Y - drop
	self:cyl(0.35, dia, CFrame.new(top.X, cy, top.Z) * UPRIGHT, P.timber, M.Wood, true)
	self:cyl(0.37, dia - 1.0, CFrame.new(top.X, cy, top.Z) * UPRIGHT, P.soot, M.Wood, true)
	for i = 1, n do
		local a = (i - 0.5) / n * math.pi * 2
		self:candle(Vector3.new(top.X + math.cos(a) * (dia / 2 - 0.25), cy + 0.18, top.Z + math.sin(a) * (dia / 2 - 0.25)), { h = 0.5 })
	end
	local hub = self:box(Vector3.new(0.2, 0.2, 0.2), CFrame.new(top.X, cy - 0.6, top.Z), P.iron, M.Metal, true)
	hub.Transparency = 1
	self:light(hub, o.range or 26, o.brightness or 1.2, o.shadows ~= false)
end

-- candle on a wall bracket; cf = wall(...)
function B:sconce(cf, v, o)
	o = o or {}
	self:box(Vector3.new(0.5, 0.9, 0.15), cf * CFrame.new(0, v, -0.08), P.iron, M.Metal, true)
	self:box(Vector3.new(0.18, 0.18, 0.7), cf * CFrame.new(0, v - 0.2, -0.4), P.iron, M.Metal, true)
	self:vcyl(0.12, 0.6, (cf * CFrame.new(0, v - 0.05, -0.75)).Position, P.iron, M.Metal, true)
	self:candle((cf * CFrame.new(0, v + 0.01, -0.75)).Position, { h = 0.5, light = o.range or 14, brightness = o.brightness or 0.8 })
end

-- stone fireplace against a wall; cf = wall(...), w = width along the wall
function B:fireplace(cf, w, o)
	o = o or {}
	local stone, mat = o.color or C(104, 72, 60), o.mat or M.Brick
	local top = self.R.top - self.F
	local h, d = 5.2, 2.2
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(1.1, h, d), cf * CFrame.new(s * (w / 2 - 0.55), h / 2, -d / 2), stone, mat)
	end
	self:box(Vector3.new(w, top - h, d - 0.4), cf * CFrame.new(0, h + (top - h) / 2, -(d - 0.4) / 2), stone, mat)
	self:box(Vector3.new(w - 2.2, h, 0.4), cf * CFrame.new(0, h / 2, -0.2), P.soot, M.Slate, true)
	self:box(Vector3.new(w + 1, 0.3, d + 1.4), cf * CFrame.new(0, 0.15, -(d + 1.4) / 2), P.stoneDark, M.Slate)
	self:box(Vector3.new(w + 0.6, 0.4, d + 0.4), cf * CFrame.new(0, h + 0.2, -d / 2 - 0.1), P.timber, M.Wood)
	for i, s in ipairs({ -1, 1 }) do
		self:cyl(w - 3.2, 0.55, cf * CFrame.new(0, 0.6 + (i - 1) * 0.35, -d / 2 + s * 0.3) * CFrame.Angles(0, s * 0.15, 0), C(70, 52, 38), M.Wood, true)
	end
	local fire = self:box(Vector3.new(w - 3.4, 0.7, 0.9), cf * CFrame.new(0, 1.0, -d / 2), P.ember, M.Neon, true)
	fire.CastShadow = false
	local flame = self:wedge(Vector3.new(w - 4.2, 1.3, 0.5), cf * CFrame.new(0, 1.9, -d / 2 + 0.1) * CFrame.Angles(0, math.pi, 0), P.flame, M.Neon, true)
	flame.CastShadow = false
	self:light(fire, o.range or 20, o.brightness or 1.6, true, EMBER)
	return h, d
end

-- wall shelves; cf = wall(...), body sticks out `depth` into the room.
-- Returns the CFrame of each board's top (centre) from the bottom up.
function B:shelves(cf, w, h, depth, levels, o)
	o = o or {}
	local c = o.color or P.planksDark
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.25, h, depth), cf * CFrame.new(s * (w / 2 - 0.125), h / 2, -depth / 2), c, M.Wood)
	end
	if o.back then
		self:box(Vector3.new(w - 0.5, h, 0.12), cf * CFrame.new(0, h / 2, -0.06), c:Lerp(P.dark, 0.25), M.WoodPlanks, true)
	end
	local tops = {}
	for i = 0, levels - 1 do
		local y = (o.low or 0.5) + (h - 0.3 - (o.low or 0.5)) * i / (levels - 1)
		self:box(Vector3.new(w - 0.5, 0.2, depth - 0.1), cf * CFrame.new(0, y, -depth / 2), c, M.Wood)
		table.insert(tops, cf * CFrame.new(0, y + 0.1, -depth / 2))
	end
	return tops
end

-- things on one shelf board (cf = board top centre, local X along the board)
function B:fill(cf, w, kind)
	local x = -w / 2 + 0.45
	local i = 0
	while x < w / 2 - 0.45 do
		i += 1
		local r = self:rand()
		if kind == "books" then
			local bw = 0.6 + r * 0.7
			if x + bw > w / 2 - 0.3 then
				break
			end
			local bh = 1.0 + self:rand() * 0.45
			self:box(Vector3.new(bw, bh, 0.9), cf * CFrame.new(x + bw / 2, bh / 2, 0), P.book[(i + math.floor(r * 7)) % #P.book + 1], M.Fabric, true)
			x += bw + 0.05
		elseif kind == "jars" or kind == "bottles" then
			local tall = kind == "bottles" and 1.0 or 0.6
			local hgt = tall + self:rand() * 0.4
			local p = self:vcyl(hgt, kind == "bottles" and 0.36 or 0.6, (cf * CFrame.new(x + 0.3, hgt / 2, 0)).Position, P.glass[(i + math.floor(r * 6)) % #P.glass + 1], M.Glass, true)
			p.Transparency = 0.12
			x += kind == "bottles" and 0.62 or 0.85
		elseif kind == "goods" then
			local k = i % 4
			if k == 0 then
				self:box(Vector3.new(0.9, 0.8, 0.8), cf * CFrame.new(x + 0.45, 0.4, 0) * CFrame.Angles(0, r * 0.4, 0), C(120, 96, 66), M.WoodPlanks, true)
			elseif k == 1 then
				self:cyl(0.5, 1.0, cf * CFrame.new(x + 0.5, 0.5, 0) * UPRIGHT, P.cheese, M.SmoothPlastic, true)
			elseif k == 2 then
				self:vcyl(1.0, 0.8, (cf * CFrame.new(x + 0.4, 0.5, 0)).Position, P.sack, M.Fabric, true)
			else
				self:box(Vector3.new(1.0, 0.45, 0.6), cf * CFrame.new(x + 0.5, 0.23, 0), P.bread, M.SmoothPlastic, true)
			end
			x += 1.15
		elseif kind == "metal" then
			if i % 2 == 1 then -- helmet
				self:ball(1.0, (cf * CFrame.new(x + 0.55, 0.35, 0)).Position, P.steel, M.Metal, true)
				self:vcyl(0.1, 1.25, (cf * CFrame.new(x + 0.55, 0.12, 0)).Position, P.iron, M.Metal, true)
			else
				self:box(Vector3.new(1.0, 0.35, 0.5), cf * CFrame.new(x + 0.5, 0.18, 0), i % 4 == 0 and C(176, 110, 70) or P.steel, M.Metal, true)
				self:box(Vector3.new(1.0, 0.35, 0.5), cf * CFrame.new(x + 0.5, 0.53, 0) * CFrame.Angles(0, 0.5, 0), P.steel, M.Metal, true)
			end
			x += 1.3
		else
			x += 1
		end
	end
end

function B:bookcase(cf, w, h, levels)
	local tops = self:shelves(cf, w, h, 1.2, levels, { back = true })
	for i, t in ipairs(tops) do
		if i < #tops then
			self:fill(t, w - 0.5, "books")
		end
	end
end

-- framed board on a wall; cf = wall(...), v = centre height
function B:board(cf, v, w, h, kind)
	self:box(Vector3.new(w, h, 0.18), cf * CFrame.new(0, v, -0.09), P.timber, M.Wood, true)
	if kind == "map" then
		self:box(Vector3.new(w - 0.4, h - 0.4, 0.06), cf * CFrame.new(0, v, -0.2), P.parchment, M.SmoothPlastic, true)
		self:box(Vector3.new(w * 0.35, h * 0.3, 0.07), cf * CFrame.new(-w * 0.12, v + h * 0.08, -0.22), C(122, 132, 104), M.SmoothPlastic, true)
		self:box(Vector3.new(w * 0.5, 0.12, 0.07), cf * CFrame.new(w * 0.05, v - h * 0.15, -0.22) * CFrame.Angles(0, 0, 0.3), C(120, 84, 60), M.SmoothPlastic, true)
	elseif kind == "slate" then
		self:box(Vector3.new(w - 0.4, h - 0.4, 0.06), cf * CFrame.new(0, v, -0.2), C(38, 40, 40), M.Slate, true)
		for k = 1, 3 do
			self:box(Vector3.new((w - 1) * (0.5 + 0.15 * (k % 2)), 0.1, 0.07), cf * CFrame.new(-0.2, v + h * 0.25 - k * h * 0.17, -0.22), C(200, 196, 186), M.SmoothPlastic, true)
		end
	else
		self:box(Vector3.new(w - 0.4, h - 0.4, 0.06), cf * CFrame.new(0, v, -0.2), C(120, 92, 64), M.Wood, true)
		for k = 1, 3 do
			local px = -w / 2 + 0.3 + (w - 0.6) * (k - 0.5) / 3
			self:box(Vector3.new(0.9, 1.1, 0.05), cf * CFrame.new(px, v + (k % 2) * 0.25 - 0.1, -0.25) * CFrame.Angles(0, 0, (k - 2) * 0.08), P.parchment, M.SmoothPlastic, true)
		end
	end
end

-- round shield on a wall face; cf = wall(...)
function B:shield(cf, v, dia, color)
	self:cyl(0.25, dia, cf * CFrame.new(0, v, -0.13) * CFrame.Angles(0, math.pi / 2, 0), color, M.Wood, true)
	self:cyl(0.28, dia * 0.88, cf * CFrame.new(0, v, -0.16) * CFrame.Angles(0, math.pi / 2, 0), color:Lerp(P.dark, 0.15), M.Fabric, true)
	self:ball(dia * 0.22, (cf * CFrame.new(0, v, -0.3)).Position, P.brass, M.Metal, true)
end

-- cloth banner hanging from a pole on a wall; v = top
function B:banner(cf, v, w, h, color)
	self:cyl(w + 0.5, 0.22, cf * CFrame.new(0, v + 0.15, -0.35), P.brass, M.Metal, true)
	self:box(Vector3.new(w, h, 0.1), cf * CFrame.new(0, v - h / 2, -0.3), color, M.Fabric, true)
	self:box(Vector3.new(w, 0.35, 0.12), cf * CFrame.new(0, v - h + 0.4, -0.31), P.brass, M.Fabric, true)
	self:wedge(Vector3.new(0.1, 1.0, w / 2), cf * CFrame.new(-w / 4, v - h - 0.5, -0.3) * CFrame.Angles(0, -math.pi / 2, math.pi), color, M.Fabric, true)
	self:wedge(Vector3.new(0.1, 1.0, w / 2), cf * CFrame.new(w / 4, v - h - 0.5, -0.3) * CFrame.Angles(0, math.pi / 2, math.pi), color, M.Fabric, true)
end

-- sword hanging point-down against a wall (or anywhere): cf = grip centre, blade along -Y
function B:sword(cf, o)
	o = o or {}
	local len = o.len or 3
	self:box(Vector3.new(0.42, len, 0.12), cf * CFrame.new(0, -0.55 - len / 2, 0), P.steel, M.Metal, true)
	self:box(Vector3.new(1.3, 0.22, 0.3), cf * CFrame.new(0, -0.5, 0), P.iron, M.Metal, true)
	self:box(Vector3.new(0.26, 0.9, 0.26), cf, o.grip or P.leather, M.Leather, true)
end

function B:axe(cf)
	self:box(Vector3.new(0.25, 3.2, 0.25), cf, C(110, 82, 56), M.Wood, true)
	self:box(Vector3.new(1.1, 0.85, 0.14), cf * CFrame.new(-0.6, 1.15, 0), P.steel, M.Metal, true)
end

-- wall rack of swords; cf = wall(...)
function B:swordRack(cf, w, n)
	for _, y in ipairs({ 1.1, 4.7 }) do
		self:box(Vector3.new(w, 0.3, 0.6), cf * CFrame.new(0, y, -0.3), P.timber, M.Wood, true)
	end
	for i = 1, n do
		local x = -w / 2 + w * (i - 0.5) / n
		self:sword(cf * CFrame.new(x, 5.4, -0.45), { len = 3.6 })
	end
end

function B:armourStand(cf, color)
	self:vcyl(0.3, 1.8, (cf * CFrame.new(0, 0.15, 0)).Position, P.timber, M.Wood)
	self:vcyl(3.2, 0.3, (cf * CFrame.new(0, 1.9, 0)).Position, P.timber, M.Wood)
	self:box(Vector3.new(2.0, 2.2, 1.1), cf * CFrame.new(0, 4.3, 0), color or P.steel, M.Metal)
	self:box(Vector3.new(1.8, 0.9, 1.0), cf * CFrame.new(0, 2.85, 0), (color or P.steel):Lerp(P.dark, 0.2), M.Metal)
	self:box(Vector3.new(2.06, 0.3, 1.16), cf * CFrame.new(0, 3.3, 0), P.leather, M.Leather, true)
	for _, s in ipairs({ -1, 1 }) do
		self:ball(1.05, (cf * CFrame.new(s * 1.1, 5.1, 0)).Position, color or P.steel, M.Metal)
	end
	self:ball(1.35, (cf * CFrame.new(0, 6.0, 0)).Position, color or P.steel, M.Metal)
	self:box(Vector3.new(0.9, 0.12, 0.1), cf * CFrame.new(0, 6.0, -0.66), P.dark, M.SmoothPlastic, true)
end

-- board of hanging tools; cf = wall(...)
function B:toolBoard(cf, v, w)
	self:box(Vector3.new(w, 3.4, 0.2), cf * CFrame.new(0, v, -0.1), C(96, 74, 52), M.WoodPlanks, true)
	local x = -w / 2 + 0.8
	local k = 0
	while x < w / 2 - 0.6 do
		k += 1
		local t = cf * CFrame.new(x, v, -0.3)
		if k % 3 == 1 then -- hammer
			self:box(Vector3.new(0.2, 1.8, 0.2), t * CFrame.new(0, -0.2, 0), C(120, 90, 60), M.Wood, true)
			self:box(Vector3.new(0.8, 0.35, 0.35), t * CFrame.new(0, 0.8, 0), P.iron, M.Metal, true)
			x += 1.2
		elseif k % 3 == 2 then -- saw
			self:box(Vector3.new(1.5, 0.7, 0.06), t * CFrame.new(0.2, -0.2, 0) * CFrame.Angles(0, 0, 0.2), P.steel, M.Metal, true)
			self:box(Vector3.new(0.5, 0.6, 0.2), t * CFrame.new(-0.65, 0.25, 0), C(120, 90, 60), M.Wood, true)
			x += 2.0
		else -- tongs / chisel
			self:box(Vector3.new(0.12, 2.0, 0.12), t * CFrame.Angles(0, 0, 0.08), P.iron, M.Metal, true)
			self:box(Vector3.new(0.12, 2.0, 0.12), t * CFrame.new(0.25, 0, 0) * CFrame.Angles(0, 0, -0.08), P.iron, M.Metal, true)
			x += 1.0
		end
	end
end

-- bundles of herbs hanging from a pole under the ceiling, along cf's X
function B:herbRack(cf, len, n)
	self:cyl(len, 0.25, cf, P.timber, M.Wood, true)
	for i = 1, n do
		local x = -len / 2 + len * (i - 0.5) / n
		self:box(Vector3.new(0.06, 0.6, 0.06), cf * CFrame.new(x, -0.4, 0), C(150, 130, 96), M.Fabric, true)
		local c = (i % 3 == 0) and C(110, 92, 60) or P.leaf:Lerp(C(120, 120, 80), (i % 2) * 0.4)
		self:box(Vector3.new(0.5, 1.0, 0.5), cf * CFrame.new(x, -1.2, 0) * CFrame.Angles(0, i, 0), c, M.Grass, true)
	end
end

function B:cauldron(pos, glow)
	self:vcyl(1.8, 2.6, pos + Vector3.new(0, 1.0, 0), C(36, 36, 38), M.Metal)
	self:vcyl(0.25, 2.8, pos + Vector3.new(0, 1.95, 0), P.iron, M.Metal, true)
	local brew = self:vcyl(0.06, 2.3, pos + Vector3.new(0, 1.9, 0), glow, M.Neon, true)
	brew.CastShadow = false
	self:light(brew, 10, 0.6, false, glow)
end

function B:grindstone(cf)
	self:cyl(0.7, 2.8, cf * CFrame.new(0, 2.3, 0), C(126, 120, 110), M.Slate)
	for _, s in ipairs({ -1, 1 }) do
		self:box(Vector3.new(0.4, 2.6, 0.5), cf * CFrame.new(s * 0.65, 1.3, 0), P.timber, M.Wood)
	end
	self:box(Vector3.new(2.4, 0.9, 1.6), cf * CFrame.new(0, 0.45, 0), P.planksDark, M.WoodPlanks)
	self:box(Vector3.new(0.25, 0.25, 1.4), cf * CFrame.new(1.0, 2.3, -0.5), P.iron, M.Metal, true)
end

function B:spinningWheel(cf)
	self:box(Vector3.new(0.6, 0.5, 3), cf * CFrame.new(0, 0.9, 0), P.planksWarm, M.Wood)
	for _, z in ipairs({ -1.2, 1.2 }) do
		self:box(Vector3.new(0.25, 0.9, 0.25), cf * CFrame.new(0, 0.45, z), P.timber, M.Wood)
	end
	self:cyl(0.18, 2.6, cf * CFrame.new(0, 2.6, 0.6), P.planksWarm, M.Wood, true)
	self:box(Vector3.new(0.25, 1.8, 0.25), cf * CFrame.new(0, 2.0, 0.6), P.timber, M.Wood, true)
	self:cyl(0.6, 0.35, cf * CFrame.new(0, 1.9, -1.1) * CFrame.Angles(0, math.pi / 2, 0), C(200, 190, 170), M.Fabric, true)
end

function B:stove(pos, pipeTop)
	self:vcyl(2.4, 2.0, pos + Vector3.new(0, 1.4, 0), C(34, 34, 36), M.Metal)
	self:vcyl(0.3, 2.3, pos + Vector3.new(0, 2.75, 0), P.iron, M.Metal)
	for _, a in ipairs({ 0, 2.1, 4.2 }) do
		self:box(Vector3.new(0.25, 0.4, 0.25), CFrame.new(pos + Vector3.new(math.cos(a) * 0.7, 0.2, math.sin(a) * 0.7)), P.iron, M.Metal, true)
	end
	local glow = self:box(Vector3.new(0.8, 0.5, 0.1), CFrame.lookAt(pos + Vector3.new(0, 1.3, 0), pos + Vector3.new(-5, 1.3, 0)) * CFrame.new(0, 0, -0.98), P.ember, M.Neon, true)
	glow.CastShadow = false
	self:light(glow, 12, 0.9, false, EMBER)
	local y0 = pos.Y + 2.9
	self:vcyl(pipeTop - y0, 0.6, Vector3.new(pos.X, (y0 + pipeTop) / 2, pos.Z), P.iron, M.Metal)
end

function B:scale(pos)
	self:box(Vector3.new(1.2, 0.2, 0.8), CFrame.new(pos + Vector3.new(0, 0.1, 0)), P.brass, M.Metal, true)
	self:box(Vector3.new(0.15, 1.5, 0.15), CFrame.new(pos + Vector3.new(0, 0.95, 0)), P.brass, M.Metal, true)
	self:box(Vector3.new(2.0, 0.1, 0.1), CFrame.new(pos + Vector3.new(0, 1.65, 0)), P.brass, M.Metal, true)
	for _, s in ipairs({ -1, 1 }) do
		self:vcyl(0.08, 0.8, pos + Vector3.new(s * 0.9, 1.0, 0), P.brass, M.Metal, true)
	end
end

---------------------------------------------------------------- cutting doorways

local function isBlock(p)
	return p.ClassName == "Part" and p.Shape == Enum.PartType.Block
end

-- the part's box in lot space, if it is turned only in right angles
local function lotBox(O, p)
	local rel = O:ToObjectSpace(p.CFrame)
	local r, u, l = rel.RightVector, rel.UpVector, rel.LookVector
	local function aligned(v)
		return math.abs(v.X) > 0.999 or math.abs(v.Y) > 0.999 or math.abs(v.Z) > 0.999
	end
	if not (aligned(r) and aligned(u) and aligned(l)) then
		return nil
	end
	local function absv(v)
		return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
	end
	local s = p.Size
	local half = (absv(r) * s.X + absv(u) * s.Y + absv(l) * s.Z) / 2
	return rel.Position - half, rel.Position + half, rel
end

local function overlaps(amin, amax, bmin, bmax)
	return amin.X < bmax.X - EPS and amax.X > bmin.X + EPS
		and amin.Y < bmax.Y - EPS and amax.Y > bmin.Y + EPS
		and amin.Z < bmax.Z - EPS and amax.Z > bmin.Z + EPS
end

-- replace a block part by the pieces of it outside the hole
local function splitOut(O, p, pmin, pmax, rel, hmin, hmax)
	local lo, hi = { pmin.X, pmin.Y, pmin.Z }, { pmax.X, pmax.Y, pmax.Z }
	local hl, hh = { hmin.X, hmin.Y, hmin.Z }, { hmax.X, hmax.Y, hmax.Z }
	local pieces = {}
	for a = 1, 3 do
		if lo[a] < hl[a] then
			local b0, b1 = table.clone(lo), table.clone(hi)
			b1[a] = hl[a]
			table.insert(pieces, { b0, b1 })
			lo[a] = hl[a]
		end
		if hi[a] > hh[a] then
			local b0, b1 = table.clone(lo), table.clone(hi)
			b0[a] = hh[a]
			table.insert(pieces, { b0, b1 })
			hi[a] = hh[a]
		end
	end
	local rot = rel.Rotation
	for _, pc in ipairs(pieces) do
		local mn = Vector3.new(pc[1][1], pc[1][2], pc[1][3])
		local mx = Vector3.new(pc[2][1], pc[2][2], pc[2][3])
		local size = mx - mn
		if size.X > 0.05 and size.Y > 0.05 and size.Z > 0.05 then
			local q = p:Clone()
			local ls = rot:VectorToObjectSpace(size)
			q.Size = Vector3.new(math.abs(ls.X), math.abs(ls.Y), math.abs(ls.Z))
			q.CFrame = O * (CFrame.new((mn + mx) / 2) * rot)
			q:SetAttribute("InteriorCut", true)
			q.Parent = p.Parent
		end
	end
end

local DOOR_MATS = { [M.Wood] = true, [M.WoodPlanks] = true, [M.Metal] = true, [M.SmoothPlastic] = true }

-- cut a box-shaped hole through the building (not through its interior)
-- o.only = { [material] = true } to cut only those parts
local function cutHole(model, O, hmin, hmax, store, o)
	o = o or {}
	local list = {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and not p:FindFirstAncestor("Interior") then
			table.insert(list, p)
		end
	end
	local n = 0
	for _, p in ipairs(list) do
		if not o.only or o.only[p.Material] then
			local pmin, pmax, rel = lotBox(O, p)
			if pmin and isBlock(p) then
				if overlaps(pmin, pmax, hmin, hmax) then
					splitOut(O, p, pmin, pmax, rel, hmin, hmax)
					store(p)
					n += 1
				end
			else
				local c = O:PointToObjectSpace(p.Position)
				if c.X > hmin.X and c.X < hmax.X and c.Y > hmin.Y and c.Y < hmax.Y and c.Z > hmin.Z and c.Z < hmax.Z then
					store(p)
					n += 1
				end
			end
		end
	end
	return n
end

local function relPath(model, inst)
	local names = {}
	local p = inst.Parent
	while p and p ~= model do
		table.insert(names, 1, p.Name)
		p = p.Parent
	end
	return table.concat(names, "/")
end

local function backupFolder(model, create)
	local root = ServerStorage:FindFirstChild("InteriorBackup")
	if not root then
		if not create then
			return nil
		end
		root = Instance.new("Folder")
		root.Name = "InteriorBackup"
		root.Parent = ServerStorage
	end
	local f = root:FindFirstChild(model.Name)
	if not f and create then
		f = Instance.new("Folder")
		f.Name = model.Name
		f.Parent = root
	end
	return f
end

-- the hole for a doorway in a wall running along X (front/back walls)
local function doorHole(R, d)
	local half = (d.t or 1) / 2 + 0.75
	return Vector3.new(d.x - d.w / 2, R.y, d.z - half), Vector3.new(d.x + d.w / 2, R.y + d.h, d.z + half)
end

---------------------------------------------------------------- designs

local D = {}
I.DESIGNS = D

-- Inn: tavern room with the bar along the back, hearth on the chimney wall
D.Inn = {
	room = { x0 = -16, x1 = 24, z0 = -10, z1 = 18, y = 1, top = 12 },
	doors = { { x = 4, z = -10.5, w = 6, h = 9.5, double = true } },
	build = function(b, R, F)
		b:floor()
		b:ceiling({ spacing = 6.5 })
		-- hearth corner
		local fp = b:wall("right", 4.5)
		b:fireplace(fp, 7)
		b:rug(18.8, 4.5, 4.4, 7.6, P.rug[1])
		b:armchair(CFrame.lookAt(b:at(19.2, 1.0), b:at(24, 4.5)), P.cloth[1])
		b:armchair(CFrame.lookAt(b:at(19.2, 8.0), b:at(24, 4.5)), P.cloth[2])
		b:shield(fp * CFrame.new(0, 0, -1.8), 7.4, 2.6, P.cloth[1])
		for _, s in ipairs({ -1, 1 }) do
			b:candle((fp * CFrame.new(s * 2.6, 5.6, -2.1)).Position, { h = 0.7 })
		end
		-- the bar
		b:counter(b:cf(-9.5, 11), 12, 2.2)
		b:npcSpot(b:at(-9.5, 13.6), b:at(-9.5, 0), "Innkeeper")
		local top = F + 3.4
		b:mug(Vector3.new(-13, top, 10.7))
		b:mug(Vector3.new(-12.2, top, 10.9))
		b:mug(Vector3.new(-6.8, top, 10.6))
		b:bottle(Vector3.new(-5.2, top, 11.2), P.glass[1])
		b:candle(Vector3.new(-9.6, top, 11.2))
		for _, x in ipairs({ -14, -11, -8, -5 }) do
			b:stool(b:at(x, 8.7))
		end
		local tops = b:shelves(b:wall("back", -13.4), 4.6, 6.4, 1.2, 3, { back = true })
		b:fill(tops[1], 4.1, "bottles")
		b:fill(tops[2], 4.1, "bottles")
		b:fill(tops[3], 4.1, "jars")
		b:box(Vector3.new(4.6, 1.2, 2.2), CFrame.new(-3, F + 0.6, 16.8), P.planksDark, M.WoodPlanks)
		b:keg(CFrame.new(-4.15, F + 2.1, 16.8), 2.2, 1.8)
		b:keg(CFrame.new(-1.85, F + 2.1, 16.8), 2.2, 1.8)
		b:crate(b:cf(-8, 16.8, 8), Vector3.new(2.2, 1.6, 1.6))
		b:hangLantern(Vector3.new(-13.5, R.top - 0.3, 11), 1.6)
		b:hangLantern(Vector3.new(-5.5, R.top - 0.3, 11), 1.6)
		-- tables
		local t1 = b:at(-10, -4)
		b:roundTable(t1, 3.2)
		b:stoolsAround(t1, 2.4, { 20, 140, 260 })
		b:candle(t1 + Vector3.new(0.2, 3, 0.1))
		b:mug(t1 + Vector3.new(-0.7, 3, 0.4))
		local t2 = b:at(-3.5, 3)
		b:roundTable(t2, 3.2)
		b:stoolsAround(t2, 2.4, { 60, 180, 300 })
		b:candle(t2 + Vector3.new(0, 3, 0))
		b:mug(t2 + Vector3.new(0.8, 3, -0.3))
		b:mug(t2 + Vector3.new(-0.6, 3, 0.6))
		b:table(b:cf(14, -4), 7.5, 2.6)
		b:bench(b:cf(14, -5.9), 7)
		b:bench(b:cf(14, -2.1), 7)
		b:candle(b:at(14, -4) + Vector3.new(0, 3, 0))
		for _, x in ipairs({ 11.6, 13, 16.4 }) do
			b:mug(b:at(x, -4.5 + (x % 2) * 0.7) + Vector3.new(0, 3, 0))
		end
		b:box(Vector3.new(1.2, 0.1, 1.2), CFrame.new(15.2, F + 3.05, -3.6), C(150, 140, 120), M.SmoothPlastic, true)
		local t3 = b:at(12.5, 11.5)
		b:roundTable(t3, 3.2)
		b:stoolsAround(t3, 2.4, { 0, 120, 240 })
		b:candle(t3 + Vector3.new(0, 3, 0))
		local t4 = b:at(19, 14.5)
		b:roundTable(t4, 2.8)
		b:stoolsAround(t4, 2.2, { 90, 200 })
		b:mug(t4 + Vector3.new(0.4, 3, 0))
		-- light and odds and ends
		b:chandelier(Vector3.new(4, R.top - 0.3, 4), 4.6, 6, { range = 28 })
		b:barrel(b:at(-14.4, -8.4))
		b:barrel(b:at(-12.0, -8.7), { h = 2.4, dia = 1.8 })
		b:crate(b:cf(-14.6, -5.8, 15), 1.8)
		b:crate(b:cf(22.6, 16.6, 5), 2.2)
		b:crate(b:cf(22.7, 16.5, 30) * CFrame.new(0, 2.2, 0), 1.6)
		b:barrel(b:at(22.8, 13.4), { h = 2.6, dia = 2 })
		b:board(b:wall("left", 6), 5.2, 3.4, 2.4, "slate")
		b:sconce(b:wall("left", 0), 6.6)
		b:sconce(b:wall("left", 12.5), 6.6)
		b:sconce(b:wall("back", 10.5), 6.4)
	end,
}

-- Bank: stone hall, columns, a long grilled teller counter and the vault door
D.Bank = {
	room = { x0 = -27, x1 = 27, z0 = -16.5, z1 = 23.5, y = 2, top = 16 },
	doors = { { x = 0, z = -17, w = 7, h = 10, double = true, color = C(70, 50, 38) } },
	build = function(b, R, F)
		b:floor(C(104, 98, 90), M.Slate)
		b:ceiling({ color = C(146, 136, 118), mat = M.Plaster, spacing = 7 })
		b:rug(0, -5.5, 4.6, 21, P.rug[1])
		-- columns
		for _, x in ipairs({ -9, 9 }) do
			for _, z in ipairs({ -9, 1 }) do
				b:box(Vector3.new(2.4, 0.8, 2.4), CFrame.new(x, F + 0.4, z), C(118, 112, 102), M.Limestone)
				b:vcyl(R.top - F - 1.6, 1.7, Vector3.new(x, (F + 0.8 + R.top - 0.8) / 2, z), C(132, 125, 112), M.Limestone)
				b:box(Vector3.new(2.4, 0.8, 2.4), CFrame.new(x, R.top - 0.4 - 0.3, z), C(118, 112, 102), M.Limestone)
			end
		end
		-- teller counter with a brass grille
		local ccf = b:cf(0, 8)
		b:counter(ccf, 34, 2.4, { color = C(92, 66, 46), top = C(120, 112, 100) })
		local gy = F + 3.4
		for i = 0, 6 do
			local x = -15 + i * 5
			b:box(Vector3.new(0.22, 3.6, 0.22), CFrame.new(x, gy + 1.8, 7.7), P.brass, M.Metal, true)
		end
		b:box(Vector3.new(30.4, 0.3, 0.3), CFrame.new(0, gy + 3.6, 7.7), P.brass, M.Metal, true)
		for _, x in ipairs({ -10, 0, 10 }) do
			for k = -1, 1 do
				b:box(Vector3.new(0.08, 3.2, 0.08), CFrame.new(x + k * 0.8, gy + 1.9, 7.7), P.brass, M.Metal, true)
			end
		end
		b:npcSpot(b:at(0, 10.4), b:at(0, 0), "Banker")
		b:coins(Vector3.new(-1.6, gy, 7.9), 4)
		b:book(CFrame.new(2.2, gy, 8.1) * CFrame.Angles(0, 0.3, 0), P.book[2])
		b:candle(Vector3.new(6.5, gy, 8.2), { light = 10 })
		-- behind the counter: vault door, ledgers, strongboxes
		local vf = b:wall("back", -15)
		b:cyl(0.6, 6.4, vf * CFrame.new(0, 3.8, -0.3) * CFrame.Angles(0, math.pi / 2, 0), C(70, 70, 74), M.Metal)
		b:cyl(0.5, 5.4, vf * CFrame.new(0, 3.8, -0.75) * CFrame.Angles(0, math.pi / 2, 0), C(96, 96, 102), M.DiamondPlate)
		b:cyl(0.3, 2.2, vf * CFrame.new(0, 3.8, -1.1) * CFrame.Angles(0, math.pi / 2, 0), P.brass, M.Metal, true)
		for k = 0, 1 do
			b:box(Vector3.new(2.8, 0.25, 0.25), vf * CFrame.new(0, 3.8, -1.3) * CFrame.Angles(0, 0, k * math.pi / 2 + 0.4), P.brass, M.Metal, true)
		end
		b:bookcase(b:wall("back", 15), 5.6, 7.5, 4)
		b:chest(b:cf(-24.4, 20.5, -90), { color = C(70, 56, 46) })
		b:chest(b:cf(-24.4, 16.8, -90), { color = C(70, 56, 46) })
		b:coins(b:at(-24.4, 20.5) + Vector3.new(0, 2.05, 0), 3)
		b:table(b:cf(21, 14, 90), 4.4, 2.6, 3.2)
		b:chair(b:cf(18.6, 14, -90))
		b:book(CFrame.new(21, F + 3.2, 13.3), P.book[1])
		b:candle(b:at(21.2, 15.2) + Vector3.new(0, 3.2, 0), { light = 10 })
		b:scale(b:at(21, 14.6) + Vector3.new(0, 3.2, 0))
		-- the public side
		for _, side in ipairs({ "left", "right" }) do
			b:bench(b:wall(side, -2.5) * CFrame.new(0, 0, -0.8), 7)
			b:banner(b:wall(side, 9.5), 11.5, 3, 6.5, P.cloth[2])
			b:sconce(b:wall(side, -12.4), 7.5)
		end
		for _, x in ipairs({ -16, 16 }) do
			b:table(b:cf(x, -2), 3.4, 2, 3.6, { color = C(92, 66, 46) })
			b:candle(b:at(x + 0.9, -2) + Vector3.new(0, 3.6, 0))
			b:box(Vector3.new(1.6, 0.06, 1.1), CFrame.new(x - 0.3, F + 3.63, -2), P.parchment, M.SmoothPlastic, true)
		end
		b:plant(b:at(-5.4, -14.6))
		b:plant(b:at(5.4, -14.6))
		b:chandelier(Vector3.new(0, R.top - 0.3, -9), 5, 6, { range = 30, drop = 3.4 })
		b:chandelier(Vector3.new(0, R.top - 0.3, 3), 5, 6, { range = 30, drop = 3.4 })
		b:hangLantern(Vector3.new(-12, R.top - 0.3, 15), 3, { range = 20 })
		b:hangLantern(Vector3.new(12, R.top - 0.3, 15), 3, { range = 20 })
	end,
}

-- Smithy shop: armour, weapon racks, a tool board; the Smith works outside at the anvil
D.Blacksmith = {
	room = { x0 = -21, x1 = 1, z0 = -9, z1 = 17, y = 1, top = 12 },
	doors = { { x = -10, z = -9.5, w = 7, h = 9.5, double = true } },
	build = function(b, R, F)
		b:floor(C(78, 74, 70), M.Slate)
		b:ceiling({ spacing = 5.5 })
		b:rug(-10, 2, 5, 8, P.rug[3])
		b:counter(b:cf(-12, 9), 8, 2.2)
		b:npcSpot(b:at(-12, 11.4), b:at(-12, 0), "Shopkeeper")
		b:candle(b:at(-14.8, 9.2) + Vector3.new(0, 3.4, 0), { light = 10 })
		b:sword(CFrame.new(-10.5, F + 3.55, 8.9) * CFrame.Angles(0, 1.8, 0) * CFrame.Angles(math.pi / 2, 0, 0), { len = 3 })
		local tops = b:shelves(b:wall("back", -10), 6.4, 6.6, 1.3, 3, { back = true })
		b:fill(tops[1], 5.9, "metal")
		b:fill(tops[2], 5.9, "metal")
		b:fill(tops[3], 5.9, "metal")
		-- weapon wall
		b:swordRack(b:wall("left", 0), 4.4, 3)
		b:swordRack(b:wall("left", 8), 4.4, 3)
		b:shield(b:wall("left", 0), 8.0, 2.6, P.cloth[1])
		b:shield(b:wall("left", 8), 8.0, 2.6, P.cloth[2])
		b:armourStand(b:cf(-3.2, -4.6, 90))
		b:armourStand(b:cf(-3.2, 13, 90), C(120, 108, 92))
		-- display table
		b:table(b:cf(-14.5, 1), 4.4, 2.6, 3)
		b:axe(CFrame.new(-15.6, F + 3.15, 1) * CFrame.Angles(math.pi / 2, 0, 0.3))
		b:sword(CFrame.new(-12.9, F + 3.15, 0.5) * CFrame.Angles(0, 1.4, 0) * CFrame.Angles(math.pi / 2, 0, 0), { len = 2 })
		b:sword(CFrame.new(-12.9, F + 3.15, 1.6) * CFrame.Angles(0, 1.7, 0) * CFrame.Angles(math.pi / 2, 0, 0), { len = 2 })
		-- tools for sale on the right wall (pickaxes, sickles, hammers)
		b:toolBoard(b:wall("right", 4.6), 5.2, 5)
		b:barrel(b:at(-18.4, -6.4))
		for i, a in ipairs({ -0.2, 0.15, 0.3 }) do
			b:sword(CFrame.new(-18.4 + (i - 2) * 0.5, F + 3.7, -6.4 + (i % 2) * 0.4) * CFrame.Angles(0, 0, a), { len = 2.6 })
		end
		b:crate(b:cf(-1.6, 15.4, 10), 2.2)
		b:crate(b:cf(-1.8, 15.6, -15) * CFrame.new(0, 2.2, 0), Vector3.new(1.8, 1.2, 1.4), C(96, 74, 52))
		for k = 0, 2 do
			b:box(Vector3.new(1.0, 0.35, 0.5), CFrame.new(-1.8 + (k - 1) * 0.6, F + 3.4 + 0.18, 15.6) * CFrame.Angles(0, k * 0.3, 0), C(150, 150, 156), M.Metal, true)
		end
		b:hangLantern(Vector3.new(-10, R.top - 0.3, 2), 1.8, { shadows = true, range = 22 })
		b:hangLantern(Vector3.new(-10, R.top - 0.3, 12), 1.8)
		b:sconce(b:wall("left", 14.6), 6.4)
		b:sconce(b:wall("right", 8.6), 6.6)
		b:sconce(b:wall("back", -19.2), 6.6)
		b:sconce(b:wall("front", -4.8), 6.6)
	end,
}

-- Travel Post office: counter, pigeonholes, a pot-bellied stove under the chimney
D.TravelPost = {
	room = { x0 = 15.5, x1 = 25.5, z0 = -6, z1 = 10, y = 1, top = 11 },
	doors = { { x = 18.1, z = -6.5, w = 4.4, h = 9 } },
	build = function(b, R, F)
		b:floor()
		b:ceiling({ spacing = 5 })
		b:rug(19, -2.5, 3.6, 5, P.rug[4])
		b:counter(b:cf(18.6, 2.6), 6.2, 2)
		b:npcSpot(b:at(18.6, 5), b:at(18.6, -3), "Clerk")
		b:book(CFrame.new(17.4, F + 3.4, 2.4) * CFrame.Angles(0, 0.2, 0), P.book[4])
		b:candle(b:at(20.6, 2.8) + Vector3.new(0, 3.4, 0), { light = 9 })
		b:scale(b:at(19.4, 2.7) + Vector3.new(0, 3.4, 0))
		-- pigeonholes
		local pf = b:wall("back", 17.4)
		b:box(Vector3.new(3.2, 4.2, 1.0), pf * CFrame.new(0, 4.6, -0.5), P.planksDark, M.Wood)
		for k = 0, 2 do
			b:box(Vector3.new(3.0, 1.0, 0.12), pf * CFrame.new(0, 3.2 + k * 1.3, -1.02), C(40, 32, 26), M.Wood, true)
		end
		for k = 0, 5 do
			b:box(Vector3.new(0.7, 0.5, 0.05), pf * CFrame.new(-1.0 + (k % 3), 3.1 + math.floor(k / 3) * 2.6, -1.1), P.parchment, M.SmoothPlastic, true)
		end
		b:stove(b:at(23.5, 7), 9.05)
		b:board(b:wall("left", -3.6), 5.4, 3.6, 2.6, "map")
		b:board(b:wall("left", 5.4), 5.0, 2.8, 2.2)
		b:bench(b:wall("right", -2) * CFrame.new(0, 0, -0.75), 4.2)
		b:sack(b:at(23.2, -5.0), C(130, 116, 90))
		b:sack(b:at(21.9, -5.2))
		b:crate(b:cf(24.3, 9.0, 10), 1.8)
		b:hangLantern(Vector3.new(20.5, R.top - 0.3, 1), 1.5, { shadows = true })
		b:sconce(b:wall("right", 2), 6.4)
		b:sconce(b:wall("left", 2.6), 6.4)
	end,
}

-- Artisan Workshop: workbenches, a tool wall, grindstone for refining, a small hearth
D.ArtisanWorkshop = {
	room = { x0 = -18, x1 = 6, z0 = -9, z1 = 17, y = 1, top = 11 },
	doors = { { x = -10, z = -9.5, w = 8, h = 9.5, double = true } },
	build = function(b, R, F)
		b:floor(C(96, 76, 56))
		b:ceiling({ spacing = 5.5 })
		b:counter(b:cf(-14.5, 4, -90), 6, 2)
		b:npcSpot(b:at(-16.6, 4), b:at(-5, 4), "Artisan")
		b:candle(b:at(-14.3, 2.2) + Vector3.new(0, 3.4, 0), { light = 9 })
		b:book(CFrame.new(-14.4, F + 3.4, 5.4) * CFrame.Angles(0, 1.2, 0), P.book[3])
		b:fireplace(b:wall("left", 14.6), 4.4, { range = 16 })
		-- centre bench
		b:table(b:cf(-6, 5), 6.4, 3.2, 3.2, { color = C(120, 92, 62) })
		local ty = F + 3.2
		b:box(Vector3.new(2.6, 0.25, 0.8), CFrame.new(-7.2, ty + 0.12, 4.6) * CFrame.Angles(0, 0.3, 0), C(150, 118, 80), M.Wood, true)
		b:box(Vector3.new(1.4, 0.5, 0.6), CFrame.new(-4.6, ty + 0.25, 5.6), C(120, 96, 66), M.Wood, true)
		b:box(Vector3.new(0.9, 0.35, 0.35), CFrame.new(-4.2, ty + 0.18, 4.2), P.iron, M.Metal, true)
		b:box(Vector3.new(0.2, 0.2, 1.4), CFrame.new(-4.4, ty + 0.1, 4.3) * CFrame.Angles(0, 0.4, 0), C(120, 90, 60), M.Wood, true)
		b:stool(b:at(-6, 2.2))
		-- side bench with a vice
		b:table(b:wall("right", 6.2) * CFrame.new(0, 0, -1.3), 5, 2.6, 3.2)
		b:box(Vector3.new(0.8, 0.9, 1.2), b:wall("right", 5) * CFrame.new(0, 3.6, -1.3), P.iron, M.Metal, true)
		b:toolBoard(b:wall("back", -6), 5.4, 8)
		b:grindstone(b:cf(1.6, 13.6, -30))
		b:box(Vector3.new(1.8, 1.4, 1.8), CFrame.new(3.6, F + 0.7, 15.4), P.planksDark, M.WoodPlanks)
		for k = 0, 3 do
			b:ball(0.4, Vector3.new(3.2 + (k % 2) * 0.7, F + 1.5, 15.0 + math.floor(k / 2) * 0.7), P.glass[k + 2], M.Glass, true)
		end
		b:spinningWheel(b:cf(-15, -5.5, 30))
		-- timber stack by the yard door
		for k = 0, 4 do
			b:box(Vector3.new(0.6, 0.4, 6), CFrame.new(3.3 + (k % 3) * 0.7, F + 0.2 + math.floor(k / 3) * 0.4, -5.6), C(150 - k * 6, 116 - k * 4, 78), M.Wood)
		end
		local tops = b:shelves(b:wall("front", -3.6), 4.2, 6, 1.1, 3)
		b:fill(tops[2], 3.7, "jars")
		b:fill(tops[3], 3.7, "jars")
		b:hangLantern(Vector3.new(-6, R.top - 0.3, 5), 1.4, { shadows = true, range = 22 })
		b:hangLantern(Vector3.new(-12, R.top - 0.3, 12), 1.4)
		b:sconce(b:wall("right", 14.2), 6.2)
		b:sconce(b:wall("front", -16.2), 6.2)
		b:sconce(b:wall("back", 3.4), 6.2)
	end,
}

-- General Store: shelves of goods round the walls, a counter, produce in the middle
D.GeneralStore = {
	room = { x0 = -15, x1 = 15, z0 = -6, z1 = 14, y = 1, top = 12 },
	doors = { { x = 4, z = -6.5, w = 4.4, h = 9, color = C(76, 60, 52) } },
	build = function(b, R, F)
		b:floor()
		b:ceiling({ spacing = 6 })
		b:rug(4, -2, 3.6, 5, P.rug[3])
		b:counter(b:cf(10, 6), 6, 2.2)
		b:npcSpot(b:at(10, 8.4), b:at(10, 0), "Shopkeeper")
		b:scale(b:at(8.4, 6) + Vector3.new(0, 3.4, 0))
		b:candle(b:at(12, 6.2) + Vector3.new(0, 3.4, 0), { light = 9 })
		b:box(Vector3.new(1.2, 0.6, 0.9), CFrame.new(11, F + 3.7, 5.9), C(150, 120, 80), M.Fabric, true)
		local function shelfWall(side, along, w)
			local tops = b:shelves(b:wall(side, along), w, 7, 1.2, 4, { back = true })
			for i = 1, 3 do
				b:fill(tops[i], w - 0.5, i == 2 and "jars" or "goods")
			end
		end
		shelfWall("back", 2.2, 6.6)
		shelfWall("back", 12.2, 4.8)
		shelfWall("left", -1.8, 6.4)
		shelfWall("left", 9.8, 6.4)
		-- produce table and barrels
		b:table(b:cf(-6, 4), 5, 3, 3)
		for k = 0, 5 do
			b:ball(0.55, b:at(-7.6 + (k % 3) * 0.55, 3.4 + math.floor(k / 3) * 0.5) + Vector3.new(0, 3.3, 0), P.apple, M.SmoothPlastic, true)
		end
		b:cyl(0.5, 1.2, CFrame.new(-5.6, F + 3.25, 4.5) * UPRIGHT, P.cheese, M.SmoothPlastic, true)
		b:box(Vector3.new(1.3, 0.55, 0.7), CFrame.new(-4.2, F + 3.28, 3.8) * CFrame.Angles(0, 0.3, 0), P.bread, M.SmoothPlastic, true)
		b:box(Vector3.new(1.0, 0.5, 0.6), CFrame.new(-4.4, F + 3.25, 5.0), P.bread, M.SmoothPlastic, true)
		b:barrel(b:at(1.4, 8.6), { fill = P.apple })
		b:barrel(b:at(-1.0, 9.4), { h = 2.6, fill = C(170, 150, 100) })
		b:sack(b:at(-10.0, -4.9))
		b:sack(b:at(-8.6, -4.6), C(130, 116, 90))
		b:crate(b:cf(-11.8, -4.6, 10), 1.8)
		b:crate(b:cf(13.4, -4.4, -8), 2)
		b:herbRack(CFrame.new(-7, R.top - 1.5, 0.5), 5, 4)
		b:hangLantern(Vector3.new(-6, R.top - 0.3, 6), 1.6, { shadows = true, range = 22 })
		b:hangLantern(Vector3.new(8, R.top - 0.3, 3), 1.6)
		b:sconce(b:wall("right", 5), 6.6)
		b:sconce(b:wall("front", 8.2), 6.6)
	end,
}

-- Apothecary: jars everywhere, drying herbs, a bubbling cauldron
D.ShopLot = {
	room = { x0 = -15, x1 = 7, z0 = -6, z1 = 12, y = 1, top = 11 },
	doors = { { x = 3, z = -6.5, w = 4, h = 9, color = C(60, 70, 62) } },
	build = function(b, R, F)
		b:floor(P.planksDark)
		b:ceiling({ spacing = 5 })
		b:rug(-4, -1.5, 5, 4, P.rug[2])
		b:counter(b:cf(-7.5, 4.5), 9, 2.2, { color = C(78, 62, 50) })
		b:npcSpot(b:at(-7.5, 7), b:at(-7.5, -3), "Apothecary")
		local top = F + 3.4
		b:vcyl(0.7, 0.9, Vector3.new(-10, top + 0.35, 4.4), C(150, 144, 132), M.Slate, true)
		b:box(Vector3.new(0.18, 1.0, 0.18), CFrame.new(-9.9, top + 0.8, 4.4) * CFrame.Angles(0, 0, 0.35), C(170, 164, 150), M.Slate, true)
		b:scale(Vector3.new(-6, top, 4.5))
		b:book(CFrame.new(-4.2, top, 4.4) * CFrame.Angles(0, -0.3, 0), P.book[5])
		b:candle(Vector3.new(-3.2, top, 4.8), { light = 9 })
		for k = 0, 2 do
			b:bottle(Vector3.new(-12 + k * 0.5, top, 4.8), P.glass[k + 1], 0.8)
		end
		local function jarWall(side, along, w, h)
			local tops = b:shelves(b:wall(side, along), w, h or 7, 1.1, 4, { back = true })
			for i = 1, #tops - 1 do
				b:fill(tops[i], w - 0.5, i % 2 == 1 and "jars" or "bottles")
			end
		end
		jarWall("back", -12.5, 4.2)
		jarWall("back", -2.8, 5.8)
		jarWall("left", 3, 3.6)
		jarWall("right", 0.2, 6.6)
		b:cauldron(b:at(4.4, 9.6), C(110, 180, 96))
		b:herbRack(CFrame.new(-5, R.top - 1.5, -2.2), 7, 6)
		b:herbRack(CFrame.new(-11, R.top - 1.5, 9.6), 5, 4)
		b:crate(b:cf(-13.6, -4.6, 12), 1.8)
		b:sack(b:at(-11.6, -4.9), C(110, 120, 90))
		b:hangLantern(Vector3.new(-1, R.top - 0.3, 3), 1.6, { shadows = true, range = 20 })
		b:sconce(b:wall("left", -4), 6.2)
		b:sconce(b:wall("right", 10.5), 6.2)
	end,
}

-- Town Hall: council chamber with a dais and the clerk's desk, tables either side
D.TownHall = {
	room = { x0 = -28, x1 = 28, z0 = -9, z1 = 15, y = 1.5, top = 13.5 },
	doors = { { x = 0, z = -13.4, w = 6, h = 10, double = true, arch = true, t = 1.2 } },
	cuts = { { x = 0, z = -9.5, w = 6, h = 10 } },
	carve = { { -7.6, 7.6, -8.98, -1.0 } },
	build = function(b, R, F)
		b:into("Vestibule")
		b:slab(-4.8, 4.8, -12.8, -8.95, C(96, 92, 86))
		b:into()
		b:floor(C(96, 92, 86), M.Slate)
		b:ceiling({ color = C(140, 128, 104), mat = M.Plaster, spacing = 7 })
		b:rug(0, -1.5, 4.4, 14.5, P.rug[1])
		-- dais and the clerk's desk
		local dy = 0.8
		b:box(Vector3.new(18, dy, 7.6), CFrame.new(0, F + dy / 2, 11.2), P.planksWarm, M.WoodPlanks)
		b:box(Vector3.new(10, dy / 2, 1.2), CFrame.new(0, F + dy / 4, 6.8), P.planksWarm, M.WoodPlanks)
		local DF = F + dy
		b:counter(CFrame.new(0, DF, 9.4), 7, 2.4, { color = C(80, 56, 40), h = 3.4 })
		b:npcSpot(Vector3.new(0, DF, 11.7), Vector3.new(0, DF, 0), "Clerk")
		b:book(CFrame.new(-1.6, DF + 3.4, 9.3) * CFrame.Angles(0, 0.2, 0), P.book[1])
		b:box(Vector3.new(1.4, 0.06, 1.0), CFrame.new(0.6, DF + 3.43, 9.2) * CFrame.Angles(0, -0.15, 0), P.parchment, M.SmoothPlastic, true)
		b:candle(Vector3.new(2.6, DF + 3.4, 9.6), { light = 10 })
		b:chair(CFrame.new(5, DF, 12.4) * CFrame.Angles(0, math.rad(-20), 0), C(100, 50, 44))
		b:shield(b:wall("back", 0), 10.1, 2.6, P.cloth[1])
		for _, s in ipairs({ -1, 1 }) do
			b:banner(b:wall("back", s * 5), 10.6, 2.2, 6.2, P.cloth[1])
			b:plant(Vector3.new(s * 7.8, DF, 13.6))
		end
		-- council tables
		for _, s in ipairs({ -1, 1 }) do
			local x = s * 17
			b:table(b:cf(x, 2), 10, 3, 3)
			b:bench(b:cf(x, 0.1), 9)
			b:bench(b:cf(x, 3.9), 9)
			b:candle(b:at(x - 2, 2) + Vector3.new(0, 3, 0))
			b:candle(b:at(x + 2.5, 2.2) + Vector3.new(0, 3, 0))
			b:box(Vector3.new(1.3, 0.06, 0.9), CFrame.new(x + 0.4, F + 3.03, 1.8) * CFrame.Angles(0, 0.4, 0), P.parchment, M.SmoothPlastic, true)
		end
		b:bookcase(b:wall("left", 3), 5, 8, 4)
		b:board(b:wall("right", 3), 6, 5, 3.4, "map")
		b:board(b:wall("front", -13.5), 5.6, 3, 2.6)
		b:board(b:wall("front", 13.5), 5.6, 3, 2.6)
		b:chandelier(Vector3.new(-12, R.top - 0.3, 3), 5, 6, { range = 28, drop = 3 })
		b:chandelier(Vector3.new(12, R.top - 0.3, 3), 5, 6, { range = 28, drop = 3 })
		b:hangLantern(Vector3.new(0, R.top - 0.3, -4), 2.4, { range = 20 })
		for _, side in ipairs({ "left", "right" }) do
			b:sconce(b:wall(side, -6.4), 7.5)
			b:sconce(b:wall(side, 12.6), 7.5)
		end
	end,
}

-- Guild Hall: adventurers' hall with the registration counter, long tables, trophies
D.GuildHall = {
	room = { x0 = -22, x1 = 22, z0 = -6, z1 = 16, y = 1.2, top = 12.2 },
	doors = { { x = 0, z = -12.5, w = 6, h = 10, double = true, arch = true, color = C(70, 50, 38) } },
	cuts = { { x = 0, z = -6.5, w = 6, h = 10 } },
	carve = { { -8.6, 8.6, -5.98, -1.8 } },
	build = function(b, R, F)
		b:into("Vestibule")
		b:slab(-6.5, 6.5, -12, -5.95, C(94, 89, 82))
		b:into()
		b:floor()
		b:ceiling({ spacing = 6 })
		b:rug(0, 2, 4.4, 12, P.rug[2])
		b:counter(b:cf(0, 10.2), 12, 2.4)
		b:npcSpot(b:at(0, 12.6), b:at(0, 0), "GuildClerk")
		local top = F + 3.4
		b:book(CFrame.new(-3, top, 10.1) * CFrame.Angles(0, 0.3, 0), P.book[2])
		b:box(Vector3.new(1.3, 0.06, 0.9), CFrame.new(1.4, top + 0.03, 10.0) * CFrame.Angles(0, -0.2, 0), P.parchment, M.SmoothPlastic, true)
		b:candle(Vector3.new(4.4, top, 10.4), { light = 10 })
		for _, s in ipairs({ -1, 1 }) do
			b:banner(b:wall("back", s * 6.6), 9.2, 2.8, 6, P.cloth[2])
			b:barrel(b:at(s * 8.6, 14))
		end
		for _, s in ipairs({ -1, 1 }) do
			b:shield(b:wall("back", s * 3.8), 7.4, 2, P.cloth[2])
		end
		-- long tables
		for _, s in ipairs({ -1, 1 }) do
			local x = s * 11.5
			b:table(b:cf(x, 2.6), 9, 3, 3)
			b:bench(b:cf(x, 0.8), 8)
			b:bench(b:cf(x, 4.4), 8)
			b:candle(b:at(x, 2.6) + Vector3.new(0, 3, 0))
			b:mug(b:at(x - 2.4, 2.2) + Vector3.new(0, 3, 0))
			b:mug(b:at(x + 2.2, 3.0) + Vector3.new(0, 3, 0))
		end
		-- hearth with a trophy, weapon wall, quest board
		local fp = b:wall("left", 4.6)
		b:fireplace(fp, 6)
		b:box(Vector3.new(1.4, 1.6, 0.8), fp * CFrame.new(0, 7.6, -1.8 - 0.4), C(90, 66, 48), M.Fabric, true)
		for _, s in ipairs({ -1, 1 }) do
			b:box(Vector3.new(0.3, 2.2, 0.3), fp * CFrame.new(s * 0.9, 9.0, -2.2) * CFrame.Angles(0, 0, -s * 0.6), C(200, 188, 160), M.SmoothPlastic, true)
			b:box(Vector3.new(0.25, 1.0, 0.25), fp * CFrame.new(s * 1.7, 9.9, -2.2) * CFrame.Angles(0, 0, s * 0.3), C(200, 188, 160), M.SmoothPlastic, true)
		end
		b:swordRack(b:wall("right", 5), 5.6, 4)
		b:shield(b:wall("right", 5), 8.8, 2.6, P.cloth[1])
		b:axe(b:wall("right", 1.8) * CFrame.new(0, 6.2, -0.3) * CFrame.Angles(0, 0, 0.25))
		b:axe(b:wall("right", 8.2) * CFrame.new(0, 6.2, -0.3) * CFrame.Angles(0, 0, -0.25))
		b:board(b:wall("front", -15.5), 5.4, 4, 3)
		b:board(b:wall("front", 15.5), 5.4, 4, 3, "map")
		b:chest(b:cf(-18.8, 14.6))
		b:crate(b:cf(18.8, 14, 8), 2.2)
		b:chandelier(Vector3.new(-11, R.top - 0.3, 4), 4.6, 6, { range = 26 })
		b:chandelier(Vector3.new(11, R.top - 0.3, 4), 4.6, 6, { range = 26 })
		b:hangLantern(Vector3.new(0, R.top - 0.3, -3.6), 2, { range = 18 })
	end,
}

---------------------------------------------------------------- build / remove

-- The window panes are neon so the houses glow at night, which from inside reads
-- as a blank lamp. Give each window an inside: a glass pane flush with the wall,
-- glazing bars and a sill.
local function insideWindows(b, model)
	local R = b.R
	local found = {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and (p.Material == M.Neon or p.Material == M.Glass) and not p:FindFirstAncestor("Interior") then
			local pmin, pmax = lotBox(b.O, p)
			if pmin then
				local c, sz = (pmin + pmax) / 2, pmax - pmin
				local inX, inZ = c.X > R.x0 and c.X < R.x1, c.Z > R.z0 and c.Z < R.z1
				local side, a0, a1
				if c.Y > R.y + 1 and c.Y < R.top and sz.Y >= 2 and sz.Y < 8 then
					if math.abs(c.Z - R.z0) < 0.9 and sz.Z < 0.6 and inX then
						side, a0, a1 = "front", pmin.X, pmax.X
					elseif math.abs(c.Z - R.z1) < 0.9 and sz.Z < 0.6 and inX then
						side, a0, a1 = "back", pmin.X, pmax.X
					elseif math.abs(c.X - R.x0) < 0.9 and sz.X < 0.6 and inZ then
						side, a0, a1 = "left", pmin.Z, pmax.Z
					elseif math.abs(c.X - R.x1) < 0.9 and sz.X < 0.6 and inZ then
						side, a0, a1 = "right", pmin.Z, pmax.Z
					end
				end
				if side and a1 - a0 >= 0.8 then
					local merged = false
					for _, f in ipairs(found) do
						if f.side == side and math.abs(f.y0 - pmin.Y) < 0.6 and math.abs(f.y1 - pmax.Y) < 0.6 and a0 < f.a1 + 1 and a1 > f.a0 - 1 then
							f.a0, f.a1 = math.min(f.a0, a0), math.max(f.a1, a1)
							merged = true
							break
						end
					end
					if not merged then
						table.insert(found, { side = side, a0 = a0, a1 = a1, y0 = pmin.Y, y1 = pmax.Y })
					end
				end
			end
		end
	end
	b:into("Windows")
	local n = 0
	for _, f in ipairs(found) do
		local w, h = f.a1 - f.a0, f.y1 - f.y0
		if w >= 1.5 then
			local cf = b:wall(f.side, (f.a0 + f.a1) / 2)
			local v = (f.y0 + f.y1) / 2 - b.F
			b:box(Vector3.new(w, h, 0.1), cf * CFrame.new(0, v, 0.05), C(150, 168, 176), M.Glass, true)
			b:box(Vector3.new(0.16, h, 0.12), cf * CFrame.new(0, v, -0.03), P.timber, M.Wood, true)
			b:box(Vector3.new(w, 0.16, 0.12), cf * CFrame.new(0, v + h * 0.12, -0.03), P.timber, M.Wood, true)
			b:box(Vector3.new(w + 0.6, 0.22, 0.55), cf * CFrame.new(0, v - h / 2 - 0.11, -0.22), P.planksWarm, M.Wood)
			n += 1
		end
	end
	b:into()
	return n
end

function I.remove(model)
	local old = model:FindFirstChild("Interior")
	if old then
		old:Destroy()
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p:GetAttribute("InteriorCut") then
			p:Destroy()
		end
	end
	local f = backupFolder(model, false)
	if f then
		for _, p in ipairs(f:GetChildren()) do
			local path = p:GetAttribute("InteriorFrom") or ""
			local parent = model
			for name in string.gmatch(path, "[^/]+") do
				parent = parent:FindFirstChild(name) or parent
			end
			p:SetAttribute("InteriorFrom", nil)
			p.Parent = parent
		end
		f:Destroy()
	end
	model:SetAttribute("InteriorParts", nil)
end

function I.build(model)
	local d = D[model.Name]
	assert(d, "no interior design for " .. model.Name)
	I.remove(model)
	local O = model:GetPivot()
	local R = d.room
	local folder = backupFolder(model, true)
	local function store(p)
		if p:GetAttribute("InteriorCut") then
			p:Destroy()
		else
			p:SetAttribute("InteriorFrom", relPath(model, p))
			p.Parent = folder
		end
	end
	-- doorways: arched ones keep their stone ring above the springing line
	for _, door in ipairs(d.doors or {}) do
		local hmin, hmax = doorHole(R, door)
		if door.arch then
			local spring = R.y + door.h - door.w / 2
			cutHole(model, O, hmin, Vector3.new(hmax.X, spring, hmax.Z), store)
			cutHole(model, O, Vector3.new(hmin.X, spring, hmin.Z), hmax, store, { only = DOOR_MATS })
		else
			cutHole(model, O, hmin, hmax, store)
		end
	end
	for _, c in ipairs(d.cuts or {}) do
		local hmin, hmax = doorHole(R, c)
		cutHole(model, O, hmin, hmax, store)
	end
	for _, k in ipairs(d.carve or {}) do
		cutHole(model, O, Vector3.new(k[1], R.y, k[3]), Vector3.new(k[2], R.top, k[4]), store)
	end
	-- the room
	local interior = Instance.new("Model")
	interior.Name = "Interior"
	local b = setmetatable({ O = O, R = R, F = R.y + 0.2, root = interior, cur = interior, n = 0, seed = 11, name = model.Name }, B)
	b:into("OpenDoors")
	for _, door in ipairs(d.doors or {}) do
		b:openDoor(door)
	end
	b:into()
	d.build(b, R, b.F)
	insideWindows(b, model)
	-- a soft fill so the corners are not black (no shadows, low brightness)
	local fill = b:box(Vector3.new(0.2, 0.2, 0.2), CFrame.new((R.x0 + R.x1) / 2, R.top - 2, (R.z0 + R.z1) / 2), P.iron, M.SmoothPlastic, true)
	fill.Name = "FillLight"
	fill.Transparency = 1
	b:light(fill, math.min(60, math.max(R.x1 - R.x0, R.z1 - R.z0) * 0.75), 0.4)
	interior.Parent = model
	model:SetAttribute("InteriorParts", b.n)
	return b.n
end

-- find a building model by name under root (top-level models first)
local function findBuilding(root, name)
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == name and (m:GetAttribute("PadSize") ~= nil or m:GetAttribute("Lot") ~= nil) then
			return m
		end
	end
	local m = root:FindFirstChild(name, true)
	return (m and m:IsA("Model")) and m or nil
end

function I.buildAll(root)
	local out = {}
	for name in pairs(D) do
		local m = findBuilding(root, name)
		if m then
			out[name] = I.build(m)
		else
			out[name] = "missing"
		end
	end
	return out
end

function I.removeAll(root)
	for name in pairs(D) do
		local m = findBuilding(root, name)
		if m then
			I.remove(m)
		end
	end
end

return I
