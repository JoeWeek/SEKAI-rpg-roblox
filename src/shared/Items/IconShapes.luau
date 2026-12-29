--!strict
-- Simple 3D looks for items that don't have a model yet, built from a few
-- parts. The Inventory draws them in its slots, and a dropped item lies on
-- the ground as one.
--
-- Each function returns a list of parts around the origin, +Y up, seen
-- from the front (+Z), about 1-2 studs across. An item can swap its look
-- for a real model any time: put a Model with the item's id in
-- ReplicatedStorage > Assets > Items (the repo's assets/Items folder).

-- An Ellipsoid is a ball stretched to its size.
export type PartShape = "Block" | "Ball" | "Cylinder" | "Wedge" | "Ellipsoid"

export type IconPart = {
	size: Vector3,
	offset: CFrame, -- from the centre of the look
	color: Color3,
	material: Enum.Material?, -- default SmoothPlastic
	shape: PartShape?, -- default Block
	transparency: number?,
	reflectance: number?,
}

export type Look = { IconPart }

local IconShapes = {}

local rad = math.rad

local WOOD = Color3.fromRGB(110, 74, 46)
local DARK_WOOD = Color3.fromRGB(72, 48, 30)
local CORK = Color3.fromRGB(150, 110, 70)
local GLASS = Color3.fromRGB(210, 230, 235)
local IRON = Color3.fromRGB(150, 155, 165)
local STONE = Color3.fromRGB(112, 106, 100)
local LEAF = Color3.fromRGB(86, 140, 70)
local LEATHER = Color3.fromRGB(112, 74, 46)

local function part(
	size: Vector3,
	at: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: PartShape?,
	turn: Vector3? -- degrees about X, Y, Z
): IconPart
	local offset = CFrame.new(at)
	if turn then
		offset *= CFrame.Angles(rad(turn.X), rad(turn.Y), rad(turn.Z))
	end
	return { size = size, offset = offset, color = color, material = material, shape = shape }
end

-- A cylinder standing up (Roblox cylinders lie along X).
local function upright(
	length: number,
	width: number,
	at: Vector3,
	color: Color3,
	material: Enum.Material?
): IconPart
	return part(
		Vector3.new(length, width, width),
		at,
		color,
		material,
		"Cylinder",
		Vector3.new(0, 0, 90)
	)
end

-- Ectoplasm: a slumped, see-through blob of ghost with a bright core and a
-- wisp curling off the top.
function IconShapes.ectoplasm(): Look
	local pale = Color3.fromRGB(160, 224, 210)
	local glow = Color3.fromRGB(120, 232, 200)
	local look: Look = {
		part(Vector3.one * 0.5, Vector3.new(0, -0.2, 0), glow, Enum.Material.Neon, "Ball"),
	}
	local blobs: { { size: number, at: Vector3 } } = {
		{ size = 1.05, at = Vector3.new(0, -0.2, 0) },
		{ size = 0.62, at = Vector3.new(-0.46, -0.42, 0.12) },
		{ size = 0.54, at = Vector3.new(0.5, -0.44, 0.06) },
		{ size = 0.46, at = Vector3.new(0.1, -0.48, 0.42) },
		{ size = 0.44, at = Vector3.new(0.12, 0.36, 0) },
		{ size = 0.28, at = Vector3.new(0.3, 0.62, 0) },
		{ size = 0.16, at = Vector3.new(0.24, 0.84, 0) },
	}
	for _, blob in blobs do
		local piece = part(Vector3.one * blob.size, blob.at, pale, nil, "Ball")
		piece.transparency = 0.35
		table.insert(look, piece)
	end
	return look
end

-- Potion bottle: round glass belly, liquid inside, neck and cork.
function IconShapes.flask(liquid: Color3): Look
	local glass =
		part(Vector3.one * 1.05, Vector3.new(0, -0.2, 0), GLASS, Enum.Material.Glass, "Ball")
	glass.transparency = 0.55
	return {
		glass,
		part(
			Vector3.one * 0.86,
			Vector3.new(0, -0.22, 0),
			liquid,
			Enum.Material.SmoothPlastic,
			"Ball"
		),
		upright(0.5, 0.36, Vector3.new(0, 0.48, 0), GLASS, Enum.Material.Glass),
		upright(0.24, 0.3, Vector3.new(0, 0.82, 0), CORK, Enum.Material.Wood),
	}
end

-- A round loaf with scored top.
function IconShapes.loaf(crust: Color3): Look
	local score = crust:Lerp(Color3.new(1, 0.95, 0.85), 0.45)
	return {
		part(
			Vector3.new(1.5, 0.85, 0.85),
			Vector3.zero,
			crust,
			Enum.Material.SmoothPlastic,
			"Cylinder"
		),
		part(
			Vector3.new(0.08, 0.1, 0.6),
			Vector3.new(-0.35, 0.4, 0),
			score,
			nil,
			nil,
			Vector3.new(0, 25, 0)
		),
		part(
			Vector3.new(0.08, 0.1, 0.6),
			Vector3.new(0, 0.42, 0),
			score,
			nil,
			nil,
			Vector3.new(0, 25, 0)
		),
		part(
			Vector3.new(0.08, 0.1, 0.6),
			Vector3.new(0.35, 0.4, 0),
			score,
			nil,
			nil,
			Vector3.new(0, 25, 0)
		),
	}
end

-- A clay mug of tea.
function IconShapes.mug(tea: Color3): Look
	local clay = Color3.fromRGB(150, 104, 74)
	return {
		upright(0.95, 0.9, Vector3.new(0, -0.05, 0), clay, Enum.Material.Slate),
		upright(0.12, 1, Vector3.new(0, 0.4, 0), clay:Lerp(Color3.new(1, 1, 1), 0.15)),
		upright(0.06, 0.8, Vector3.new(0, 0.46, 0), tea, Enum.Material.Glass),
		-- The handle.
		part(Vector3.new(0.34, 0.12, 0.16), Vector3.new(0.56, 0.2, 0), clay, Enum.Material.Slate),
		part(Vector3.new(0.34, 0.12, 0.16), Vector3.new(0.56, -0.25, 0), clay, Enum.Material.Slate),
		part(Vector3.new(0.12, 0.56, 0.16), Vector3.new(0.72, -0.03, 0), clay, Enum.Material.Slate),
	}
end

-- A sprig: two leaves on a stem.
function IconShapes.sprig(color: Color3): Look
	return {
		part(
			Vector3.new(0.08, 1.4, 0.08),
			Vector3.new(0, -0.1, 0),
			color:Lerp(Color3.new(0.2, 0.3, 0.1), 0.5)
		),
		part(
			Vector3.new(0.38, 0.85, 0.06),
			Vector3.new(-0.25, 0.2, 0),
			color,
			nil,
			nil,
			Vector3.new(0, 0, 30)
		),
		part(
			Vector3.new(0.38, 0.85, 0.06),
			Vector3.new(0.25, 0.35, 0),
			color,
			nil,
			nil,
			Vector3.new(0, 0, -30)
		),
		part(Vector3.new(0.3, 0.6, 0.06), Vector3.new(0, 0.75, 0), color),
	}
end

-- Round iron bomb with a lit fuse.
function IconShapes.bomb(): Look
	return {
		part(
			Vector3.one * 1.1,
			Vector3.new(0, -0.15, 0),
			Color3.fromRGB(45, 42, 44),
			Enum.Material.Metal,
			"Ball"
		),
		upright(0.2, 0.3, Vector3.new(0, 0.45, 0), IRON, Enum.Material.Metal),
		part(
			Vector3.new(0.07, 0.35, 0.07),
			Vector3.new(0.08, 0.68, 0),
			CORK,
			nil,
			nil,
			Vector3.new(0, 0, -20)
		),
		part(
			Vector3.one * 0.2,
			Vector3.new(0.15, 0.88, 0),
			Color3.fromRGB(255, 170, 60),
			Enum.Material.Neon,
			"Ball"
		),
	}
end

-- Wooden torch with a flame.
function IconShapes.torch(): Look
	return {
		upright(1.5, 0.2, Vector3.new(0, -0.35, 0), WOOD, Enum.Material.Wood),
		upright(
			0.4,
			0.32,
			Vector3.new(0, 0.5, 0),
			Color3.fromRGB(90, 70, 55),
			Enum.Material.Fabric
		),
		part(
			Vector3.one * 0.42,
			Vector3.new(0, 0.82, 0),
			Color3.fromRGB(255, 120, 40),
			Enum.Material.Neon,
			"Ball"
		),
		part(
			Vector3.one * 0.24,
			Vector3.new(0, 1.02, 0),
			Color3.fromRGB(255, 215, 110),
			Enum.Material.Neon,
			"Ball"
		),
	}
end

-- A single big scale, set on its corner.
function IconShapes.scale(color: Color3): Look
	return {
		part(
			Vector3.new(0.85, 0.85, 0.12),
			Vector3.zero,
			color,
			Enum.Material.Metal,
			nil,
			Vector3.new(0, 0, 45)
		),
		part(
			Vector3.new(0.5, 0.5, 0.14),
			Vector3.new(0, 0, 0.01),
			color:Lerp(Color3.new(1, 1, 1), 0.3),
			Enum.Material.Metal,
			nil,
			Vector3.new(0, 0, 45)
		),
	}
end

-- A rock with chunks of ore poking out.
function IconShapes.ore(color: Color3): Look
	return {
		part(Vector3.one * 1.05, Vector3.zero, STONE, Enum.Material.Slate, "Ball"),
		part(
			Vector3.one * 0.36,
			Vector3.new(-0.32, 0.25, 0.3),
			color,
			Enum.Material.Metal,
			nil,
			Vector3.new(20, 30, 10)
		),
		part(
			Vector3.one * 0.3,
			Vector3.new(0.3, 0.05, 0.38),
			color,
			Enum.Material.Metal,
			nil,
			Vector3.new(40, 10, 30)
		),
		part(
			Vector3.one * 0.26,
			Vector3.new(0.05, 0.42, 0.22),
			color,
			Enum.Material.Metal,
			nil,
			Vector3.new(10, 45, 20)
		),
	}
end

-- A metal ingot.
function IconShapes.bar(color: Color3): Look
	return {
		part(Vector3.new(1.4, 0.36, 0.62), Vector3.zero, color, Enum.Material.Metal),
		part(
			Vector3.new(1.16, 0.12, 0.42),
			Vector3.new(0, 0.22, 0),
			color:Lerp(Color3.new(1, 1, 1), 0.15),
			Enum.Material.Metal
		),
	}
end

-- A tied bundle of wheat.
function IconShapes.wheat(): Look
	local stalk = Color3.fromRGB(214, 180, 96)
	local ear = Color3.fromRGB(226, 196, 110)
	local look: Look = {}
	for index, x in { -0.24, -0.08, 0.08, 0.24 } do
		local lean = (index - 2.5) * 6
		table.insert(
			look,
			part(
				Vector3.new(0.06, 1.3, 0.06),
				Vector3.new(x, -0.2, 0),
				stalk,
				nil,
				nil,
				Vector3.new(0, 0, -lean)
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.14, 0.45, 0.12),
				Vector3.new(x * 1.35, 0.62, 0),
				ear,
				nil,
				nil,
				Vector3.new(0, 0, -lean)
			)
		)
	end
	table.insert(look, part(Vector3.new(0.6, 0.1, 0.16), Vector3.new(0, -0.15, 0.02), LEATHER))
	return look
