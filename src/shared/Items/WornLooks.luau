--!strict
-- What armour looks like on the body: for each piece, a list of parts and
-- the body part each one hangs from. Built from parts in the same style as
-- the items' icons (IconShapes) and the tools: chunky panels, darker trim,
-- straps and buckles.
--
-- Everything is fitted to the standard body (Shared/AvatarLook), which every
-- player has. Offsets are from the middle of the body part, with the front
-- at -Z, so a left side is -X and a right side +X.
--
-- To give a new item a look, write a function for it here and add it to
-- LOOKS under the item's id. Off-hand items need nothing: they go on the
-- left arm with the look they have in the Inventory.
--
-- What keeps pieces from cutting through each other:
--   * cloth and plates are shells a little bigger than the body part, and
--     what's worn over something is bigger still (legs 1.06 studs wide,
--     boots 1.1, the skirt of a chest piece 1.12)
--   * what crosses a joint hangs from the part that moves: skirts from the
--     legs, shoulder pads from the arms

local IconShapes = require(script.Parent.IconShapes)
local ItemTypes = require(script.Parent.ItemTypes)

-- One part of a worn look. `offset` is from the middle of `on`.
export type WornPart = IconShapes.IconPart & { on: string }
export type WornLook = { WornPart }

local WornLooks = {}

-- Off-hand items hang on the outside of the left forearm, facing out.
local SHIELD_ON = "LeftLowerArm"
local SHIELD_AT = CFrame.new(-0.66, -0.1, 0) * CFrame.Angles(0, math.rad(-90), 0)
local SHIELD_SCALE = 1.3

local LEATHER = Color3.fromRGB(112, 74, 46)
local LEATHER_SHADE = Color3.fromRGB(94, 62, 38)
local LEATHER_TRIM = Color3.fromRGB(78, 52, 34)
local THREAD = Color3.fromRGB(196, 164, 116)
local COPPER = Color3.fromRGB(196, 112, 68)
local IRON = Color3.fromRGB(150, 155, 165)
local IRON_TRIM = Color3.fromRGB(105, 110, 120)
local MAIL = Color3.fromRGB(132, 137, 147)
local BRASS = Color3.fromRGB(176, 140, 76)
local CLOTH = Color3.fromRGB(70, 92, 62)
local CLOTH_LIGHT = Color3.fromRGB(92, 116, 80)
local FEATHER = Color3.fromRGB(224, 214, 190)

local HIDE = Enum.Material.Leather
local METAL = Enum.Material.Metal
local FABRIC = Enum.Material.Fabric
local RINGS = Enum.Material.DiamondPlate

local LEFT, RIGHT = -1, 1
local NAMES: { [number]: string } = { [LEFT] = "Left", [RIGHT] = "Right" }

type Shape = IconShapes.PartShape

local function put(
	look: WornLook,
	on: string,
	size: Vector3,
	at: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Shape?,
	turn: Vector3? -- degrees about X, Y, Z
)
	local offset = CFrame.new(at)
	if turn then
		offset *= CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
	end
	table.insert(look, {
		on = on,
		size = size,
		offset = offset,
		color = color,
		material = material,
		shape = shape,
	})
end

-- A standing cylinder: `size` is its width and height.
local function drum(
	look: WornLook,
	on: string,
	width: number,
	height: number,
	y: number,
	color: Color3,
	material: Enum.Material?
)
	put(
		look,
		on,
		Vector3.new(height, width, width),
		Vector3.new(0, y, 0),
		color,
		material,
		"Cylinder",
		Vector3.new(0, 0, 90)
	)
end

-- A shell around an arm or leg. It only grows outwards: grown inwards, the
-- two legs' shells would cut into each other.
local function sleeve(
	look: WornLook,
	limb: string, -- "UpperArm", "LowerLeg", ...
	side: number,
	size: Vector3,
	y: number,
	color: Color3,
	material: Enum.Material?,
	turn: Vector3?
)
	local at = Vector3.new(side * (size.X / 2 - 0.51), y, 0)
	put(look, NAMES[side] .. limb, size, at, color, material, nil, turn)
