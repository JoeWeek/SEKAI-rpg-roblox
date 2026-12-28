--!strict
-- The Banner Court: a wide court open to the night, hung with the
-- Castellan's banners. The great fire in the middle is lit once it's won.

local Flames = require(script.Parent.Parent.Parent.Lib.Flames)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Fittings = require(script.Parent.Fittings)

local LOOKS = Masonry.LOOKS

export type Court = {
	entrance: CFrame,
	elites: { CFrame },
	fire: Flames.Fire,
	respawn: CFrame, -- beside the great fire
	gate: Fittings.Gate,
	exit: CFrame, -- the middle of the throne hall's floor
}

local LENGTH = 116
local HALF = 56
local CORNER = 22 -- the corners are cut off by this much
local HEIGHT = 48
local MIDDLE = -LENGTH / 2
local HOLE = 28 -- half the width of the open sky
local PASSAGE = 14
-- From the passage's end to the middle of the throne hall (its wall is a
-- little past Castellan.ARENA.RADIUS).
local TO_THRONE = 59

local Court = {}

local function wallPiece(mason: Masonry.Mason, frame: CFrame, half: number)
	local at = mason.at(frame)
	at.box("Wall", LOOKS.Wall, -half, half, -4, HEIGHT, -4, 0)
	at.box("WallFoot", LOOKS.WallDark, -half, half, 0, 4, 0, 1.2)
	at.box("WallFootCap", LOOKS.Trim, -half, half, 4, 4.7, 0, 1.5)
	at.box("Course", LOOKS.Trim, -half, half, 37, 38.2, 0, 0.8)
	at.box("Cornice", LOOKS.Trim, -half, half, HEIGHT - 3, HEIGHT - 1.4, 0, 1.8)
end

local function pier(mason: Masonry.Mason, frame: CFrame)
	local at = mason.at(frame)
	at.box("Pier", LOOKS.WallDark, -3.2, 3.2, 0, HEIGHT, -3.2, 3.2)
	at.box("PierFoot", LOOKS.Trim, -4.1, 4.1, 0, 2.4, -4.1, 4.1)
	at.box("PierBand", LOOKS.Trim, -3.7, 3.7, 35.6, 37, -3.7, 3.7)
	at.box("PierCap", LOOKS.Trim, -4.3, 4.3, HEIGHT - 4.4, HEIGHT - 2, -4.3, 4.3)
end