end

-- A corn cob in its husk.
function IconShapes.corn(): Look
	local husk = Color3.fromRGB(140, 170, 80)
	return {
		upright(1.2, 0.48, Vector3.new(0, 0.05, 0), Color3.fromRGB(240, 200, 70)),
		part(
			Vector3.new(0.3, 1.0, 0.06),
			Vector3.new(-0.2, -0.15, 0.1),
			husk,
			nil,
			nil,
			Vector3.new(0, 0, 18)
		),
		part(
			Vector3.new(0.3, 1.0, 0.06),
			Vector3.new(0.2, -0.15, 0.1),
			husk,
			nil,
			nil,
			Vector3.new(0, 0, -18)
		),
	}
end

-- A cluster of berries on a leaf.
function IconShapes.berries(color: Color3): Look
	return {
		part(
			Vector3.new(0.9, 0.5, 0.06),
			Vector3.new(0.1, 0.35, -0.2),
			LEAF,
			nil,
			nil,
			Vector3.new(0, 0, -20)
		),
		part(Vector3.one * 0.42, Vector3.new(-0.22, -0.05, 0), color, nil, "Ball"),
		part(Vector3.one * 0.42, Vector3.new(0.2, -0.05, 0), color, nil, "Ball"),
		part(Vector3.one * 0.42, Vector3.new(0, 0.25, 0.05), color, nil, "Ball"),
		part(Vector3.one * 0.38, Vector3.new(0, -0.33, 0.05), color, nil, "Ball"),
	}