end

-- A strap's square buckle, facing the front.
local function buckle(look: WornLook, on: string, at: Vector3, size: number, color: Color3)
	for _, x in { -1, 1 } do
		put(
			look,
			on,
			Vector3.new(size * 0.22, size, 0.06),
			at + Vector3.new(x * size * 0.45, 0, 0),
			color,
			METAL
		)
	end
	for _, y in { -1, 1 } do
		put(
			look,
			on,
			Vector3.new(size * 0.9, size * 0.22, 0.06),
			at + Vector3.new(0, y * size * 0.4, 0),
			color,
			METAL
		)
	end
end

-- A row of stitches on the front.
local function stitches(look: WornLook, on: string, from: Vector3, to: Vector3, count: number)
	local along = to - from
	local tilt = math.deg(math.atan2(along.Y, along.X))
	for index = 1, count do
		put(
			look,
			on,
			Vector3.new(along.Magnitude / count * 0.55, 0.04, 0.03),
			from + along * ((index - 0.5) / count),
			THREAD,
			FABRIC,
			nil,
			Vector3.new(0, 0, tilt)
		)
	end
end

-- What hangs from a helmet over the back of the neck: three panels round the
-- head.
local function neckGuard(
	look: WornLook,
	height: number,
	y: number,
	color: Color3,
	material: Enum.Material
)
	for step = -1, 1 do
		local angle = math.rad(step * 48)
		put(
			look,
			"Head",
			Vector3.new(0.62, height, 0.12),
			Vector3.new(math.sin(angle) * 0.64, y, math.cos(angle) * 0.64),
			color,
			material,
			nil,
			Vector3.new(0, step * 48, 0)
		)
	end
end

-- Helmets --------------------------------------------------------------------

-- The leather cap: a domed crown with a ridge over it, a thick brow band,
-- and flaps over the ears and neck.
local function leatherCap(): WornLook
	local look: WornLook = {}
	put(
		look,
		"Head",
		Vector3.new(1.44, 1.08, 1.44),
		Vector3.new(0, 0.36, 0),
		LEATHER,
		HIDE,
		"Ellipsoid"
	)
	put(
		look,
		"Head",
		Vector3.new(0.2, 1.16, 1.52),
		Vector3.new(0, 0.37, 0),
		LEATHER_TRIM,
		HIDE,
		"Ellipsoid"
	)
	drum(look, "Head", 1.48, 0.2, 0.3, LEATHER_TRIM, HIDE)
	neckGuard(look, 0.56, -0.02, LEATHER, HIDE)
	for _, side in { LEFT, RIGHT } do
		put(
			look,
			"Head",
			Vector3.new(0.14, 0.66, 0.56),
			Vector3.new(side * 0.63, -0.06, -0.04),
			LEATHER,
			HIDE
		)
		put(
			look,
			"Head",
			Vector3.new(0.18, 0.12, 0.6),
			Vector3.new(side * 0.63, -0.38, -0.04),
			LEATHER_TRIM,
			HIDE
		)
	end
	-- Stitches round the front of the band.
	for _, step in { -3, -2, -1, 1, 2, 3 } do
		local angle = math.rad(step * 22)
		put(
			look,
			"Head",
			Vector3.new(0.13, 0.04, 0.03),
			Vector3.new(math.sin(angle) * 0.745, 0.3, -math.cos(angle) * 0.745),
			THREAD,
			FABRIC,
			nil,
			Vector3.new(0, -step * 22, 0)
		)
	end
	buckle(look, "Head", Vector3.new(0, 0.3, -0.76), 0.22, COPPER)
	return look
end

