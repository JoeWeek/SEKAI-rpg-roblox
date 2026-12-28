--!strict
-- The Broken Span: a stone bridge over a chasm, with three blades swinging
-- across it and a gap where its middle arch came down.

local Flames = require(script.Parent.Parent.Parent.Lib.Flames)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Fittings = require(script.Parent.Fittings)

local LOOKS = Masonry.LOOKS
local fixed = Masonry.fixed

export type Span = {
	start: CFrame, -- where a fall puts you back
	ghosts: { CFrame },
	blades: { Fittings.Blade },
	hasFallen: (at: Vector3) -> boolean, -- whether that's down in the chasm
	gate: Fittings.Gate,
	exit: CFrame,
}

local HALF = 50
local HEIGHT = 62
local DEEP = -78 -- the chasm's floor
local NEAR = -28 -- the edge you leave
local FAR = -150 -- the edge you reach
local LENGTH = 190
local DECK = 7 -- the bridge's half width
local GAP_FROM, GAP_TO = -86, -92
local PIERS = { -62, -116 }
local HAZE = "rbxassetid://16669505937" -- the Tornado-01 haze from Joseph's packs

-- Where each blade hangs along the bridge, and how it swings (Keep.BLADE).
local BLADES = {
	{ z = -46, period = 3.2, offset = 0 },
	{ z = -76, period = 2.8, offset = 0.35 },
	{ z = -130, period = 2.5, offset = 0.7 },
}
local PIVOT = 40

local Span = {}

-- The chasm's sides: big slabs of rock that lean out more the deeper they
-- are, under the hall's own walls.
local function cliffs(mason: Masonry.Mason)
	for side = -1, 1, 2 do
		for index = 0, 8 do
			local z = NEAR + 6 - index * 16.5
			for tier = 0, 2 do
				local seed = index * 7 + tier * 31 + side * 3
				local height = 30
				local out = HALF + 4 - tier * 4.5 - fixed(seed, 9) * 5
				mason.rough(
					"Cliff",
					if (index + tier) % 3 == 0 then LOOKS.RockDark else LOOKS.Rock,
					Vector3.new(16, height, 19),
					CFrame.new(side * out, -11 - tier * 25, z),
					seed,
					0.16
				)
			end
		end
	end
	for _, edge in { { NEAR, 1 }, { FAR, -1 } } do
		local z, back = edge[1], edge[2]
		for index = 0, 6 do
			for tier = 0, 2 do
				local seed = index * 13 + tier * 17 + z
				mason.rough(
					"Cliff",
					if (index + tier) % 2 == 0 then LOOKS.Rock else LOOKS.RockDark,
					Vector3.new(17, 28, 13),
					CFrame.new(
						-45 + index * 15,
						-18.5 - tier * 24,
						z + back * (8 - tier * 2.5 - fixed(seed, 5) * 2)
					),
					seed,
					0.12
				)
			end
		end
	end
end

local function bridge(mason: Masonry.Mason)
	-- The deck, in two halves.
	for _, half in { { NEAR, GAP_FROM }, { GAP_TO, FAR } } do
		local from, to = half[1], half[2]
		mason.box("Deck", LOOKS.WallDark, -DECK, DECK, -4, 0, from, to)
		mason.paving(-DECK + 0.4, DECK - 0.4, 0, from, to, 3, 9)
		for side = -1, 1, 2 do
			mason.box(
				"DeckEdge",
				LOOKS.Trim,
				side * DECK,
				side * (DECK + 0.9),
				-2.2,
				-0.4,
				from,
				to
			)
		end
	end
	-- Broken stone where the middle fell away.
	for index = 0, 3 do
		for end_ = -1, 1, 2 do
			local x = -DECK + 1.75 + index * 3.5
			local reach = 0.4 + fixed(index, end_ + 20) * 1.7
			local z = if end_ == 1 then GAP_FROM else GAP_TO
			mason.box(
				"DeckBreak",
				if index % 2 == 0 then LOOKS.WallDark else LOOKS.Wall,
				x - 1.7,
				x + 1.7,
				-3.4 + fixed(index, end_) * 1.2,
				-0.05,
				z,
				z - end_ * reach
			)
		end
	end

	-- The two piers it stands on, wider towards the bottom.
	for _, z in PIERS do
		for index, course in
			{ { 0, -4, -9, 1.6 }, { 0, -9, -34, 0 }, { 0, -34, -58, 2 }, { 0, -58, DEEP, 4.4 } }
		do
			local top, bottom, grow = course[2], course[3], course[4]
			mason.box(
				"Pier",
				if index % 2 == 0 then LOOKS.Wall else LOOKS.WallDark,
				-DECK - grow + 0.6,
				DECK + grow - 0.6,
				bottom,
				top,
				z - 5 - grow,
				z + 5 + grow
			)
			mason.box(
				"PierBand",
				LOOKS.Trim,
				-DECK - grow,
				DECK + grow,
				top - 1.2,
				top,
				z - 5.6 - grow,
				z + 5.6 + grow
			)
		end
	end

	-- The arches under it; the middle one lost its crown.
	local turned = CFrame.Angles(0, math.rad(90), 0)
	for _, it in
		{
			{ from = NEAR + 1, to = PIERS[1] + 5, stones = 7, missing = nil },
			{
				from = PIERS[1] - 5,
				to = PIERS[2] + 5,
				stones = 8,
				missing = { [7] = true, [8] = true, [15] = true, [16] = true },
			},
			{ from = PIERS[2] - 5, to = FAR - 1, stones = 7, missing = nil },
		} :: { any }
	do
		local half = math.abs(it.to - it.from) / 2
		mason.arch(
			"BridgeArch",
			LOOKS.Trim,
			CFrame.new(0, -24, (it.from + it.to) / 2) * turned,
			{ half = half, spring = 0, rise = 17.4 },
			2.4,
			DECK * 2 - 1.5,
			it.stones,
			it.missing
		)
	end

	-- Low walls by the piers, where they still stand.
	for index, z in { NEAR - 4, PIERS[1], PIERS[2], FAR + 4 } do
		for side = -1, 1, 2 do
			if index == 2 and side == 1 then
				continue
			end
			mason.box(
				"Curb",
				LOOKS.Wall,
				side * (DECK - 1.3),
				side * (DECK + 0.4),
				0,
				2.4,
				z - 3.4,
				z + 3.4
			)
			mason.box(
				"CurbCap",
				LOOKS.Trim,
				side * (DECK - 1.6),
				side * (DECK + 0.7),
				2.4,
				3,
				z - 3.7,
				z + 3.7
			)
		end
	end