end

-- An apple with a stem and leaf.
function IconShapes.apple(color: Color3): Look
	return {
		part(Vector3.one * 1.0, Vector3.zero, color, nil, "Ball"),
		part(
			Vector3.new(0.07, 0.3, 0.07),
			Vector3.new(0, 0.55, 0),
			DARK_WOOD,
			nil,
			nil,
			Vector3.new(0, 0, -10)
		),
		part(
			Vector3.new(0.3, 0.14, 0.05),
			Vector3.new(0.18, 0.62, 0),
			LEAF,
			nil,
			nil,
			Vector3.new(0, 0, 20)
		),
	}
end

-- A helmet: dome, brim and nose guard.
function IconShapes.helm(color: Color3, trim: Color3, material: Enum.Material?): Look
	return {
		part(Vector3.one * 1.1, Vector3.new(0, 0.05, 0), color, material, "Ball"),
		upright(0.16, 1.18, Vector3.new(0, -0.08, 0), trim, material),
		part(Vector3.new(0.14, 0.5, 0.08), Vector3.new(0, -0.3, 0.55), trim, material),
	}
end

-- A chest piece: body, shoulders and belt.
function IconShapes.chest(color: Color3, trim: Color3, material: Enum.Material?): Look
	return {
		part(Vector3.new(1.1, 1.05, 0.5), Vector3.zero, color, material),
		part(Vector3.one * 0.46, Vector3.new(-0.62, 0.38, 0), trim, material, "Ball"),
		part(Vector3.one * 0.46, Vector3.new(0.62, 0.38, 0), trim, material, "Ball"),
		part(
			Vector3.new(1.14, 0.16, 0.54),
			Vector3.new(0, -0.32, 0),
			DARK_WOOD,
			Enum.Material.Fabric
		),
		part(
			Vector3.new(0.18, 0.14, 0.04),
			Vector3.new(0, -0.32, 0.28),
			Color3.fromRGB(200, 200, 205),
			Enum.Material.Metal
		),
	}
end

-- Leggings: waistband and two legs.
function IconShapes.legs(color: Color3, trim: Color3, material: Enum.Material?): Look
	return {
		part(Vector3.new(1.0, 0.24, 0.46), Vector3.new(0, 0.55, 0), trim, material),
		part(Vector3.new(0.42, 1.1, 0.42), Vector3.new(-0.25, -0.12, 0), color, material),
		part(Vector3.new(0.42, 1.1, 0.42), Vector3.new(0.25, -0.12, 0), color, material),
	}
end

-- A pair of boots.
function IconShapes.boots(color: Color3, trim: Color3, material: Enum.Material?): Look
	local look: Look = {}
	for _, x in { -0.3, 0.3 } do
		table.insert(
			look,
			part(Vector3.new(0.38, 0.7, 0.38), Vector3.new(x, 0.15, -0.1), color, material)
		)
		table.insert(
			look,
			part(Vector3.new(0.38, 0.26, 0.7), Vector3.new(x, -0.28, 0.06), color, material)
		)
		table.insert(
			look,
			part(Vector3.new(0.42, 0.1, 0.42), Vector3.new(x, 0.48, -0.1), trim, material)
		)
	end
	return look
end

-- The leather set: boiled leather panels sewn with pale thread, straps in a
-- darker hide and copper buckles.
local THREAD = Color3.fromRGB(196, 164, 116)
local BUCKLE = Color3.fromRGB(196, 112, 68)

-- A row of stitches from `from` to `to`, on a panel facing the front.
local function stitches(look: Look, from: Vector3, to: Vector3, count: number)
	local along = to - from
	local tilt = math.deg(math.atan2(along.Y, along.X))
	for index = 1, count do
		table.insert(
			look,
			part(
				Vector3.new(along.Magnitude / count * 0.55, 0.035, 0.03),
				from + along * ((index - 0.5) / count),
				THREAD,
				Enum.Material.Fabric,
				nil,
				Vector3.new(0, 0, tilt)
			)
		)
	end
end

-- A strap's square buckle, facing the front.
local function buckle(look: Look, at: Vector3, size: number)
	for _, x in { -1, 1 } do
		table.insert(
			look,
			part(
				Vector3.new(size * 0.22, size, 0.05),
				at + Vector3.new(x * size * 0.45, 0, 0),
				BUCKLE,
				Enum.Material.Metal
			)
		)
	end
	for _, y in { -1, 1 } do
		table.insert(
			look,
			part(
				Vector3.new(size * 0.9, size * 0.22, 0.05),
				at + Vector3.new(0, y * size * 0.4, 0),
				BUCKLE,
				Enum.Material.Metal
			)
		)
	end
end

-- A cap: a domed crown with a ridge over it, a thick brow band and flaps
-- over the ears.
function IconShapes.leatherCap(color: Color3, trim: Color3): Look
	local leather = Enum.Material.Leather
	local look: Look = {
		part(Vector3.one * 1.12, Vector3.new(0, 0.08, 0), color, leather, "Ball"),
		-- The ridge from brow to nape.
		part(Vector3.new(0.17, 1.2, 1.2), Vector3.new(0, 0.08, 0), trim, leather, "Cylinder"),
		-- The brow band, and the lining under it.
		upright(0.24, 1.2, Vector3.new(0, -0.12, 0), trim, leather),
		upright(0.3, 1.04, Vector3.new(0, -0.36, 0), color:Lerp(Color3.new(0, 0, 0), 0.4), leather),
	}
	for _, side in { -1, 1 } do
		table.insert(
			look,
			part(
				Vector3.new(0.12, 0.62, 0.5),
				Vector3.new(side * 0.55, -0.46, 0.02),
				color,
				leather,
				nil,
				Vector3.new(0, 0, side * 5)
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.14, 0.12, 0.54),
				Vector3.new(side * 0.525, -0.76, 0.02),
				trim,
				leather,
				nil,
				Vector3.new(0, 0, side * 5)
			)
		)
		stitches(
			look,
			Vector3.new(side * 0.12, -0.04, 0.6),
			Vector3.new(side * 0.42, -0.04, 0.45),
			3
		)
	end
	buckle(look, Vector3.new(0, -0.12, 0.61), 0.2)
	return look
end

