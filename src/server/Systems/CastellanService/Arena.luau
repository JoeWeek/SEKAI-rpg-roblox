--!strict
-- The throne hall, where the Castellan is fought: a round floor 110 studs
-- across, six standing pillars, and a dome broken open to the moon. Only the
-- pillars matter to the fight: a hook that hits one sticks, and pulling it
-- out brings the pillar down. The door is on its +z side, his throne across
-- from it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Flames = require(script.Parent.Parent.Parent.Lib.Flames)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Fittings = require(script.Parent.Parent.DungeonService.Fittings)

local LOOKS = Masonry.LOOKS
local fixed = Masonry.fixed

export type Arena = {
	center: Vector3, -- the middle of the floor
	entrance: CFrame, -- where players come in, facing the middle
	folder: Folder,
	standing: () -> { [number]: Vector3 }, -- pillar number -> where it stands
	breakPillar: (index: number) -> (),
	restore: () -> (), -- puts every pillar back
	exit: Fittings.Gate, -- the way out, shut until he's beaten
	exitAt: Vector3, -- in that gateway, at chest height
	destroy: () -> (),
}

local SIDES = 24 -- side 0 is behind the throne, side DOOR the way in
local DOOR = SIDES / 2
local EXIT = 17 -- the way out, on the right as you come in
local WALL_HEIGHT = 44
local PILLAR_HEIGHT = 27
local DOME_RISE = 34
local DOME_TOP = math.rad(70) -- how far up its curve the dome's open ring is

-- What hangs on each side: a banner, a window, or a fire on an iron arm.
local BANNERS = { [2] = true, [5] = true, [8] = true, [16] = true, [19] = true, [22] = true }
local WINDOWS = { [3] = true, [4] = true, [9] = true, [15] = true, [20] = true, [21] = true }
local FIRES = { [1] = true, [6] = true, [10] = true, [14] = true, [18] = true, [23] = true }

local Arena = {}

local function buildPillar(mason: Masonry.Mason, index: number, at: Vector3): Model
	local parts = mason.into(`Pillar{index}`)
	local radius = Castellan.ARENA.PILLAR_RADIUS
	local function up(y: number): Vector3
		return at + Vector3.new(0, y, 0)
	end
	parts.drum("Foot", LOOKS.WallDark, radius + 1, 1.3, at)
	parts.drum("FootRing", LOOKS.Trim, radius + 0.6, 0.9, up(1.3))
	parts.drum("Shaft", LOOKS.Wall, radius - 0.45, PILLAR_HEIGHT, at)
	local turn = fixed(index, 3) * math.pi
	for rib = 0, 7 do
		-- Slim ribs round it; some snapped off short.
		local angle = turn + rib / 8 * math.pi * 2
		local tall = PILLAR_HEIGHT - 1 - fixed(index, rib) ^ 3 * 9
		parts.drum(
			"Rib",
			LOOKS.Trim,
			0.62,
			tall - 1.3,
			at
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (radius - 0.55)
				+ Vector3.yAxis * 1.3
		)
	end
	-- The iron that chained them up.
	for _, y in { 8.5, 17 } do
		parts.drum("Band", LOOKS.Rust, radius + 0.42, 1, up(y))
	end
	-- What's left of a chain, hanging from the upper one.
	for link = 0, 1 do
		local angle = turn + link * 2.4
		local from = up(17) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (radius + 0.75)
		parts.chain(from, from - Vector3.new(0, 4.6 + link * 2, 0), 2.2)
	end
	-- A broken top.
	for block = 0, 4 do
		local angle = turn + block / 5 * math.pi * 2
		parts.rough(
			"Crown",
			if block % 2 == 0 then LOOKS.Wall else LOOKS.WallDark,
			Vector3.new(2.6, 2.2 + fixed(index, block + 40) * 3.4, 2.6),
			CFrame.new(up(PILLAR_HEIGHT + 0.2))
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(1.35, 0, 0),
			index * 11 + block,
			0.35
		)
	end
	return parts.folder :: Model
end