end

-- Pale mist hanging in the chasm, and a little light from under it.
local function mist(mason: Masonry.Mason)
	for index = 0, 2 do
		local source = mason.box(
			"Mist",
			LOOKS.Hidden,
			-HALF + 8,
			HALF - 8,
			-52,
			-50,
			NEAR - index * 41,
			NEAR - (index + 1) * 41
		)
		source.CanCollide = false
		source.CanQuery = false
		local haze = Instance.new("ParticleEmitter")
		haze.Name = "Haze"
		haze.Texture = HAZE
		haze.Color = ColorSequence.new(Color3.fromRGB(120, 140, 165))
		haze.LightInfluence = 0.2
		haze.LightEmission = 0.15
		haze.Size = NumberSequence.new(38)
		haze.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.93),
			NumberSequenceKeypoint.new(0.7, 0.93),
			NumberSequenceKeypoint.new(1, 1),
		})
		haze.Lifetime = NumberRange.new(9, 13)
		haze.Rate = 1.6
		haze.Speed = NumberRange.new(0.6, 1.8)
		haze.SpreadAngle = Vector2.new(60, 60)
		haze.Rotation = NumberRange.new(0, 360)
		haze.RotSpeed = NumberRange.new(-5, 5)
		haze.Shape = Enum.ParticleEmitterShape.Box
		haze.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		haze.Parent = source

		local light = Instance.new("PointLight")
		light.Name = "ChasmLight"
		light.Color = Color3.fromRGB(150, 180, 220)
		light.Brightness = 0.5
		light.Range = 56
		light.Shadows = false
		light.Parent = source
	end
end

