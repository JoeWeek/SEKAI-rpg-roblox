--!strict
-- Everything below the belt and behind him: iron tassets and a torn tabard
-- over a body that thins out into mist, and his cape.

local Kit = require(script.Parent.Kit)

local LOOKS = Kit.LOOKS
local at = Kit.at
local v = Vector3.new

-- Joseph's VFX packs: Big/Tornado-01's haze and the soft round glow (the
-- same ones as in Client/Combat/VfxPack).
local HAZE = "rbxassetid://16669505937"
local MOTE = "rbxassetid://4509687978"

local Mist = {}

-- Torn strips of ghost hanging in an oval round his middle.
local function shroud(
	build: Kit.Builder,
	bone: Part,
	center: Vector3,
	radius: Vector2,
	lengths: { number },
	width: number,
	style: Kit.Look
)
	for index, length in lengths do
		local angle = (index - 0.5) / #lengths * math.pi * 2
		local out = v(math.sin(angle), 0, -math.cos(angle))
		local foot = center + v(out.X * radius.X, 0, out.Z * radius.Y)
		local across = out:Cross(Vector3.yAxis)
		build.shard(
			bone,
			"Shroud",
			foot,
			foot + out * 0.1 - v(0, length, -0.12),
			width,
			0.12,
			style,
			if index % 2 == 0 then across else -across
		)
	end
end

local function tassets(build: Kit.Builder, tail: Part)
	for _, x in { -1, 1 } do
		-- Two long plates in front, pointed at the bottom.
		local front = at(x * 0.86, -1.56, -0.76, 8, x * -20, x * 7)
		build.block(tail, "Tasset", v(0.66, 0.9, 0.13), front, LOOKS.IronDark)
		build.spike(
			tail,
			"TassetPoint",
			front * v(0, -0.45, 0),
			front * v(0, -0.82, 0),
			0.66,
			0.13,
			LOOKS.IronDark
		)
		build.block(tail, "TassetTrim", v(0.7, 0.1, 0.18), front * at(0, 0.4, 0), LOOKS.Rust)
		build.block(
			tail,
			"TassetRidge",
			v(0.08, 0.94, 0.19),
			front * at(0, -0.1, 0),
			LOOKS.IronLight
		)
		-- And two over each hip.
		for index = 0, 1 do
			local hip = at(
				x * (1.12 + index * 0.12),
				-1.42 - index * 0.46,
				0.02,
				0,
				0,
				x * (14 + index * 8)
			)
			build.block(
				tail,
				"HipPlate",
				v(0.16, 0.62, 1.16 - index * 0.14),
				hip,
				if index == 0 then LOOKS.Iron else LOOKS.IronDark
			)
			build.block(
				tail,
				"HipPlateTrim",
				v(0.2, 0.09, 1.2 - index * 0.14),
				hip * at(0, -0.3, 0),
				LOOKS.Rust
			)
			build.rivet(tail, hip * v(x * 0.1, 0.12, -0.36), 0.13, LOOKS.Gold)
			build.rivet(tail, hip * v(x * 0.1, 0.12, 0.36), 0.13, LOOKS.Gold)
		end
	end
end

local function tabard(build: Kit.Builder, tail: Part)
	local block = build.block
	local top = at(0, -1.76, -0.94, 4)
	local low = at(0, -2.86, -0.93, -5)
	block(tail, "Tabard", v(1, 1.4, 0.09), top, LOOKS.Cloth)
	block(tail, "TabardLow", v(0.94, 0.9, 0.09), low, LOOKS.Cloth)
	for _, x in { -1, 1 } do
		block(tail, "TabardTrim", v(0.1, 1.4, 0.12), top * at(x * 0.48, 0, 0), LOOKS.Gold)
		block(tail, "TabardTrim", v(0.1, 0.9, 0.12), low * at(x * 0.45, 0, 0), LOOKS.Gold)
	end
	-- His crest: a horned skull.
	block(tail, "Crest", v(0.34, 0.34, 0.1), top * at(0, 0.1, -0.03, 0, 0, 45), LOOKS.Gold)
	block(tail, "CrestJaw", v(0.18, 0.22, 0.1), top * at(0, -0.16, -0.03), LOOKS.Gold)
	for _, x in { -1, 1 } do
		block(
			tail,
			"CrestEye",
			v(0.08, 0.08, 0.1),
			top * at(x * 0.08, 0.09, -0.05),
			LOOKS.ClothDark
		)
		build.bar(
			tail,
			"CrestHorn",
			top * v(x * 0.16, 0.18, -0.03),
			top * v(x * 0.34, 0.26, -0.03),
			0.09,
			0.1,
			LOOKS.Gold
		)
		build.spike(
			tail,
			"CrestHorn",
			top * v(x * 0.32, 0.22, -0.03),
			top * v(x * 0.34, 0.54, -0.03),
			0.12,
			0.1,
			LOOKS.Gold
		)
	end
	-- Its torn end.
	for index, tear in { { -0.31, 0.62, 1 }, { 0, 0.34, -1 }, { 0.31, 0.8, -1 } } do
		build.shard(
			tail,
			"TabardTear",
			low * v(tear[1], -0.44, 0),
			low * v(tear[1], -0.44 - tear[2], 0.03),
			0.32,
			0.09,
			if index == 2 then LOOKS.ClothDark else LOOKS.Cloth,
			Vector3.xAxis * tear[3]
		)
	end
