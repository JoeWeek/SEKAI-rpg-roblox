--!strict
-- What he fights with: an executioner's cleaver, chipped and split, and the
-- chain he died in, wound round his arm down to a hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HookShape = require(ReplicatedStorage.Shared.Combat.HookShape)
local Kit = require(script.Parent.Kit)
local Torso = require(script.Parent.Torso)

local LOOKS = Kit.LOOKS
local at = Kit.at
local v = Vector3.new

local Weapons = {}

-- The middle of the cleaver's grip. The blade runs forward (-Z) from it with
-- the edge down.
local GRIP = v(1.75, -2, 0)

function Weapons.cleaver(build: Kit.Builder, weapon: Part)
	local block = build.block
	local x, y = GRIP.X, GRIP.Y

	-- The grip: leather straps between iron rings, and a heavy pommel.
	for index = 0, 5 do
		block(
			weapon,
			"Wrap",
			v(0.3, 0.3, 0.2),
			at(x, y, 0.56 - index * 0.3, 0, 0, if index % 2 == 0 then 8 else -8),
			if index % 2 == 0 then LOOKS.LeatherDark else LOOKS.Leather
		)
	end
	block(weapon, "PommelRing", v(0.4, 0.4, 0.12), at(x, y, 0.76, 0, 0, 45), LOOKS.Gold)
	block(weapon, "Pommel", v(0.42, 0.42, 0.26), at(x, y, 0.94), LOOKS.IronDark)
	build.spike(
		weapon,
		"PommelPoint",
		v(x, y, 1.05),
		v(x, y, 1.4),
		0.32,
		0.3,
		LOOKS.Iron,
		Vector3.yAxis
	)

	-- The guard, its claws gripping the blade.
	block(weapon, "Guard", v(0.42, 0.66, 0.26), at(x, y - 0.06, -1.36), LOOKS.Rust)
	block(weapon, "GuardTrim", v(0.48, 0.74, 0.1), at(x, y - 0.06, -1.24), LOOKS.Gold)
	for _, claw in { { 0.24, 0.12 }, { -0.36, -0.2 } } do
		build.spike(
			weapon,
			"GuardClaw",
			v(x, y + claw[1] - 0.06, -1.44),
			v(x, y + claw[2] - 0.06, -2.2),
			0.32,
			0.34,
			LOOKS.Rust,
			Vector3.yAxis
		)
	end

	-- The blade, thick along the back.
	local blade = block(weapon, "Blade", v(0.2, 1.24, 3), at(x, -2.2, -3), LOOKS.Iron)
	block(weapon, "BladeBack", v(0.32, 0.24, 2.9), at(x, -1.6, -2.98), LOOKS.IronDark)
	for index = 0, 3 do
		build.rivet(weapon, v(x, -1.58, -1.95 - index * 0.7), 0.4, LOOKS.Rust)
	end
	-- The front runs out to a chopping corner, with a hooked spike on its back.
	build.shard(
		weapon,
		"BladeFront",
		v(x, -2.2, -4.5),
		v(x, -2.2, -5.3),
		1.24,
		0.2,
		LOOKS.Iron,
		-Vector3.yAxis
	)
	build.shard(
		weapon,
		"BackSpike",
		v(x, -1.55, -4.2),
		v(x, -0.95, -4.62),
		0.5,
		0.2,
		LOOKS.IronLight,
		-Vector3.zAxis
	)
	-- The edge: ground thin and bright, nicked and with one bite out of it.
	block(weapon, "BladeBevel", v(0.22, 0.08, 3.6), at(x, -2.8, -3.35), LOOKS.IronLight)
	for _, piece in
		{
			{ from = -1.55, to = -2.5, drop = 0.42 },
			{ from = -2.54, to = -3.12, drop = 0.39 },
			{ from = -3.3, to = -4.24, drop = 0.42 },
			{ from = -4.27, to = -5.24, drop = 0.44 },
		}
	do
		local middle, length = (piece.from + piece.to) / 2, piece.from - piece.to
		for _, side in { -1, 1 } do
			build.wedge(
				weapon,
				"BladeEdge",
				v(length, piece.drop, 0.1),
				-- (Full height against the blade's middle, thin at the bottom.)
				at(x + side * 0.05, -2.82 - piece.drop / 2, middle, 0, side * -90, 0)
					* CFrame.Angles(0, 0, math.pi),
				LOOKS.Steel
			)
		end
	end
	-- A hole to hang it by, and what age and use did to it.
	build.disc(weapon, "BladeHoleRim", 0.27, 0.24, CFrame.new(x, -2.02, -4.1), LOOKS.Rust)
	build.disc(weapon, "BladeHole", 0.19, 0.26, CFrame.new(x, -2.02, -4.1), LOOKS.Hollow)
	block(weapon, "RustPatch", v(0.215, 0.34, 0.5), at(x, -2.52, -1.98, 12), LOOKS.Rust)
	block(weapon, "RustPatch", v(0.215, 0.2, 0.44), at(x, -1.86, -3.3, -8), LOOKS.Rust)
	block(weapon, "RustPatch", v(0.215, 0.26, 0.3), at(x, -2.6, -4.2, 24), LOOKS.Rust)
	local split = {
		v(x, -2.86, -3),
		v(x, -2.56, -2.86),
		v(x, -2.44, -3.14),
		v(x, -2.16, -3.02),
		v(x, -2.02, -3.3),
	}
	for index = 1, #split - 1 do
		build.bar(
			weapon,
			"BladeCrack",
			split[index],
			split[index + 1],
			0.08,
			0.23,
			LOOKS.Soul,
			Vector3.xAxis
		)
	end

	-- The swing's trail runs between these two.
	build.attach(blade, "TrailTip", v(x, -2.6, -5))
	build.attach(blade, "TrailBase", v(x, -2.6, -2))
	for index = 0, 2 do
		build.kindle(blade, v(x, -2.5, -2.2 - index * 1.2), 1.6)
	end
end

-- The hook hangs straight down from his fist, its point towards the front.
-- The one he throws is the same (Client/Combat/ChainDrawer).
function Weapons.hook(build: Kit.Builder, hook: Part)
	local colors: { [string]: Kit.Look } = {
		Iron = LOOKS.IronDark,
		Edge = LOOKS.IronLight,
		Rust = LOOKS.Rust,
	}
	local hang = CFrame.new(-1.75, -2.25, 0) * CFrame.Angles(math.rad(-90), 0, math.pi)
	for _, piece in HookShape.PIECES do
		if piece.wedge then
			build.wedge(hook, "HookPiece", piece.size, hang * piece.cframe, colors[piece.look])
		else
			build.block(hook, "HookPiece", piece.size, hang * piece.cframe, colors[piece.look])
		end
	end
end

-- The chain round his left forearm, and the end that runs to the hook.
function Weapons.woundChain(build: Kit.Builder, hand: Part)
	local radius = 0.64
	local turns, links = 2, 16
	local function spot(index: number): Vector3
		local share = index / links
		local angle = share * turns * math.pi * 2 + math.pi
		return v(-1.75 + math.cos(angle) * radius, -0.78 - share * 0.84, math.sin(angle) * radius)
	end
	for index = 0, links - 1 do
		local from, to = spot(index), spot(index + 1)
		local out = (from + to) / 2 - v(-1.75, (from.Y + to.Y) / 2, 0)
		Torso.link(
			build,
			hand,
			"WoundChain",
			from,
			to,
			0.33,
			index % 2 == 1,
			out.Unit,
			if index % 2 == 1
				then LOOKS.IronDark
				elseif index % 6 == 2 then LOOKS.Rust
				else LOOKS.Iron
		)
	end
end

return Weapons
