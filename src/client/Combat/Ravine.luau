--!strict
-- The ravine the Castellan climbs out of: a crack runs across the throne
-- hall, the floor along it breaks up and falls into the dark, and later the
-- same stones climb back up and lock into place.
--
-- Only on this client, and only while his opening plays (CastellanIntro). The
-- hall's real floor stays where it is to stand on, but isn't drawn: a copy
-- made of slabs that fit round the hole is, with the shaft under it. Colours,
-- rings and the crest are read off the hall's own floor (server,
-- CastellanService/Arena), so the two look the same.
--
-- Everything is worked out from the scene's time, so everyone sees the same
-- fall, whenever they got here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)

export type Stone = {
	home: CFrame, -- where it lies in the floor
	size: number, -- about how far across it is
	fallsAt: number, -- scene time it gives way
	locksAt: number, -- scene time it's back
}

export type Times = {
	crack: number, -- the crack starts to run...
	cracked: number, -- ...and is through
	tear: number, -- the first stone goes
	close: number, -- the first stone comes back up
	closed: number, -- the last one locks
}

export type Ravine = {
	-- Along the ravine: x runs its length, z across it (+z towards the door).
	frame: CFrame,
	stones: { Stone },
	-- Where the crack's head is now (it runs from +x to -x).
	head: (time: number) -> Vector3,
	-- How far the front (or back) edge is from the middle line at `along`.
	edge: (along: number, front: boolean) -> number,
	update: (time: number) -> (),
	destroy: () -> (),
}

local HALF_LENGTH = 28
local DEPTH = 54 -- studs, to the bottom
-- Its middle, from the middle of the hall, and how it's turned.
local MIDDLE = CFrame.new(0, 0, -13.2) * CFrame.Angles(0, math.rad(7), 0)
local FRONT, BACK = 9.2, 9.6 -- how wide, at the middle

local ROCK = Color3.fromRGB(70, 67, 70)
local ROCK_DEEP = Color3.fromRGB(16, 18, 20)
local GLOW = Color3.fromRGB(70, 240, 205)
local AWAY = CFrame.new(0, -900, 0)

-- Falling and rising.
local SHUDDER = 0.55 -- seconds a stone trembles before it goes
local TIP = 0.4 -- seconds it takes to tip over the edge
local PULL = 95 -- studs a second, a second
local RISE = 1.05 -- seconds a stone takes to come up
local OVERSHOOT = 1.1 -- studs it comes up too far, before it drops into place

local Ravine = {}

-- The same shape for everyone: a number from 0 to 1 for a place in a list.
local function fixed(a: number, b: number): number
	local value = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return value - math.floor(value)
end

local function hidden(part: BasePart, how: boolean)
	part.LocalTransparencyModifier = if how then 1 else 0
end

-- One thing that moves as a whole: its parts, and where they are in it.
type Piece = {
	stone: Stone,
	parts: { BasePart },
	offsets: { CFrame },
	tip: Vector3, -- the axis it tips over (from its home)
	spin: Vector3,
	drift: Vector3,
	resting: boolean, -- already drawn at home
	away: boolean,
}

-- Every part's shape: its edges on the floor, seen from above.
type Look = { color: Color3, material: Enum.Material }

