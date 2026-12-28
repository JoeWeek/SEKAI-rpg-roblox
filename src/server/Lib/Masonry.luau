--!strict
-- Masonry: builds castle rooms out of parts, in the ruined castle's stone.
--
-- A Mason works in its own frame: x to the right, y up, and the way you walk
-- into the room is -z. Everything it makes is anchored and goes in one
-- folder.
--
--   local mason = Masonry.new(folder, CFrame.new(0, 400, 0))
--   mason.box("Wall", LOOKS.Wall, -20, 20, 0, 40, -4, 0)   from x to x, y to y, z to z
--   mason.archWall({ ... })                                a wall with a pointed opening
--   local side = mason.at(CFrame.Angles(0, math.rad(90), 0))  the same, turned
--
-- Only plain parts, so it needs nothing from the place.

export type Look = {
	color: Color3,
	material: Enum.Material,
	shadow: boolean?, -- casts one (default true)
	solid: boolean?, -- players bump into it (default true)
	transparency: number?,
}

export type Arch = {
	half: number, -- half the opening's width
	spring: number, -- how high the sides go straight up
	rise: number, -- from there to the point
}

export type Opening = {
	name: string,
	look: Look,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	at: number?, -- the opening's middle (x; default 0)
	arch: Arch,
	trim: Look?, -- the ring of stones round the opening (none if nil)
	ring: number?, -- how thick that ring is (default 2)
	proud: number?, -- how far it stands out of the wall on each side (default 0.6)
	stones: number?, -- stones to each side of the point (default 6)
}

export type Mason = {
	folder: Instance,
	base: CFrame,
	at: (offset: CFrame) -> Mason,
	into: (name: string) -> Mason, -- the same frame, in a Model of its own
	box: (
		name: string,
		look: Look,
		x0: number,
		x1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number
	) -> Part,
	part: (name: string, look: Look, size: Vector3, frame: CFrame) -> Part,
	wedge: (name: string, look: Look, size: Vector3, frame: CFrame) -> WedgePart,
	-- An upright round part standing on `foot`.
	drum: (name: string, look: Look, radius: number, height: number, foot: Vector3) -> Part,
	-- A pointed ring of stones standing on y = 0 of `frame`, `thick` wide and
	-- `depth` deep (along z).
	arch: (
		name: string,
		look: Look,
		frame: CFrame,
		arch: Arch,
		thick: number,
		depth: number,
		stones: number,
		missing: { [number]: boolean }?
	) -> (),
	archWall: (opening: Opening) -> (),
	-- Big floor slabs with dark joints between them.
	paving: (
		x0: number,
		x1: number,
		y: number,
		z0: number,
		z1: number,
		across: number,
		along: number
	) -> (),
	-- Steps from y0 (at z0) up to y1 (at z1), with a smooth ramp to walk on.
	stairs: (x0: number, x1: number, y0: number, y1: number, z0: number, z1: number) -> (),
	-- A hanging banner: `top` is the middle of its pole, facing +z.
	banner: (top: CFrame, width: number, height: number) -> (),
	-- Links from `from` to `to`, `size` studs long each.
	chain: (from: Vector3, to: Vector3, size: number) -> (),
	-- A standing fire bowl; returns the part the fire burns on.
	brazier: (foot: Vector3, scale: number) -> BasePart,
	-- A bowl on an iron arm, on a wall that faces +z at `frame`.
	sconce: (frame: CFrame) -> BasePart,
	-- A row of irregular slabs, for cliffs: see Rooms.
	rough: (
		name: string,
		look: Look,
		size: Vector3,
		frame: CFrame,
		seed: number,
		by: number
	) -> Part,
}

local Masonry = {}

local function look(hex: string, material: Enum.Material, more: { [string]: any }?): Look
	local made: any = { color = Color3.fromHex(hex), material = material }
	if more then
		for key, value in more do
			made[key] = value
		end
	end
	return table.freeze(made) :: Look
end

