--!strict
-- His armour from the neck to the belt: a breastplate burst open down the
-- middle, his soul burning behind the ribs, and the castle's keys on his
-- belt.

local Kit = require(script.Parent.Kit)

local LOOKS = Kit.LOOKS
local at = Kit.at
local v = Vector3.new

-- What the glow throws on things near it: pale, or his dark armour turns
-- green.
local GLOW_LIGHT = Color3.fromRGB(222, 240, 234)

local Torso = {}

local function chest(build: Kit.Builder, torso: Part)
	local block, bar = build.block, build.bar

	-- The hole, the soul in it and the ribs across it.
	block(torso, "ChestHollow", v(0.95, 1.75, 0.1), at(0, 0.62, -0.6), LOOKS.Hollow)
	local core =
		block(torso, "SoulCore", v(0.34, 0.34, 0.2), at(0, 0.78, -0.68, 0, 0, 45), LOOKS.Soul)
	build.spike(torso, "SoulFlame", v(0, 0.86, -0.68), v(0, 1.42, -0.68), 0.32, 0.12, LOOKS.Soul)
	build.spike(torso, "SoulFlame", v(0, 0.7, -0.68), v(0, -0.12, -0.68), 0.32, 0.12, LOOKS.Soul)
	local glow = Instance.new("PointLight")
	glow.Color = GLOW_LIGHT
	glow.Brightness = 0.35
	glow.Range = 12
	glow.Shadows = false
	glow.Parent = core
	for _, x in { -1, 1 } do
		for index = 0, 3 do
			local y = 1.14 - index * 0.3
			-- (The lowest left rib is broken off short.)
			local reach = if x < 0 and index == 2 then 0.26 else 0.1
			bar(
				torso,
				"Rib",
				v(x * 0.52, y + 0.12, -0.74),
				v(x * reach, y - 0.05, -0.84),
				0.1,
				0.12,
				LOOKS.Bone
			)
		end

		-- The breastplate, bent back like a ship's bow.
		local turn = x * -16
		block(
			torso,
			"Breastplate",
			v(0.96, 1.24, 0.26),
			at(x * 0.83, 0.75, -0.72, 0, turn, 0),
			LOOKS.IronDark
		)
		block(
			torso,
			"BreastplateTop",
			v(0.84, 0.2, 0.3),
			at(x * 0.86, 1.36, -0.66, -24, turn, x * -5),
			LOOKS.Iron
		)
		block(
			torso,
			"BreastplateTrim",
			v(0.98, 0.1, 0.32),
			at(x * 0.83, 0.16, -0.73, 0, turn, 0),
			LOOKS.Rust
		)
		block(
			torso,
			"BreastplateRidge",
			v(0.07, 1.1, 0.3),
			at(x * 0.95, 0.77, -0.7, 0, turn, x * 6),
			LOOKS.IronLight
		)
		-- Torn metal along the split.
		for _, tear in
			{
				{ y = 1.24, down = 0.36, width = 0.17 },
				{ y = 0.94, down = 0.4, width = 0.24 },
				{ y = 0.58, down = 0.36, width = 0.16 },
			}
		do
			build.shard(
				torso,
				"Tear",
				v(x * 0.42, tear.y, -0.86),
				v(x * (0.44 - tear.width * 0.2), tear.y - tear.down, -0.9),
				tear.width,
				0.12,
				LOOKS.Iron,
				Vector3.xAxis * x
			)
		end
		-- Cracks running out from it, the light coming through.
		for _, crack in
			{
				{ v(0.46, 1.06, -0.93), v(0.7, 1.2, -0.87), v(0.86, 1.1, -0.83) },
				{
					v(0.44, 0.6, -0.95),
					v(0.68, 0.5, -0.88),
					v(0.8, 0.62, -0.85),
					v(1.08, 0.5, -0.77),
				},
			}
		do
			for index = 1, #crack - 1 do
				local flip = v(x, 1, 1)
				bar(
					torso,
					"Crack",
					crack[index] * flip,
					crack[index + 1] * flip,
					0.055,
					0.1,
					LOOKS.Soul
				)
			end
		end
		build.rivet(torso, v(x * 1.18, 1.18, -0.74))
		build.rivet(torso, v(x * 1.18, 0.32, -0.74))
		block(torso, "SidePlate", v(0.16, 1.5, 0.9), at(x * 1.24, 0.5, -0.1), LOOKS.IronDark)
	end

	-- Three plates over the belly, each tucked under the one above.
	for index = 0, 2 do
		local y = -0.08 - index * 0.26
		local wide = 1.36 - index * 0.06
		local style = if index % 2 == 0 then LOOKS.Iron else LOOKS.IronDark
		block(torso, "BellyPlate", v(wide, 0.32, 0.24), at(0, y, -0.76 + index * 0.02, -8), style)
		for _, x in { -1, 1 } do
			block(
				torso,
				"BellyPlate",
				v(0.86, 0.32, 0.24),
				at(x * (wide / 2 + 0.28), y, -0.6 + index * 0.02, -8, x * -38, 0),
				style
			)
		end
	end
	build.spike(torso, "BellyPoint", v(0, 0.06, -0.9), v(0, 0.36, -0.9), 0.5, 0.08, LOOKS.Rust)

	block(torso, "Backplate", v(2.5, 1.9, 0.22), at(0, 0.45, 0.68), LOOKS.IronDark)
end