end

-- Folds of cloth down a half of the cape, every other one in shadow.
local function folds(
	build: Kit.Builder,
	bone: Part,
	top: number,
	bottom: number,
	wide: number,
	widen: number
): { Vector3 }
	local ends: { Vector3 } = {}
	local count = 5
	for index = 0, count - 1 do
		local share = (index + 0.5) / count - 0.5
		local out = if index % 2 == 0 then 0.12 else 0.04
		local from = v(share * wide, top, 1.02 + out)
		local to = v(share * (wide + widen), bottom, 1.06 + out)
		build.bar(
			bone,
			"CapeFold",
			from,
			to,
			(wide + widen) / count * (if index % 2 == 0 then 1.02 else 0.8),
			0.1,
			if index % 2 == 0 then LOOKS.Cloth else LOOKS.ClothDark
		)
		table.insert(ends, to)
	end
	return ends
end

local function cape(build: Kit.Builder, upper: Part, lower: Part)
	folds(build, upper, 1.3, -1, 2.3, 0.3)
	-- Held by a gold bar and two brooches.
	build.block(upper, "CapeBar", v(2.5, 0.16, 0.2), at(0, 1.3, 1.08), LOOKS.Gold)
	for _, x in { -1, 1 } do
		build.block(
			upper,
			"Brooch",
			v(0.34, 0.34, 0.22),
			at(x * 1.2, 1.3, 1.08, 0, 0, 45),
			LOOKS.GoldDark
		)
	end
	local ends = folds(build, lower, -0.95, -2.62, 2.6, 0.4)
	local lengths = { 0.9, 0.5, 1.15, 0.36, 0.75 }
	for index, foot in ends do
		local style = if index % 2 == 1 then LOOKS.Cloth else LOOKS.ClothDark
		build.shard(
			lower,
			"CapeTear",
			foot + v(0, 0.02, 0),
			foot - v(0, lengths[index], -0.05),
			0.6,
			0.1,
			style,
			Vector3.xAxis * (if index % 3 == 0 then -1 else 1)
		)
	end
end

local function sequence(points: { { number } }): NumberSequence
	local keypoints: { NumberSequenceKeypoint } = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

-- The haze he trails, and motes of soul rising out of it.
local function haze(bone: Part, rate: number, size: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Haze"
	emitter.Texture = HAZE
	emitter.Color = ColorSequence.new(LOOKS.Ghost.color)
	emitter.LightEmission = 0.3
	emitter.LightInfluence = 0.4
	emitter.Size = sequence({ { 0, size * 0.6 }, { 1, size } })
	emitter.Transparency = sequence({ { 0, 1 }, { 0.25, 0.72 }, { 0.7, 0.82 }, { 1, 1 } })
	emitter.Lifetime = NumberRange.new(1.1, 1.9)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(0.6, 2)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.Parent = bone
end

local function motes(bone: Part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Motes"
	emitter.Texture = MOTE
	emitter.Color = ColorSequence.new(LOOKS.Soul.color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = sequence({ { 0, 0 }, { 0.2, 0.22 }, { 1, 0 } })
	emitter.Lifetime = NumberRange.new(1.4, 2.6)
	emitter.Rate = 7
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.Acceleration = v(0, 2.4, 0)
	emitter.Drag = 0.6
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Parent = bone
end

function Mist.build(build: Kit.Builder, tails: { Part }, upperCape: Part, lowerCape: Part)
	local tail1, tail2, tail3 = tails[1], tails[2], tails[3]
	tassets(build, tail1)
	tabard(build, tail1)
	shroud(
		build,
		tail1,
		v(0, -1.7, 0.05),
		Vector2.new(0.98, 0.6),
		{ 1.5, 1.9, 1.4, 2, 1.6, 1.75, 1.9, 1.45, 2.05, 1.5 },
		0.62,
		LOOKS.GhostThin
	)
	shroud(
		build,
		tail2,
		v(0, -2.9, 0.18),
		Vector2.new(0.72, 0.5),
		{ 1.7, 1.3, 1.9, 1.5, 1.8, 1.35, 1.6 },
		0.56,
		LOOKS.GhostFaint
	)
	shroud(
		build,
		tail3,
		v(0, -4.1, 0.38),
		Vector2.new(0.42, 0.32),
		{ 1.5, 1.15, 1.6, 1.25, 1.4 },
		0.42,
		LOOKS.GhostFaint
	)
	cape(build, upperCape, lowerCape)
	haze(tail2, 6, 4.2)
	haze(tail3, 8, 5)
	motes(tail1)
end

return Mist