-- The ruined castle's own colours (Workspace.Buildings.DungeonEntrance), a
-- step lighter: in here the lamps are kept low so the ghosts aren't blown out.
Masonry.LOOKS = table.freeze({
	Wall = look("646264", Enum.Material.Slate),
	WallDark = look("565456", Enum.Material.Slate),
	Trim = look("89837e", Enum.Material.Slate),
	Joint = look("3d3a3d", Enum.Material.Slate, { shadow = false }),
	Floor = look("3d3a3d", Enum.Material.Basalt, { shadow = false }),
	Slab = look("545154", Enum.Material.Slate, { shadow = false }),
	SlabWarm = look("5f5956", Enum.Material.Slate, { shadow = false }),
	SlabLight = look("6d6764", Enum.Material.Slate, { shadow = false }),
	Rock = look("48464b", Enum.Material.Slate),
	RockDark = look("38353c", Enum.Material.Slate),
	Iron = look("56524f", Enum.Material.Metal),
	IronThin = look("56524f", Enum.Material.Metal, { solid = false }),
	Rust = look("664638", Enum.Material.Metal, { shadow = false }),
	Cloth = look("561216", Enum.Material.Fabric, { solid = false }),
	ClothDark = look("3a0c10", Enum.Material.Fabric, { solid = false, shadow = false }),
	ClothTrim = look("282422", Enum.Material.Fabric, { solid = false, shadow = false }),
	Gold = look("7d6536", Enum.Material.SmoothPlastic, { solid = false, shadow = false }),
	Void = look("0c0a0a", Enum.Material.SmoothPlastic, { shadow = false }),
	Coals = look("c44e18", Enum.Material.Neon, { solid = false, shadow = false }),
	Moonlit = look("565f70", Enum.Material.Neon, {
		solid = false,
		shadow = false,
		transparency = 0.15,
	}),
	Hidden = look("545154", Enum.Material.Slate, { shadow = false, transparency = 1 }),
})

local LOOKS = Masonry.LOOKS
local SLABS = { LOOKS.Slab, LOOKS.SlabWarm, LOOKS.Slab, LOOKS.SlabLight }

-- The same number from 0 to 1 every time for the same place, so a room looks
-- the same each time it's built.
local function fixed(a: number, b: number): number
	local mixed = math.sin(a * 127.1 + b * 311.7) * 43758.5453
	return mixed - math.floor(mixed)
end
Masonry.fixed = fixed

local function dress(part: BasePart, name: string, style: Look, size: Vector3, frame: CFrame)
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = frame
	part.Color = style.color
	part.Material = style.material
	part.Transparency = style.transparency or 0
	part.CastShadow = style.shadow ~= false
	local solid = style.solid ~= false
	part.CanCollide = solid
	part.CanQuery = solid
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

-- The radius of a pointed arch's two arcs, and how far each one sweeps.
local function arcOf(arch: Arch): (number, number)
	local radius = (arch.half * arch.half + arch.rise * arch.rise) / (2 * arch.half)
	return radius, math.atan2(arch.rise, radius - arch.half)
end

-- Half the opening's width at `up` studs above the spring line.
local function halfAt(arch: Arch, up: number): number
	if up <= 0 then
		return arch.half
	end
	if up >= arch.rise then
		return 0
	end
	local radius = arcOf(arch)
	return math.max(0, arch.half - radius + math.sqrt(math.max(0, radius * radius - up * up)))
end