local function collar(build: Kit.Builder, torso: Part)
	-- A gorget in two steps, and the iron collar he was chained by.
	build.ring(
		torso,
		"Gorget",
		CFrame.new(0, 1.38, 0),
		Vector2.new(1.02, 0.84),
		0.32,
		0.16,
		8,
		LOOKS.IronDark,
		{ lean = -14 }
	)
	build.ring(
		torso,
		"GorgetTrim",
		CFrame.new(0, 1.24, 0),
		Vector2.new(1.1, 0.92),
		0.1,
		0.18,
		8,
		LOOKS.Gold
	)
	build.block(torso, "Shoulders", v(2.3, 0.24, 1.2), at(0, 1.3, 0.04), LOOKS.IronDark)
	build.ring(
		torso,
		"Shackle",
		CFrame.new(0, 1.6, 0.04),
		Vector2.new(0.8, 0.7),
		0.2,
		0.12,
		8,
		LOOKS.Rust,
		{ skip = { [1] = true } }
	)
	-- A few links of its chain still hang down his chest.
	local links =
		{ v(-0.5, 1.5, -0.78), v(-0.6, 1.24, -0.98), v(-0.64, 0.96, -1), v(-0.66, 0.68, -1) }
	for index = 1, #links - 1 do
		Torso.link(
			build,
			torso,
			"CollarChain",
			links[index],
			links[index + 1],
			0.24,
			index % 2 == 0
		)
	end
end

-- One link of chain between two points: a frame of four bars seen from the
-- front, or a single bar seen edge on.
function Torso.link(
	build: Kit.Builder,
	bone: BasePart,
	name: string,
	from: Vector3,
	to: Vector3,
	width: number,
	edgeOn: boolean,
	facing: Vector3?,
	style: Kit.Look?
)
	local thick = width * 0.32
	local iron = style or LOOKS.Iron
	local toward = facing or Vector3.zAxis
	local along = (to - from).Unit
	-- (Links overlap, so the next one goes through this one.)
	local head, foot = from - along * thick, to + along * thick
	if edgeOn then
		build.bar(bone, name, head, foot, thick, width, iron, toward)
		return
	end
	local side = along:Cross(toward).Unit * (width - thick) / 2
	build.bar(bone, name, head + side, foot + side, thick, thick, iron, toward)
	build.bar(bone, name, head - side, foot - side, thick, thick, iron, toward)
	for _, stop in { head + along * thick / 2, foot - along * thick / 2 } do
		build.bar(bone, name, stop - side, stop + side, thick, thick, iron, toward)
	end
end

local function key(build: Kit.Builder, torso: Part, top: Vector3, foot: Vector3, style: Kit.Look)
	local along = (foot - top).Unit
	local across = along:Cross(Vector3.zAxis).Unit
	build.disc(
		torso,
		"KeyBow",
		0.13,
		0.07,
		CFrame.new(top + along * 0.08) * CFrame.Angles(0, math.pi / 2, 0),
		style
	)
	build.bar(torso, "KeyShaft", top + along * 0.16, foot, 0.08, 0.08, style)
	for _, back in { 0.05, 0.17 } do
		local from = foot - along * back
		build.bar(torso, "KeyTooth", from, from + across * 0.17, 0.07, 0.07, style)
	end
end

local function belt(build: Kit.Builder, torso: Part)
	local block = build.block
	build.ring(
		torso,
		"Belt",
		CFrame.new(0, -0.92, 0),
		Vector2.new(1.3, 0.82),
		0.36,
		0.2,
		8,
		LOOKS.Leather
	)
	-- The buckle: a horned plate.
	block(torso, "Buckle", v(0.6, 0.48, 0.12), at(0, -0.92, -0.95), LOOKS.Gold)
	block(torso, "BuckleFace", v(0.4, 0.28, 0.12), at(0, -0.92, -0.98), LOOKS.LeatherDark)
	block(torso, "BuckleStone", v(0.17, 0.17, 0.14), at(0, -0.92, -0.99, 0, 0, 45), LOOKS.Gold)
	for _, x in { -1, 1 } do
		build.spike(
			torso,
			"BuckleHorn",
			v(x * 0.26, -0.8, -0.95),
			v(x * 0.52, -0.5, -0.95),
			0.18,
			0.1,
			LOOKS.Gold
		)
		block(
			torso,
			"BeltStud",
			v(0.14, 0.14, 0.1),
			at(x * 0.78, -0.92, -0.86, 0, x * -30, 45),
			LOOKS.Gold
		)
	end

	-- The keys to every door in the castle.
	local hang = v(-1.02, -1.36, -1)
	build.bar(
		torso,
		"KeyStrap",
		v(-0.98, -0.8, -0.94),
		v(-1.02, -1.12, -1),
		0.16,
		0.08,
		LOOKS.LeatherDark
	)
	build.ring(
		torso,
		"KeyRing",
		CFrame.new(hang) * CFrame.Angles(math.rad(90), 0, math.rad(12)),
		Vector2.new(0.28, 0.28),
		0.07,
		0.07,
		8,
		LOOKS.IronLight
	)
	key(build, torso, hang + v(-0.24, -0.14, -0.02), hang + v(-0.46, -0.86, 0), LOOKS.Rust)
	key(build, torso, hang + v(-0.06, -0.24, -0.05), hang + v(-0.12, -1.06, -0.06), LOOKS.Gold)
	key(build, torso, hang + v(0.16, -0.2, -0.02), hang + v(0.26, -0.84, -0.02), LOOKS.Iron)
end

function Torso.build(build: Kit.Builder, torso: Part)
	chest(build, torso)
	collar(build, torso)
	belt(build, torso)
end

return Torso
