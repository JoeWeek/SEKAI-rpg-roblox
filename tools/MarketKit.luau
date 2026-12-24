--!strict
-- MarketKit: the market square (x 95..198, z -52..52, ground y 4), rebuilt
-- busy: dyed and striped cloth stalls with sagging awnings, a round tent, a
-- handcart, goods of every kind, crates, barrels and sacks, and strings of
-- pennants. Lives in SEKAI as ServerStorage.ItemKit.MarketKit (this file is
-- the master copy; it isn't synced by Rojo).
--
--   local M = require(game.ServerStorage.ItemKit.MarketKit)
--   M.makeMeshes()  -- publishes the cloth meshes missing from ItemKit.Meshes
--   M.build()       -- builds Workspace.Market (clears it first); the old
--                   -- stalls move to ServerStorage.MarketBackup
--
-- Cloth (awnings, the tent, pennants) is EditableMesh geometry published as
-- plain meshes and tinted with the part's Color, so one mesh serves every
-- dye. Striped cloth is two meshes over each other (the odd and the even
-- stripes), each with its own colour; both carry tiny corner triangles so
-- they share the same bounds and line up at any size.

local AssetService = game:GetService("AssetService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}

local GROUND = 4
local SEED = 9311

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Muted dyes (the village's palette).
local DYES = {
	madder = rgb(142, 64, 52),
	ochre = rgb(178, 138, 72),
	indigo = rgb(64, 78, 106),
	olive = rgb(106, 110, 66),
	plum = rgb(106, 70, 94),
	teal = rgb(62, 104, 100),
	rust = rgb(156, 90, 54),
	moss = rgb(84, 104, 70),
	cream = rgb(206, 192, 162),
	canvas = rgb(176, 160, 128),
}

local WOOD = rgb(104, 78, 54)
local WOOD_DARK = rgb(78, 58, 40)
local WOOD_LIGHT = rgb(140, 108, 74)
local WICKER = rgb(158, 124, 78)
local IRON = rgb(48, 48, 52)
local ROPE = rgb(150, 132, 100)

local rng = Random.new(SEED)

-- Meshes -----------------------------------------------------------------------

local function addTri(
	em: EditableMesh,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ua: Vector2,
	ub: Vector2,
	uc: Vector2
)
	local ia, ib, ic = em:AddVertex(a), em:AddVertex(b), em:AddVertex(c)
	local face = em:AddTriangle(ia, ib, ic)
	local ta, tb, tc = em:AddUV(ua), em:AddUV(ub), em:AddUV(uc)
	em:SetFaceUVs(face, { ta, tb, tc })
end

-- A quad seen from both sides (a front copy and a back copy, the back one
-- nudged along its normal so they don't fight).
local function cloth(
	em: EditableMesh,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	uv: { Vector2 }
)
	local normal = (b - a):Cross(d - a)
	local n = if normal.Magnitude > 1e-6 then normal.Unit * 0.004 else Vector3.zero
	addTri(em, a, b, c, uv[1], uv[2], uv[3])
	addTri(em, a, c, d, uv[1], uv[3], uv[4])
	addTri(em, a - n, c - n, b - n, uv[1], uv[3], uv[2])
	addTri(em, a - n, d - n, c - n, uv[1], uv[4], uv[3])
end

-- Tiny triangles at two opposite corners, so every mesh of a set has the
-- same bounds.
local function anchors(em: EditableMesh, min: Vector3, max: Vector3)
	local e = 0.001
	local uv = Vector2.zero
	addTri(em, min, min + Vector3.new(e, 0, 0), min + Vector3.new(0, e, 0), uv, uv, uv)
	addTri(em, max, max - Vector3.new(0, e, 0), max - Vector3.new(e, 0, 0), uv, uv, uv)
end

local STRIPES = 8

-- A stall awning: a cloth sheet from a high back bar to a lower front bar,
-- sagging between them and between the front posts, with a scalloped
-- valance along the front. x across (-0.5..0.5), z back to front, y up.
local function awningMeshes(): (EditableMesh, EditableMesh)
	local meshes = { AssetService:CreateEditableMesh(), AssetService:CreateEditableMesh() }
	local nx, nz = 32, 8
	local function sheet(u: number, t: number): Vector3
		-- u 0..1 across, t 0..1 back to front
		local y = 0.5 - 0.8 * t
		y -= 0.14 * math.sin(math.pi * t) -- belly between the bars
		y -= 0.1 * t * math.sin(math.pi * u) -- slack between the front posts
		y += 0.012 * math.sin(u * 37) * math.sin(math.pi * t) -- creases
		return Vector3.new(u - 0.5, y, t - 0.5)
	end
	for i = 0, nx - 1 do
		local u0, u1 = i / nx, (i + 1) / nx
		local em = meshes[(math.floor(i / (nx / STRIPES)) % 2) + 1]
		for j = 0, nz - 1 do
			local t0, t1 = j / nz, (j + 1) / nz
			cloth(em, sheet(u0, t0), sheet(u1, t0), sheet(u1, t1), sheet(u0, t1), {
				Vector2.new(u0, t0),
				Vector2.new(u1, t0),
				Vector2.new(u1, t1),
				Vector2.new(u0, t1),
			})
		end
		-- the valance under the front edge: scalloped, two scallops a stripe
		local top0, top1 = sheet(u0, 1), sheet(u1, 1)
		local function drop(u: number): number
			local s = math.abs(math.sin(u * math.pi * STRIPES * 2))
			return 0.11 + 0.08 * s
		end
		local bottom0 = top0 - Vector3.new(0, drop(u0), -0.01)
		local bottom1 = top1 - Vector3.new(0, drop(u1), -0.01)
		cloth(
			em,
			bottom0,
			bottom1,
			top1,
			top0,
			{ Vector2.new(u0, 0), Vector2.new(u1, 0), Vector2.new(u1, 0.2), Vector2.new(u0, 0.2) }
		)
	end
	for _, em in meshes do
		anchors(em, Vector3.new(-0.5, -0.5, -0.5), Vector3.new(0.5, 0.5, 0.5))
	end
	return meshes[1], meshes[2]
end

-- A round market tent: a hanging wall open at the front (-Z... the front is
-- +Z), a bell-shaped roof and a scalloped valance at the eaves.
local function tentMeshes(): (EditableMesh, EditableMesh)
	local meshes = { AssetService:CreateEditableMesh(), AssetService:CreateEditableMesh() }
	local segments = 24
	local eave = 0.02
	local function roofAt(angle: number, t: number): Vector3
		-- t 0 at the eave, 1 at the apex; the roof bows in (a bell)
		local r = 0.5 * (1 - t) ^ 1.35
		local y = eave + 0.48 * t
		return Vector3.new(math.sin(angle) * r, y, math.cos(angle) * r)
	end
	for k = 0, segments - 1 do
		local a0 = k / segments * math.pi * 2
		local a1 = (k + 1) / segments * math.pi * 2
		local em = meshes[(math.floor(k / 2) % 2) + 1]
		local rings = 6
		for j = 0, rings - 1 do
			local t0, t1 = j / rings, (j + 1) / rings
			cloth(em, roofAt(a0, t0), roofAt(a1, t0), roofAt(a1, t1), roofAt(a0, t1), {
				Vector2.new(k / segments, t0),
				Vector2.new((k + 1) / segments, t0),
				Vector2.new((k + 1) / segments, t1),
				Vector2.new(k / segments, t1),
			})
		end
		-- valance
		local function edge(angle: number, y: number): Vector3
			return Vector3.new(math.sin(angle) * 0.505, y, math.cos(angle) * 0.505)
		end
		local d0 = 0.06 + 0.05 * math.abs(math.sin(k * math.pi / 2))
		local d1 = 0.06 + 0.05 * math.abs(math.sin((k + 1) * math.pi / 2))
		cloth(
			em,
			edge(a0, eave - d0),
			edge(a1, eave - d1),
			edge(a1, eave),
			edge(a0, eave),
			{ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(1, 0.1), Vector2.new(0, 0.1) }
		)
		-- the wall, except a doorway at the front (+Z, angle 0)
		local mid = (a0 + a1) / 2
		local front = math.abs(math.atan2(math.sin(mid), math.cos(mid))) < math.rad(40)
		if not front then
			local function wall(angle: number, y: number): Vector3
				return Vector3.new(math.sin(angle) * 0.49, y, math.cos(angle) * 0.49)
			end
			cloth(
				em,
				wall(a0, -0.5),
				wall(a1, -0.5),
				wall(a1, eave),
				wall(a0, eave),
				{ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(1, 1), Vector2.new(0, 1) }
			)
		end
	end
	for _, em in meshes do
		anchors(em, Vector3.new(-0.5, -0.5, -0.5), Vector3.new(0.5, 0.5, 0.5))
	end
	return meshes[1], meshes[2]
end

-- A parasol: a shallow striped cone with a scalloped edge (no wall).
local function parasolMeshes(): (EditableMesh, EditableMesh)
	local meshes = { AssetService:CreateEditableMesh(), AssetService:CreateEditableMesh() }
	local segments = 16
	local eave = -0.3
	local function roofAt(angle: number, t: number): Vector3
		local r = 0.5 * (1 - t) ^ 1.15
		return Vector3.new(math.sin(angle) * r, eave + 0.8 * t, math.cos(angle) * r)
	end
	for k = 0, segments - 1 do
		local a0 = k / segments * math.pi * 2
		local a1 = (k + 1) / segments * math.pi * 2
		local em = meshes[(k % 2) + 1]
		local rings = 4
		for j = 0, rings - 1 do
			local t0, t1 = j / rings, (j + 1) / rings
			cloth(em, roofAt(a0, t0), roofAt(a1, t0), roofAt(a1, t1), roofAt(a0, t1), {
				Vector2.new(k / segments, t0),
				Vector2.new((k + 1) / segments, t0),
				Vector2.new((k + 1) / segments, t1),
				Vector2.new(k / segments, t1),
			})
		end
		-- one scallop a panel
		local function edge(angle: number, y: number): Vector3
			return Vector3.new(math.sin(angle) * 0.502, y, math.cos(angle) * 0.502)
		end
		local mid = (a0 + a1) / 2
		local uv =
			{ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(1, 0.1), Vector2.new(0, 0.1) }
		cloth(em, edge(a0, eave - 0.06), edge(mid, eave - 0.2), edge(mid, eave), edge(a0, eave), uv)
		cloth(em, edge(mid, eave - 0.2), edge(a1, eave - 0.06), edge(a1, eave), edge(mid, eave), uv)
	end
	for _, em in meshes do
		anchors(em, Vector3.new(-0.5, -0.5, -0.5), Vector3.new(0.5, 0.5, 0.5))
	end
	return meshes[1], meshes[2]
end

-- A pennant: a two-sided triangle hanging point down.
local function pennantMesh(): EditableMesh
	local em = AssetService:CreateEditableMesh()
	local a, b, c = Vector3.new(-0.5, 0.5, 0), Vector3.new(0.5, 0.5, 0), Vector3.new(0, -0.5, 0.06)
	local ua, ub, uc = Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0.5, 1)
	addTri(em, a, c, b, ua, uc, ub)
	addTri(
		em,
		a + Vector3.new(0, 0, -0.01),
		b + Vector3.new(0, 0, -0.01),
		c + Vector3.new(0, 0, -0.01),
		ua,
		ub,
		uc
	)
	return em
end

local MESH_NAMES = { "AwningA", "AwningB", "TentA", "TentB", "ParasolA", "ParasolB", "Pennant" }

function M.makeMeshes(remake: boolean?)
	local folder = ServerStorage:WaitForChild("ItemKit"):WaitForChild("Meshes")
	local a1, a2 = awningMeshes()
	local t1, t2 = tentMeshes()
	local p1, p2 = parasolMeshes()
	local built: { [string]: EditableMesh } = {
		AwningA = a1,
		AwningB = a2,
		TentA = t1,
		TentB = t2,
		ParasolA = p1,
		ParasolB = p2,
		Pennant = pennantMesh(),
	}
	for _, name in MESH_NAMES do
		local key = "Market" .. name
		local old = folder:FindFirstChild(key)
		if old and not remake then
			continue -- already published (pass true to publish them all again)
		end
		if old then
			old:Destroy()
		end
		local content = AssetService:CreatePlatformContentAsync(
			built[name],
			Enum.AssetType.Mesh,
			{ Name = key }
		)
		local uri = content.Uri
		assert(uri, "no asset id came back")
		local id = string.match(uri, "^(rbxassetid://%d+)") or uri
		local part = AssetService:CreateMeshPartAsync(Content.fromUri(id), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		part.Name = "Body"
		part.Anchored = true
		local model = Instance.new("Model")
		model.Name = key
		model:SetAttribute("AssetId", id)
		model:SetAttribute("Builder", "MarketKit.makeMeshes")
		part.Parent = model
		model.PrimaryPart = part
		model.Parent = folder
	end
end

local function meshTemplate(name: string): MeshPart
	local model = ServerStorage:WaitForChild("ItemKit")
		:WaitForChild("Meshes")
		:FindFirstChild("Market" .. name)
	local body = model and model:FindFirstChild("Body")
	assert(body and body:IsA("MeshPart"), "run M.makeMeshes() first (Market" .. name .. ")")
	return body
end

-- Parts ------------------------------------------------------------------------

type Props = { [string]: any }

local function part(
	parent: Instance,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- Small things: no shadows, no collisions, no queries.
local SMALL: Props = { CastShadow = false, CanCollide = false, CanQuery = false, CanTouch = false }

local function ball(
	parent: Instance,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	-- an ellipsoid: a Ball part is always round, a sphere mesh stretches
	local p = part(parent, size, cframe, color, material, SMALL)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function cylinder(
	parent: Instance,
	length: number,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): BasePart
	-- a Part cylinder runs along its X axis; `cframe` gives it standing up
	local p = part(
		parent,
		Vector3.new(length, diameter, diameter),
		cframe * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		props or SMALL
	);
	(p :: Part).Shape = Enum.PartType.Cylinder
	return p
end

local function vary(c: Color3, amount: number): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(
		h,
		math.clamp(s * (1 + rng:NextNumber(-amount, amount)), 0, 1),
		math.clamp(v * (1 + rng:NextNumber(-amount, amount)), 0, 1)
	)
end

-- Containers -----------------------------------------------------------------

-- A crate standing at `at` (its foot). `fill`: what's heaped in it, if open.
local function crate(
	parent: Instance,
	at: CFrame,
	size: Vector3,
	fill: Color3?,
	fillMaterial: Enum.Material?
)
	local model = Instance.new("Model")
	model.Name = "Crate"
	local wood = vary(WOOD_LIGHT, 0.12)
	local base = at * CFrame.new(0, size.Y / 2, 0)
	if fill then
		-- an open crate: walls of slats, a heap of goods
		local t = 0.18
		part(
			model,
			Vector3.new(size.X, t, size.Z),
			at * CFrame.new(0, t / 2, 0),
			wood,
			Enum.Material.WoodPlanks
		)
		for _, side in { -1, 1 } do
			for k = 0, 2 do
				local y = 0.25 + k * (size.Y - 0.3) / 3 + (size.Y - 0.3) / 6
				part(
					model,
					Vector3.new(size.X, (size.Y - 0.3) / 3 - 0.06, t),
					at * CFrame.new(0, y, side * (size.Z / 2 - t / 2)),
					wood,
					Enum.Material.WoodPlanks
				)
				part(
					model,
					Vector3.new(t, (size.Y - 0.3) / 3 - 0.06, size.Z - t * 2),
					at * CFrame.new(side * (size.X / 2 - t / 2), y, 0),
					wood,
					Enum.Material.WoodPlanks
				)
			end
		end
		for _ = 1, math.floor(size.X * size.Z * 2.2) do
			local d = rng:NextNumber(0.42, 0.6)
			ball(
				model,
				Vector3.one * d,
				at
					* CFrame.new(
						rng:NextNumber(-size.X / 2 + 0.4, size.X / 2 - 0.4),
						size.Y - 0.25 + rng:NextNumber(0, 0.3),
						rng:NextNumber(-size.Z / 2 + 0.4, size.Z / 2 - 0.4)
					),
				vary(fill, 0.12),
				fillMaterial
			)
		end
	else
		part(model, size, base, wood, Enum.Material.WoodPlanks, { CanCollide = true })
		-- corner battens
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				part(
					model,
					Vector3.new(0.2, size.Y + 0.02, 0.2),
					base * CFrame.new(sx * (size.X / 2 - 0.08), 0, sz * (size.Z / 2 - 0.08)),
					WOOD_DARK,
					Enum.Material.Wood,
					SMALL
				)
			end
		end
	end
	model.Parent = parent
end

local function barrel(parent: Instance, at: CFrame, height: number, fill: Color3?)
	local model = Instance.new("Model")
	model.Name = "Barrel"
	local d = height * 0.72
	cylinder(
		model,
		height,
		d,
		at * CFrame.new(0, height / 2, 0),
		vary(WOOD, 0.1),
		Enum.Material.Wood,
		{ CanCollide = true }
	)
	cylinder(
		model,
		height * 0.7,
		d + 0.12,
		at * CFrame.new(0, height / 2, 0),
		vary(WOOD, 0.1),
		Enum.Material.Wood
	)
	for _, y in { 0.16, 0.84 } do
		cylinder(
			model,
			0.14,
			d + 0.16,
			at * CFrame.new(0, height * y, 0),
			IRON,
			Enum.Material.Metal
		)
	end
	if fill then
		cylinder(
			model,
			0.1,
			d - 0.15,
			at * CFrame.new(0, height - 0.02, 0),
			fill,
			Enum.Material.Sand
		)
	end
	model.Parent = parent
end

local function sack(parent: Instance, at: CFrame, size: number, open: Color3?)
	local model = Instance.new("Model")
	model.Name = "Sack"
	local burlap = vary(rgb(170, 148, 108), 0.1)
	local body = ball(
		model,
		Vector3.new(size, size * 1.15, size * 0.95),
		at * CFrame.new(0, size * 0.5, 0),
		burlap,
		Enum.Material.Fabric
	)
	body.CastShadow = true
	if open then
		cylinder(
			model,
			size * 0.35,
			size * 0.72,
			at * CFrame.new(0, size * 0.98, 0),
			burlap,
			Enum.Material.Fabric
		)
		ball(
			model,
			Vector3.new(size * 0.66, size * 0.3, size * 0.66),
			at * CFrame.new(0, size * 1.15, 0),
			open,
			Enum.Material.Sand
		)
	else
		cylinder(
			model,
			size * 0.25,
			size * 0.3,
			at * CFrame.new(0, size * 1.12, 0),
			burlap,
			Enum.Material.Fabric
		)
		cylinder(
			model,
			0.08,
			size * 0.34,
			at * CFrame.new(0, size * 1.02, 0),
			ROPE,
			Enum.Material.Fabric
		)
	end
	model.Parent = parent
end

-- A wicker basket heaped with round things (apples, onions, eggs...).
local function basket(
	parent: Instance,
	at: CFrame,
	diameter: number,
	fill: Color3?,
	fillSize: number?
)
	local model = Instance.new("Model")
	model.Name = "Basket"
	local h = diameter * 0.45
	cylinder(
		model,
		h,
		diameter,
		at * CFrame.new(0, h / 2, 0),
		vary(WICKER, 0.08),
		Enum.Material.Fabric
	)
	cylinder(
		model,
		0.12,
		diameter + 0.1,
		at * CFrame.new(0, h, 0),
		vary(WICKER, 0.1),
		Enum.Material.Wood
	)
	if fill then
		local s = fillSize or 0.42
		local count = math.floor((diameter / s) ^ 2 * 1.1)
		for i = 1, count do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber()) * (diameter / 2 - s / 2)
			local heap = (1 - r / (diameter / 2)) * s * 1.3
			ball(
				model,
				Vector3.one * s * rng:NextNumber(0.9, 1.1),
				at
					* CFrame.new(
						math.cos(a) * r,
						h + heap * 0.5 + (if i % 3 == 0 then s * 0.4 else 0),
						math.sin(a) * r
					),
				vary(fill, 0.12)
			)
		end
	end
	model.Parent = parent
end

-- Goods ------------------------------------------------------------------------

local function itemModel(name: string): Model?
	local items = ReplicatedStorage:FindFirstChild("PlaceAssets")
	local found = items and items:FindFirstChild("Items")
	local model = found and found:FindFirstChild(name)
	if model and model:IsA("Model") then
		local copy = model:Clone()
		for _, d in copy:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				if d.Name == "Handle" then
					d.Transparency = 1
				end
			end
		end
		return copy
	end
	return nil
end

-- Sets a model down with its foot at `at`.
local function setDown(model: Model, at: CFrame, parent: Instance)
	model:PivotTo(at)
	local cframe, size = model:GetBoundingBox()
	local bottom = cframe.Position.Y - size.Y / 2
	model:PivotTo(model:GetPivot() + Vector3.new(0, at.Position.Y - bottom, 0))
	model.Parent = parent
end

local function items(
	parent: Instance,
	name: string,
	at: CFrame,
	count: number,
	spread: Vector3,
	scale: number?
)
	for _ = 1, count do
		local model = itemModel(name)
		if model == nil then
			return
		end
		if scale then
			model:ScaleTo(model:GetScale() * scale)
		end
		local offset =
			Vector3.new(rng:NextNumber(-spread.X, spread.X), 0, rng:NextNumber(-spread.Z, spread.Z))
		local lying = if name == "BakedBread"
				or name == "Corn"
				or name == "Wheat"
			then CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
			else CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		setDown(model, at * CFrame.new(offset) * lying, parent)
	end
end

local function jar(parent: Instance, at: CFrame, height: number, color: Color3)
	local model = Instance.new("Model")
	model.Name = "Jar"
	local w = height * rng:NextNumber(0.6, 0.85)
	ball(
		model,
		Vector3.new(w, height * 0.8, w),
		at * CFrame.new(0, height * 0.4, 0),
		color,
		Enum.Material.Slate
	)
	cylinder(
		model,
		height * 0.25,
		w * 0.45,
		at * CFrame.new(0, height * 0.82, 0),
		color,
		Enum.Material.Slate
	)
	cylinder(
		model,
		0.08,
		w * 0.58,
		at * CFrame.new(0, height * 0.95, 0),
		color,
		Enum.Material.Slate
	)
	model.Parent = parent
end

local function bowl(parent: Instance, at: CFrame, diameter: number, color: Color3, heap: Color3?)
	cylinder(
		parent,
		diameter * 0.32,
		diameter,
		at * CFrame.new(0, diameter * 0.16, 0),
		color,
		Enum.Material.Slate
	)
	if heap then
		ball(
			parent,
			Vector3.new(diameter * 0.86, diameter * 0.42, diameter * 0.86),
			at * CFrame.new(0, diameter * 0.34, 0),
			heap,
			Enum.Material.Sand
		)
	end
end

local function fish(parent: Instance, at: CFrame, length: number, color: Color3)
	local body = ball(
		parent,
		Vector3.new(length, length * 0.28, length * 0.36),
		at * CFrame.new(0, length * 0.14, 0),
		color,
		Enum.Material.Metal
	)
	body.Reflectance = 0.08
	local tail = part(
		parent,
		Vector3.new(0.05, length * 0.36, length * 0.3),
		at * CFrame.new(-length * 0.55, length * 0.16, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color:Lerp(Color3.new(0, 0, 0), 0.2),
		Enum.Material.SmoothPlastic,
		SMALL
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Wedge
	mesh.Parent = tail
end

local function clothBolt(parent: Instance, at: CFrame, length: number, color: Color3)
	cylinder(
		parent,
		length,
		0.7,
		at * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.Material.Fabric
	)
end

-- Things hanging from the awning frame: herbs, sausages, garlic, cloth.
local function hangers(parent: Instance, from: CFrame, width: number, kind: string)
	local count = math.floor(width / 0.9)
	for i = 1, count do
		local x = -width / 2 + (i - 0.5) * width / count + rng:NextNumber(-0.15, 0.15)
		local drop = rng:NextNumber(0.5, 1.1)
		local top = from * CFrame.new(x, 0, 0)
		part(
			parent,
			Vector3.new(0.05, drop, 0.05),
			top * CFrame.new(0, -drop / 2, 0),
			ROPE,
			Enum.Material.Fabric,
			SMALL
		)
		local hang = top * CFrame.new(0, -drop, 0)
		if kind == "herbs" then
			ball(
				parent,
				Vector3.new(0.5, 1.1, 0.5),
				hang * CFrame.new(0, -0.45, 0),
				vary(rgb(96, 116, 64), 0.15),
				Enum.Material.Grass
			)
		elseif kind == "sausages" then
			for k = 0, 2 do
				cylinder(
					parent,
					0.9,
					0.3,
					hang * CFrame.new(rng:NextNumber(-0.1, 0.1), -0.5 - k * 0.15, (k - 1) * 0.25),
					vary(rgb(132, 66, 52), 0.1),
					Enum.Material.SmoothPlastic
				)
			end
		elseif kind == "garlic" then
			-- a plait of bulbs, alternating left and right
			for k = 0, 5 do
				local side = if k % 2 == 0 then -0.09 else 0.09
				ball(
					parent,
					Vector3.new(0.27, 0.24, 0.27),
					hang * CFrame.new(side, -0.12 - k * 0.17, rng:NextNumber(-0.03, 0.03)),
					vary(rgb(206, 192, 186), 0.05)
				)
			end
		elseif kind == "cloth" then
			local c = vary(
				({ DYES.madder, DYES.indigo, DYES.ochre, DYES.plum, DYES.teal, DYES.cream })[rng:NextInteger(
					1,
					6
				)],
				0.08
			)
			part(
				parent,
				Vector3.new(0.8, 2.2, 0.06),
				hang * CFrame.new(0, -1.1, 0) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
				c,
				Enum.Material.Fabric,
				SMALL
			)
		elseif kind == "lantern" then
			cylinder(
				parent,
				0.5,
				0.45,
				hang * CFrame.new(0, -0.25, 0),
				rgb(205, 112, 44),
				Enum.Material.Neon
			)
		end
	end
end

-- What's on a stall's counter (a strip `w` wide, `d` deep, top at `top`).
local function goods(parent: Instance, kind: string, top: CFrame, w: number, d: number)
	local slots = math.max(2, math.floor(w / 1.8))
	local function slot(i: number): CFrame
		return top * CFrame.new(-w / 2 + (i - 0.5) * w / slots, 0, rng:NextNumber(-0.15, 0.15))
	end
	if kind == "produce" then
		local fills = {
			rgb(150, 44, 40),
			rgb(126, 150, 70),
			rgb(196, 130, 52),
			rgb(120, 64, 96),
			rgb(190, 160, 70),
		}
		for i = 1, slots do
			basket(parent, slot(i), math.min(1.6, d * 0.7), fills[(i - 1) % #fills + 1], 0.4)
		end
	elseif kind == "apples" then
		for i = 1, slots do
			if i % 2 == 1 then
				basket(parent, slot(i), 1.5, rgb(150, 44, 40), 0.42)
			else
				items(parent, "Apple", slot(i), 4, Vector3.new(0.5, 0, 0.4), 0.8)
			end
		end
	elseif kind == "bread" then
		for i = 1, slots do
			if i % 3 == 0 then
				basket(parent, slot(i), 1.5)
				items(
					parent,
					"BakedBread",
					slot(i) * CFrame.new(0, 0.7, 0),
					2,
					Vector3.new(0.2, 0, 0.2),
					0.7
				)
			else
				items(parent, "BakedBread", slot(i), 3, Vector3.new(0.4, 0, 0.4), 0.8)
			end
		end
	elseif kind == "pottery" then
		local glazes = {
			rgb(160, 92, 62),
			rgb(92, 108, 120),
			rgb(196, 180, 150),
			rgb(120, 84, 60),
			rgb(84, 104, 90),
		}
		for i = 1, slots do
			local c = glazes[rng:NextInteger(1, #glazes)]
			if i % 2 == 0 then
				bowl(parent, slot(i), 1.2, c)
				bowl(parent, slot(i) * CFrame.new(0, 0.38, 0), 1.0, c)
			else
				jar(parent, slot(i), rng:NextNumber(1.2, 1.9), c)
			end
		end
	elseif kind == "fish" then
		-- a bed of ice and rows of fish
		part(
			parent,
			Vector3.new(w - 0.2, 0.25, d - 0.2),
			top * CFrame.new(0, 0.12, 0),
			rgb(196, 212, 218),
			Enum.Material.Ice,
			SMALL
		)
		local colors =
			{ rgb(150, 156, 160), rgb(122, 130, 120), rgb(170, 164, 150), rgb(110, 120, 136) }
		-- two rows, lying side on, heads towards the middle
		local count = math.max(2, math.floor(w / 1.8))
		for _, row in { -1, 1 } do
			for i = 1, count do
				local x = -w / 2 + (i - 0.5) * w / count + rng:NextNumber(-0.15, 0.15)
				local turn = (if row == 1 then math.pi else 0) + rng:NextNumber(-0.25, 0.25)
				fish(
					parent,
					top * CFrame.new(x, 0.25, row * d * 0.24) * CFrame.Angles(0, turn, 0),
					rng:NextNumber(1.3, 1.7),
					colors[rng:NextInteger(1, #colors)]
				)
			end
		end
	elseif kind == "fabric" then
		local dyes =
			{ DYES.madder, DYES.indigo, DYES.ochre, DYES.plum, DYES.teal, DYES.olive, DYES.cream }
		for i = 1, slots do
			for k = 0, rng:NextInteger(1, 2) do
				clothBolt(
					parent,
					slot(i)
						* CFrame.new(0, k * 0.66, 0)
						* CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0),
					math.min(d, 1.8),
					vary(dyes[rng:NextInteger(1, #dyes)], 0.08)
				)
			end
		end
	elseif kind == "herbs" then
		local spices = {
			rgb(176, 120, 46),
			rgb(150, 58, 40),
			rgb(110, 124, 70),
			rgb(196, 170, 96),
			rgb(96, 70, 52),
		}
		for i = 1, slots do
			bowl(
				parent,
				slot(i) * CFrame.new(0, 0, -0.3),
				1.0,
				rgb(120, 84, 60),
				spices[(i - 1) % #spices + 1]
			)
			sack(parent, slot(i) * CFrame.new(0.3, 0, 0.35), 0.8, spices[(i + 1) % #spices + 1])
		end
	elseif kind == "meat" then
		for i = 1, slots do
			ball(
				parent,
				Vector3.new(1.2, 0.8, 0.9),
				slot(i) * CFrame.new(0, 0.4, 0),
				vary(rgb(150, 76, 62), 0.1),
				Enum.Material.SmoothPlastic
			)
			ball(
				parent,
				Vector3.new(0.9, 0.5, 0.7),
				slot(i) * CFrame.new(0.3, 0.25, 0.4),
				vary(rgb(186, 120, 96), 0.1),
				Enum.Material.SmoothPlastic
			)
		end
	elseif kind == "cheese" then
		for i = 1, slots do
			for k = 0, rng:NextInteger(0, 2) do
				cylinder(
					parent,
					0.5,
					1.3,
					slot(i) * CFrame.new(rng:NextNumber(-0.1, 0.1), 0.25 + k * 0.5, 0),
					vary(rgb(206, 170, 86), 0.08),
					Enum.Material.SmoothPlastic
				)
			end
			basket(parent, slot(i) * CFrame.new(0.5, 0, 0.4), 0.9, rgb(222, 210, 186), 0.28)
		end
	elseif kind == "potions" then
		local names = { "HealthPotion", "ManaDraught", "Antidote", "SpeedTonic" }
		for i = 1, slots do
			items(parent, names[(i - 1) % #names + 1], slot(i), 3, Vector3.new(0.5, 0, 0.3), 0.8)
		end
		items(parent, "Moonleaf", top * CFrame.new(0, 0, 0.3), 3, Vector3.new(w * 0.4, 0, 0.1))
	elseif kind == "tools" then
		local names = {
			"StarterPickaxe",
			"StarterAxe",
			"StarterSickle",
			"SmithHammer",
			"CopperPickaxe",
			"CopperAxe",
		}
		for i = 1, slots do
			local model = itemModel(names[(i - 1) % #names + 1])
			if model then
				-- laid flat on the counter
				setDown(
					model,
					slot(i) * CFrame.Angles(math.pi / 2, 0, rng:NextNumber(-0.3, 0.3)),
					parent
				)
			end
		end
		items(parent, "IronBar", top * CFrame.new(-w / 4, 0, 0.3), 3, Vector3.new(0.3, 0, 0.1))
		items(parent, "CopperBar", top * CFrame.new(w / 4, 0, 0.3), 3, Vector3.new(0.3, 0, 0.1))
	elseif kind == "flowers" then
		local petals = {
			rgb(196, 120, 120),
			rgb(214, 196, 120),
			rgb(150, 120, 170),
			rgb(226, 220, 206),
			rgb(200, 110, 70),
		}
		for i = 1, slots do
			local at = slot(i)
			cylinder(
				parent,
				0.9,
				1.0,
				at * CFrame.new(0, 0.45, 0),
				vary(rgb(110, 90, 70), 0.1),
				Enum.Material.Wood
			)
			local c = petals[(i - 1) % #petals + 1]
			for _ = 1, 9 do
				local a = rng:NextNumber(0, 6.28)
				local r = rng:NextNumber(0, 0.4)
				local stemTop = at
					* CFrame.new(math.cos(a) * r, 1.4 + rng:NextNumber(0, 0.4), math.sin(a) * r)
				part(
					parent,
					Vector3.new(0.06, 0.6, 0.06),
					stemTop * CFrame.new(0, -0.3, 0),
					rgb(84, 110, 62),
					Enum.Material.Grass,
					SMALL
				)
				ball(parent, Vector3.one * rng:NextNumber(0.26, 0.38), stemTop, vary(c, 0.1))
			end
		end
	elseif kind == "grain" then
		for i = 1, slots do
			sack(parent, slot(i), 1.1, if i % 2 == 0 then rgb(206, 178, 110) else nil)
		end
		items(parent, "Wheat", top * CFrame.new(0, 0, 0.35), 3, Vector3.new(w * 0.35, 0, 0.1))
	elseif kind == "harvest" then
		for i = 1, slots do
			if i % 3 == 1 then
				ball(
					parent,
					Vector3.new(1.3, 0.95, 1.3),
					slot(i) * CFrame.new(0, 0.47, 0),
					vary(rgb(196, 118, 52), 0.08),
					Enum.Material.SmoothPlastic
				)
				cylinder(
					parent,
					0.3,
					0.14,
					slot(i) * CFrame.new(0, 1.0, 0),
					rgb(96, 84, 52),
					Enum.Material.Wood
				)
			elseif i % 3 == 2 then
				items(parent, "Corn", slot(i), 3, Vector3.new(0.4, 0, 0.3))
			else
				basket(parent, slot(i), 1.4, rgb(110, 140, 70), 0.55)
			end
		end
	elseif kind == "candles" then
		for i = 1, slots * 2 do
			local x = -w / 2 + (i - 0.5) * w / (slots * 2)
			local h = rng:NextNumber(0.5, 1.2)
			cylinder(
				parent,
				h,
				0.3,
				top * CFrame.new(x, h / 2, rng:NextNumber(-0.3, 0.3)),
				vary(rgb(226, 214, 186), 0.04),
				Enum.Material.SmoothPlastic
			)
		end
		items(parent, "Torch", top * CFrame.new(0, 0, 0.3), 2, Vector3.new(w * 0.3, 0, 0.1))
	end
end

-- Stalls -----------------------------------------------------------------------

export type StallSpec = {
	name: string,
	x: number,
	z: number,
	yaw: number, -- degrees; 0 faces +Z
	w: number,
	d: number,
	h: number?,
	cloth: { Color3 }, -- one colour (plain) or two (striped)
	goods: string,
	hang: string?,
	sign: boolean?,
	lamp: boolean?,
	back: string?, -- what's stacked behind the counter
}

local function awning(parent: Instance, cframe: CFrame, size: Vector3, colors: { Color3 })
	local a = meshTemplate("AwningA"):Clone()
	local b = meshTemplate("AwningB"):Clone()
	for i, piece in { a, b } do
		piece.Name = "Awning"
		piece.Size = size
		piece.CFrame = cframe
		piece.Color = colors[math.min(i, #colors)]
		if #colors == 1 and i == 2 then
			-- plain cloth: a faint second shade, like dye that took unevenly
			piece.Color = vary(colors[1], 0.05)
		end
		piece.Material = Enum.Material.Fabric
		piece.CanCollide = false
		piece.CanTouch = false
		piece.CastShadow = true
		piece.Parent = parent
	end
end

local function stall(parent: Instance, spec: StallSpec)
	local model = Instance.new("Model")
	model.Name = spec.name
	local origin = CFrame.new(spec.x, GROUND, spec.z) * CFrame.Angles(0, math.rad(spec.yaw), 0)
	local w, d = spec.w, spec.d
	local h = spec.h or 7.6
	local front = h - 1.6
	local wood = vary(WOOD, 0.1)
	local lean = math.rad(rng:NextNumber(-1.5, 1.5))
	-- posts
	for _, sx in { -1, 1 } do
		part(
			model,
			Vector3.new(0.45, h, 0.45),
			origin * CFrame.new(sx * (w / 2 - 0.3), h / 2, -d / 2 + 0.3) * CFrame.Angles(0, 0, lean),
			wood,
			Enum.Material.Wood,
			{ CanCollide = true }
		)
		part(
			model,
			Vector3.new(0.4, front, 0.4),
			origin
				* CFrame.new(sx * (w / 2 - 0.3), front / 2, d / 2 - 0.3)
				* CFrame.Angles(0, 0, lean),
			wood,
			Enum.Material.Wood,
			{ CanCollide = true }
		)
		-- side rail, back to front
		local a = Vector3.new(sx * (w / 2 - 0.3), h - 0.2, -d / 2 + 0.3)
		local b = Vector3.new(sx * (w / 2 - 0.3), front - 0.15, d / 2 - 0.3)
		local mid = (a + b) / 2
		part(
			model,
			Vector3.new(0.3, 0.3, (b - a).Magnitude + 0.3),
			origin * CFrame.lookAt(mid, b),
			wood,
			Enum.Material.Wood,
			SMALL
		)
	end
	part(
		model,
		Vector3.new(w - 0.2, 0.32, 0.32),
		origin * CFrame.new(0, h - 0.2, -d / 2 + 0.3),
		wood,
		Enum.Material.Wood,
		SMALL
	)
	part(
		model,
		Vector3.new(w - 0.2, 0.3, 0.3),
		origin * CFrame.new(0, front - 0.15, d / 2 - 0.3),
		wood,
		Enum.Material.Wood,
		SMALL
	)
	-- the awning over it all
	local drop = 2.2
	awning(
		model,
		origin * CFrame.new(0, h + 0.15 - drop / 2, 0.15),
		Vector3.new(w + 1.1, drop, d + 1.2),
		spec.cloth
	)
	-- the counter at the front, draped
	local counterTop = 2.6 -- waist high on the stallholder
	local counterD = math.min(2.6, d * 0.45)
	local cz = d / 2 - 0.4 - counterD / 2
	part(
		model,
		Vector3.new(w - 0.5, 0.26, counterD),
		origin * CFrame.new(0, counterTop, cz),
		vary(WOOD_LIGHT, 0.08),
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	part(
		model,
		Vector3.new(w - 0.7, counterTop - 0.1, counterD - 0.3),
		origin * CFrame.new(0, (counterTop - 0.1) / 2, cz),
		WOOD_DARK,
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	local drape = spec.cloth[#spec.cloth]
	part(
		model,
		Vector3.new(w - 0.4, 1.4, 0.08),
		origin * CFrame.new(0, counterTop - 0.75, cz + counterD / 2 + 0.05),
		drape,
		Enum.Material.Fabric,
		SMALL
	)
	goods(model, spec.goods, origin * CFrame.new(0, counterTop + 0.13, cz), w - 1.1, counterD - 0.3)
	-- behind the counter: stock
	local backZ = -d / 2 + 1.1
	local back = spec.back or "crates"
	if back == "crates" then
		crate(
			model,
			origin * CFrame.new(-w / 4, 0, backZ) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0),
			Vector3.new(1.6, 1.2, 1.2)
		)
		crate(
			model,
			origin
				* CFrame.new(-w / 4 + 0.1, 1.2, backZ)
				* CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
			Vector3.new(1.3, 1, 1)
		)
		barrel(model, origin * CFrame.new(w / 4, 0, backZ), 1.7)
	elseif back == "sacks" then
		for i = -1, 1 do
			sack(model, origin * CFrame.new(i * 1.2, 0, backZ), 1.2)
		end
	elseif back == "shelf" then
		local shelfW = w - 1.2
		for k = 0, 2 do
			part(
				model,
				Vector3.new(shelfW, 0.18, 1),
				origin * CFrame.new(0, 1.2 + k * 1.3, -d / 2 + 0.85),
				WOOD,
				Enum.Material.WoodPlanks,
				SMALL
			)
		end
		for _, sx in { -1, 1 } do
			part(
				model,
				Vector3.new(0.2, 4.2, 1),
				origin * CFrame.new(sx * shelfW / 2, 2.1, -d / 2 + 0.85),
				WOOD_DARK,
				Enum.Material.Wood,
				SMALL
			)
		end
		for k = 0, 2 do
			local shelf = origin * CFrame.new(0, 1.29 + k * 1.3, -d / 2 + 0.85)
			for i = 1, math.floor(shelfW / 1.1) do
				local x = -shelfW / 2 + (i - 0.5) * shelfW / math.floor(shelfW / 1.1)
				jar(
					model,
					shelf * CFrame.new(x, 0, 0),
					rng:NextNumber(0.7, 1.1),
					vary(
						({ rgb(160, 92, 62), rgb(92, 108, 120), rgb(196, 180, 150) })[rng:NextInteger(
							1,
							3
						)],
						0.08
					)
				)
			end
		end
	end
	if spec.hang then
		hangers(model, origin * CFrame.new(0, front - 0.3, d / 2 - 0.3), w - 1, spec.hang)
	end
	if spec.lamp then
		local glow = cylinder(
			model,
			0.7,
			0.5,
			origin * CFrame.new(w / 2 - 1, front - 0.9, d / 2 - 0.3),
			rgb(205, 112, 44),
			Enum.Material.Neon
		)
		cylinder(
			model,
			0.15,
			0.6,
			origin * CFrame.new(w / 2 - 1, front - 0.5, d / 2 - 0.3),
			IRON,
			Enum.Material.Metal
		)
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 176, 104)
		light.Range = 14
		light.Brightness = 0.8
		light.Shadows = true
		light.Parent = glow
	end
	if spec.sign then
		local board = part(
			model,
			Vector3.new(2.4, 1.1, 0.16),
			origin
				* CFrame.new(-w / 2 + 0.3, front - 1.3, d / 2 + 0.05)
				* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-4, 4))),
			WOOD_LIGHT,
			Enum.Material.WoodPlanks,
			SMALL
		)
		board.Name = "Sign"
	end
	-- stock on the ground beside it
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	if rng:NextNumber() < 0.7 then
		crate(
			model,
			origin
				* CFrame.new(side * (w / 2 + 0.9), 0, d / 2 - 1)
				* CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
			Vector3.new(1.4, 1, 1.2),
			({ rgb(150, 44, 40), rgb(126, 150, 70), rgb(196, 130, 52) })[rng:NextInteger(1, 3)]
		)
	end
	if rng:NextNumber() < 0.6 then
		basket(
			model,
			origin * CFrame.new(-side * (w / 2 + 0.7), 0, d / 2 - 0.6),
			1.3,
			({ rgb(214, 196, 150), rgb(120, 64, 96), rgb(110, 140, 70) })[rng:NextInteger(1, 3)],
			0.4
		)
	end
	model.Parent = parent
	return model
end

-- A round tent with a rug and a little table inside.
local function tent(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	yaw: number,
	size: number,
	colors: { Color3 }
)
	local model = Instance.new("Model")
	model.Name = name
	local origin = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw), 0)
	local height = size * 0.95
	local a = meshTemplate("TentA"):Clone()
	local b = meshTemplate("TentB"):Clone()
	for i, piece in { a, b } do
		piece.Name = "Tent"
		piece.Size = Vector3.new(size, height, size)
		piece.CFrame = origin * CFrame.new(0, height / 2, 0)
		piece.Color = colors[math.min(i, #colors)]
		piece.Material = Enum.Material.Fabric
		piece.CanCollide = false
		piece.CastShadow = true
		piece.Parent = model
	end
	cylinder(
		model,
		height + 0.8,
		0.35,
		origin * CFrame.new(0, (height + 0.8) / 2, 0),
		WOOD_DARK,
		Enum.Material.Wood,
		{ CanCollide = true }
	)
	ball(
		model,
		Vector3.one * 0.5,
		origin * CFrame.new(0, height + 0.85, 0),
		rgb(178, 150, 90),
		Enum.Material.Metal
	)
	-- rug and a low table with curiosities
	part(
		model,
		Vector3.new(size * 0.7, 0.08, size * 0.6),
		origin * CFrame.new(0, 0.04, 0.4),
		DYES.madder,
		Enum.Material.Fabric,
		SMALL
	)
	part(
		model,
		Vector3.new(2.6, 0.2, 1.4),
		origin * CFrame.new(0, 1.6, 1),
		WOOD,
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	part(
		model,
		Vector3.new(2.3, 1.5, 1.1),
		origin * CFrame.new(0, 0.75, 1),
		WOOD_DARK,
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	goods(model, "potions", origin * CFrame.new(0, 1.7, 1), 2.2, 1.1)
	for _, sx in { -1, 1 } do
		jar(model, origin * CFrame.new(sx * size * 0.32, 0, -size * 0.15), 1.6, rgb(120, 84, 60))
	end
	local glow = cylinder(
		model,
		0.6,
		0.45,
		origin * CFrame.new(0, height * 0.5, 0.6),
		rgb(205, 112, 44),
		Enum.Material.Neon
	)
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 170, 110)
	light.Range = 12
	light.Brightness = 0.9
	light.Parent = glow
	model.Parent = parent
end

-- A handcart heaped with produce, under a parasol.
local function cart(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	yaw: number,
	colors: { Color3 }
)
	local model = Instance.new("Model")
	model.Name = name
	local origin = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw), 0)
	local tilt = CFrame.Angles(math.rad(-4), 0, 0)
	local bed = origin * CFrame.new(0, 2.3, 0) * tilt
	part(
		model,
		Vector3.new(3.4, 0.25, 4.6),
		bed,
		WOOD_LIGHT,
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	for _, sx in { -1, 1 } do
		part(
			model,
			Vector3.new(0.2, 0.9, 4.6),
			bed * CFrame.new(sx * 1.6, 0.5, 0),
			WOOD,
			Enum.Material.WoodPlanks,
			SMALL
		)
		-- wheels
		local hub = origin * CFrame.new(sx * 2.0, 1.4, -0.4)
		local wheel =
			part(model, Vector3.new(0.28, 2.8, 2.8), hub, WOOD_DARK, Enum.Material.Wood, SMALL);
		(wheel :: Part).Shape = Enum.PartType.Cylinder
		local rim = part(model, Vector3.new(0.3, 2.9, 2.9), hub, IRON, Enum.Material.Metal, SMALL);
		(rim :: Part).Shape = Enum.PartType.Cylinder
		rim.Transparency = 0
		-- handles reaching forward
		part(
			model,
			Vector3.new(0.22, 0.22, 3.2),
			bed * CFrame.new(sx * 1.4, -0.1, 3.6) * CFrame.Angles(math.rad(-6), 0, 0),
			WOOD,
			Enum.Material.Wood,
			SMALL
		)
	end
	part(
		model,
		Vector3.new(3.4, 0.9, 0.2),
		bed * CFrame.new(0, 0.5, -2.2),
		WOOD,
		Enum.Material.WoodPlanks,
		SMALL
	)
	part(
		model,
		Vector3.new(0.3, 2, 0.3),
		origin * CFrame.new(0, 1, 2.2),
		WOOD_DARK,
		Enum.Material.Wood,
		SMALL
	)
	-- the load
	basket(model, bed * CFrame.new(-0.8, 0.12, -1.2), 1.5, rgb(150, 44, 40), 0.42)
	basket(model, bed * CFrame.new(0.8, 0.12, -1.2), 1.5, rgb(196, 130, 52), 0.45)
	crate(model, bed * CFrame.new(0, 0.12, 0.6), Vector3.new(2.4, 0.9, 1.6), rgb(126, 150, 70))
	items(model, "Corn", bed * CFrame.new(0, 0.12, 1.8), 3, Vector3.new(0.8, 0, 0.2))
	-- a parasol over it
	local stick = origin * CFrame.new(1.2, 0, -1.6)
	cylinder(model, 7.2, 0.2, stick * CFrame.new(0, 3.6, 0), WOOD_DARK, Enum.Material.Wood)
	local a = meshTemplate("ParasolA"):Clone()
	local b = meshTemplate("ParasolB"):Clone()
	for i, piece in { a, b } do
		piece.Name = "Parasol"
		piece.Size = Vector3.new(6, 2.2, 6)
		piece.CFrame = stick * CFrame.new(0, 6.2, 0)
		piece.Color = colors[math.min(i, #colors)]
		piece.Material = Enum.Material.Fabric
		piece.CanCollide = false
		piece.Parent = model
	end
	model.Parent = parent
end

-- Pennants on a sagging rope between two points.
local function bunting(parent: Instance, a: Vector3, b: Vector3, sag: number, colors: { Color3 })
	local template = meshTemplate("Pennant")
	local model = Instance.new("Model")
	model.Name = "Bunting"
	local length = (b - a).Magnitude
	local steps = math.max(4, math.floor(length / 1.4))
	local function at(t: number): Vector3
		return a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
	end
	local previous = at(0)
	for i = 1, steps do
		local t = i / steps
		local p = at(t)
		local mid = (previous + p) / 2
		part(
			model,
			Vector3.new(0.07, 0.07, (p - previous).Magnitude + 0.05),
			CFrame.lookAt(mid, p),
			ROPE,
			Enum.Material.Fabric,
			SMALL
		)
		local flag = template:Clone()
		flag.Name = "Pennant"
		flag.Size = Vector3.new(0.9, 1.1, 0.06)
		local dir = (p - previous).Unit
		flag.CFrame = CFrame.lookAt(mid, mid + dir:Cross(Vector3.yAxis))
			* CFrame.new(0, -0.6, 0)
			* CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, 0)
		flag.Color = colors[(i - 1) % #colors + 1]
		flag.Material = Enum.Material.Fabric
		flag.CanCollide = false
		flag.CanQuery = false
		flag.CanTouch = false
		flag.CastShadow = false
		flag.Parent = model
		previous = p
	end
	model.Parent = parent
end

-- A tall pole with a lantern, to hang bunting from.
local function pole(parent: Instance, x: number, z: number, height: number): Vector3
	local model = Instance.new("Model")
	model.Name = "Pole"
	local base = CFrame.new(x, GROUND, z)
	cylinder(
		model,
		height,
		0.45,
		base * CFrame.new(0, height / 2, 0),
		WOOD_DARK,
		Enum.Material.Wood,
		{ CanCollide = true }
	)
	cylinder(
		model,
		0.8,
		1.0,
		base * CFrame.new(0, 0.4, 0),
		rgb(110, 104, 96),
		Enum.Material.Cobblestone,
		{ CanCollide = true }
	)
	part(
		model,
		Vector3.new(1.4, 0.25, 0.25),
		base * CFrame.new(0.6, height - 0.8, 0),
		WOOD_DARK,
		Enum.Material.Wood,
		SMALL
	)
	local glow = cylinder(
		model,
		0.75,
		0.5,
		base * CFrame.new(1.1, height - 1.5, 0),
		rgb(205, 112, 44),
		Enum.Material.Neon
	)
	cylinder(model, 0.15, 0.65, base * CFrame.new(1.1, height - 1.05, 0), IRON, Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 176, 104)
	light.Range = 18
	light.Brightness = 0.9
	light.Shadows = true
	light.Parent = glow
	model.Parent = parent
	return Vector3.new(x, GROUND + height - 0.3, z)
end

-- Loose stock around the square: stacks of crates, barrels, sacks.
local function pile(parent: Instance, x: number, z: number, yaw: number)
	local origin = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw), 0)
	local kind = rng:NextInteger(1, 4)
	if kind == 1 then
		crate(parent, origin, Vector3.new(1.8, 1.4, 1.4))
		crate(
			parent,
			origin * CFrame.new(0.1, 1.4, 0) * CFrame.Angles(0, 0.3, 0),
			Vector3.new(1.4, 1.1, 1.2)
		)
		barrel(parent, origin * CFrame.new(1.9, 0, 0.3), 1.8)
	elseif kind == 2 then
		for i = 0, 2 do
			sack(parent, origin * CFrame.new(i * 1.1 - 1.1, 0, rng:NextNumber(-0.2, 0.2)), 1.2)
		end
		sack(parent, origin * CFrame.new(-0.5, 1.1, 0), 1.1)
	elseif kind == 3 then
		barrel(parent, origin, 2, rgb(196, 170, 100))
		barrel(parent, origin * CFrame.new(1.6, 0, 0.5), 1.8)
		basket(parent, origin * CFrame.new(0.4, 0, 1.6), 1.4, rgb(150, 44, 40), 0.42)
	else
		crate(parent, origin, Vector3.new(1.6, 1.1, 1.3), rgb(196, 130, 52))
		crate(
			parent,
			origin * CFrame.new(1.8, 0, 0.2),
			Vector3.new(1.6, 1.1, 1.3),
			rgb(126, 150, 70)
		)
		sack(parent, origin * CFrame.new(0.9, 0, -1.3), 1.1, rgb(206, 178, 110))
	end
end

-- More things for the square ---------------------------------------------------

local SIGNS: { [string]: string } = {
	produce = "Fresh Greens",
	apples = "Apples",
	bread = "Bread",
	pottery = "Pots & Jars",
	fabric = "Cloth",
	herbs = "Herbs & Spice",
	meat = "Butcher",
	fish = "Fish",
	flowers = "Flowers",
	potions = "Tonics",
	harvest = "Harvest",
	tools = "Tools",
	grain = "Grain",
	candles = "Candles",
	cheese = "Cheese",
}

-- Paints the stall's sign board with its trade.
local function paintSign(model: Model, kind: string)
	local board = model:FindFirstChild("Sign")
	local text = SIGNS[kind]
	if board == nil or text == nil then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- the side facing the customers
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 1
	gui.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.FontFace = Font.fromEnum(Enum.Font.Fantasy)
	label.TextColor3 = rgb(58, 40, 28)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.08, 0)
	pad.PaddingRight = UDim.new(0.08, 0)
	pad.PaddingTop = UDim.new(0.14, 0)
	pad.PaddingBottom = UDim.new(0.14, 0)
	pad.Parent = label
	label.Parent = gui
	gui.Parent = board
end

-- A street seller's spread: a rug with goods laid out on it, a crate to
-- sit on and a parasol.
local function rugSpread(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	yaw: number,
	rug: Color3,
	kind: string,
	shade: { Color3 }
)
	local model = Instance.new("Model")
	model.Name = name
	local origin = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw), 0)
	part(
		model,
		Vector3.new(5, 0.08, 3.6),
		origin * CFrame.new(0, 0.04, 0.6),
		rug,
		Enum.Material.Fabric,
		SMALL
	)
	part(
		model,
		Vector3.new(4.4, 0.09, 3),
		origin * CFrame.new(0, 0.045, 0.6),
		rug:Lerp(DYES.cream, 0.35),
		Enum.Material.Fabric,
		SMALL
	)
	part(
		model,
		Vector3.new(3.8, 0.1, 2.4),
		origin * CFrame.new(0, 0.05, 0.6),
		rug,
		Enum.Material.Fabric,
		SMALL
	)
	goods(model, kind, origin * CFrame.new(0, 0.1, 0.6), 4, 2.6)
	crate(
		model,
		origin * CFrame.new(-1.6, 0, -1.9) * CFrame.Angles(0, 0.3, 0),
		Vector3.new(1.4, 1.2, 1.2)
	)
	basket(
		model,
		origin * CFrame.new(1.9, 0, -1.6),
		1.3,
		({ rgb(150, 44, 40), rgb(126, 150, 70), rgb(196, 130, 52) })[rng:NextInteger(1, 3)],
		0.4
	)
	-- the parasol leans a little
	local stick = origin * CFrame.new(2.4, 0, -1.2) * CFrame.Angles(math.rad(-7), 0, math.rad(6))
	cylinder(model, 7, 0.2, stick * CFrame.new(0, 3.5, 0), WOOD_DARK, Enum.Material.Wood)
	local a = meshTemplate("ParasolA"):Clone()
	local b = meshTemplate("ParasolB"):Clone()
	for i, piece in { a, b } do
		piece.Name = "Parasol"
		piece.Size = Vector3.new(6.4, 2.2, 6.4)
		piece.CFrame = stick * CFrame.new(0, 6, 0)
		piece.Color = shade[math.min(i, #shade)]
		piece.Material = Enum.Material.Fabric
		piece.CanCollide = false
		piece.Parent = model
	end
	model.Parent = parent
end

-- A plank bench.
local function bench(parent: Instance, x: number, z: number, yaw: number)
	local model = Instance.new("Model")
	model.Name = "Bench"
	local origin = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw), 0)
	part(
		model,
		Vector3.new(5, 0.25, 1.2),
		origin * CFrame.new(0, 1.55, 0),
		vary(WOOD_LIGHT, 0.08),
		Enum.Material.WoodPlanks,
		{ CanCollide = true }
	)
	for _, sx in { -1, 1 } do
		part(
			model,
			Vector3.new(0.3, 1.45, 1),
			origin * CFrame.new(sx * 2, 0.72, 0),
			WOOD_DARK,
			Enum.Material.Wood,
			{ CanCollide = true }
		)
	end
	model.Parent = parent
end

-- Layout -----------------------------------------------------------------------

local D = DYES

-- Where each kind of trade's stallholder comes from (NpcLooks.VENDORS).
local FOLK: { [string]: number } = {
	bread = 1,
	produce = 2,
	apples = 2,
	harvest = 2,
	pottery = 3,
	fabric = 4,
	herbs = 5,
	meat = 6,
	fish = 7,
	potions = 8,
	grain = 9,
	candles = 10,
	tools = 10,
	flowers = 11,
	cheese = 12,
}

local function spec(
	name: string,
	x: number,
	z: number,
	yaw: number,
	w: number,
	goodsKind: string,
	colors: { Color3 },
	extra: Props?
): StallSpec
	local s: Props = {
		name = name,
		x = x,
		z = z,
		yaw = yaw,
		w = w,
		d = 6,
		cloth = colors,
		goods = goodsKind,
	}
	if extra then
		for k, v in extra do
			s[k] = v
		end
	end
	return (s :: any) :: StallSpec
end

M.STALLS = {
	-- north row (z -43), facing into the square
	spec(
		"Stall_N1",
		102,
		-42,
		3,
		10,
		"produce",
		{ D.cream, D.madder },
		{ hang = "garlic", sign = true }
	),
	spec(
		"Stall_N2",
		114.5,
		-44,
		-4,
		9,
		"bread",
		{ D.ochre },
		{ back = "sacks", lamp = true, sign = true }
	),
	spec(
		"Stall_N3",
		127,
		-42,
		2,
		10,
		"pottery",
		{ D.cream, D.indigo },
		{ back = "shelf", h = 8.2 }
	),
	spec("Stall_N4", 140, -43, -2, 9, "fabric", { D.plum }, { hang = "cloth", sign = true }),
	spec("Stall_N5", 152.5, -42, 5, 10, "herbs", { D.cream, D.olive }, { hang = "herbs" }),
	spec(
		"Stall_N6",
		165,
		-44,
		-3,
		9,
		"meat",
		{ D.rust },
		{ hang = "sausages", lamp = true, sign = true }
	),
	spec("Stall_N7", 178, -42, 4, 10, "fish", { D.cream, D.teal }, { sign = true }),
	spec("Stall_N8", 190, -43, -2, 8, "grain", { D.canvas }, { back = "sacks" }),
	-- north islands: two stalls back to back (centres z -24), one facing the
	-- north lane, one the middle of the square
	spec("Stall_NI1a", 106, -27, 180, 9, "apples", { D.cream, D.moss }, { sign = true }),
	spec("Stall_NI1b", 106, -21, 0, 9, "flowers", { D.cream, D.moss }),
	spec(
		"Stall_NI2a",
		120.5,
		-27,
		182,
		9,
		"cheese",
		{ D.madder },
		{ hang = "garlic", sign = true }
	),
	spec("Stall_NI2b", 120.5, -21, 2, 9, "candles", { D.madder }, { hang = "lantern" }),
	spec("Stall_NI3a", 155.5, -27, 178, 9, "grain", { D.cream, D.ochre }, { back = "sacks" }),
	spec(
		"Stall_NI3b",
		155.5,
		-21,
		-2,
		9,
		"produce",
		{ D.cream, D.ochre },
		{ lamp = true, sign = true }
	),
	spec("Stall_NI4a", 170, -27, 181, 9, "tools", { D.indigo }, { hang = "lantern", sign = true }),
	spec("Stall_NI4b", 170, -21, 1, 9, "bread", { D.indigo }, { back = "sacks" }),
	spec("Stall_NI5a", 184.5, -27, 179, 9, "herbs", { D.cream, D.rust }, { hang = "herbs" }),
	spec("Stall_NI5b", 184.5, -21, -1, 9, "pottery", { D.cream, D.rust }, { back = "shelf" }),
	-- south islands (centres z 24)
	spec("Stall_SI1a", 106, 27, 0, 9, "fabric", { D.teal }, { hang = "cloth", sign = true }),
	spec("Stall_SI1b", 106, 21, 180, 9, "bread", { D.teal }, { lamp = true }),
	spec(
		"Stall_SI2a",
		120.5,
		27,
		-2,
		9,
		"potions",
		{ D.cream, D.plum },
		{ back = "shelf", sign = true }
	),
	spec("Stall_SI2b", 120.5, 21, 178, 9, "apples", { D.cream, D.plum }),
	spec("Stall_SI3a", 155.5, 27, 2, 9, "harvest", { D.olive }, { hang = "garlic", sign = true }),
	spec("Stall_SI3b", 155.5, 21, 182, 9, "cheese", { D.olive }),
	spec("Stall_SI4a", 170, 27, -1, 9, "meat", { D.cream, D.madder }, { hang = "sausages" }),
	spec("Stall_SI4b", 170, 21, 179, 9, "fish", { D.cream, D.madder }, { sign = true }),
	spec("Stall_SI5a", 184.5, 27, 1, 9, "flowers", { D.ochre }),
	spec(
		"Stall_SI5b",
		184.5,
		21,
		181,
		9,
		"candles",
		{ D.ochre },
		{ hang = "lantern", lamp = true }
	),
	-- south row (z 43), facing into the square
	spec("Stall_S1", 103, 42, 178, 10, "flowers", { D.cream, D.ochre }),
	spec(
		"Stall_S2",
		115.5,
		44,
		183,
		9,
		"potions",
		{ D.teal },
		{ back = "shelf", lamp = true, sign = true }
	),
	spec("Stall_S3", 128, 42, 176, 10, "harvest", { D.cream, D.plum }, { hang = "garlic" }),
	spec(
		"Stall_S4",
		141,
		43,
		182,
		9,
		"tools",
		{ D.canvas },
		{ hang = "lantern", h = 8, sign = true }
	),
	spec("Stall_S5", 153.5, 42, 177, 10, "bread", { D.cream, D.madder }, { back = "sacks" }),
	spec(
		"Stall_S6",
		166.5,
		44,
		181,
		10,
		"grain",
		{ D.ochre },
		{ back = "sacks", lamp = true, sign = true }
	),
	spec("Stall_S7", 179, 42, 176, 9, "candles", { D.cream, D.indigo }, { hang = "lantern" }),
	spec("Stall_S8", 190.5, 43, 182, 8, "cheese", { D.moss }, { hang = "garlic" }),
	-- the two stalls on the fountain plaza, west of the market
	spec("Stall_P13", -43, -42, 46, 9, "apples", { D.cream, D.madder }, { sign = true }),
	spec("Stall_P14", 44, -41, -47, 9, "bread", { D.cream, D.teal }, { lamp = true }),
}

-- Stalls with nobody behind the counter (they've stepped away).
local UNATTENDED: { [string]: boolean } = {
	Stall_N5 = true,
	Stall_N8 = true,
	Stall_NI3a = true,
	Stall_NI5b = true,
	Stall_SI3b = true,
	Stall_SI5a = true,
	Stall_S3 = true,
	Stall_S7 = true,
}

-- People out shopping: look (NpcLooks.VENDORS), where they stand, what
-- they face, what they carry.
M.SHOPPERS = {
	{ look = 13, x = 128.2, z = -36.5, face = Vector3.new(127, 0, -42) },
	{ look = 14, x = 115, z = -33, face = Vector3.new(106, 0, -29), prop = "BakedBread" },
	{ look = 15, x = 168, z = -33.5, face = Vector3.new(165, 0, -42) },
	{ look = 16, x = 155, z = 34, face = Vector3.new(153.5, 0, 42), prop = "Apple" },
	{ look = 13, x = 171, z = -15.2, face = Vector3.new(170, 0, -21) },
	{ look = 14, x = 121.5, z = 15.6, face = Vector3.new(120.5, 0, 21), prop = "Wheat" },
	{ look = 15, x = 136, z = 6, face = Vector3.new(138, 0, -2) },
	{ look = 16, x = 107, z = 34.2, face = Vector3.new(106, 0, 29) },
}

M.POLES = {
	{ x = 99, z = -13 },
	{ x = 116, z = 12 },
	{ x = 132, z = -13 },
	{ x = 148, z = 12 },
	{ x = 164, z = -13 },
	{ x = 180, z = 12 },
	{ x = 194, z = -13 },
}

M.PILES = {
	{ 108.5, -37.5, 10 },
	{ 146.5, -37, -20 },
	{ 184, -37.5, -5 },
	{ 113, -24, 90 },
	{ 162.8, -24, 80 },
	{ 113, 24, 270 },
	{ 177.5, 24, 260 },
	{ 109.5, 37.5, 170 },
	{ 135, 37, 200 },
	{ 172.5, 38, 175 },
	{ 145, -10, 60 },
	{ 129, 9.5, 250 },
	{ 196, 33.5, 180 },
	{ 196, -33, 0 },
}

local function stallOrigin(s: StallSpec): CFrame
	return CFrame.new(s.x, GROUND, s.z) * CFrame.Angles(0, math.rad(s.yaw), 0)
end

-- Where the stallholder stands: behind the middle of the counter.
local function vendorSpot(s: StallSpec): CFrame
	local counterD = math.min(2.6, s.d * 0.45)
	local cz = s.d / 2 - 0.4 - counterD / 2
	return stallOrigin(s)
		* CFrame.new(rng:NextNumber(-0.6, 0.6), 0, cz - counterD / 2 - 0.95)
		* CFrame.Angles(0, math.rad(rng:NextNumber(-15, 15)), 0)
		* CFrame.Angles(0, math.pi, 0) -- (a CFrame looks down its -Z)
end

-- Removes the market folk an earlier build placed.
local function clearFolk()
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, model in npcs:GetChildren() do
			if model:GetAttribute("MarketFolk") then
				model:Destroy()
			end
		end
	end
end

local function placeFolk()
	local kit = ServerStorage:WaitForChild("ItemKit")
	-- a fresh copy (Studio keeps required modules cached), parented next to
	-- NpcKit, which it requires
	local copy = kit:WaitForChild("NpcLooks"):Clone()
	copy.Name = "NpcLooksFresh"
	copy.Parent = kit
	local looks = (require :: any)(copy)
	copy:Destroy()
	for _, s in M.STALLS do
		local look = FOLK[s.goods]
		if look and not UNATTENDED[s.name] then
			looks.placeFolk(look, "Vendor_" .. string.sub(s.name, 7), vendorSpot(s), GROUND)
			task.wait()
		end
	end
	-- the round tent's keeper
	looks.placeFolk(
		8,
		"Vendor_Tent",
		CFrame.new(191, GROUND, -9)
			* CFrame.Angles(0, math.rad(-51), 0)
			* CFrame.new(0, 0, -0.9)
			* CFrame.Angles(0, math.pi, 0),
		GROUND
	)
	for i, p in M.SHOPPERS do
		local at = Vector3.new(p.x, GROUND, p.z)
		local face = Vector3.new(p.face.X, GROUND, p.face.Z)
		looks.placeFolk(p.look, "Shopper_" .. i, CFrame.lookAt(at, face), GROUND, p.prop)
		task.wait()
	end
end

function M.build(withFolk: boolean?)
	rng = Random.new(SEED)
	local old = Workspace:FindFirstChild("Market")
	if old then
		old:Destroy()
	end
	-- the old stalls go to a backup (once)
	local backup = ServerStorage:FindFirstChild("MarketBackup")
	if backup == nil then
		local made = Instance.new("Folder")
		made.Name = "MarketBackup"
		made.Parent = ServerStorage
		backup = made
	end
	local buildings = Workspace:FindFirstChild("Buildings")
	if buildings then
		for _, child in buildings:GetChildren() do
			if string.match(child.Name, "^Stall_%d+$") then
				child.Parent = backup
			end
		end
	end

	local root = Instance.new("Folder")
	root.Name = "Market"
	root.Parent = Workspace
	local stalls = Instance.new("Folder")
	stalls.Name = "Stalls"
	stalls.Parent = root
	for _, s in M.STALLS do
		local model = stall(stalls, s)
		if s.sign then
			paintSign(model, s.goods)
		end
		task.wait()
	end
	tent(root, "RoundTent", 191, -9, -51, 10.5, { D.cream, D.plum })
	cart(root, "Handcart", 186, 8, -100, { D.cream, D.madder })
	rugSpread(root, "Spread_1", 118, 9, 160, D.madder, "pottery", { D.cream, D.teal })
	rugSpread(root, "Spread_2", 158, -10, -20, D.indigo, "herbs", { D.ochre })
	rugSpread(root, "Spread_3", 172, 9, 175, D.olive, "fabric", { D.cream, D.rust })

	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = root
	for _, p in M.PILES do
		pile(props, p[1], p[2], p[3])
		task.wait()
	end
	bench(props, 131, -9, 20)
	bench(props, 146, 6.5, 200)
	bench(props, 196, 16, 90)

	-- bunting: a zigzag of poles down the middle, strings between the stalls
	-- along each row, and strings across the lanes
	local decor = Instance.new("Folder")
	decor.Name = "Bunting"
	decor.Parent = root
	local tops = {}
	for _, p in M.POLES do
		table.insert(tops, pole(decor, p.x, p.z, 12.5))
	end
	local cycle = { D.madder, D.ochre, D.indigo, D.cream, D.teal, D.plum }
	for i = 1, #tops - 1 do
		bunting(decor, tops[i], tops[i + 1], 1.6, cycle)
	end
	local byName: { [string]: StallSpec } = {}
	for _, s in M.STALLS do
		byName[s.name] = s
	end
	-- the front post's top on the side facing world +X (side 1) or -X (-1)
	local function corner(s: StallSpec, side: number): Vector3
		local h = (s.h or 7.6) - 1.6
		local sign = if s.yaw > 90 or s.yaw < -90 then -side else side
		return (stallOrigin(s) * CFrame.new(sign * (s.w / 2 - 0.3), h, s.d / 2 - 0.3)).Position
	end
	local function row(names: { string })
		for i = 1, #names - 1 do
			bunting(
				decor,
				corner(byName[names[i]], 1),
				corner(byName[names[i + 1]], -1),
				0.7,
				cycle
			)
		end
	end
	row({
		"Stall_N1",
		"Stall_N2",
		"Stall_N3",
		"Stall_N4",
		"Stall_N5",
		"Stall_N6",
		"Stall_N7",
		"Stall_N8",
	})
	row({
		"Stall_S1",
		"Stall_S2",
		"Stall_S3",
		"Stall_S4",
		"Stall_S5",
		"Stall_S6",
		"Stall_S7",
		"Stall_S8",
	})
	-- across the lanes, from each island to the stall it faces
	local across = {
		{ "Stall_NI1a", "Stall_N1" },
		{ "Stall_NI2a", "Stall_N2" },
		{ "Stall_NI3a", "Stall_N5" },
		{ "Stall_NI4a", "Stall_N6" },
		{ "Stall_NI5a", "Stall_N7" },
		{ "Stall_SI1a", "Stall_S1" },
		{ "Stall_SI2a", "Stall_S2" },
		{ "Stall_SI3a", "Stall_S5" },
		{ "Stall_SI4a", "Stall_S6" },
		{ "Stall_SI5a", "Stall_S7" },
	}
	for i, pair in across do
		local side = if i % 2 == 0 then 1 else -1
		bunting(decor, corner(byName[pair[1]], side), corner(byName[pair[2]], side), 1.1, cycle)
	end

	clearFolk()
	if withFolk ~= false then
		placeFolk()
	end
	return root
end

M.clearFolk = clearFolk

return M