-- A tunic: two chest panels laced together, shoulder pads in layers, a belt
-- and a split skirt.
function IconShapes.leatherTunic(color: Color3, trim: Color3): Look
	local leather = Enum.Material.Leather
	local shade = color:Lerp(Color3.new(0, 0, 0), 0.18)
	local look: Look = {
		part(Vector3.new(1.02, 0.98, 0.46), Vector3.new(0, 0.12, 0), shade, leather),
	}
	for _, side in { -1, 1 } do
		-- Chest panel, and the skirt below the belt.
		table.insert(
			look,
			part(Vector3.new(0.45, 0.9, 0.1), Vector3.new(side * 0.265, 0.14, 0.23), color, leather)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.5, 0.42, 0.5),
				Vector3.new(side * 0.28, -0.56, 0.01),
				color,
				leather,
				nil,
				Vector3.new(0, 0, side * 6)
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.52, 0.09, 0.53),
				Vector3.new(side * 0.302, -0.76, 0.01),
				trim,
				leather,
				nil,
				Vector3.new(0, 0, side * 6)
			)
		)
		-- Shoulder pads, one over the other.
		table.insert(
			look,
			part(
				Vector3.new(0.4, 0.16, 0.6),
				Vector3.new(side * 0.64, 0.36, 0),
				color,
				leather,
				nil,
				Vector3.new(0, 0, side * -38)
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.46, 0.16, 0.66),
				Vector3.new(side * 0.55, 0.54, 0),
				trim,
				leather,
				nil,
				Vector3.new(0, 0, side * -24)
			)
		)
		-- Collar.
		table.insert(
			look,
			part(
				Vector3.new(0.3, 0.14, 0.4),
				Vector3.new(side * 0.2, 0.66, 0.05),
				trim,
				leather,
				nil,
				Vector3.new(0, 0, side * 14)
			)
		)
		stitches(
			look,
			Vector3.new(side * 0.42, -0.2, 0.29),
			Vector3.new(side * 0.42, 0.48, 0.29),
			6
		)
	end
	-- The lacing, crossed.
	for row = 0, 2 do
		for _, turn in { -32, 32 } do
			table.insert(
				look,
				part(
					Vector3.new(0.27, 0.045, 0.04),
					Vector3.new(0, 0.02 + row * 0.18, 0.3),
					THREAD,
					Enum.Material.Fabric,
					nil,
					Vector3.new(0, 0, turn)
				)
			)
		end
	end
	table.insert(look, part(Vector3.new(1.1, 0.17, 0.58), Vector3.new(0, -0.31, 0), trim, leather))
	buckle(look, Vector3.new(0, -0.31, 0.31), 0.26)
	return look
end

-- Leggings: a belted waist, two legs a little apart, and a patch sewn on
-- each knee.
function IconShapes.leatherLeggings(color: Color3, trim: Color3): Look
	local leather = Enum.Material.Leather
	local look: Look = {
		part(Vector3.new(1.0, 0.34, 0.5), Vector3.new(0, 0.56, 0), color, leather),
		part(Vector3.new(1.06, 0.16, 0.56), Vector3.new(0, 0.7, 0), trim, leather),
	}
	for _, side in { -1, 1 } do
		table.insert(
			look,
			part(
				Vector3.new(0.45, 0.72, 0.46),
				Vector3.new(side * 0.27, 0.1, 0),
				color,
				leather,
				nil,
				Vector3.new(0, 0, side * 3)
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(0.38, 0.6, 0.4),
				Vector3.new(side * 0.305, -0.5, 0),
				color,
				leather,
				nil,
				Vector3.new(0, 0, side * 3)
			)
		)
		table.insert(
			look,
			part(Vector3.new(0.44, 0.12, 0.46), Vector3.new(side * 0.32, -0.78, 0), trim, leather)
		)
		-- The knee patch, with its stitches.
		local knee = Vector3.new(side * 0.29, -0.16, 0.24)
		table.insert(look, part(Vector3.new(0.34, 0.34, 0.08), knee, trim, leather))
		for _, y in { -0.12, 0.12 } do
			stitches(look, knee + Vector3.new(-0.14, y, 0.05), knee + Vector3.new(0.14, y, 0.05), 3)
		end
	end
	buckle(look, Vector3.new(0, 0.7, 0.3), 0.24)
	return look
end

-- A pair of boots: a sole, a rounded toe, a turned-down cuff and a strap
-- over the ankle.
function IconShapes.leatherBoots(color: Color3, trim: Color3): Look
	local leather = Enum.Material.Leather
	local look: Look = {}
	for _, x in { -0.34, 0.34 } do
		local function at(y: number, z: number): Vector3
			return Vector3.new(x, y, z)
		end
		table.insert(look, part(Vector3.new(0.4, 0.74, 0.44), at(0.12, -0.14), color, leather))
		table.insert(look, part(Vector3.new(0.4, 0.28, 0.6), at(-0.3, 0.02), color, leather))
		table.insert(
			look,
			part(
				Vector3.new(0.4, 0.4, 0.4),
				at(-0.3, 0.32),
				color,
				leather,
				"Cylinder" -- the toe
			)
		)
		table.insert(look, part(Vector3.new(0.46, 0.1, 0.96), at(-0.48, 0.09), trim, leather))
		table.insert(look, part(Vector3.new(0.5, 0.24, 0.54), at(0.46, -0.14), trim, leather))
		table.insert(
			look,
			part(
				Vector3.new(0.44, 0.12, 0.5),
				at(-0.04, -0.1),
				trim,
				leather,
				nil,
				Vector3.new(14, 0, 0)
			)
		)
		buckle(look, at(-0.08, 0.17), 0.18)
		stitches(
			look,
			at(0.38, 0.14) - Vector3.new(0.2, 0, 0),
			at(0.38, 0.14) + Vector3.new(0.2, 0, 0),
			4
		)
	end
	return look
end