-- The iron helm: a dome held by two crossed bands, a riveted brow, a nose
-- guard, cheek plates and mail over the neck.
local function ironHelm(): WornLook
	local look: WornLook = {}
	put(
		look,
		"Head",
		Vector3.new(1.46, 1.34, 1.46),
		Vector3.new(0, 0.34, 0),
		IRON,
		METAL,
		"Ellipsoid"
	)
	for _, size in { Vector3.new(0.18, 1.42, 1.54), Vector3.new(1.54, 1.42, 0.18) } do
		put(look, "Head", size, Vector3.new(0, 0.34, 0), IRON_TRIM, METAL, "Ellipsoid")
	end
	put(look, "Head", Vector3.one * 0.18, Vector3.new(0, 1.07, 0), IRON_TRIM, METAL, "Ball")
	drum(look, "Head", 1.54, 0.22, 0.3, IRON_TRIM, METAL)
	for _, step in { -3, -2, -1, 1, 2, 3 } do
		local angle = math.rad(step * 26)
		put(
			look,
			"Head",
			Vector3.one * 0.1,
			Vector3.new(math.sin(angle) * 0.765, 0.3, -math.cos(angle) * 0.765),
			IRON,
			METAL,
			"Ball"
		)
	end
	put(look, "Head", Vector3.new(0.17, 0.56, 0.1), Vector3.new(0, 0, -0.75), IRON_TRIM, METAL)
	put(look, "Head", Vector3.new(0.26, 0.12, 0.12), Vector3.new(0, -0.26, -0.75), IRON_TRIM, METAL)
	for _, side in { LEFT, RIGHT } do
		put(
			look,
			"Head",
			Vector3.new(0.12, 0.62, 0.58),
			Vector3.new(side * 0.67, -0.08, -0.14),
			IRON,
			METAL
		)
		put(
			look,
			"Head",
			Vector3.new(0.15, 0.1, 0.62),
			Vector3.new(side * 0.67, -0.4, -0.14),
			IRON_TRIM,
			METAL
		)
	end
	neckGuard(look, 0.84, -0.14, MAIL, RINGS)
	return look
end

-- Chest pieces ---------------------------------------------------------------

-- The skirt below the belt: it hangs from the legs, so it moves with them.
local function skirt(
	look: WornLook,
	height: number,
	color: Color3,
	material: Enum.Material,
	hem: Color3,
	hemMaterial: Enum.Material
)
	for _, side in { LEFT, RIGHT } do
		sleeve(
			look,
			"UpperLeg",
			side,
			Vector3.new(1.12, height, 1.16),
			0.62 - height / 2,
			color,
			material
		)
		sleeve(
			look,
			"UpperLeg",
			side,
			Vector3.new(1.16, 0.1, 1.22),
			0.62 - height,
			hem,
			hemMaterial
		)
	end
end

