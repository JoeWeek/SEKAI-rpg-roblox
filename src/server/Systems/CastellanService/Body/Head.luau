--!strict
-- His head: a horned skull, soul light behind the eyes and teeth, in an iron
-- helm that's split over the left eye. What's left of a crown sits on it.

local Kit = require(script.Parent.Kit)

local LOOKS = Kit.LOOKS
local at = Kit.at
local v = Vector3.new

local Head = {}

-- A horn out of his temple: where it bends, and how thick it is there.
local HORN: { { at: Vector3, width: number } } = {
	{ at = v(0.66, 2.98, 0.1), width = 0.5 },
	{ at = v(1.2, 3.02, 0.06), width = 0.46 },
	{ at = v(1.68, 3.26, -0.02), width = 0.39 },
	{ at = v(2, 3.7, -0.13), width = 0.31 },
	{ at = v(2.08, 4.2, -0.27), width = 0.22 },
	{ at = v(1.92, 4.68, -0.42), width = 0.13 },
}
local HORN_TIP = v(1.66, 5.02, -0.56)
local BROKEN_AT = 4 -- the left one ends here

local function horn(build: Kit.Builder, head: Part, x: number)
	local flip = v(x, 1, 1)
	local last = if x < 0 then BROKEN_AT else #HORN
	for index = 1, last - 1 do
		local from, to = HORN[index].at * flip, HORN[index + 1].at * flip
		local width = (HORN[index].width + HORN[index + 1].width) / 2
		local along = (to - from).Unit
		-- (Each piece runs on a little, so the bends have no gaps.)
		build.bar(head, "Horn", from, to + along * width * 0.22, width, width, LOOKS.Bone)
		-- A darker ridge at every bend.
		if index > 1 then
			local thick = HORN[index].width * 1.12
			build.bar(
				head,
				"HornRidge",
				from - along * 0.05,
				from + along * 0.07,
				thick,
				thick,
				LOOKS.BoneDark
			)
		end
	end
	-- An iron collar where it leaves the helm.
	build.bar(
		head,
		"HornSocket",
		HORN[1].at * flip,
		(HORN[1].at + v(0.24, 0.02, 0)) * flip,
		0.66,
		0.66,
		LOOKS.Rust
	)
	local stop = HORN[last].at * flip
	if x > 0 then
		build.spike(head, "HornTip", stop, HORN_TIP, 0.16, 0.14, LOOKS.Bone)
		local top = build.bar(
			head,
			"HornRidge",
			stop - v(-0.02, 0.05, 0),
			stop + v(-0.02, 0.05, -0.02),
			0.18,
			0.18,
			LOOKS.BoneDark
		)
		build.kindle(top, HORN_TIP, 1)
	else
		-- Broken off: splinters, and the light inside.
		local core = build.bar(
			head,
			"HornCore",
			stop - v(0, 0.12, 0),
			stop + v(-0.02, 0.1, -0.02),
			0.17,
			0.17,
			LOOKS.Soul
		)
		build.kindle(core, stop, 1.4)
		build.shard(
			head,
			"HornSplinter",
			stop + v(-0.1, -0.05, 0),
			stop + v(-0.14, 0.42, -0.06),
			0.18,
			0.26,
			LOOKS.Bone,
			-Vector3.xAxis
		)
		build.shard(
			head,
			"HornSplinter",
			stop + v(0.08, -0.05, 0),
			stop + v(0.08, 0.2, -0.04),
			0.14,
			0.26,
			LOOKS.BoneDark
		)
	end
end