local function buildFloor(mason: Masonry.Mason)
	local numbers = Castellan.ARENA
	local function disc(name: string, look: Masonry.Look, radius: number, top: number)
		local new = mason.drum(name, look, radius, 1, Vector3.new(0, top - 1, 0))
		new.CanCollide = false
		new.CanQuery = false
	end
	-- (Stone thrown up by a hit takes this one's colour, so it's a slab's; the
	-- dark of the joints is a skin on top.)
	mason.drum("Floor", LOOKS.Slab, numbers.RADIUS + 5, 5, Vector3.new(0, -5, 0))
	disc("OuterJoint", LOOKS.Joint, numbers.RADIUS + 5, 0.02)
	-- The outer floor (it burns in the last phase): two rings of long slabs,
	-- each as wide as its outer edge. They lap over each other towards the
	-- middle, so every other one sits a hair higher, and a dark line covers
	-- each seam.
	local slabs = 36
	for index = 1, slabs do
		local turn = CFrame.Angles(0, index / slabs * math.pi * 2, 0)
		for ring, deep in { 8.7, 8.7 } do
			local out = numbers.FIRE_FROM + 1.4 + (ring - 0.5) * 9
			local slab = mason.part(
				"Slab",
				if fixed(index, ring) < 0.6 then LOOKS.Slab else LOOKS.SlabWarm,
				Vector3.new(2 * (out + deep / 2) * math.tan(math.pi / slabs), 0.5, deep),
				turn * CFrame.new(0, -0.16 + (index % 2) * 0.025, -out)
			)
			slab.CanCollide = false
			slab.CanQuery = false
		end
		local seam = mason.part(
			"FloorJoint",
			LOOKS.Joint,
			Vector3.new(0.3, 0.1, 17.7),
			CFrame.Angles(0, (index - 0.5) / slabs * math.pi * 2, 0)
				* CFrame.new(0, 0.08, -(numbers.FIRE_FROM + 1.4 + 9))
		)
		seam.CanCollide = false
		seam.CanQuery = false
	end
	-- The middle, that never burns: rings of paler stone.
	disc("InnerEdge", LOOKS.Trim, numbers.FIRE_FROM + 0.9, 0.13)
	disc("InnerJoint", LOOKS.Joint, numbers.FIRE_FROM, 0.15)
	disc("InnerFloor", LOOKS.SlabLight, numbers.FIRE_FROM - 0.6, 0.17)
	disc("MiddleEdge", LOOKS.Joint, 19.4, 0.19)
	disc("MiddleRing", LOOKS.Trim, 18.8, 0.21)
	disc("MiddleJoint", LOOKS.Joint, 17.2, 0.23)
	disc("MiddleFloor", LOOKS.Slab, 16.6, 0.25)
	for index = 1, 16 do
		local spoke = mason.part(
			"FloorJoint",
			LOOKS.Joint,
			Vector3.new(0.3, 0.1, numbers.FIRE_FROM - 20),
			CFrame.Angles(0, (index - 0.5) / 16 * math.pi * 2, 0)
				* CFrame.new(0, 0.14, -(numbers.FIRE_FROM - 0.6 + 19.4) / 2)
		)
		spoke.CanCollide = false
		spoke.CanQuery = false
	end
	-- His crest in the middle: the broken shackle, in dull gold.
	for index = 1, 15 do
		local angle = math.rad(28 + (index - 1) * (304 / 14))
		mason.part(
			"FloorCrest",
			LOOKS.Gold,
			Vector3.new(2.95, 0.1, 1.7),
			CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.24, 10.5)
		)
	end
	for side = -1, 1, 2 do
		mason.part(
			"FloorCrest",
			LOOKS.Gold,
			Vector3.new(1.7, 0.1, 5.4),
			CFrame.Angles(0, side * math.rad(24), 0) * CFrame.new(0, 0.24, 11.4)
		)
	end
end