-- The leather tunic: two chest panels laced together over a darker coat, a
-- belt with a pouch, a split skirt and shoulder pads in two layers.
local function leatherTunic(): WornLook
	local look: WornLook = {}
	local torso = "UpperTorso"
	put(look, torso, Vector3.new(2.08, 1.64, 1.12), Vector3.zero, LEATHER_SHADE, HIDE)
	put(look, torso, Vector3.new(1.72, 1.24, 0.08), Vector3.new(0, 0.1, 0.57), LEATHER, HIDE)
	for _, side in { LEFT, RIGHT } do
		put(
			look,
			torso,
			Vector3.new(0.86, 1.24, 0.1),
			Vector3.new(side * 0.5, 0.1, -0.57),
			LEATHER,
			HIDE
		)
		-- The collar, sloping down to the shoulders.
		put(
			look,
			torso,
			Vector3.new(0.66, 0.16, 1.2),
			Vector3.new(side * 0.5, 0.83, 0),
			LEATHER_TRIM,
			HIDE,
			nil,
			Vector3.new(0, 0, side * -8)
		)
		stitches(
			look,
			torso,
			Vector3.new(side * 0.84, -0.42, -0.625),
			Vector3.new(side * 0.84, 0.62, -0.625),
			5
		)
		sleeve(look, "UpperArm", side, Vector3.new(1.08, 0.74, 1.08), 0.24, LEATHER_SHADE, HIDE)
		sleeve(look, "UpperArm", side, Vector3.new(1.13, 0.11, 1.14), -0.12, LEATHER_TRIM, HIDE)
		-- Shoulder pads: one lying on the shoulder, one hanging over it.
		put(
			look,
			NAMES[side] .. "UpperArm",
			Vector3.new(0.15, 0.5, 1.18),
			Vector3.new(side * 0.6, 0.34, 0),
			LEATHER,
			HIDE,
			nil,
			Vector3.new(0, 0, side * 8)
		)
		put(
			look,
			NAMES[side] .. "UpperArm",
			Vector3.new(1.06, 0.16, 1.26),
			Vector3.new(side * 0.1, 0.63, 0),
			LEATHER_TRIM,
			HIDE,
			nil,
			Vector3.new(0, 0, side * -8)
		)
	end
	-- The lacing, crossed.
	for row = 0, 3 do
		for _, turn in { -32, 32 } do
			put(
				look,
				torso,
				Vector3.new(0.36, 0.05, 0.04),
				Vector3.new(0, -0.24 + row * 0.24, -0.63),
				THREAD,
				FABRIC,
				nil,
				Vector3.new(0, 0, turn)
			)
		end
	end
	local hips = "LowerTorso"
	put(look, hips, Vector3.new(2.1, 0.44, 1.14), Vector3.zero, LEATHER_SHADE, HIDE)
	put(look, hips, Vector3.new(2.16, 0.22, 1.22), Vector3.new(0, 0.1, 0), LEATHER_TRIM, HIDE)
	buckle(look, hips, Vector3.new(0, 0.1, -0.63), 0.3, COPPER)
	put(look, hips, Vector3.new(0.42, 0.36, 0.2), Vector3.new(0.64, -0.06, -0.68), LEATHER, HIDE)
	put(
		look,
		hips,
		Vector3.new(0.46, 0.15, 0.24),
		Vector3.new(0.64, 0.08, -0.68),
		LEATHER_TRIM,
		HIDE
	)
	skirt(look, 0.44, LEATHER, HIDE, LEATHER_TRIM, HIDE)
	return look
end

-- The hauberk: a coat of mail to the thighs with a round breastplate on
-- leather straps, iron shoulders and brass hems.
local function chainmailHauberk(): WornLook
	local look: WornLook = {}
	local torso = "UpperTorso"
	put(look, torso, Vector3.new(2.08, 1.64, 1.12), Vector3.zero, MAIL, RINGS)
	put(look, torso, Vector3.new(1.3, 0.2, 1.2), Vector3.new(0, 0.84, 0), IRON_TRIM, RINGS)
	-- The breastplate, facing the front, and its straps.
	put(
		look,
		torso,
		Vector3.new(0.1, 0.94, 0.94),
		Vector3.new(0, 0.16, -0.61),
		BRASS,
		METAL,
		"Cylinder",
		Vector3.new(0, 90, 0)
	)
	put(
		look,
		torso,
		Vector3.new(0.12, 0.78, 0.78),
		Vector3.new(0, 0.16, -0.63),
		IRON,
		METAL,
		"Cylinder",
		Vector3.new(0, 90, 0)
	)
	put(look, torso, Vector3.one * 0.26, Vector3.new(0, 0.16, -0.68), BRASS, METAL, "Ball")
	for _, side in { LEFT, RIGHT } do
		for _, z in { -0.57, 0.57 } do
			put(
				look,
				torso,
				Vector3.new(0.2, 1.62, 0.07),
				Vector3.new(side * 0.56, 0, z),
				LEATHER_TRIM,
				HIDE
			)
		end
		sleeve(look, "UpperArm", side, Vector3.new(1.08, 0.96, 1.08), 0.12, MAIL, RINGS)
		sleeve(look, "UpperArm", side, Vector3.new(1.12, 0.09, 1.13), -0.35, BRASS, METAL)
		local arm = NAMES[side] .. "UpperArm"
		put(
			look,
			arm,
			Vector3.new(1.26, 0.86, 1.32),
			Vector3.new(side * 0.12, 0.36, 0),
			IRON,
			METAL,
			"Ellipsoid"
		)
		put(
			look,
			arm,
			Vector3.new(0.16, 0.94, 1.4),
			Vector3.new(side * 0.12, 0.36, 0),
			IRON_TRIM,
			METAL,
			"Ellipsoid"
		)
	end
	local hips = "LowerTorso"
	put(look, hips, Vector3.new(2.1, 0.44, 1.14), Vector3.zero, MAIL, RINGS)
	put(look, hips, Vector3.new(2.16, 0.24, 1.22), Vector3.new(0, 0.1, 0), LEATHER_TRIM, HIDE)
	buckle(look, hips, Vector3.new(0, 0.1, -0.63), 0.32, BRASS)
	skirt(look, 0.66, MAIL, RINGS, BRASS, METAL)
	return look