-- A hide rolled up and tied with a strap, its loose end hanging out.
function IconShapes.leatherRoll(color: Color3, trim: Color3): Look
	local leather = Enum.Material.Leather
	local inside = color:Lerp(Color3.fromRGB(214, 176, 128), 0.55)
	local look: Look = {
		part(Vector3.new(1.35, 0.78, 0.78), Vector3.new(0, 0.06, 0), color, leather, "Cylinder"),
		-- The end of the hide, coming off the roll and lying flat.
		part(
			Vector3.new(1.3, 0.1, 0.8),
			Vector3.new(0, -0.32, 0.42),
			color,
			leather,
			nil,
			Vector3.new(8, 0, 0)
		),
	}
	-- The rings of the roll, seen at both ends.
	for _, side in { -1, 1 } do
		for index, width in { 0.64, 0.46, 0.28 } do
			table.insert(
				look,
				part(
					Vector3.new(0.03, width, width),
					Vector3.new(side * (0.67 + index * 0.012), 0.06, 0),
					if index % 2 == 1 then inside else color,
					leather,
					"Cylinder"
				)
			)
		end
	end
	for _, x in { -0.34, 0.34 } do
		table.insert(
			look,
			part(Vector3.new(0.13, 0.84, 0.84), Vector3.new(x, 0.06, 0), trim, leather, "Cylinder")
		)
	end
	return look
end

-- A round shield facing the front, with a metal boss.
function IconShapes.shield(color: Color3, trim: Color3, material: Enum.Material?): Look
	return {
		part(
			Vector3.new(0.16, 1.5, 1.5),
			Vector3.zero,
			trim,
			Enum.Material.Metal,
			"Cylinder",
			Vector3.new(0, 90, 0)
		),
		part(
			Vector3.new(0.17, 1.32, 1.32),
			Vector3.new(0, 0, 0.015),
			color,
			material,
			"Cylinder",
			Vector3.new(0, 90, 0)
		),
		part(Vector3.one * 0.4, Vector3.new(0, 0, 0.1), trim, Enum.Material.Metal, "Ball"),
	}
end

-- A kite shield facing the front: flat across the top, running to a point,
-- with the castle's tower on it.
function IconShapes.kiteShield(color: Color3, trim: Color3): Look
	local metal = Enum.Material.Metal
	local look: Look = {}
	-- One layer: a block with its lower corners cut to a point.
	local function layer(
		width: number,
		top: number,
		middle: number,
		tip: number,
		thick: number,
		z: number,
		tint: Color3,
		material: Enum.Material
	)
		table.insert(
			look,
			part(
				Vector3.new(width, top - middle, thick),
				Vector3.new(0, (top + middle) / 2, z),
				tint,
				material
			)
		)
		for side = -1, 1, 2 do
			-- A wedge standing on its head, its tall face to the middle.
			table.insert(
				look,
				{
					size = Vector3.new(thick, middle - tip, width / 2),
					offset = CFrame.fromMatrix(
						Vector3.new(side * width / 4, (middle + tip) / 2, z),
						Vector3.new(0, 0, -side),
						Vector3.new(0, -1, 0),
						Vector3.new(-side, 0, 0)
					),
					color = tint,
					material = material,
					shape = "Wedge",
				} :: IconPart
			)
		end
	end
	layer(1.3, 0.86, -0.1, -1.05, 0.12, 0, trim, metal)
	layer(1.1, 0.76, -0.1, -0.86, 0.12, 0.035, color, Enum.Material.Wood)
	-- The tower: walls, three merlons and a gate.
	table.insert(look, part(Vector3.new(0.5, 0.5, 0.05), Vector3.new(0, 0.18, 0.11), trim, metal))
	for x = -1, 1 do
		table.insert(
			look,
			part(Vector3.new(0.13, 0.15, 0.05), Vector3.new(x * 0.185, 0.5, 0.11), trim, metal)
		)
	end
	table.insert(
		look,
		part(
			Vector3.new(0.16, 0.28, 0.06),
			Vector3.new(0, 0.07, 0.115),
			color:Lerp(Color3.new(0, 0, 0), 0.5)
		)
	)
	return look
end

-- A ring: a band of eight short pieces with a gem on top.
function IconShapes.ring(band: Color3, gem: Color3): Look
	local look: Look = {}
	local radius = 0.42
	for step = 0, 7 do
		local angle = step * math.pi / 4
		table.insert(look, {
			size = Vector3.new(0.36, 0.12, 0.14),
			offset = CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius - 0.1, 0)
				* CFrame.Angles(0, 0, angle + math.pi / 2),
			color = band,
			material = Enum.Material.Metal,
		})
	end
	table.insert(
		look,
		part(Vector3.one * 0.34, Vector3.new(0, 0.38, 0), gem, Enum.Material.Glass, "Ball")
	)
	return look
end

-- The Shacklebreaker: a heavy band of dark iron that doesn't meet at the
-- top, edged in gold, with a cold soul-light caught in the break.
function IconShapes.shackleRing(): Look
	local iron = Color3.fromRGB(74, 72, 80)
	local gold = Color3.fromRGB(196, 152, 66)
	local look: Look = {}
	local radius = 0.44
	local pieces = 11
	for step = 0, pieces - 1 do
		-- From one side of the break, down and round to the other.
		local angle = rad(90 + 27 + step * (306 / (pieces - 1)))
		local frame = CFrame.Angles(0, 0, angle)
		table.insert(look, {
			size = Vector3.new(0.17, 0.27, 0.32),
			offset = CFrame.new(0, -0.1, 0) * frame * CFrame.new(radius, 0, 0),
			color = iron,
			material = Enum.Material.Metal,
		})
		for side = -1, 1, 2 do
			table.insert(look, {
				size = Vector3.new(0.06, 0.3, 0.07),
				offset = CFrame.new(0, -0.1, 0)
					* frame
					* CFrame.new(radius + 0.075, 0, side * 0.145),
				color = gold,
				material = Enum.Material.Metal,
			})
		end
	end
	for side = -1, 1, 2 do
		-- The lugs its bolt went through.
		table.insert(
			look,
			part(
				Vector3.new(0.13, 0.32, 0.38),
				Vector3.new(side * 0.21, 0.42, 0),
				iron,
				Enum.Material.Metal,
				nil,
				Vector3.new(0, 0, side * -14)
			)
		)
	end
	table.insert(
		look,
		part(
			Vector3.one * 0.22,
			Vector3.new(0, 0.42, 0),
			Color3.fromRGB(110, 220, 196),
			Enum.Material.Neon,
			"Ball"
		)
	)
	return look
end