local function buildThrone(at: Masonry.Mason)
	-- An alcove behind the wall. `at` faces the hall, on the floor.
	local steps = 5
	local high = steps * 0.9
	at.box("AlcoveFloor", LOOKS.WallDark, -10, 10, -4, 0, -20, 0)
	for step = 1, steps do
		at.box(
			"DaisStep",
			LOOKS.Trim,
			-7.5,
			7.5,
			(step - 1) * 0.9,
			step * 0.9,
			-20,
			-0.4 - step * 1.3
		)
	end
	at.box("AlcoveBack", LOOKS.WallDark, -10, 10, 0, 40, -23, -20)
	at.box("AlcoveRoof", LOOKS.WallDark, -10, 10, 37, 40, -20, -3)
	Fittings.window(at, CFrame.new(0, high + 21, -20), 2.4, 13)
	for side = -1, 1, 2 do
		at.box("AlcoveWall", LOOKS.Wall, side * 7.5, side * 10, 0, 37, -20, -3)
		at.box("ThroneArm", LOOKS.Wall, side * 3, side * 4.6, high, high + 5, -17, -11)
		at.box(
			"ThroneArmCap",
			LOOKS.Trim,
			side * 2.8,
			side * 4.9,
			high + 5,
			high + 5.8,
			-17.2,
			-10.5
		)
		at.box("ThronePost", LOOKS.WallDark, side * 3.2, side * 4.8, high, high + 17, -19, -16.6)
		at.box(
			"ThronePostCap",
			LOOKS.Trim,
			side * 2.9,
			side * 5.1,
			high + 17,
			high + 18.2,
			-19.2,
			-16.3
		)
		-- The horns on top.
		at.part(
			"ThroneHorn",
			LOOKS.Rust,
			Vector3.new(1.2, 5.4, 1.2),
			CFrame.new(side * 4.9, high + 20.2, -17.7) * CFrame.Angles(0, 0, -side * math.rad(30))
		)
		at.part(
			"ThroneHorn",
			LOOKS.Rust,
			Vector3.new(0.8, 4.2, 0.8),
			CFrame.new(side * 5.7, high + 24, -17.7) * CFrame.Angles(0, 0, side * math.rad(14))
		)
	end
	at.box("ThroneSeat", LOOKS.WallDark, -3.4, 3.4, high, high + 3.2, -17, -11.4)
	at.box("ThroneCushion", LOOKS.Cloth, -2.9, 2.9, high + 3.2, high + 3.7, -16.8, -11.6)
	at.box("ThroneBack", LOOKS.Wall, -3.4, 3.4, high + 3, high + 18.4, -19, -17)
	at.box("ThroneCloth", LOOKS.Cloth, -2.3, 2.3, high + 3.6, high + 17, -17, -16.8)
	at.box("ThroneTop", LOOKS.Trim, -3.6, 3.6, high + 18.4, high + 20, -19.2, -16.6)
end

-- The way out: a gate, and past it a short passage that climbs to the open
-- night. `at` faces the hall, on the floor.
local EXIT_ARCH = table.freeze({ half = 4.4, spring = 10, rise = 7 })
local function buildExit(at: Masonry.Mason, half: number): Fittings.Gate
	at.archWall({
		name = "ExitArch",
		look = LOOKS.Wall,
		x0 = -half,
		x1 = half,
		y0 = 0,
		y1 = WALL_HEIGHT,
		z0 = -4,
		z1 = 0,
		arch = EXIT_ARCH,
		trim = LOOKS.Trim,
		ring = 1.4,
		proud = 0.7,
		stones = 5,
	})
	for side = -1, 1, 2 do
		local inner = side * (EXIT_ARCH.half + 1.4)
		at.box("WallFoot", LOOKS.WallDark, inner, side * half, 0, 3.6, 0, 1)
		at.box("WallFootCap", LOOKS.Trim, inner, side * half, 3.6, 4.3, 0, 1.25)
		at.box("PassageWall", LOOKS.WallDark, side * 5.4, side * 7.4, -1, 21, -17, -4)
	end
	at.box("PassageFloor", LOOKS.Floor, -5.4, 5.4, -3, 0, -17, 0)
	at.box("PassageRoof", LOOKS.WallDark, -7.4, 7.4, 21, 23, -17, -4)
	at.box("PassageBack", LOOKS.WallDark, -7.4, 7.4, -1, 21, -19, -17)
	for step = 1, 3 do
		at.box("PassageStep", LOOKS.Trim, -5.4, 5.4, 0, step * 0.9, -17, -7.4 - step * 1.7)
	end
	Fittings.window(at, CFrame.new(0, 3.4, -17), 3, 15)
	-- The moon falls in on the steps.
	local moon = at.part("ExitMoon", LOOKS.Hidden, Vector3.one, CFrame.new(0, 14, -15.6))
	moon.CanCollide = false
	moon.CanQuery = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 176, 232)
	light.Brightness = 0.9
	light.Range = 20
	light.Shadows = false
	light.Parent = moon
	return Fittings.gate(
		at.at(CFrame.new(0, 0, -2)),
		EXIT_ARCH.half + 0.2,
		EXIT_ARCH.spring + EXIT_ARCH.rise
	)