function Masonry.new(folder: Instance, base: CFrame): Mason
	local mason = {} :: any
	mason.folder = folder
	mason.base = base

	function mason.at(offset: CFrame): Mason
		return Masonry.new(folder, base * offset)
	end

	function mason.into(name: string): Mason
		local model = Instance.new("Model")
		model.Name = name
		model.Parent = folder
		return Masonry.new(model, base)
	end

	function mason.part(name: string, style: Look, size: Vector3, frame: CFrame): Part
		local new = Instance.new("Part")
		dress(new, name, style, size, base * frame)
		new.Parent = folder
		return new
	end

	function mason.wedge(name: string, style: Look, size: Vector3, frame: CFrame): WedgePart
		local new = Instance.new("WedgePart")
		dress(new, name, style, size, base * frame)
		new.Parent = folder
		return new
	end

	function mason.box(
		name: string,
		style: Look,
		x0: number,
		x1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number
	): Part
		return mason.part(
			name,
			style,
			Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0)),
			CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
		)
	end

	function mason.drum(
		name: string,
		style: Look,
		radius: number,
		height: number,
		foot: Vector3
	): Part
		-- (A Cylinder's axis runs along its X.)
		local new = mason.part(
			name,
			style,
			Vector3.new(height, radius * 2, radius * 2),
			CFrame.new(foot + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		)
		new.Shape = Enum.PartType.Cylinder
		return new
	end

	function mason.arch(
		name: string,
		style: Look,
		frame: CFrame,
		arch: Arch,
		thick: number,
		depth: number,
		stones: number,
		missing: { [number]: boolean }?
	)
		local radius, sweep = arcOf(arch)
		local step = sweep / stones
		local length = 2 * (radius + thick) * math.tan(step / 2) + 0.05
		local count = 0
		for side = -1, 1, 2 do
			for index = 1, stones do
				count += 1
				if missing and missing[count] then
					continue
				end
				local angle = (index - 0.5) * step
				-- (A little into the opening, clear of the wall's own face.)
				local reach = radius + thick / 2 - 0.12
				mason.part(
					name,
					style,
					Vector3.new(thick, length, depth),
					frame
						* CFrame.new(
							side * (arch.half - radius + math.cos(angle) * reach),
							arch.spring + math.sin(angle) * reach,
							0
						)
						* CFrame.Angles(0, 0, side * angle)
				)
			end
		end
		if not missing then
			-- The keystone.
			mason.part(
				`{name}Key`,
				style,
				Vector3.new(thick * 0.9, thick * 1.5, depth + 0.5),
				frame * CFrame.new(0, arch.spring + arch.rise + thick * 0.55, 0)
			)
		end
	end

	function mason.archWall(opening: Opening)
		local arch = opening.arch
		local middle = opening.at or 0
		local name, style = opening.name, opening.look
		local z0, z1 = opening.z0, opening.z1
		local y0, y1 = opening.y0, opening.y1
		local left, right = middle - arch.half, middle + arch.half
		if left > opening.x0 + 0.01 then
			mason.box(name, style, opening.x0, left, y0, y1, z0, z1)
		end
		if right < opening.x1 - 0.01 then
			mason.box(name, style, right, opening.x1, y0, y1, z0, z1)
		end
		-- The corners over the opening, in courses that follow the curve.
		local springs = y0 + arch.spring
		local courses = math.max(4, math.ceil(arch.rise / 2.4))
		local tall = arch.rise / courses
		for index = 0, courses - 1 do
			local bottom = springs + index * tall
			local gap = halfAt(arch, (index + 0.35) * tall)
			if arch.half - gap > 0.05 then
				mason.box(name, style, left, middle - gap, bottom, bottom + tall, z0, z1)
				mason.box(name, style, middle + gap, right, bottom, bottom + tall, z0, z1)
			end
		end
		if y1 > springs + arch.rise then
			mason.box(name, style, left, right, springs + arch.rise, y1, z0, z1)
		end
		local trim = opening.trim
		if trim then
			local ring = opening.ring or 2
			local proud = opening.proud or 0.6
			local depth = math.abs(z1 - z0) + proud * 2
			local at = CFrame.new(middle, y0, (z0 + z1) / 2)
			mason.arch(`{name}Arch`, trim, at, arch, ring, depth, opening.stones or 6)
			for side = -1, 1, 2 do
				local inner = middle + side * arch.half
				mason.box(
					`{name}Jamb`,
					trim,
					inner - side * 0.12,
					inner + side * ring,
					y0,
					springs,
					(z0 + z1) / 2 - depth / 2,
					(z0 + z1) / 2 + depth / 2
				)
				-- The stone the arch stands on.
				mason.box(
					`{name}Impost`,
					trim,
					inner - side * 0.35,
					inner + side * (ring + 0.5),
					springs - 0.6,
					springs + 0.6,
					(z0 + z1) / 2 - depth / 2 - 0.35,
					(z0 + z1) / 2 + depth / 2 + 0.35
				)
			end
		end
	end

	function mason.paving(
		x0: number,
		x1: number,
		y: number,
		z0: number,
		z1: number,
		across: number,
		along: number
	)
		local wide, long = (x1 - x0) / across, (z1 - z0) / along
		for column = 0, across - 1 do
			for row = 0, along - 1 do
				local pick = fixed(column + x0, row + z0)
				-- A hair up or down, so the light catches some edges.
				local top = y + 0.12 + pick * 0.1
				mason.box(
					"Slab",
					SLABS[1 + math.floor(pick * #SLABS)],
					x0 + column * wide + 0.14,
					x0 + (column + 1) * wide - 0.14,
					y - 0.3,
					top,
					z0 + row * long + 0.14 * math.sign(long),
					z0 + (row + 1) * long - 0.14 * math.sign(long)
				)
			end
		end
	end

	function mason.stairs(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
		local rise = 0.75
		local count = math.max(1, math.round((y1 - y0) / rise))
		local tall, deep = (y1 - y0) / count, (z1 - z0) / count
		for index = 1, count do
			local top = y0 + index * tall
			local step = mason.box(
				"Step",
				if index % 2 == 0 then LOOKS.Slab else LOOKS.SlabWarm,
				x0,
				x1,
				top - tall - 1.5,
				top,
				z0 + (index - 1) * deep,
				z0 + (index + 0.15) * deep
			)
			step.CanCollide = false
			step.CanQuery = false
			local nose = mason.box(
				"StepNose",
				LOOKS.Trim,
				x0,
				x1,
				top - 0.16,
				top + 0.03,
				z0 + (index - 1) * deep - 0.12 * math.sign(deep),
				z0 + (index - 0.72) * deep
			)
			nose.CanCollide = false
			nose.CanQuery = false
			nose.CastShadow = false
		end
		-- What you walk on: a plain slope through the middle of the steps.
		local run = z1 - z0
		local up = y1 - y0
		local length = math.sqrt(run * run + up * up)
		local slope =
			CFrame.lookAt(Vector3.new((x0 + x1) / 2, y0, z0), Vector3.new((x0 + x1) / 2, y1, z1))
		mason.part(
			"Ramp",
			LOOKS.Hidden,
			Vector3.new(math.abs(x1 - x0), 2, length),
			slope * CFrame.new(0, -1 + tall * 0.45, -length / 2)
		)
	end

	function mason.banner(top: CFrame, width: number, height: number)
		mason.part(
			"BannerPole",
			LOOKS.IronThin,
			Vector3.new(width + 2.4, 0.5, 0.5),
			top * CFrame.new(0, 0, 0.6)
		)
		for side = -1, 1, 2 do
			mason.part(
				"BannerBracket",
				LOOKS.IronThin,
				Vector3.new(0.35, 0.35, 1.4),
				top * CFrame.new(side * (width / 2 + 0.7), 0, 0.2)
			)
			mason.part(
				"BannerPoint",
				LOOKS.Gold,
				Vector3.new(0.7, 0.7, 0.7),
				top
					* CFrame.new(side * (width / 2 + 1.3), 0, 0.6)
					* CFrame.Angles(0, 0, math.rad(45))
			)
		end
		local thick = 0.22
		mason.part(
			"Banner",
			LOOKS.Cloth,
			Vector3.new(width, height, thick),
			top * CFrame.new(0, -height / 2, 0.6)
		)
		local tail = width * 0.42
		for side = -1, 1, 2 do
			-- Two points at the bottom (a wedge slopes along its own z).
			mason.wedge(
				"BannerTail",
				LOOKS.Cloth,
				Vector3.new(thick, tail, width / 2),
				top
					* CFrame.new(side * width / 4, -height - tail / 2, 0.6)
					* CFrame.Angles(0, side * math.rad(90), 0)
					* CFrame.Angles(math.rad(180), 0, 0)
			)
			mason.part(
				"BannerTrim",
				LOOKS.ClothTrim,
				Vector3.new(width * 0.06, height, thick + 0.06),
				top * CFrame.new(side * width * 0.42, -height / 2, 0.6)
			)
		end
		mason.part(
			"BannerTrim",
			LOOKS.ClothDark,
			Vector3.new(width * 0.3, height * 0.86, thick + 0.04),
			top * CFrame.new(0, -height * 0.5, 0.6)
		)
		-- The crest: a shackle, broken open at the top.
		local ring = width * 0.25
		for index = 1, 7 do
			local angle = math.rad(90 + 38 + (index - 1) * (284 / 6))
			mason.part(
				"BannerCrest",
				LOOKS.Gold,
				Vector3.new(ring * 0.28, ring * 0.86, thick + 0.12),
				top
					* CFrame.new(0, -height * 0.42, 0.6)
					* CFrame.Angles(0, 0, angle)
					* CFrame.new(ring, 0, 0)
			)
		end
	end

	function mason.chain(from: Vector3, to: Vector3, size: number)
		local offset = to - from
		local count = math.max(1, math.round(offset.Magnitude / (size * 0.72)))
		local up = if math.abs(offset.Unit.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
		local along = CFrame.lookAt(from, to, up)
		local gap = offset.Magnitude / count
		local wire = size * 0.17
		local wide = size * 0.3
		for index = 1, count do
			local middle = along
				* CFrame.new(0, 0, -(index - 0.5) * gap)
				* CFrame.Angles(0, 0, if index % 2 == 0 then math.rad(90) else 0)
			for side = -1, 1, 2 do
				mason.part(
					"ChainLink",
					LOOKS.IronThin,
					Vector3.new(wire, wire, size * 0.78),
					middle * CFrame.new(side * wide, 0, 0)
				)
				mason.part(
					"ChainLink",
					LOOKS.IronThin,
					Vector3.new(wide * 2 + wire * 0.4, wire, wire),
					middle * CFrame.new(0, 0, side * (size / 2 - wire / 2))
				)
			end
		end
	end

	function mason.brazier(foot: Vector3, scale: number): BasePart
		local function up(y: number): Vector3
			return foot + Vector3.new(0, y * scale, 0)
		end
		mason.part(
			"BrazierStand",
			LOOKS.WallDark,
			Vector3.new(1.5, 1.2, 1.5) * scale,
			CFrame.new(up(0.6))
		)
		mason.part("BrazierCap", LOOKS.Trim, Vector3.new(2, 0.4, 2) * scale, CFrame.new(up(1.4)))
		for index = 0, 2 do
			mason.part(
				"BrazierLeg",
				LOOKS.IronThin,
				Vector3.new(0.2, 1.5, 0.2) * scale,
				CFrame.new(up(2.2))
					* CFrame.Angles(0, index / 3 * math.pi * 2, 0)
					* CFrame.new(0, 0, 0.75 * scale)
					* CFrame.Angles(math.rad(24), 0, 0)
			)
		end
		mason.drum("BrazierBowl", LOOKS.Iron, 1.55 * scale, 0.8 * scale, up(2.8))
		mason.drum("BrazierRim", LOOKS.Rust, 1.72 * scale, 0.28 * scale, up(3.45))
		return mason.drum("Coals", LOOKS.Coals, 1.3 * scale, 0.3 * scale, up(3.55))
	end

	function mason.sconce(frame: CFrame): BasePart
		mason.part(
			"SconcePlate",
			LOOKS.IronThin,
			Vector3.new(0.9, 2.6, 0.3),
			frame * CFrame.new(0, -0.6, 0.15)
		)
		mason.part(
			"SconceArm",
			LOOKS.IronThin,
			Vector3.new(0.35, 0.35, 2.2),
			frame * CFrame.new(0, -0.5, 1.1) * CFrame.Angles(math.rad(18), 0, 0)
		)
		local cup = frame * CFrame.new(0, 0, 2.1)
		mason.drum("SconceCup", LOOKS.IronThin, 0.8, 0.7, (cup * CFrame.new(0, -0.5, 0)).Position)
		mason.drum("SconceRim", LOOKS.Rust, 0.92, 0.2, (cup * CFrame.new(0, 0.1, 0)).Position)
		return mason.drum("Coals", LOOKS.Coals, 0.66, 0.2, (cup * CFrame.new(0, 0.18, 0)).Position)
	end

	function mason.rough(
		name: string,
		style: Look,
		size: Vector3,
		frame: CFrame,
		seed: number,
		by: number
	): Part
		return mason.part(
			name,
			style,
			size * (0.85 + fixed(seed, 1) * 0.35),
			frame
				* CFrame.Angles(
					(fixed(seed, 2) - 0.5) * by,
					(fixed(seed, 3) - 0.5) * by * 2,
					(fixed(seed, 4) - 0.5) * by
				)
		)
	end

	return table.freeze(mason) :: Mason
end

return table.freeze(Masonry)