-- Three links of a heavy chain, the last one snapped open.
function IconShapes.shackleLink(): Look
	local iron = Color3.fromRGB(92, 90, 98)
	local rust = Color3.fromRGB(112, 74, 56)
	local look: Look = {}
	-- A link: two straight sides and two rounded ends, lying in its frame's
	-- XY plane. `gap`: leave its right side broken.
	local function link(frame: CFrame, color: Color3, gap: boolean)
		local half, turn, thick = 0.24, 0.2, 0.15
		local function add(size: Vector3, at: CFrame)
			table.insert(look, {
				size = size,
				offset = frame * at,
				color = color,
				material = Enum.Material.Metal,
			})
		end
		add(Vector3.new(thick, half * 2 + 0.06, thick), CFrame.new(-turn - 0.02, 0, 0))
		if gap then
			for side = -1, 1, 2 do
				add(
					Vector3.new(thick, half * 0.7, thick),
					CFrame.new(turn + 0.05, side * half * 0.72, 0)
						* CFrame.Angles(0, 0, side * rad(-16))
				)
			end
		else
			add(Vector3.new(thick, half * 2 + 0.06, thick), CFrame.new(turn + 0.02, 0, 0))
		end
		for side = -1, 1, 2 do
			for step = -1, 1 do
				local angle = rad(90 * side + step * 55)
				add(
					Vector3.new(thick, 0.25, thick),
					CFrame.new(0, side * half, 0)
						* CFrame.Angles(0, 0, angle)
						* CFrame.new(turn, 0, 0)
				)
			end
		end
	end
	link(CFrame.new(-0.2, 0.36, 0) * CFrame.Angles(0, rad(24), rad(28)), iron, false)
	link(CFrame.new(0.16, -0.3, 0) * CFrame.Angles(rad(8), rad(80), rad(-8)), rust, false)
	link(CFrame.new(0.42, -0.62, 0.1) * CFrame.Angles(rad(-20), rad(10), rad(64)), iron, true)
	return look
end

-- An amulet: a chain and a pendant with a gem.
function IconShapes.amulet(chain: Color3, gem: Color3): Look
	local look: Look = {}
	for step = -3, 3 do
		local x = step * 0.16
		table.insert(
			look,
			part(
				Vector3.one * 0.12,
				Vector3.new(x, 0.55 - (x * x) * 1.4, 0),
				chain,
				Enum.Material.Metal,
				"Ball"
			)
		)
	end
	table.insert(
		look,
		part(
			Vector3.new(0.6, 0.6, 0.12),
			Vector3.new(0, -0.15, 0),
			chain,
			Enum.Material.Metal,
			nil,
			Vector3.new(0, 0, 45)
		)
	)
	table.insert(
		look,
		part(Vector3.one * 0.36, Vector3.new(0, -0.15, 0.06), gem, Enum.Material.Glass, "Ball")
	)
	return look
end

-- What Elite Ghosts drop (Catalog/Accessories): old grave goods in tarnished
-- metal, each with a soul-light in it.

local TARNISH = Color3.fromRGB(108, 112, 116)
local GRAVE_IRON = Color3.fromRGB(70, 72, 80)
local PALE_SILVER = Color3.fromRGB(186, 196, 200)
local BONE = Color3.fromRGB(214, 206, 184)

-- A smooth band of `pieces` parts, `width` deep (front to back).
local function addBand(look: Look, radius: number, width: number, thick: number, color: Color3)
	local pieces = 14
	for step = 0, pieces - 1 do
		local angle = step * 2 * math.pi / pieces
		table.insert(look, {
			size = Vector3.new(thick, radius * 2 * math.sin(math.pi / pieces) + 0.04, width),
			offset = CFrame.new(0, -0.12, 0)
				* CFrame.Angles(0, 0, angle)
				* CFrame.new(radius, 0, 0),
			color = color,
			material = Enum.Material.Metal,
		})
	end
end

-- The two sides of a chain, from the shoulders down to a ring at (0, 0.2).
local function addChain(look: Look, color: Color3)
	for side = -1, 1, 2 do
		for step = 0, 5 do
			local along = step / 5
			-- Links turn every other way, like a real chain's.
			local wide = if step % 2 == 0 then 0.13 else 0.06
			table.insert(
				look,
				part(
					Vector3.new(wide, 0.17, 0.19 - wide),
					Vector3.new(side * (0.06 + 0.56 * along), 0.3 + 0.62 * along ^ 1.25, 0),
					color,
					Enum.Material.Metal,
					nil,
					Vector3.new(0, 0, side * -(46 - 14 * along))
				)
			)
		end
	end
	table.insert(
		look,
		part(
			Vector3.new(0.1, 0.24, 0.24),
			Vector3.new(0, 0.2, 0),
			color,
			Enum.Material.Metal,
			"Cylinder",
			Vector3.new(0, 90, 0)
		)
	)
end

-- The Restless Band: four bone claws closed round an ember that won't go out.
function IconShapes.clawRing(): Look
	local look: Look = {}
	addBand(look, 0.44, 0.26, 0.13, GRAVE_IRON)
	table.insert(
		look,
		part(Vector3.new(0.4, 0.14, 0.36), Vector3.new(0, 0.36, 0), GRAVE_IRON, Enum.Material.Metal)
	)
	table.insert(
		look,
		part(
			Vector3.one * 0.34,
			Vector3.new(0, 0.55, 0),
			Color3.fromRGB(255, 96, 60),
			Enum.Material.Neon,
			"Ball"
		)
	)
	for side = -1, 1, 2 do
		for depth = -1, 1, 2 do
			local z = depth * 0.12
			-- Each claw: out and up, then curling in over the ember.
			table.insert(
				look,
				part(
					Vector3.new(0.1, 0.3, 0.1),
					Vector3.new(side * 0.22, 0.5, z),
					BONE,
					nil,
					nil,
					Vector3.new(0, 0, side * -14)
				)
			)
			table.insert(
				look,
				part(
					Vector3.new(0.08, 0.22, 0.08),
					Vector3.new(side * 0.18, 0.7, z * 0.8),
					BONE,
					nil,
					nil,
					Vector3.new(0, 0, side * 42)
				)
			)
		end
	end
	return look
end

-- The Mourner's Ring: a pale green stone in a round of silver beads.
function IconShapes.mournerRing(): Look
	local look: Look = {}
	addBand(look, 0.44, 0.17, 0.11, PALE_SILVER)
	local center = Vector3.new(0, 0.5, 0)
	table.insert(
		look,
		part(
			Vector3.new(0.16, 0.5, 0.5),
			center,
			TARNISH,
			Enum.Material.Metal,
			"Cylinder",
			Vector3.new(0, 90, 0)
		)
	)
	table.insert(
		look,
		part(
			Vector3.one * 0.36,
			center + Vector3.new(0, 0, 0.06),
			Color3.fromRGB(96, 208, 128),
			Enum.Material.Neon,
			"Ball"
		)
	)
	for step = 0, 9 do
		local angle = step * math.pi / 5
		local out = Vector3.new(math.cos(angle), math.sin(angle), 0) * 0.27
		table.insert(
			look,
			part(
				Vector3.one * 0.13,
				center + out + Vector3.new(0, 0, 0.05),
				PALE_SILVER,
				Enum.Material.Metal,
				"Ball"
			)
		)
	end
	return look
