--!strict
-- The Hall of Shackles: a tall prison hall. Arcades run down both sides with
-- barred cells behind them and a gallery on top.

local Flames = require(script.Parent.Parent.Parent.Lib.Flames)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Fittings = require(script.Parent.Fittings)

local LOOKS = Masonry.LOOKS

export type Shackles = {
	entrance: CFrame,
	waves: { { CFrame } },
	elite: CFrame,
	gate: Fittings.Gate,
	exit: CFrame,
}

local LENGTH = 140
local NAVE = 28 -- half the width of the open middle
local OUTER = 48 -- to the outer walls
local HEIGHT = 56
local GALLERY = 22
local BAYS = 6
local BAY = 22
local MARGIN = (LENGTH - BAYS * BAY) / 2
local PIER = 5 -- how thick the arcade is

local Shackles = {}

-- One side of the hall. Its frame has +z facing the nave; `along(s)` is the x
-- of a spot `s` studs into the hall.
local function buildSide(hall: Masonry.Mason, side: number)
	local mason = hall.at(CFrame.new(side * NAVE, 0, 0) * CFrame.Angles(0, -side * math.rad(90), 0))
	local function along(s: number): number
		return -side * s
	end
	local function long(
		name: string,
		style: Masonry.Look,
		s0: number,
		s1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number
	): Part
		return mason.box(name, style, along(s0), along(s1), y0, y1, z0, z1)
	end
	local back = -(OUTER - NAVE) -- the aisle's outer wall

	long("Wall", LOOKS.Wall, 0, LENGTH, -4, HEIGHT, back - 4, back)
	long("GalleryFloor", LOOKS.WallDark, 0, LENGTH, GALLERY - 2.4, GALLERY, back, 0)
	long("GalleryEdge", LOOKS.Trim, 0, LENGTH, GALLERY - 1.2, GALLERY + 0.2, 0, 0.8)
	long("Cornice", LOOKS.Trim, 0, LENGTH, HEIGHT - 4, HEIGHT - 2.8, back, back + 1.2)
	long("ArcadeEnd", LOOKS.Wall, 0, MARGIN, 0, GALLERY - 2.4, -PIER, 0)
	long("ArcadeEnd", LOOKS.Wall, LENGTH - MARGIN, LENGTH, 0, GALLERY - 2.4, -PIER, 0)

	for bay = 1, BAYS do
		local from = MARGIN + (bay - 1) * BAY
		local middle = from + BAY / 2
		local a, b = along(from), along(from + BAY)
		mason.archWall({
			name = "Arcade",
			look = LOOKS.Wall,
			x0 = math.min(a, b),
			x1 = math.max(a, b),
			y0 = 0,
			y1 = GALLERY - 2.4,
			z0 = -PIER,
			z1 = 0,
			at = along(middle),
			arch = { half = 7.4, spring = 8.5, rise = 9 },
			trim = LOOKS.Trim,
			ring = 1.7,
			proud = 0.45,
			stones = 5,
		})

		-- The gallery's low wall, broken away here and there.
		local broken = (bay * 3 + (side + 1)) % 5 == 0
		local width = if broken then BAY * 0.52 else BAY - 0.6
		long(
			"Parapet",
			LOOKS.WallDark,
			from + 0.3,
			from + 0.3 + width,
			GALLERY,
			GALLERY + 3,
			-1.6,
			0
		)
		long(
			"ParapetCap",
			LOOKS.Trim,
			from + 0.1,
			from + 0.4 + width,
			GALLERY + 3,
			GALLERY + 3.6,
			-1.9,
			0.3
		)

		-- The cell behind this arch.
		long("CellDark", LOOKS.Void, middle - 5, middle + 5, 0, 11, back, back + 0.15)
		for bar = 0, 6 do
			local s = middle - 4.5 + bar * 1.5
			long("CellBar", LOOKS.IronThin, s - 0.2, s + 0.2, 0, 11, back + 0.5, back + 0.9)
		end
		for _, y in { 3.4, 8.2 } do
			long(
				"CellRail",
				LOOKS.IronThin,
				middle - 5,
				middle + 5,
				y - 0.22,
				y + 0.22,
				back + 0.4,
				back + 1
			)
		end
		for post = -1, 1, 2 do
			long(
				"CellJamb",
				LOOKS.Trim,
				middle + post * 5,
				middle + post * 6.4,
				0,
				11,
				back,
				back + 1.4
			)
		end
		long("CellLintel", LOOKS.Trim, middle - 7, middle + 7, 11, 12.8, back, back + 1.7)

		-- Moonlight over the gallery.
		Fittings.window(mason, CFrame.new(along(middle), GALLERY + 9, back), 2.1, 17)
	end

	-- Piers up the arcade, to carry the vault.
	for pier = 0, BAYS do
		local s = MARGIN + pier * BAY
		long("Pilaster", LOOKS.WallDark, s - 1.7, s + 1.7, 0, 36, 0, 1.8)
		long("PilasterFoot", LOOKS.Trim, s - 2.3, s + 2.3, 0, 2, 0, 2.5)
		long("PilasterBand", LOOKS.Trim, s - 2.1, s + 2.1, GALLERY - 1.4, GALLERY + 0.4, 0, 2.3)
		long("PilasterCap", LOOKS.Trim, s - 2.4, s + 2.4, 36, 37.6, -0.4, 2.7)
		if pier % 2 == 1 then
			local foot = Vector3.new(along(s), 0, 4.6)
			Flames.light(mason.brazier(foot, 1.5), 1.5, { range = 40, brightness = 1 })
		end
	end