end

-- Leggings -------------------------------------------------------------------

-- The leather leggings: a belted waist, a patch sewn on each knee and
-- turned hems.
local function leatherLeggings(): WornLook
	local look: WornLook = {}
	local hips = "LowerTorso"
	put(look, hips, Vector3.new(2.04, 0.42, 1.05), Vector3.zero, LEATHER, HIDE)
	put(look, hips, Vector3.new(2.08, 0.17, 1.1), Vector3.new(0, 0.12, 0), LEATHER_TRIM, HIDE)
	buckle(look, hips, Vector3.new(0, 0.12, -0.57), 0.24, COPPER)
	for _, side in { LEFT, RIGHT } do
		sleeve(look, "UpperLeg", side, Vector3.new(1.06, 1.23, 1.06), 0, LEATHER, HIDE)
		sleeve(look, "LowerLeg", side, Vector3.new(1.04, 0.92, 1.04), 0.15, LEATHER, HIDE)
		sleeve(look, "LowerLeg", side, Vector3.new(1.08, 0.13, 1.09), -0.3, LEATHER_TRIM, HIDE)
		local thigh = NAMES[side] .. "UpperLeg"
		put(
			look,
			thigh,
			Vector3.new(0.7, 0.52, 0.08),
			Vector3.new(side * 0.02, -0.3, -0.55),
			LEATHER_TRIM,
			HIDE
		)
		for _, y in { -0.48, -0.12 } do
			stitches(
				look,
				thigh,
				Vector3.new(side * 0.02 - 0.29, y, -0.595),
				Vector3.new(side * 0.02 + 0.29, y, -0.595),
				3
			)
		end
	end
	return look
end

-- Boots ----------------------------------------------------------------------

-- The part of a boot around the foot: the upper, a rounded toe and a sole.
local function shoe(
	look: WornLook,
	side: number,
	color: Color3,
	material: Enum.Material,
	toe: Color3
)
	local foot = NAMES[side] .. "Foot"
	local x = side * 0.04
	put(look, foot, Vector3.new(1.1, 0.3, 1.14), Vector3.new(x, 0.03, -0.02), color, material)
	put(
		look,
		foot,
		Vector3.new(1.1, 0.36, 0.36),
		Vector3.new(x, 0.02, -0.56),
		toe,
		HIDE,
		"Cylinder"
	)
	put(
		look,
		foot,
		Vector3.new(1.16, 0.1, 1.36),
		Vector3.new(x + side * 0.02, -0.1, -0.1),
		LEATHER_TRIM,
		HIDE
	)
end

