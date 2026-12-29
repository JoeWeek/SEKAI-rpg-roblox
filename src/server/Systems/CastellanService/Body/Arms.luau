--!strict
-- His arms: ghostly under stacked shoulder plates, with iron gauntlets. The
-- shoulders don't match: the left one has a high guard beside his neck, the
-- right one spikes.

local Kit = require(script.Parent.Kit)

local LOOKS = Kit.LOOKS
local at = Kit.at
local v = Vector3.new

local Arms = {}

local function shoulder(build: Kit.Builder, x: number, upper: Part)
	local block = build.block
	-- Three plates, stepping down and out.
	for index = 0, 2 do
		local wide = 1.12 - index * 0.14
		local deep = 1.72 - index * 0.16
		local lean = x * -(16 + index * 14)
		local spot = at(x * (1.78 + index * 0.21), 1.3 - index * 0.3, 0, 0, 0, lean)
		block(
			upper,
			"Pauldron",
			v(wide, 0.18, deep),
			spot,
			if index == 1 then LOOKS.Iron else LOOKS.IronDark
		)
		-- Their front and back turn down.
		for _, z in { -1, 1 } do
			block(
				upper,
				"PauldronSide",
				v(wide, 0.16, 0.36),
				spot * at(0, -0.1, z * (deep / 2 + 0.1), z * 42),
				if index == 1 then LOOKS.IronDark else LOOKS.Iron
			)
		end
		-- (The edge of the plate that hangs lowest.)
		block(
			upper,
			"PauldronTrim",
			v(0.12, 0.22, deep + 0.1),
			spot * at(x * (wide / 2), -0.04, 0),
			LOOKS.Rust
		)
		for _, z in { -0.5, 0.5 } do
			local rivet = spot * v(x * (wide / 2 - 0.16), 0.1, z * (deep - 0.5))
			build.rivet(upper, rivet, 0.13, LOOKS.Gold)
		end
	end
	local top = at(x * 1.7, 1.38, 0, 0, 0, x * -16)
	build.kindle(upper, top * v(x * 0.1, 0.3, 0), 1.5)
	if x < 0 then
		-- The guard: three plates standing up beside his neck.
		for index = -1, 1 do
			block(
				upper,
				"NeckPlate",
				v(0.14, 0.66 - math.abs(index) * 0.14, 0.58),
				top * at(0.34 - math.abs(index) * 0.06, 0.34, index * 0.52, 0, index * -16, -10),
				LOOKS.Iron
			)
		end
		block(upper, "NeckPlateTrim", v(0.2, 0.1, 1.5), top * at(0.36, 0.06, 0), LOOKS.Rust)
	else
		for index = -1, 1 do
			local foot = top * v(0.02 + math.abs(index) * 0.04, 0.05, index * 0.52)
			local tip = top * v(0.24, 0.92 - math.abs(index) * 0.26, index * 0.66)
			build.spike(upper, "ShoulderSpike", foot, tip, 0.34, 0.2, LOOKS.IronLight)
			block(
				upper,
				"SpikeCollar",
				v(0.42, 0.12, 0.34),
				top * at(0.04, 0.12, index * 0.52),
				LOOKS.Rust
			)
		end
	end
	block(upper, "Armlet", v(0.88, 0.16, 0.88), at(x * 1.75, 0.02, 0), LOOKS.Rust)
	-- Torn ends of his sleeve.
	for index, z in { -0.26, 0.02, 0.28 } do
		build.shard(
			upper,
			"Sleeve",
			v(x * 2.16, 0.3, z),
			v(x * 2.24, -0.42 + index * 0.1, z),
			0.3,
			0.1,
			LOOKS.GhostThin,
			Vector3.zAxis * (if index == 2 then -1 else 1)
		)
	end
end

local function gauntlet(build: Kit.Builder, x: number, lower: Part): Part
	local block = build.block
	local center = v(x * 1.75, 0, 0)
	-- A cuff that flares at the elbow, and a point over it.
	build.ring(
		lower,
		"Cuff",
		CFrame.new(center + v(0, -0.72, 0)),
		Vector2.new(0.5, 0.5),
		0.42,
		0.13,
		8,
		LOOKS.Iron,
		{ lean = 14 }
	)
	block(lower, "CuffTrim", v(0.9, 0.12, 0.9), CFrame.new(center + v(0, -0.95, 0)), LOOKS.Rust)
	build.shard(
		lower,
		"ElbowPoint",
		center + v(x * 0.52, -0.72, 0),
		center + v(x * 0.78, -0.06, 0.1),
		0.42,
		0.14,
		LOOKS.IronLight,
		Vector3.zAxis
	)
	block(lower, "Gauntlet", v(0.8, 0.72, 0.8), CFrame.new(center + v(0, -1.32, 0)), LOOKS.IronDark)
	block(
		lower,
		"GauntletRidge",
		v(0.14, 0.62, 0.5),
		CFrame.new(center + v(x * 0.42, -1.32, 0)),
		LOOKS.Iron
	)
	block(lower, "Wrist", v(0.86, 0.12, 0.86), CFrame.new(center + v(0, -1.68, 0)), LOOKS.Rust)

	-- A fist round whatever he holds.
	local hand = block(
		lower,
		"Hand",
		v(0.62, 0.46, 0.76),
		CFrame.new(center + v(0, -1.92, 0)),
		LOOKS.IronDark
	)
	for index = 0, 3 do
		local z = -0.27 + index * 0.18
		block(
			lower,
			"Finger",
			v(0.24, 0.34, 0.15),
			at(x * 2.05, -1.98, z, 0, 0, x * 10),
			LOOKS.Iron
		)
	end
	block(lower, "Fingertips", v(0.42, 0.16, 0.7), at(x * 1.86, -2.2, 0), LOOKS.Iron)
	block(lower, "Thumb", v(0.2, 0.42, 0.22), at(x * 1.44, -2, -0.18, 0, 0, x * -8), LOOKS.Iron)
	return hand
end

-- One arm (x: -1 left, 1 right). Returns the hand.
function Arms.build(build: Kit.Builder, x: number, upper: Part, lower: Part): Part
	shoulder(build, x, upper)
	return gauntlet(build, x, lower)
end

return Arms