end

-- The Wisp Ring: two thin bands, and a small blue ghost-flame over them.
function IconShapes.wispRing(): Look
	local look: Look = {}
	local flame = Color3.fromRGB(110, 150, 255)
	for side = -1, 1, 2 do
		local from = #look + 1
		addBand(look, 0.44, 0.07, 0.08, PALE_SILVER)
		for index = from, #look do
			look[index].offset = CFrame.new(0, 0, side * 0.09)
				* CFrame.Angles(0, rad(side * 7), 0)
				* look[index].offset
		end
		-- The prongs the flame sits between.
		table.insert(
			look,
			part(
				Vector3.new(0.07, 0.26, 0.07),
				Vector3.new(side * 0.17, 0.42, 0),
				TARNISH,
				Enum.Material.Metal,
				nil,
				Vector3.new(0, 0, side * -24)
			)
		)
	end
	local puffs: { { size: number, at: Vector3 } } = {
		{ size = 0.34, at = Vector3.new(0, 0.56, 0) },
		{ size = 0.25, at = Vector3.new(0.03, 0.73, 0) },
		{ size = 0.16, at = Vector3.new(0.09, 0.88, 0) },
		{ size = 0.09, at = Vector3.new(0.07, 1, 0) },
	}
	for _, puff in puffs do
		table.insert(
			look,
			part(Vector3.one * puff.size, puff.at, flame, Enum.Material.Neon, "Ball")
		)
	end
	return look
end

-- The Warden's Locket: a small iron shield with a keyhole.
function IconShapes.wardenLocket(): Look
	local look: Look = {}
	addChain(look, TARNISH)
	-- Plates from the shield's flat top down to its point, dark over pale so
	-- the pale one shows as an edge.
	local plates: { { width: number, height: number, y: number } } = {
		{ width = 0.74, height = 0.42, y = -0.14 },
		{ width = 0.6, height = 0.16, y = -0.4 },
		{ width = 0.4, height = 0.14, y = -0.54 },
		{ width = 0.18, height = 0.12, y = -0.66 },
	}
	for _, plate in plates do
		table.insert(
			look,
			part(
				Vector3.new(plate.width + 0.1, plate.height + 0.06, 0.12),
				Vector3.new(0, plate.y, 0),
				PALE_SILVER,
				Enum.Material.Metal
			)
		)
		table.insert(
			look,
			part(
				Vector3.new(plate.width - 0.04, plate.height + 0.02, 0.2),
				Vector3.new(0, plate.y, 0),
				Color3.fromRGB(62, 78, 104),
				Enum.Material.Metal
			)
		)
	end
	local light = Color3.fromRGB(150, 205, 255)
	table.insert(
		look,
		part(
			Vector3.new(0.24, 0.2, 0.2),
			Vector3.new(0, -0.15, 0),
			light,
			Enum.Material.Neon,
			"Cylinder",
			Vector3.new(0, 90, 0)
		)
	)
	table.insert(
		look,
		part(Vector3.new(0.09, 0.26, 0.24), Vector3.new(0, -0.32, 0), light, Enum.Material.Neon)
	)
	return look
end

-- The Hollow Eye: a dark eye in silver lids, its slit always open.
function IconShapes.hollowEye(): Look
	local look: Look = {}
	addChain(look, TARNISH)
	local center = Vector3.new(0, -0.24, 0)
	-- The lids: an arc above and one below, meeting at the corners.
	for side = -1, 1, 2 do
		for step = -3, 3 do
			local x = step * 0.15
			local y = side * (0.33 - x * x * 1.35)
			table.insert(
				look,
				part(
					Vector3.new(0.19, 0.11, 0.18),
					center + Vector3.new(x, y, 0),
					PALE_SILVER,
					Enum.Material.Metal,
					nil,
					Vector3.new(0, 0, -side * math.deg(math.atan(2.7 * x)))
				)
			)
		end
	end
	table.insert(look, part(Vector3.new(0.72, 0.36, 0.08), center, GRAVE_IRON, Enum.Material.Metal))
	table.insert(
		look,
		part(
			Vector3.new(0.18, 0.46, 0.46),
			center,
			Color3.fromRGB(196, 92, 232),
			Enum.Material.Neon,
			"Cylinder",
			Vector3.new(0, 90, 0)
		)
	)
	table.insert(look, part(Vector3.new(0.1, 0.36, 0.24), center, Color3.fromRGB(20, 14, 26)))
	return look
end

-- The Drifter's Charm: three pale feathers on a cord, tipped with light.
function IconShapes.drifterCharm(): Look
	local look: Look = {}
	addChain(look, LEATHER)
	table.insert(
		look,
		part(Vector3.new(0.34, 0.12, 0.16), Vector3.new(0, 0.05, 0), TARNISH, Enum.Material.Metal)
	)
	local vane = Color3.fromRGB(222, 232, 230)
	local tip = Color3.fromRGB(120, 232, 200)
	for index = -1, 1 do
		local long = if index == 0 then 0.8 else 0.6
		local hang = CFrame.new(index * 0.11, 0.02, if index == 0 then 0.05 else -0.03)
			* CFrame.Angles(0, 0, rad(index * 27))
		local function add(size: Vector3, y: number, color: Color3, material: Enum.Material?)
			table.insert(look, {
				size = size,
				offset = hang * CFrame.new(0, y, 0),
				color = color,
				material = material,
			})
		end
		add(Vector3.new(0.04, long, 0.1), -long / 2, TARNISH)
		add(Vector3.new(0.14, 0.14, 0.06), -0.16, vane)
		add(Vector3.new(0.22, long - 0.34, 0.06), -0.2 - (long - 0.34) / 2, vane)
		add(Vector3.new(0.15, 0.12, 0.06), -long + 0.1, vane)
		add(Vector3.new(0.09, 0.12, 0.08), -long, tip, Enum.Material.Neon)
	end
	return look
end