end

function Shackles.build(mason: Masonry.Mason): Shackles
	mason.box("Floor", LOOKS.Floor, -OUTER, OUTER, -4, 0, -LENGTH, 0)
	mason.paving(-NAVE + 4, NAVE - 4, 0, -4, -LENGTH + 4, 4, 11)
	-- A dark border and a paler line round the middle.
	for side = -1, 1, 2 do
		mason.box(
			"FloorLine",
			LOOKS.Trim,
			side * (NAVE - 3.5),
			side * (NAVE - 2.6),
			-0.2,
			0.16,
			-LENGTH + 3,
			-3
		)
	end
	mason.box("Ceiling", LOOKS.WallDark, -OUTER - 4, OUTER + 4, HEIGHT, HEIGHT + 3, -LENGTH, 0)
	mason.box("Ridge", LOOKS.Trim, -1.4, 1.4, HEIGHT - 1.6, HEIGHT, -LENGTH, 0)
	for pier = 0, BAYS do
		local z = -(MARGIN + pier * BAY)
		mason.arch(
			"Rib",
			LOOKS.Trim,
			CFrame.new(0, 0, z),
			{ half = NAVE - 1.9, spring = 37.6, rise = HEIGHT - 40.4 },
			2.2,
			3,
			7
		)
	end
	buildSide(mason, -1)
	buildSide(mason, 1)

	-- The shackles the hall is named for.
	for index, at in
		{
			Vector3.new(-9, 27, -48),
			Vector3.new(10, 31, -70),
			Vector3.new(-4, 24, -103),
		}
	do
		mason.chain(Vector3.new(at.X, HEIGHT - 1, at.Z), at, 4.6)
		Fittings.shackle(mason, at, 2.6 + index * 0.25)
	end
	mason.chain(Vector3.new(-NAVE + 1, 30, -37), Vector3.new(NAVE - 1, 41, -81), 5)

	local gate = Fittings.doorway(
		mason.at(CFrame.new(0, 0, -LENGTH)),
		{ half = OUTER, height = HEIGHT },
		{ half = 50, height = 62 }
	)

	local function facingBack(x: number, z: number): CFrame
		return mason.base * CFrame.new(x, 0.2, z) * CFrame.Angles(0, math.pi, 0)
	end
	return {
		entrance = mason.base * CFrame.new(0, 0, -6),
		waves = {
			{ facingBack(-13, -62), facingBack(13, -62), facingBack(0, -78) },
			{ facingBack(-15, -72), facingBack(15, -72), facingBack(0, -92) },
		},
		elite = facingBack(0, -98),
		gate = gate,
		exit = mason.base * CFrame.new(0, 0, -LENGTH - Fittings.DOOR_DEPTH),
	}
end

return Shackles