function Ravine.new(center: Vector3, hall: Instance, parent: Instance, times: Times): Ravine?
	-- The hall's own floor.
	local originals: { [string]: BasePart } = {}
	local spokes: { BasePart } = {}
	local crest: { BasePart } = {}
	for _, part in hall:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "FloorJoint" then
			table.insert(spokes, part)
		elseif part.Name == "FloorCrest" then
			table.insert(crest, part)
		elseif not originals[part.Name] then
			originals[part.Name] = part
		end
	end
	local DISCS = {
		"Floor",
		"OuterJoint",
		"InnerEdge",
		"InnerJoint",
		"InnerFloor",
		"MiddleEdge",
		"MiddleRing",
		"MiddleJoint",
		"MiddleFloor",
	}
	local radius: { [string]: number } = {}
	local top: { [string]: number } = {}
	for _, name in DISCS do
		local disc: BasePart? = originals[name]
		if disc == nil then
			return nil -- not all of it has loaded
		end
		-- (A drum lies along its own x.)
		radius[name] = disc.Size.Y / 2
		top[name] = disc.CFrame.Position.Y + disc.Size.X / 2 - center.Y
	end
	local function lookOf(name: string): Look
		return { color = originals[name].Color, material = originals[name].Material }
	end
	local light, dark = lookOf("InnerFloor"), lookOf("MiddleFloor")
	local joint, trim = lookOf("OuterJoint"), lookOf("MiddleRing")
	local rock: Look = { color = ROCK, material = Enum.Material.Slate }

	local frame = CFrame.new(center) * MIDDLE
	local folder = Instance.new("Folder")
	folder.Name = "Ravine"
	folder.Parent = parent
	local hiding: { BasePart } = {}

	-- Parts ---------------------------------------------------------------------------

	local function make(
		class: "Part" | "WedgePart",
		look: Look,
		size: Vector3,
		at: CFrame
	): BasePart
		local part = Instance.new(class) :: Part
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Color = look.color
		part.Material = look.material
		part.Size = size
		part.CFrame = at
		part.Parent = folder
		return part
	end

	-- A right-angled triangle lying flat: `corner`, and the two sides from it.
	local function halfTile(
		look: Look,
		corner: Vector3,
		one: Vector3,
		other: Vector3,
		thick: number
	): BasePart
		local up, back = one.Unit, -other.Unit
		return make(
			"WedgePart",
			look,
			Vector3.new(thick, one.Magnitude, other.Magnitude),
			frame
				* CFrame.fromMatrix(
					corner + (one + other) / 2 - Vector3.new(0, thick / 2, 0),
					up:Cross(back),
					up,
					back
				)
		)
	end

	-- A slab between x0 and x1, from the line (near0, near1) to the line (far0,
	-- far1): its z at x0 and at x1. `high` is its top.
	type Outline = {
		x0: number,
		x1: number,
		near0: number,
		near1: number,
		far0: number,
		far1: number,
	}
	local function slab(look: Look, o: Outline, high: number, thick: number): { BasePart }
		local parts: { BasePart } = {}
		local wide = o.x1 - o.x0
		local from, to = math.max(o.near0, o.near1), math.min(o.far0, o.far1)
		if to - from > 0.05 then
			table.insert(
				parts,
				make(
					"Part",
					look,
					Vector3.new(wide, thick, to - from),
					frame * CFrame.new((o.x0 + o.x1) / 2, high - thick / 2, (from + to) / 2)
				)
			)
			for _, side in { { o.near0, o.near1, from, -1 }, { o.far0, o.far1, to, 1 } } do
				local at0, at1, line, way = side[1], side[2], side[3], side[4]
				local reach = math.abs(at0 - at1)
				if reach > 0.05 then
					-- The end of it that sticks out furthest.
					local first = (if way < 0 then at0 < at1 else at0 > at1)
					local x = if first then o.x0 else o.x1
					table.insert(
						parts,
						halfTile(
							look,
							Vector3.new(x, high, line),
							Vector3.new(if first then wide else -wide, 0, 0),
							Vector3.new(0, 0, reach * way),
							thick
						)
					)
				end
			end
		else
			-- Too slanted for that: only the triangle that's really there.
			local at0, at1 = o.far0 - o.near0, o.far1 - o.near1
			local first = at0 > at1
			local x = if first then o.x0 else o.x1
			local tall = math.max(at0, at1)
			if tall > 0.3 then
				local near = if first then o.near0 else o.near1
				table.insert(
					parts,
					halfTile(
						look,
						Vector3.new(x, high, near),
						Vector3.new(if first then wide else -wide, 0, 0),
						Vector3.new(0, 0, tall),
						thick
					)
				)
			end
		end
		return parts
	end

	-- The hole -------------------------------------------------------------------------

	-- Lines across the ravine; its edges are straight between them.
	local stations: { number } = {}
	do
		local x = -HALF_LENGTH
		local index = 0
		while x < HALF_LENGTH - 1.5 do
			table.insert(stations, x)
			index += 1
			x += 2.7 + 1.5 * fixed(index, 1)
		end
		table.insert(stations, HALF_LENGTH)
	end
	local frontAt: { number } = {}
	local backAt: { number } = {}
	for index, x in stations do
		local share = math.abs(x) / HALF_LENGTH
		local wide = (1 - share ^ 2) ^ 0.75
		-- Even where he climbs out, ragged elsewhere.
		local ragged = math.clamp((math.abs(x) - 5) / 5, 0.25, 1)
		frontAt[index] = FRONT * wide * (1 + (fixed(index, 2) - 0.6) * 0.5 * ragged)
		backAt[index] = -BACK * wide * (1 + (fixed(index, 3) - 0.6) * 0.5)
	end
	local function edge(along: number, front: boolean): number
		local list = if front then frontAt else backAt
		for index = 1, #stations - 1 do
			local x0, x1 = stations[index], stations[index + 1]
			if along >= x0 and along <= x1 then
				local share = (along - x0) / (x1 - x0)
				return math.abs(list[index] + (list[index + 1] - list[index]) * share)
			end
		end
		return 0
	end
	local function inHole(spot: Vector3): boolean
		return math.abs(spot.X) < HALF_LENGTH
			and spot.Z < edge(spot.X, true)
			and spot.Z > -edge(spot.X, false)
	end

	-- Where a circle round the middle of the hall crosses a line: its z on the
	-- far side and the near one.
	local heart = frame:PointToObjectSpace(center)
	local function crossing(reach: number, x: number): (number, number)
		local off = x - heart.X
		local half = math.sqrt(math.max(reach * reach - off * off, 0))
		return heart.Z - half, heart.Z + half
	end

	-- A strip of floor from `near` to `far` (z at x0, and at x1), cut where the
	-- round darker middle starts.
	local function strip(
		x0: number,
		x1: number,
		near: { number },
		far: { number },
		add: (look: Look, outline: Outline, high: number) -> ()
	)
		local a0, b0 = crossing(radius.MiddleJoint, x0)
		local a1, b1 = crossing(radius.MiddleJoint, x1)
		local function piece(
			look: Look,
			near0: number,
			near1: number,
			far0: number,
			far1: number,
			high: number
		)
			far0, far1 = math.max(far0, near0), math.max(far1, near1)
			if (far0 - near0) + (far1 - near1) > 0.3 then
				add(look, {
					x0 = x0,
					x1 = x1,
					near0 = near0,
					near1 = near1,
					far0 = far0,
					far1 = far1,
				}, high)
			end
		end
		local high, middle = top.InnerFloor, top.MiddleFloor
		piece(light, near[1], near[2], math.min(far[1], a0), math.min(far[2], a1), high)
		piece(
			dark,
			math.max(near[1], a0),
			math.max(near[2], a1),
			math.min(far[1], b0),
			math.min(far[2], b1),
			middle
		)
		piece(light, math.max(near[1], b0), math.max(near[2], b1), far[1], far[2], high)
	end

	-- The floor that stays ---------------------------------------------------------------

	local RIM = 1.5 -- how thick it is, seen from inside
	local function lay(look: Look, outline: Outline, high: number)
		slab(look, outline, high, RIM + high)
	end
	local lines = table.clone(stations)
	do
		-- On past its two ends, out to the wall.
		local reach = radius.InnerJoint - 0.3
		for _, side in { -1, 1 } do
			local last = heart.X + side * reach
			for step = 1, 3 do
				local x = side * HALF_LENGTH + (last - side * HALF_LENGTH) * (step / 3) ^ 0.7
				if side < 0 then
					table.insert(lines, 1, x)
				else
					table.insert(lines, x)
				end
			end
		end
		for index = 1, #lines - 1 do
			local x0, x1 = lines[index], lines[index + 1]
			local a0, b0 = crossing(reach, x0)
			local a1, b1 = crossing(reach, x1)
			if x0 >= -HALF_LENGTH and x1 <= HALF_LENGTH then
				strip(x0, x1, { a0, a1 }, { -edge(x0, false), -edge(x1, false) }, lay)
				strip(x0, x1, { edge(x0, true), edge(x1, true) }, { b0, b1 }, lay)
			else
				strip(x0, x1, { a0, a1 }, { b0, b1 }, lay)
			end
		end
		-- Under the outer slabs, which stay as they are.
		local sides = 24
		local inner, outer = radius.InnerJoint - 0.6, radius.Floor
		for index = 1, sides do
			make(
				"Part",
				joint,
				Vector3.new(2 * outer * math.tan(math.pi / sides), 1, outer - inner),
				CFrame.new(center)
					* CFrame.Angles(0, index / sides * math.pi * 2, 0)
					* CFrame.new(
						0,
						top.OuterJoint - 0.5 - (index % 2) * 0.004,
						-(inner + outer) / 2
					)
			)
		end
	end

	-- What gives way ---------------------------------------------------------------------

	local pieces: { Piece } = {}
	local stones: { Stone } = {}
	for index = 1, #stations - 1 do
		local x0, x1 = stations[index], stations[index + 1]
		local far = { frontAt[index], frontAt[index + 1] }
		local near = { backAt[index], backAt[index + 1] }
		local count = math.max(1, math.round((far[1] + far[2] - near[1] - near[2]) / 2 / 3.7))
		local from0, from1 = near[1], near[2]
		for row = 1, count do
			local share = row / count
			local bend = if row == count then 0 else 1.5 * (fixed(index * 7, row) - 0.5)
			local to0 = near[1] + (far[1] - near[1]) * share + bend
			local to1 = near[2] + (far[2] - near[2]) * share - bend
			local thick = 1.3 + 1.2 * fixed(index, row + 20)
			strip(x0, x1, { from0, from1 }, { to0, to1 }, function(look, o, high)
				local parts = slab(look, o, high, thick)
				if #parts == 0 then
					return
				end
				local z = (o.near0 + o.near1 + o.far0 + o.far1) / 4
				local long = (o.far0 + o.far1 - o.near0 - o.near1) / 2
				local x = (x0 + x1) / 2
				-- Rough stone under it.
				table.insert(
					parts,
					make(
						"Part",
						rock,
						Vector3.new((x1 - x0) * 0.74, 1.6, math.max(long * 0.7, 0.4)),
						frame
							* CFrame.new(x, high - thick - 0.7, z)
							* CFrame.Angles(
								0.2 * (fixed(row, index) - 0.5),
								0.4 * (fixed(index, row + 3) - 0.5),
								0
							)
					)
				)
				local home = frame * CFrame.new(x, high - thick / 2, z)
				local along = math.abs(x) / HALF_LENGTH
				local across = math.clamp(math.abs(z) / 9, 0, 1)
				local chance = fixed(index * 3 + row, 5)
				-- The middle goes first, then out to both ends and the edges;
				-- it closes the other way round.
				local stone: Stone = {
					home = home,
					size = math.max(x1 - x0, long),
					fallsAt = times.tear + 0.85 * along + 0.4 * across + 0.25 * chance,
					locksAt = times.closed
						- (times.closed - times.close - RISE)
							* math.clamp(0.72 * along + 0.18 * across + 0.1 * chance, 0, 1),
				}
				if along < 0.12 and across < 0.5 then
					stone.locksAt = times.closed -- the last ones, right behind him
				end
				table.insert(stones, stone)
				local side = if z > 0 then 1 else -1
				local piece: Piece = {
					stone = stone,
					parts = parts,
					offsets = {},
					-- Over its inner edge, a little askew.
					tip = Vector3.new(-side, 0, (chance - 0.5) * 1.4).Unit,
					spin = Vector3.new(
						(fixed(index, row + 40) - 0.5) * 5,
						(fixed(index, row + 50) - 0.5) * 4,
						(fixed(index, row + 60) - 0.5) * 5
					),
					drift = Vector3.new(
						(fixed(index, row + 70) - 0.5) * 6,
						0,
						-side * (1 + 3 * chance)
					),
					resting = true,
					away = false,
				}
				table.insert(pieces, piece)
			end)
			from0, from1 = to0, to1
		end
	end
	-- The stone under a spot on the floor.
	local function pieceAt(spot: Vector3): Piece?
		local best: Piece? = nil
		local closest = math.huge
		for _, piece in pieces do
			local away = (piece.stone.home.Position - spot).Magnitude
			if away < closest then
				best, closest = piece, away
			end
		end
		return best
	end
	-- Something lying on the floor: on a stone if that's where it is.
	local function rest(part: BasePart)
		if inHole(frame:PointToObjectSpace(part.CFrame.Position)) then
			local piece = pieceAt(part.CFrame.Position)
			if piece then
				table.insert(piece.parts, part)
			end
		end
	end

	-- Rings, spokes and the crest, laid again in short lengths ------------------------------

	local function ring(look: Look, inner: number, outer: number, high: number, count: number)
		for index = 1, count do
			local turn = CFrame.new(center) * CFrame.Angles(0, index / count * math.pi * 2, 0)
			rest(
				make(
					"Part",
					look,
					Vector3.new(2 * outer * math.tan(math.pi / count) + 0.02, 0.12, outer - inner),
					turn * CFrame.new(0, high - 0.06 - (index % 2) * 0.003, -(inner + outer) / 2)
				)
			)
		end
	end
	ring(trim, radius.InnerJoint, radius.InnerEdge, top.InnerEdge, 48)
	ring(joint, radius.MiddleFloor, radius.MiddleEdge, top.MiddleFloor + 0.02, 48)
	ring(trim, radius.MiddleJoint, radius.MiddleRing, top.MiddleFloor + 0.04, 48)
	for _, spoke in spokes do
		local flat = spoke.CFrame.Position - center
		if Vector3.new(flat.X, 0, flat.Z).Magnitude > radius.InnerFloor then
			continue -- out among the slabs
		end
		table.insert(hiding, spoke)
		local count = 5
		local length = spoke.Size.Z / count
		for step = 1, count do
			rest(
				make(
					"Part",
					{ color = spoke.Color, material = spoke.Material },
					Vector3.new(spoke.Size.X, spoke.Size.Y, length),
					spoke.CFrame * CFrame.new(0, 0.05, (step - (count + 1) / 2) * length)
				)
			)
		end
	end
	for _, plate in crest do
		if inHole(frame:PointToObjectSpace(plate.CFrame.Position)) then
			table.insert(hiding, plate)
			rest(
				make(
					"Part",
					{ color = plate.Color, material = plate.Material },
					plate.Size,
					plate.CFrame * CFrame.new(0, 0.03, 0)
				)
			)
		end
	end
	for _, piece in pieces do
		for index, part in piece.parts do
			piece.offsets[index] = piece.stone.home:ToObjectSpace(part.CFrame)
		end
	end

	-- The shaft --------------------------------------------------------------------------

	local layers = 4
	for index = 1, #stations - 1 do
		local x0, x1 = stations[index], stations[index + 1]
		for side = -1, 1, 2 do
			local list = if side > 0 then frontAt else backAt
			local out = (list[index] + list[index + 1]) / 2
			for layer = 1, layers do
				local seed = index * 11 + layer * 3 + side
				local tall = DEPTH / layers
				-- It narrows as it goes down, with ledges here and there.
				local face = out * (1 - 0.13 * (layer - 1))
					- side * (0.1 + 1.5 * fixed(seed, 1) ^ 2) * (if layer == 1 then 0.25 else 1)
				local shade = ((layer - 1) / (layers - 1)) ^ 0.7
				local wall = make(
					"Part",
					{ color = ROCK:Lerp(ROCK_DEEP, shade), material = Enum.Material.Slate },
					Vector3.new(x1 - x0 + 0.9, tall + 1.5, 8),
					frame
						* CFrame.new((x0 + x1) / 2, -RIM - tall * (layer - 0.5), face + side * 4)
						* CFrame.Angles(
							0.06 * (fixed(seed, 2) - 0.5),
							0.2 * (fixed(seed, 3) - 0.5),
							0.05 * (fixed(seed, 4) - 0.5)
						)
				)
				wall.Name = "Shaft"
			end
		end
	end
	make(
		"Part",
		{ color = Color3.new(0, 0, 0), material = Enum.Material.SmoothPlastic },
		Vector3.new(HALF_LENGTH * 2.4, 1, 40),
		frame * CFrame.new(0, -RIM - DEPTH, 0)
	).Name =
		"Bottom"

	-- The crack ----------------------------------------------------------------------------

	type Vein = { part: BasePart, at: number, width: number }
	local veins: { Vein } = {}
	local function vein(from: Vector3, to: Vector3, at: number, width: number)
		local part = make(
			"Part",
			{ color = GLOW, material = Enum.Material.Neon },
			Vector3.new(width, 0.1, (to - from).Magnitude + width * 0.6),
			frame * CFrame.lookAt((from + to) / 2, to)
		)
		part.Name = "Vein"
		part.Transparency = 1
		table.insert(veins, { part = part, at = at, width = width })
	end
	local path: { Vector3 } = {}
	do
		local steps = 30
		for step = 0, steps do
			local share = step / steps
			local x = HALF_LENGTH * (1 - 2 * share)
			local wide = 1 - math.abs(1 - 2 * share) ^ 2
			table.insert(
				path,
				Vector3.new(
					x,
					top.MiddleFloor + 0.08,
					(fixed(step, 9) - 0.5) * 4.4 * (0.35 + 0.65 * wide)
				)
			)
		end
		for step = 1, steps do
			local share = step / steps
			vein(path[step], path[step + 1], share, 0.34 + 0.3 * fixed(step, 10))
			if step % 3 == 1 and step > 2 and step < steps - 2 then
				-- A branch, out towards an edge.
				local side = if step % 2 == 0 then 1 else -1
				local spot = path[step]
				for reach = 1, 3 do
					local next = spot
						+ Vector3.new(
							-1.6 + 2.6 * (fixed(step, reach + 11) - 0.5),
							0,
							side * (1.6 + 1.5 * fixed(step, reach + 15))
						)
					if not inHole(next) then
						break
					end
					vein(spot, next, math.min(share + reach * 0.03, 1), 0.3 - reach * 0.06)
					spot = next
				end
			end
		end
	end
	local function ran(time: number): number
		-- It starts slowly and shoots off.
		local share = math.clamp((time - times.crack) / (times.cracked - times.crack), 0, 1)
		return share ^ 1.7
	end

	-- Swap the floors.
	for _, name in DISCS do
		table.insert(hiding, originals[name])
	end
	for _, part in hiding do
		hidden(part, true)
	end

	-- Where a stone is at `time`; nil when it's out of sight.
	local function frameOf(piece: Piece, time: number): CFrame?
		local stone = piece.stone
		local home = stone.home
		if time >= stone.locksAt then
			return home
		end
		local coming = time - (stone.locksAt - RISE)
		if coming >= 0 then
			local share = coming / RISE
			if share < 0.8 then
				-- Up out of the dark, straightening as it comes...
				local left = (1 - share / 0.8) ^ 2.4
				return home
					* CFrame.new(
						piece.drift * left * 1.6
							+ Vector3.new(0, OVERSHOOT - (DEPTH + OVERSHOOT) * left, 0)
					)
					* CFrame.Angles(piece.spin.X * left, piece.spin.Y * left, piece.spin.Z * left)
			end
			-- ...a little too far, and down into place.
			local drop = (share - 0.8) / 0.2
			return home * CFrame.new(0, OVERSHOOT * (1 - drop ^ 3), 0)
		end
		local gone = time - stone.fallsAt
		if gone < -SHUDDER then
			return home
		elseif gone < 0 then
			-- It trembles, and sinks a little.
			local much = (1 + gone / SHUDDER) ^ 2
			local shake = 0.09 * much
			return home
				* CFrame.new(
					shake * math.sin(time * 71 + home.X),
					-0.3 * much + shake * math.sin(time * 93 + home.Z),
					0
				)
				* CFrame.fromAxisAngle(piece.tip, 0.07 * much)
		end
		-- It tips over its inner edge, and goes.
		local tipped = 0.07 + 0.75 * math.min(gone / TIP, 1) ^ 2
		local dropping = math.max(gone - TIP * 0.55, 0)
		local down = 0.3 + 1.4 * math.min(gone / TIP, 1) ^ 2 + PULL / 2 * dropping * dropping
		if down > DEPTH then
			return nil
		end
		return home
			* CFrame.new(piece.drift * dropping * 0.9 - Vector3.new(0, down, 0))
			* CFrame.fromAxisAngle(piece.tip, tipped + dropping * 0.9)
			* CFrame.Angles(
				piece.spin.X * dropping,
				piece.spin.Y * dropping * 0.6,
				piece.spin.Z * dropping
			)
	end

	local function update(time: number)
		local parts: { BasePart } = {}
		local frames: { CFrame } = {}
		for _, piece in pieces do
			local at = frameOf(piece, time)
			local home = at == piece.stone.home
			if (home and piece.resting) or (at == nil and piece.away) then
				continue
			end
			piece.resting, piece.away = home, at == nil
			for index, part in piece.parts do
				table.insert(parts, part)
				table.insert(frames, if at then at * piece.offsets[index] else AWAY)
			end
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end

		local reached = ran(time)
		local after = time - times.closed
		for _, line in veins do
			local shown = 0
			if after >= 0 then
				-- The seams glow where it closed, and cool.
				shown = math.clamp(1 - after / 2.4, 0, 1) ^ 1.5
			elseif time < times.tear + 0.5 and reached >= line.at and time > times.crack then
				shown = 1 - 0.35 * fixed(math.floor(time * 24), line.at * 100)
			end
			line.part.Transparency = 1 - shown
		end
	end

	return {
		frame = frame,
		stones = stones,
		head = function(time)
			local along = ran(time) * (#path - 1)
			local index = math.clamp(math.floor(along) + 1, 1, #path - 1)
			return frame * path[index]:Lerp(path[index + 1], math.min(along - (index - 1), 1))
		end,
		edge = edge,
		update = update,
		destroy = function()
			for _, part in hiding do
				hidden(part, false)
			end
			folder:Destroy()
		end,
	}
end

Ravine.DEPTH = DEPTH
Ravine.HALF_LENGTH = HALF_LENGTH
Ravine.RADIUS = Castellan.ARENA.FIRE_FROM

return Ravine