end

-- Returns the gate of the way out, and where its prompt goes.
local function buildWalls(mason: Masonry.Mason): (Fittings.Gate, Vector3)
	local exit: Fittings.Gate? = nil
	local exitAt = Vector3.zero
	local radius = Castellan.ARENA.RADIUS
	local half = (radius + 5) * math.tan(math.pi / SIDES)
	local inside = radius * math.tan(math.pi / SIDES)
	for index = 0, SIDES - 1 do
		local turn = CFrame.Angles(0, index / SIDES * math.pi * 2, 0)
		local at = mason.at(turn * CFrame.new(0, 0, -radius - 1))
		if index == 0 or index == DOOR then
			local throne = index == 0
			at.archWall({
				name = if throne then "ThroneArch" else "DoorArch",
				look = LOOKS.Wall,
				x0 = -half,
				x1 = half,
				y0 = 0,
				y1 = WALL_HEIGHT,
				z0 = -3.6,
				z1 = 0,
				arch = { half = 6, spring = if throne then 23 else 12, rise = 9 },
				trim = LOOKS.Trim,
				ring = 1.7,
				proud = 0.8,
				stones = 6,
			})
			if throne then
				buildThrone(at)
				-- Keeps the fight on the arena's floor.
				at.box("ThroneStop", LOOKS.Hidden, -6, 6, 0, 32, -0.6, 0.4).CanQuery = false
			end
		elseif index == EXIT then
			exit = buildExit(at, half)
			exitAt = at.base * Vector3.new(0, 3.6, -1)
		else
			at.box("Wall", LOOKS.Wall, -half, half, 0, WALL_HEIGHT, -4, 0)
			at.box("WallFoot", LOOKS.WallDark, -half, half, 0, 3.6, 0, 1)
			at.box("WallFootCap", LOOKS.Trim, -inside, inside, 3.6, 4.3, 0, 1.25)
			if BANNERS[index] then
				at.banner(CFrame.new(0, 33, 0), 8.4, 17)
			elseif WINDOWS[index] then
				Fittings.window(at, CFrame.new(0, 11, 0), 2.7, 23)
			elseif FIRES[index] then
				local coals = at.sconce(CFrame.new(0, 10.5, 0))
				Flames.light(coals, 1.15)
			else
				-- A blind arch.
				at.arch(
					"BlindArch",
					LOOKS.Trim,
					CFrame.new(0, 4.3, 0.2),
					{ half = 4, spring = 16, rise = 7 },
					1.2,
					1.2,
					4
				)
			end
		end
		at.box("Course", LOOKS.Trim, -half, half, 36.4, 37.4, 0, 0.7)
		at.box("Cornice", LOOKS.Trim, -half, half, WALL_HEIGHT - 2, WALL_HEIGHT, 0, 1.7)

		-- A pier where this side meets the next.
		local joint = mason.at(
			CFrame.Angles(0, (index + 0.5) / SIDES * math.pi * 2, 0)
				* CFrame.new(0, 0, -(radius + 1) / math.cos(math.pi / SIDES))
		)
		joint.box("Pier", LOOKS.WallDark, -1.5, 1.5, 0, WALL_HEIGHT, -0.8, 1.7)
		joint.box("PierFoot", LOOKS.Trim, -2, 2, 0, 4.8, -0.8, 2.1)
		joint.box("PierCap", LOOKS.Trim, -2.1, 2.1, WALL_HEIGHT - 3.4, WALL_HEIGHT, -0.8, 2.4)
	end
	return exit :: Fittings.Gate, exitAt
end

-- Where the dome is at `angle` up its curve: how far out, and how high.
local function domeAt(angle: number): (number, number)
	return (Castellan.ARENA.RADIUS + 3.5) * math.cos(angle),
		WALL_HEIGHT + DOME_RISE * math.sin(angle)
end