local function skull(build: Kit.Builder, head: Part, jaw: Part)
	local block, bar = build.block, build.bar
	-- Hollows first, the bone round them stands out in front.
	block(head, "FaceHollow", v(0.92, 0.5, 0.14), at(0, 2.36, -0.53), LOOKS.Hollow)
	block(head, "MouthHollow", v(0.6, 0.34, 0.5), at(0, 1.86, -0.2), LOOKS.Hollow)
	block(head, "MouthLight", v(0.42, 0.16, 0.3), at(0, 1.84, -0.36), LOOKS.Soul)
	for _, x in { -1, 1 } do
		local eye = block(
			head,
			"Eye",
			v(0.27, 0.15, 0.08),
			at(x * 0.27, 2.4, -0.62, 0, 0, x * 14),
			LOOKS.Soul
		)
		build.kindle(eye, v(x * 0.27, 2.46, -0.66), 0.55)
		-- A brow drawn down towards the nose.
		block(head, "Brow", v(0.56, 0.18, 0.3), at(x * 0.31, 2.6, -0.56, 0, 0, x * 15), LOOKS.Bone)
		bar(head, "Cheek", v(x * 0.54, 2.3, -0.4), v(x * 0.26, 2.06, -0.64), 0.17, 0.2, LOOKS.Bone)
		bar(
			head,
			"CheekBack",
			v(x * 0.54, 2.32, -0.42),
			v(x * 0.52, 2, 0.05),
			0.12,
			0.2,
			LOOKS.BoneDark,
			Vector3.xAxis
		)
		build.spike(
			head,
			"Fang",
			v(x * 0.26, 1.95, -0.62),
			v(x * 0.25, 1.62, -0.66),
			0.13,
			0.12,
			LOOKS.Bone
		)
		build.spike(
			jaw,
			"Tusk",
			v(x * 0.16, 1.74, -0.6),
			v(x * 0.17, 1.94, -0.64),
			0.1,
			0.1,
			LOOKS.Bone
		)
		-- The jaw's hinge.
		bar(
			jaw,
			"JawHinge",
			v(x * 0.4, 1.66, -0.1),
			v(x * 0.42, 2, 0.12),
			0.14,
			0.24,
			LOOKS.BoneDark
		)
	end
	block(head, "NoseBridge", v(0.15, 0.32, 0.16), at(0, 2.38, -0.6), LOOKS.Bone)
	block(head, "Muzzle", v(0.62, 0.22, 0.3), at(0, 2, -0.52), LOOKS.Bone)
	build.spike(head, "NoseHollow", v(0, 2.06, -0.67), v(0, 2.28, -0.65), 0.2, 0.06, LOOKS.Hollow)
	for index = -1, 1 do
		block(head, "Tooth", v(0.1, 0.13, 0.1), at(index * 0.13, 1.86, -0.63), LOOKS.Bone)
	end
	block(jaw, "Chin", v(0.42, 0.24, 0.16), at(0, 1.62, -0.6), LOOKS.Bone)
	for _, x in { -0.05, 0.05 } do
		block(jaw, "Tooth", v(0.09, 0.12, 0.09), at(x, 1.8, -0.58), LOOKS.BoneDark)
	end
end