function Court.build(mason: Masonry.Mason): Court
	mason.box("Floor", LOOKS.Floor, -HALF, HALF, -4, 0, -LENGTH, 0)
	mason.paving(-HALF + 2, HALF - 2, 0, -2, -LENGTH + 2, 8, 8)

	for side = -1, 1, 2 do
		local turn = CFrame.Angles(0, -side * math.rad(90), 0)
		wallPiece(mason, CFrame.new(side * HALF, 0, MIDDLE) * turn, LENGTH / 2 - CORNER)
		for index = -1, 1 do
			mason.banner(CFrame.new(side * HALF, 34, MIDDLE + index * 21) * turn, 9.5, 19)
		end
		for end_ = -1, 1, 2 do
			-- The cut corner, with a window in it.
			local z = MIDDLE - end_ * (LENGTH / 2 - CORNER / 2)
			local corner = CFrame.new(side * (HALF - CORNER / 2), 0, z)
				* CFrame.Angles(0, math.atan2(-side, end_), 0)
			wallPiece(mason, corner, CORNER * 0.72)
			Fittings.window(mason, corner * CFrame.new(0, 10, 0), 3.2, 24)
			pier(mason, CFrame.new(side * HALF, 0, MIDDLE - end_ * (LENGTH / 2 - CORNER)))
			pier(mason, CFrame.new(side * (HALF - CORNER), 0, MIDDLE - end_ * LENGTH / 2))
			-- Banners to each side of the doors.
			mason.banner(
				CFrame.new(side * 21, 34, MIDDLE - end_ * LENGTH / 2)
					* CFrame.Angles(0, if end_ == 1 then 0 else math.pi, 0),
				9.5,
				19
			)
			local coals = mason.brazier(Vector3.new(side * 44, 0, MIDDLE - end_ * 36), 1.6)
			Flames.light(coals, 1.6)
		end
	end

	-- The roof round the open sky, with what's left of its beams.
	local over = HALF + 4
	mason.box("Roof", LOOKS.WallDark, -over, over, HEIGHT, HEIGHT + 4, 0, MIDDLE + HOLE)
	mason.box("Roof", LOOKS.WallDark, -over, over, HEIGHT, HEIGHT + 4, MIDDLE - HOLE, -LENGTH)
	for side = -1, 1, 2 do
		mason.box(
			"Roof",
			LOOKS.WallDark,
			side * HOLE,
			side * over,
			HEIGHT,
			HEIGHT + 4,
			MIDDLE + HOLE,
			MIDDLE - HOLE
		)
		mason.box(
			"RoofEdge",
			LOOKS.Trim,
			side * (HOLE - 1),
			side * (HOLE + 1),
			HEIGHT - 1.4,
			HEIGHT + 4.6,
			MIDDLE + HOLE + 1,
			MIDDLE - HOLE - 1
		)
		mason.box(
			"RoofEdge",
			LOOKS.Trim,
			-HOLE,
			HOLE,
			HEIGHT - 1.4,
			HEIGHT + 4.6,
			MIDDLE + side * (HOLE - 1),
			MIDDLE + side * (HOLE + 1)
		)
	end
	for index, beam in { { -1, 11, 17 }, { 1, -9, 11 }, { -1, -13, 7 }, { 1, 13, 22 } } do
		local side, z, long = beam[1], MIDDLE + beam[2], beam[3]
		local tip = side * (HOLE - long)
		mason.box(
			"RoofBeam",
			LOOKS.Wall,
			side * HOLE,
			tip,
			HEIGHT - 0.6,
			HEIGHT + 2.6,
			z - 1.6,
			z + 1.6
		)
		mason.rough(
			"RoofBeamBreak",
			LOOKS.WallDark,
			Vector3.new(3, 3.2, 3.2),
			CFrame.new(tip, HEIGHT + 1, z),
			index * 9,
			0.7
		)
	end

	-- The great fire, on three round steps.
	Fittings.moonlight(mason, Vector3.new(0, HEIGHT - 3, MIDDLE), HEIGHT - 4, 13)

	for index, step in { { 17, 0.7 }, { 14, 1.4 }, { 11, 2.1 } } do
		mason.drum(
			"FireStep",
			if index == 2 then LOOKS.SlabLight else LOOKS.Trim,
			step[1],
			step[2] + 1,
			Vector3.new(0, -1, MIDDLE)
		)
	end
	mason.drum("GreatBowlFoot", LOOKS.WallDark, 3.6, 1.6, Vector3.new(0, 2.1, MIDDLE))
	mason.drum("GreatBowl", LOOKS.Iron, 5, 2, Vector3.new(0, 3.7, MIDDLE))
	mason.drum("GreatBowlRim", LOOKS.Rust, 5.5, 0.7, Vector3.new(0, 5.4, MIDDLE))
	for index = 0, 7 do
		mason.part(
			"GreatBowlClaw",
			LOOKS.IronThin,
			Vector3.new(0.9, 3.6, 0.9),
			CFrame.new(0, 5.4, MIDDLE)
				* CFrame.Angles(0, index / 8 * math.pi * 2, 0)
				* CFrame.new(0, 0, 5.5)
				* CFrame.Angles(math.rad(14), 0, 0)
		)
	end
	local coals = mason.drum("GreatCoals", LOOKS.Coals, 4.7, 0.6, Vector3.new(0, 5.7, MIDDLE))
	local fire =
		Flames.light(coals, 4.2, { lit = false, range = 60, brightness = 0.9, smoke = true })

	-- Through to the throne hall.
	local passageTop = 26
	local gate = Fittings.doorway(
		mason.at(CFrame.new(0, 0, -LENGTH)),
		{ half = HALF, height = HEIGHT },
		{ half = 13, height = 44 }
	)
	local from = -LENGTH - Fittings.DOOR_DEPTH
	local to = from - PASSAGE
	mason.box("Floor", LOOKS.Floor, -13, 13, -4, 0, from, to - 4)
	mason.paving(-8, 8, 0, from, to, 3, 2)
	mason.box("PassageRoof", LOOKS.WallDark, -13, 13, passageTop, passageTop + 3, from, to)
	for side = -1, 1, 2 do
		mason.box("PassageWall", LOOKS.Wall, side * 9, side * 13, 0, passageTop, from, to)
		mason.box("PassageFoot", LOOKS.Trim, side * 9, side * 8.4, 0, 2, from, to)
	end

	local function at(x: number, z: number): CFrame
		return mason.base * CFrame.new(x, 0.2, z) * CFrame.Angles(0, math.pi, 0)
	end
	return {
		entrance = mason.base * CFrame.new(0, 0, -6),
		elites = { at(-24, MIDDLE - 12), at(24, MIDDLE - 12) },
		fire = fire,
		respawn = mason.base * CFrame.new(0, 0, MIDDLE + 23),
		gate = gate,
		exit = mason.base * CFrame.new(0, 0, to - TO_THRONE),
	}
end

return Court