local function buildDome(mason: Masonry.Mason)
	local tiers = 5
	local ribs = 12
	-- How much of each rib still stands, in tiers: it fell in on one side.
	local standing = { 5, 5, 4, 2, 2, 3, 5, 5, 5, 4, 5, 5 }
	for rib = 1, ribs do
		local turn = CFrame.Angles(0, (rib + 0.5) / ribs * math.pi * 2, 0)
		local between = CFrame.Angles(0, (rib + 1) / ribs * math.pi * 2, 0)
		local whole = math.min(standing[rib], standing[rib % ribs + 1])
		for tier = 1, tiers do
			local r0, y0 = domeAt((tier - 1) / tiers * DOME_TOP)
			local r1, y1 = domeAt(tier / tiers * DOME_TOP)
			-- Along its own y, this piece climbs from the tier's foot to its
			-- top; its +z faces in.
			local climb = y1 - y0
			local inward = r0 - r1
			local length = math.sqrt(climb * climb + inward * inward)
			local frame = CFrame.new(0, (y0 + y1) / 2, -(r0 + r1) / 2)
				* CFrame.Angles(math.atan2(inward, climb), 0, 0)
			if tier <= standing[rib] then
				local snapped = tier == standing[rib] and tier < tiers
				local stands = if snapped then length * 0.62 else length + 0.6
				mason.part(
					"DomeRib",
					LOOKS.Trim,
					Vector3.new(2.6, stands, 3),
					turn * frame * CFrame.new(0, if snapped then (stands - length) / 2 else 0, 0)
				)
			end
			if tier <= whole and tier < tiers then
				-- The panel to the next rib (a little wide, so its edges are
				-- behind the ribs).
				mason.part(
					"DomePanel",
					if (tier + rib) % 2 == 0 then LOOKS.Wall else LOOKS.WallDark,
					Vector3.new(2 * r0 * math.tan(math.pi / ribs), length + 0.3, 1.6),
					between * frame * CFrame.new(0, 0, -1.1)
				)
			elseif tier == whole + 1 and tier < tiers then
				-- Broken edges.
				for piece = -1, 1 do
					local reach = length * (0.15 + fixed(rib, piece) * 0.5)
					mason.rough(
						"DomeBreak",
						if (tier + rib) % 2 == 0 then LOOKS.Wall else LOOKS.WallDark,
						Vector3.new(r0 * 0.19, reach, 2.1),
						between
							* frame
							* CFrame.new(piece * r0 * 0.175, (reach - length) / 2 - 0.6, -1),
						rib * 7 + piece,
						0.1
					)
				end
			end
		end
	end
	-- The ring round the open top, where the ribs still meet.
	local r, y = domeAt(DOME_TOP)
	for rib = 1, ribs do
		if standing[rib] == tiers and standing[rib % ribs + 1] == tiers then
			mason.part(
				"DomeRing",
				LOOKS.Trim,
				Vector3.new(2 * r * math.tan(math.pi / ribs) + 0.6, 3.6, 3),
				CFrame.Angles(0, (rib + 1) / ribs * math.pi * 2, 0) * CFrame.new(0, y, -r)
			)
		end
	end
end

-- Builds the hall with its floor's middle at `center`, in `parent`.
function Arena.build(center: Vector3, parent: Instance?): Arena
	local folder = Instance.new("Folder")
	folder.Name = "ThroneHall"
	folder.Parent = parent or Workspace
	local mason = Masonry.new(folder, CFrame.new(center))
	buildFloor(mason)
	local exit, exitAt = buildWalls(mason)
	buildDome(mason)
	Fittings.moonlight(mason, Vector3.new(0, 56, 0), 56, 15)

	local offsets = Castellan.pillarOffsets()
	local pillars: { [number]: Model } = {}
	local function restore()
		for index, offset in offsets do
			if not pillars[index] then
				pillars[index] = buildPillar(mason, index, offset)
			end
		end
	end
	restore()
	-- His opening finds the floor and the fires by this.
	CollectionService:AddTag(folder, Castellan.OPENING.HALL_TAG)

	local entry = center + Vector3.new(0, 0, Castellan.ARENA.RADIUS + 8)
	return {
		center = center,
		entrance = CFrame.lookAt(entry, center),
		folder = folder,
		exit = exit,
		exitAt = exitAt,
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