local function helm(build: Kit.Builder, head: Part)
	local block, bar = build.block, build.bar
	local center = CFrame.new(0, 0, 0.04)
	-- A brow band, a domed top, and plates down the back and sides.
	build.ring(
		head,
		"HelmBand",
		center + v(0, 2.8, 0),
		Vector2.new(0.76, 0.78),
		0.24,
		0.16,
		8,
		LOOKS.Rust
	)
	build.ring(
		head,
		"HelmDome",
		center + v(0, 3.02, 0),
		Vector2.new(0.66, 0.68),
		0.4,
		0.14,
		8,
		LOOKS.IronDark,
		{ lean = -26 }
	)
	block(head, "HelmTop", v(1.02, 0.14, 1.04), at(0, 3.2, 0.04), LOOKS.IronDark)
	block(head, "HelmTop", v(0.62, 0.12, 0.7), at(0, 3.3, 0.04), LOOKS.Iron)
	build.ring(
		head,
		"HelmBack",
		center + v(0, 2.32, 0.02),
		Vector2.new(0.7, 0.72),
		0.8,
		0.13,
		8,
		LOOKS.IronDark,
		{ skip = { [1] = true, [2] = true, [8] = true } }
	)
	-- A skirt of plates over his neck.
	build.ring(
		head,
		"NeckGuard",
		center + v(0, 1.86, 0.06),
		Vector2.new(0.76, 0.8),
		0.3,
		0.11,
		8,
		LOOKS.Iron,
		{ lean = -22, skip = { [1] = true, [2] = true, [3] = true, [7] = true, [8] = true } }
	)
	for _, x in { -1, 1 } do
		-- A cheek plate, cut to a point beside the jaw.
		block(
			head,
			"CheekGuard",
			v(0.13, 0.74, 0.5),
			at(x * 0.68, 2.36, -0.36, 0, x * 10, x * -7),
			LOOKS.Iron
		)
		build.wedge(
			head,
			"CheekGuardPoint",
			v(0.13, 0.5, 0.5),
			at(x * 0.62, 1.78, -0.36, 180, x * -10, x * 7),
			LOOKS.Iron
		)
		bar(
			head,
			"CheekGuardTrim",
			v(x * 0.71, 2.7, -0.61),
			v(x * 0.62, 1.98, -0.61),
			0.15,
			0.08,
			LOOKS.Rust
		)
		build.rivet(head, v(x * 0.78, 2.56, -0.3))
		build.rivet(head, v(x * 0.78, 2.14, -0.3))
		build.rivet(head, v(x * 0.34, 2.8, -0.82))
	end
	-- The nose guard, down over the bridge.
	block(head, "NoseGuard", v(0.17, 0.5, 0.1), at(0, 2.58, -0.77), LOOKS.IronDark)
	build.spike(
		head,
		"NoseGuardPoint",
		v(0, 2.34, -0.77),
		v(0, 2.12, -0.75),
		0.17,
		0.1,
		LOOKS.IronDark
	)
	-- The split: from the crown down to his left eye.
	local split = {
		v(-0.42, 3.24, -0.44),
		v(-0.28, 3.06, -0.68),
		v(-0.4, 2.88, -0.83),
		v(-0.28, 2.64, -0.82),
	}
	for index = 1, #split - 1 do
		bar(head, "Split", split[index], split[index + 1], 0.08, 0.1, LOOKS.Soul)
	end
end

-- The crown has eight points; these are what the years left of them.
local CROWN: { number } = { 0.62, 0.42, 0, 0.44, 0.14, 0.4, 0, 0.12 }

local function crown(build: Kit.Builder, head: Part)
	local center = v(0, 3, 0.04)
	build.ring(
		head,
		"Crown",
		CFrame.new(center),
		Vector2.new(0.79, 0.81),
		0.17,
		0.1,
		8,
		LOOKS.Gold,
		-- (The horns come out at 3 and 7.)
		{ skip = { [3] = true, [7] = true } }
	)
	for index, height in CROWN do
		if height == 0 then
			continue
		end
		local angle = (index - 1) / #CROWN * math.pi * 2
		local out = v(math.sin(angle), 0, -math.cos(angle))
		local foot = center + out * 0.8 + v(0, 0.06, 0)
		local across = out:Cross(Vector3.yAxis)
		if height < 0.2 then
			-- Snapped off.
			build.shard(
				head,
				"CrownStump",
				foot,
				foot + out * 0.02 + v(0, height + 0.08, 0),
				0.34,
				0.09,
				LOOKS.GoldDark,
				across
			)
		else
			build.spike(
				head,
				"CrownPoint",
				foot,
				foot + out * height * 0.24 + v(0, height, 0),
				0.4,
				0.09,
				LOOKS.Gold,
				across
			)
		end
	end
	-- The front point holds a dark red stone.
	build.block(head, "CrownStone", v(0.17, 0.17, 0.1), at(0, 3.08, -0.83, 8, 0, 45), LOOKS.Cloth)
end

function Head.build(build: Kit.Builder, head: Part, jaw: Part)
	skull(build, head, jaw)
	helm(build, head)
	crown(build, head)
	horn(build, head, -1)
	horn(build, head, 1)
end

return Head