-- The leather boots: a turned-down cuff, and a buckled strap over the ankle.
local function leatherBoots(): WornLook
	local look: WornLook = {}
	for _, side in { LEFT, RIGHT } do
		local shin = NAMES[side] .. "LowerLeg"
		sleeve(look, "LowerLeg", side, Vector3.new(1.1, 0.74, 1.12), -0.25, LEATHER, HIDE)
		sleeve(look, "LowerLeg", side, Vector3.new(1.18, 0.27, 1.21), 0.13, LEATHER_TRIM, HIDE)
		sleeve(look, "LowerLeg", side, Vector3.new(1.14, 0.14, 1.17), -0.36, LEATHER_TRIM, HIDE)
		buckle(look, shin, Vector3.new(side * 0.05, -0.36, -0.6), 0.2, COPPER)
		stitches(
			look,
			shin,
			Vector3.new(side * 0.05 - 0.42, 0.13, -0.615),
			Vector3.new(side * 0.05 + 0.42, 0.13, -0.615),
			4
		)
		shoe(look, side, LEATHER, HIDE, LEATHER)
	end
	return look
end

-- The wayfarer's boots: tall green cloth, wrapped in straps, with a feather
-- tucked into the cuff.
local function wayfarerBoots(): WornLook
	local look: WornLook = {}
	for _, side in { LEFT, RIGHT } do
		local shin = NAMES[side] .. "LowerLeg"
		sleeve(look, "LowerLeg", side, Vector3.new(1.1, 0.9, 1.12), -0.17, CLOTH, FABRIC)
		sleeve(look, "LowerLeg", side, Vector3.new(1.18, 0.24, 1.21), 0.27, CLOTH_LIGHT, FABRIC)
		for _, strap in
			{ { y = 0.02, turn = 9 }, { y = -0.22, turn = -9 }, { y = -0.44, turn = 0 } }
		do
			sleeve(
				look,
				"LowerLeg",
				side,
				Vector3.new(1.15, 0.1, 1.17),
				strap.y,
				LEATHER_TRIM,
				HIDE,
				Vector3.new(0, 0, strap.turn)
			)
		end
		buckle(look, shin, Vector3.new(side * 0.05, -0.44, -0.6), 0.18, BRASS)
		-- Two vanes on a quill, leaning back.
		for index, z in { 0.1, 0.24 } do
			put(
				look,
				shin,
				Vector3.new(0.05, 0.56 - index * 0.08, 0.15),
				Vector3.new(side * 0.71, 0.4 - index * 0.04, z),
				if index == 1 then FEATHER else CLOTH_LIGHT,
				FABRIC,
				nil,
				Vector3.new(-18 - index * 8, 0, 0)
			)
		end
		shoe(look, side, CLOTH, FABRIC, LEATHER)
	end
	return look
end

local LOOKS: { [string]: () -> WornLook } = {
	LeatherCap = leatherCap,
	IronHelm = ironHelm,
	LeatherTunic = leatherTunic,
	ChainmailHauberk = chainmailHauberk,
	LeatherLeggings = leatherLeggings,
	LeatherBoots = leatherBoots,
	WayfarerBoots = wayfarerBoots,
}

-- Its look in the Inventory, bigger, on the arm.
local function shield(icon: IconShapes.Look): WornLook
	local look: WornLook = {}
	for _, spec in icon do
		local offset = spec.offset
		table.insert(look, {
			on = SHIELD_ON,
			size = spec.size * SHIELD_SCALE,
			offset = SHIELD_AT * (offset.Rotation + offset.Position * SHIELD_SCALE),
			color = spec.color,
			material = spec.material,
			shape = spec.shape,
			transparency = spec.transparency,
			reflectance = spec.reflectance,
		})
	end
	return look
end

local made: { [string]: WornLook } = {}

-- What `def` looks like worn, or nil if it doesn't show (rings, amulets).
function WornLooks.get(def: ItemTypes.ItemDef): WornLook?
	local look = made[def.id]
	if look then
		return look
	end
	local make = LOOKS[def.id]
	if make then
		look = make()
	elseif def.slot == "OffHand" and def.icon then
		look = shield(def.icon)
	end
	if look then
		made[def.id] = look
	end
	return look
end

return WornLooks