function Span.build(mason: Masonry.Mason): Span
	-- The two edges.
	for _, edge in { { 0, NEAR }, { FAR, -LENGTH } } do
		mason.box("Floor", LOOKS.Floor, -HALF, HALF, -5, 0, edge[1], edge[2])
		mason.paving(-HALF + 1, HALF - 1, 0, edge[1], edge[2], 8, 3)
	end
	for _, z in { NEAR, FAR } do
		local out = if z == NEAR then -1 else 1
		mason.box("Lip", LOOKS.Trim, -HALF, -DECK - 1, -1.6, 0.2, z, z + out * 0.9)
		mason.box("Lip", LOOKS.Trim, DECK + 1, HALF, -1.6, 0.2, z, z + out * 0.9)
	end
	mason.box(
		"ChasmFloor",
		LOOKS.RockDark,
		-HALF - 6,
		HALF + 6,
		DEEP - 4,
		DEEP,
		NEAR + 14,
		FAR - 14
	)

	for side = -1, 1, 2 do
		local wall = side * HALF
		mason.box("Wall", LOOKS.Wall, wall, wall + side * 5, -8, HEIGHT, 0, -LENGTH)
		mason.box("WallFoot", LOOKS.WallDark, wall, wall - side * 1.4, -8, 4, 0, -LENGTH)
		mason.box("WallFootCap", LOOKS.Trim, wall, wall - side * 1.7, 4, 4.7, 0, -LENGTH)
		mason.box("Cornice", LOOKS.Trim, wall, wall - side * 1.6, 47, 48.2, 0, -LENGTH)
		local facing = CFrame.Angles(0, -side * math.rad(90), 0)
		for bay = 0, 5 do
			local z = -16 - bay * 32
			mason.box("Buttress", LOOKS.WallDark, wall, wall - side * 3.2, -8, 47, z - 2.6, z + 2.6)
			mason.box("ButtressCap", LOOKS.Trim, wall, wall - side * 3.9, 45, 47, z - 3.3, z + 3.3)
			mason.box("ButtressBand", LOOKS.Trim, wall, wall - side * 3.7, 20, 21, z - 3.1, z + 3.1)
			if bay < 5 then
				Fittings.window(mason, CFrame.new(wall, 14, z - 16) * facing, 3.4, 26)
			end
		end
	end

	-- The roof, fallen in over the bridge's broken middle.
	local hole = { x = 17, from = -58, to = -122 }
	mason.box("Ceiling", LOOKS.WallDark, -HALF - 5, HALF + 5, HEIGHT, HEIGHT + 3, 0, hole.from)
	mason.box("Ceiling", LOOKS.WallDark, -HALF - 5, HALF + 5, HEIGHT, HEIGHT + 3, hole.to, -LENGTH)
	for side = -1, 1, 2 do
		mason.box(
			"Ceiling",
			LOOKS.WallDark,
			side * hole.x,
			side * (HALF + 5),
			HEIGHT,
			HEIGHT + 3,
			hole.from,
			hole.to
		)
		for index = 0, 5 do
			mason.rough(
				"RoofBreak",
				if index % 2 == 0 then LOOKS.Wall else LOOKS.WallDark,
				Vector3.new(6, 4.5, 12),
				CFrame.new(side * (hole.x + 0.5), HEIGHT + 0.6, hole.from - 5 - index * 10.8),
				index * 5 + side,
				0.2
			)
		end
	end

	for _, z in { -70, -110 } do
		Fittings.moonlight(mason, Vector3.new(0, HEIGHT - 4, z), HEIGHT - 4, 10)
	end
	cliffs(mason)
	bridge(mason)
	mist(mason)

	local blades: { Fittings.Blade } = {}
	for _, it in BLADES do
		-- The beam it hangs from, wall to wall.
		mason.box(
			"BladeBeam",
			LOOKS.WallDark,
			-HALF,
			HALF,
			PIVOT + 1.2,
			PIVOT + 5.6,
			it.z - 2.4,
			it.z + 2.4
		)
		mason.box(
			"BladeBeamTrim",
			LOOKS.Trim,
			-HALF,
			HALF,
			PIVOT + 0.6,
			PIVOT + 1.4,
			it.z - 2.8,
			it.z + 2.8
		)
		for side = -1, 1, 2 do
			mason.box(
				"BladeBracket",
				LOOKS.Rust,
				-1.4,
				1.4,
				PIVOT - 1.8,
				PIVOT + 0.7,
				it.z + side * 2.3,
				it.z + side * 1.5
			)
		end
		table.insert(
			blades,
			Fittings.blade(mason, Vector3.new(0, PIVOT, it.z), it.period, it.offset)
		)
	end

	for _, at in { { 11, NEAR + 5 }, { 11, FAR - 5 } } do
		for side = -1, 1, 2 do
			local coals = mason.brazier(Vector3.new(side * at[1], 0, at[2]), 1.6)
			Flames.light(coals, 1.6)
		end
	end
	for side = -1, 1, 2 do
		local coals = mason.brazier(Vector3.new(side * 34, 0, -LENGTH + 9), 1.5)
		Flames.light(coals, 1.5)
	end

	local gate = Fittings.doorway(
		mason.at(CFrame.new(0, 0, -LENGTH)),
		{ half = HALF, height = HEIGHT },
		{ half = 56, height = 48 }
	)
	local function facingBack(x: number, z: number): CFrame
		return mason.base * CFrame.new(x, 0.2, z) * CFrame.Angles(0, math.pi, 0)
	end
	return {
		start = mason.base * CFrame.new(0, 0, -17),
		ghosts = { facingBack(-15, -168), facingBack(15, -168), facingBack(0, -177) },
		blades = blades,
		hasFallen = function(at: Vector3): boolean
			local offset = mason.base:PointToObjectSpace(at)
			return offset.Y < -20 and offset.Z < 0 and offset.Z > -LENGTH
		end,
		gate = gate,
		exit = mason.base * CFrame.new(0, 0, -LENGTH - Fittings.DOOR_DEPTH),
	}
end

return Span