-- A pickaxe: long handle and a curved head.
function IconShapes.pickaxe(head: Color3): Look
	return {
		part(Vector3.new(0.14, 1.9, 0.14), Vector3.new(0, -0.15, 0), WOOD, Enum.Material.Wood),
		part(
			Vector3.new(0.85, 0.2, 0.2),
			Vector3.new(-0.38, 0.72, 0),
			head,
			Enum.Material.Metal,
			nil,
			Vector3.new(0, 0, -15)
		),
		part(
			Vector3.new(0.85, 0.2, 0.2),
			Vector3.new(0.38, 0.72, 0),
			head,
			Enum.Material.Metal,
			nil,
			Vector3.new(0, 0, 15)
		),
		part(Vector3.new(0.26, 0.3, 0.26), Vector3.new(0, 0.78, 0), head, Enum.Material.Metal),
	}
end

-- A sickle: short handle and a hooked blade.
function IconShapes.sickle(blade: Color3): Look
	local look: Look = {
		part(Vector3.new(0.16, 0.8, 0.16), Vector3.new(0, -0.6, 0), WOOD, Enum.Material.Wood),
	}
	local radius = 0.55
	for step = 0, 5 do
		local angle = rad(-20 + step * 38)
		table.insert(look, {
			size = Vector3.new(0.34, 0.12, 0.06),
			offset = CFrame.new(math.cos(angle) * radius - 0.5, math.sin(angle) * radius - 0.05, 0)
				* CFrame.Angles(0, 0, angle + math.pi / 2),
			color = blade,
			material = Enum.Material.Metal,
		})
	end
	return look
end

-- A smith's hammer.
function IconShapes.hammer(head: Color3): Look
	return {
		part(Vector3.new(0.14, 1.6, 0.14), Vector3.new(0, -0.2, 0), WOOD, Enum.Material.Wood),
		part(Vector3.new(0.8, 0.4, 0.4), Vector3.new(0, 0.65, 0), head, Enum.Material.Metal),
		part(
			Vector3.new(0.1, 0.44, 0.44),
			Vector3.new(-0.42, 0.65, 0),
			head:Lerp(Color3.new(0, 0, 0), 0.25),
			Enum.Material.Metal
		),
	}
end

-- A woodcutter's axe: long handle and a wedge head with a bright edge.
function IconShapes.axe(head: Color3): Look
	return {
		part(Vector3.new(0.14, 1.9, 0.14), Vector3.new(0, -0.15, 0), WOOD, Enum.Material.Wood),
		part(Vector3.new(0.5, 0.42, 0.18), Vector3.new(-0.28, 0.6, 0), head, Enum.Material.Metal),
		part(
			Vector3.new(0.08, 0.62, 0.2),
			Vector3.new(-0.55, 0.6, 0),
			head:Lerp(Color3.new(1, 1, 1), 0.35),
			Enum.Material.Metal
		),
		part(Vector3.new(0.22, 0.26, 0.22), Vector3.new(0.05, 0.6, 0), head, Enum.Material.Metal),
	}
end

-- A fishing rod: a long thin pole with a reel and a line.
function IconShapes.rod(): Look
	return {
		part(
			Vector3.new(0.08, 2.2, 0.08),
			Vector3.new(0.1, 0.1, 0),
			WOOD,
			Enum.Material.Wood,
			nil,
			Vector3.new(0, 0, -12)
		),
		part(Vector3.new(0.14, 0.5, 0.14), Vector3.new(0.3, -0.9, 0), LEATHER),
		upright(0.12, 0.3, Vector3.new(0.38, -0.55, 0.12), IRON, Enum.Material.Metal),
		part(Vector3.new(0.02, 1.4, 0.02), Vector3.new(-0.2, 0.4, 0.08), GLASS),
	}
end

-- A fish lying on its side, nose to the left.
function IconShapes.fish(body: Color3, fin: Color3): Look
	return {
		part(Vector3.new(1.4, 0.55, 0.32), Vector3.zero, body, nil, "Ball"),
		part(
			Vector3.new(0.4, 0.5, 0.06),
			Vector3.new(0.78, 0, 0),
			fin,
			nil,
			nil,
			Vector3.new(0, 0, 45)
		),
		part(
			Vector3.new(0.5, 0.18, 0.05),
			Vector3.new(0.05, 0.3, 0),
			fin,
			nil,
			nil,
			Vector3.new(0, 0, -8)
		),
		part(Vector3.one * 0.1, Vector3.new(-0.45, 0.06, 0.16), Color3.new(0.05, 0.05, 0.05)),
	}
end

-- Two cut logs, one on the other.
function IconShapes.logs(): Look
	local bark = Color3.fromRGB(88, 62, 42)
	local cut = Color3.fromRGB(196, 160, 110)
	return {
		part(
			Vector3.new(1.5, 0.5, 0.5),
			Vector3.new(0, -0.2, 0.15),
			bark,
			Enum.Material.Wood,
			"Cylinder",
			Vector3.new(0, 30, 0)
		),
		part(
			Vector3.new(1.5, 0.5, 0.5),
			Vector3.new(0, 0.25, -0.1),
			bark,
			Enum.Material.Wood,
			"Cylinder",
			Vector3.new(0, -20, 0)
		),
		part(
			Vector3.new(0.04, 0.44, 0.44),
			Vector3.new(0.66, -0.2, 0.53),
			cut,
			Enum.Material.Wood,
			"Cylinder",
			Vector3.new(0, 30, 0)
		),
	}
end

-- A lump of coal.
function IconShapes.coal(): Look
	local black = Color3.fromRGB(34, 33, 36)
	return {
		part(
			Vector3.new(0.9, 0.7, 0.8),
			Vector3.zero,
			black,
			Enum.Material.Slate,
			nil,
			Vector3.new(15, 30, 10)
		),
		part(
			Vector3.new(0.55, 0.5, 0.55),
			Vector3.new(0.35, 0.2, 0.1),
			black,
			Enum.Material.Slate,
			nil,
			Vector3.new(40, 10, 30)
		),
		part(
			Vector3.new(0.45, 0.4, 0.4),
			Vector3.new(-0.3, 0.25, 0.15),
			black,
			Enum.Material.Slate,
			nil,
			Vector3.new(10, 45, 20)
		),
	}
end

-- Colours other catalogs reuse.
IconShapes.COLORS = {
	WOOD = WOOD,
	IRON = IRON,
	LEATHER = LEATHER,
	STONE = STONE,
	LEAF = LEAF,
}

return IconShapes
