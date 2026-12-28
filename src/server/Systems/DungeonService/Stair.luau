--!strict
-- The gatehouse stair: three wide flights climbing from the gate to the
-- keep, with a landing after each one.

local Flames = require(script.Parent.Parent.Parent.Lib.Flames)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Fittings = require(script.Parent.Fittings)

local LOOKS = Masonry.LOOKS

export type Stair = {
	start: CFrame, -- where you come in
	backAt: Vector3, -- in the gate behind you, at chest height
	ghosts: { CFrame },
	gate: Fittings.Gate,
	exit: CFrame, -- where the next room starts
}

local HALF = 22 -- the hall's half width
local STEPS = 14 -- the stair's half width
local HEIGHT = 42
local RISE = 12 -- of each flight

type Section = { from: number, landing: number, to: number, y: number }

local SECTIONS: { Section } = {
	{ from = 0, landing = -30, to = -54, y = 0 },
	{ from = -54, landing = -80, to = -104, y = RISE },
	{ from = -104, landing = -130, to = -154, y = RISE * 2 },
	{ from = -154, landing = -186, to = -186, y = RISE * 3 },
}

local Stair = {}

local function section(mason: Masonry.Mason, index: number, it: Section)
	local y, top = it.y, it.y + HEIGHT
	local last = it.to == it.landing
	mason.box("Floor", LOOKS.Floor, -HALF, HALF, y - 4, y, it.from, it.landing)
	mason.paving(-HALF + 0.5, HALF - 0.5, y, it.from, it.landing, 4, 3)
	mason.box("Ceiling", LOOKS.WallDark, -HALF - 4, HALF + 4, top, top + 3, it.from, it.to)
	-- Beams across it.
	local beams = if last then 2 else 4
	for beam = 1, beams do
		local z = it.from + (it.to - it.from) * (beam - 0.5) / beams
		mason.box("Beam", LOOKS.Joint, -HALF, HALF, top - 1.6, top, z - 1, z + 1)
	end

	for side = -1, 1, 2 do
		local wall = side * HALF
		mason.box("Wall", LOOKS.Wall, wall, wall + side * 4, y - 4, top, it.from, it.to)
		-- The foot of the wall, a ledge halfway up and a cornice.
		mason.box(
			"WallFoot",
			LOOKS.WallDark,
			wall,
			wall - side * 0.9,
			y,
			y + 3.2,
			it.from,
			it.landing
		)
		mason.box(
			"WallFootCap",
			LOOKS.Trim,
			wall,
			wall - side * 1.15,
			y + 3.2,
			y + 3.8,
			it.from,
			it.landing
		)
		mason.box("Course", LOOKS.Trim, wall, wall - side * 0.6, y + 27, y + 28, it.from, it.to)
		mason.box(
			"Cornice",
			LOOKS.Trim,
			wall,
			wall - side * 1.4,
			top - 2.6,
			top - 1.6,
			it.from,
			it.to
		)

		-- A banner over the landing.
		local middle = (it.from + it.landing) / 2 - 1.5
		mason.banner(
			CFrame.new(wall, y + 25.5, middle) * CFrame.Angles(0, -side * math.rad(90), 0),
			6.5,
			13.5
		)

		if not last then
			-- Big blocks step up beside the flight.
			local half = (it.landing + it.to) / 2
			local inner = side * STEPS
			for step, block in { { it.landing, half, RISE / 2 }, { half, it.to, RISE } } do
				local high = y + block[3] + 1.6
				mason.box("Flank", LOOKS.WallDark, inner, wall, y - 4, high, block[1], block[2])
				mason.box(
					"FlankCap",
					LOOKS.Trim,
					inner - side * 0.35,
					wall,
					high,
					high + 0.7,
					block[1] + (if step == 1 then 0.35 else 0),
					block[2]
				)
			end
			-- Fires at the foot of the flight.
			local coals =
				mason.brazier(Vector3.new(side * 18, y + RISE / 2 + 2.3, it.landing - 5.5), 1.35)
			Flames.light(coals, 1.4)
		else
			local coals = mason.brazier(Vector3.new(side * 15, y, it.to + 7), 1.5)
			Flames.light(coals, 1.5)
		end
	end
	if not last then
		mason.stairs(-STEPS, STEPS, y, y + RISE, it.landing, it.to)
	end
	if index > 1 then
		-- The arch you walk under as you reach a landing.
		mason.archWall({
			name = "Frame",
			look = LOOKS.Wall,
			x0 = -HALF,
			x1 = HALF,
			y0 = y,
			y1 = top,
			z0 = it.from - 1.6,
			z1 = it.from + 1.6,
			arch = { half = STEPS + 0.5, spring = 12, rise = 15 },
			trim = LOOKS.Trim,
			ring = 2.2,
			proud = 0.7,
			stones = 7,
		})
	end
end

function Stair.build(mason: Masonry.Mason): Stair
	for index, it in SECTIONS do
		section(mason, index, it)
	end

	-- The gate you came in by, shut behind you.
	local door = Fittings.DOOR
	mason.archWall({
		name = "BackWall",
		look = LOOKS.Wall,
		x0 = -HALF,
		x1 = HALF,
		y0 = 0,
		y1 = HEIGHT,
		z0 = 0,
		z1 = 4,
		arch = door,
		trim = LOOKS.Trim,
		ring = 2.4,
		stones = 6,
	})
	mason.box("Night", LOOKS.Void, -9, 9, 0, 22, 4, 5)
	Fittings.gate(mason.at(CFrame.new(0, 0, 1)), door.half + 0.4, door.spring + door.rise)

	local last = SECTIONS[#SECTIONS]
	local gate = Fittings.doorway(
		mason.at(CFrame.new(0, last.y, last.to)),
		{ half = HALF, height = HEIGHT },
		{ half = 48, height = 56 }
	)

	local ghosts: { CFrame } = {}
	for index = 2, #SECTIONS do
		local it = SECTIONS[index]
		-- Facing whoever comes up the stair.
		table.insert(
			ghosts,
			mason.base
				* CFrame.new(0, it.y + 0.2, (it.from + it.landing) / 2 - 4)
				* CFrame.Angles(0, math.pi, 0)
		)
	end
	return {
		start = mason.base * CFrame.new(0, 0, -18),
		backAt = mason.base * Vector3.new(0, 3.6, -0.6),
		ghosts = ghosts,
		gate = gate,
		exit = mason.base * CFrame.new(0, last.y, last.to - Fittings.DOOR_DEPTH),
	}
end

return Stair
