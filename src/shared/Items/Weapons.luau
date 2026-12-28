--!strict
-- Weapon catalog: every weapon a character can hold is one entry here.
-- Shared so the client (and later the equipment menu) can read names and
-- looks; the server decides what each player actually holds.
--
-- How a weapon is held (see Server/Systems/EquipmentService/WeaponRig):
--   * It's a Model named "Weapon" inside the character. Its root part is
--     always called "Handle".
--   * The model also has an invisible grip part named "Part", joined to
--     RightHand by a Motor6D named "WeaponGrip" with no offset. That's the
--     same setup as the sword in the Moon Animator rig (an Easy Weld
--     "Animatable" joint from RightHand to a part called "Part"), so
--     animations made on that rig move it the same way in game. Animations
--     find the joint by part name, so GRIP_PART must match the rig's part.
--   * The Handle is welded either to the grip part (sword drawn, in the
--     hand) or to the left hip (sword in its sheath). See WeaponHold.
--
-- Two ways to give a weapon a look:
--   parts  Built from parts, listed below. Offsets are from the centre of
--          the Handle, with the blade pointing up +Y.
--   asset  Name of a Model in ReplicatedStorage > Assets > Weapons (e.g. a
--          mesh made in Blender). It needs a part called "Handle", lined up
--          the same way (blade up +Y). If the model isn't there, `parts` is
--          used instead, so a weapon always shows up.
--          A Model with the same name in Assets > Sheaths becomes the
--          weapon's sheath. Its main part needs an Attachment named
--          "SwordMount" where the Handle sits when the weapon is put away
--          (same axes as the Handle). Without one, a plain sheath is built
--          around the Blade part, coloured by `sheath`.
--          The models are .model.json files in the repo's assets/ folder,
--          which Rojo syncs in. The part-built ones were made in the
--          ModelBank place (Workspace > SwordDrafts).

local Types = require(script.Parent.Parent.Types)

export type PartShape = "Block" | "Ball" | "Cylinder"

export type WeaponPart = {
	name: string,
	size: Vector3,
	offset: CFrame, -- from the Handle's centre
	color: Color3,
	material: Enum.Material,
	shape: PartShape?, -- default Block
	reflectance: number?,
}

-- Swing trail between two points on one part (offsets from its centre).
export type WeaponTrail = {
	part: string,
	base: Vector3,
	tip: Vector3,
	color: Color3,
}

-- Colours of the scabbard the weapon hangs in when it's put away.
export type SheathLook = {
	color: Color3,
	trim: Color3,
}

export type Scaling = { [Types.AttributeName]: Types.ScalingRating }

export type Weapon = {
	id: string,
	displayName: string,
	class: Types.ClassName, -- only this class can hold it
	-- Base damage. The holder's ability points raise it by its ratings, and
	-- then the usual % bonuses do (see StatMath).
	damage: number,
	-- How well it uses each attribute (Config.SCALING). One not listed adds
	-- nothing. Any class's weapon can use any attribute: swords are best with
	-- Strength and second best with Dexterity; a bow would be the reverse.
	scaling: Scaling,
	parts: { WeaponPart }, -- must include one named "Handle"
	trail: WeaponTrail?,
	-- Where the Handle sits relative to the grip part in the hand. Leave
	-- out for the standard hold (Weapons.HOLD).
	grip: CFrame?,
	sheath: SheathLook?,
	asset: string?,
}

local METAL = Color3.fromRGB(205, 210, 220)
local DARK_STEEL = Color3.fromRGB(120, 130, 150)
local GOLD = Color3.fromRGB(212, 166, 72)
local SILVER = Color3.fromRGB(190, 195, 205)
local WOOD = Color3.fromRGB(70, 45, 30)
local LEATHER = Color3.fromRGB(40, 32, 50)
local SAPPHIRE = Color3.fromRGB(70, 140, 255)

type Look =
	{ size: Vector3, y: number, color: Color3, material: Enum.Material, reflectance: number? }

-- Weapons that use a model from Assets (see `asset` above). Their `parts`
-- are only a plain stand-in (grip, guard, blade) in case the model is
-- missing. `blade` copies the model's part named Blade, so the swing trail
-- (base just above the guard, tip at the point, `tipY` up from the Handle)
-- lines up on either.
local function modelled(spec: {
	id: string,
	displayName: string,
	damage: number,
	scaling: Scaling,
	handle: Look,
	guard: Look,
	blade: Look,
	tipY: number,
	trail: Color3,
	sheath: SheathLook,
}): Weapon
	local function part(name: string, look: Look): WeaponPart
		return {
			name = name,
			size = look.size,
			offset = CFrame.new(0, look.y, 0),
			color = look.color,
			material = look.material,
			reflectance = look.reflectance,
		}
	end
	return {
		id = spec.id,
		displayName = spec.displayName,
		class = "Warrior",
		damage = spec.damage,
		scaling = spec.scaling,
		parts = {
			part("Handle", spec.handle),
			part("Guard", spec.guard),
			part("Blade", spec.blade),
		},
		trail = {
			part = "Blade",
			base = Vector3.new(0, -spec.blade.size.Y / 2 + 0.35, 0),
			tip = Vector3.new(0, spec.tipY - spec.blade.y, 0),
			color = spec.trail,
		},
		sheath = spec.sheath,
		asset = spec.id,
	}
end

local CATALOG: { [string]: Weapon } = {
	-- A bigger second sword, mainly to test swapping (/weapon KnightBlade).
	KnightBlade = {
		id = "KnightBlade",
		displayName = "Knight's Blade",
		class = "Warrior",
		damage = 18,
		scaling = { Strength = "B", Dexterity = "C" },
		parts = {
			{
				name = "Handle",
				size = Vector3.new(0.24, 1.2, 0.24),
				offset = CFrame.identity,
				color = LEATHER,
				material = Enum.Material.Fabric,
			},
			{
				name = "Pommel",
				size = Vector3.new(0.3, 0.3, 0.3),
				offset = CFrame.new(0, -0.72, 0),
				color = SAPPHIRE,
				material = Enum.Material.Glass,
				shape = "Ball",
			},
			{
				name = "Guard",
				size = Vector3.new(1.6, 0.22, 0.36),
				offset = CFrame.new(0, 0.7, 0),
				color = SILVER,
				material = Enum.Material.Metal,
			},
			{
				name = "Gem",
				size = Vector3.new(0.26, 0.26, 0.4),
				offset = CFrame.new(0, 0.7, 0),
				color = SAPPHIRE,
				material = Enum.Material.Neon,
				shape = "Ball",
			},
			{
				name = "Blade",
				size = Vector3.new(0.42, 4.2, 0.1),
				offset = CFrame.new(0, 2.91, 0),
				color = DARK_STEEL,
				material = Enum.Material.Metal,
				reflectance = 0.25,
			},
			{
				name = "Fuller",
				size = Vector3.new(0.1, 3.4, 0.12),
				offset = CFrame.new(0, 2.7, 0),
				color = SAPPHIRE,
				material = Enum.Material.Neon,
			},
		},
		trail = {
			part = "Blade",
			base = Vector3.new(0, -1.7, 0),
			tip = Vector3.new(0, 2.1, 0),
			color = SAPPHIRE,
		},
		sheath = { color = LEATHER, trim = SILVER },
	},

	-- Part-built models from the ModelBank place (assets/Weapons and
	-- assets/Sheaths). Try one with /weapon <id>.

	-- Beech practice sword: disc guard, ball pommel, rounded tip. The
	-- Warrior's starting sword.
	TrainingSword = modelled({
		id = "TrainingSword",
		displayName = "Training Stick",
		damage = 10,
		scaling = { Strength = "B", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.22, 1, 0.22),
			y = 0,
			color = Color3.fromRGB(214, 164, 112),
			material = Enum.Material.Wood,
		},
		guard = {
			size = Vector3.new(0.8, 0.1, 0.3),
			y = 0.56,
			color = Color3.fromRGB(196, 146, 96),
			material = Enum.Material.Wood,
		},
		blade = {
			size = Vector3.new(0.32, 3.3, 0.09),
			y = 2.26,
			color = Color3.fromRGB(214, 164, 112),
			material = Enum.Material.Wood,
		},
		tipY = 4.07,
		trail = Color3.fromRGB(255, 235, 200),
		sheath = { color = Color3.fromRGB(120, 84, 54), trim = Color3.fromRGB(72, 72, 78) },
	}),

	-- Copper blade with twin grooves, red grip, S-curved brass guard.
	CopperSword = modelled({
		id = "CopperSword",
		displayName = "Copper Sword",
		damage = 15,
		scaling = { Strength = "A", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.2, 1, 0.2),
			y = 0,
			color = Color3.fromRGB(150, 32, 28),
			material = Enum.Material.Wood,
		},
		guard = {
			size = Vector3.new(0.7, 0.1, 0.12),
			y = 0.57,
			color = Color3.fromRGB(222, 178, 70),
			material = Enum.Material.Metal,
		},
		blade = {
			size = Vector3.new(0.28, 3.25, 0.06),
			y = 2.265,
			color = Color3.fromRGB(196, 112, 68),
			material = Enum.Material.Metal,
			reflectance = 0.1,
		},
		tipY = 4.45,
		trail = Color3.fromRGB(255, 170, 110),
		sheath = { color = Color3.fromRGB(92, 40, 30), trim = Color3.fromRGB(222, 178, 70) },
	}),

	-- Steel longsword: black cross-wrapped grip, hooked guard, raised ridge.
	SteelLongsword = modelled({
		id = "SteelLongsword",
		displayName = "Iron Sword",
		damage = 22,
		scaling = { Strength = "A", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.22, 1, 0.22),
			y = 0,
			color = Color3.fromRGB(28, 28, 30),
			material = Enum.Material.Fabric,
		},
		guard = {
			size = Vector3.new(1, 0.12, 0.16),
			y = 0.61,
			color = Color3.fromRGB(200, 205, 212),
			material = Enum.Material.Metal,
		},
		blade = {
			size = Vector3.new(0.3, 3.45, 0.06),
			y = 2.415,
			color = Color3.fromRGB(200, 205, 212),
			material = Enum.Material.Metal,
			reflectance = 0.2,
		},
		tipY = 4.62,
		trail = Color3.fromRGB(200, 220, 255),
		sheath = { color = Color3.fromRGB(32, 32, 36), trim = Color3.fromRGB(200, 205, 212) },
	}),

	-- The first part-built draft: gold guard with a sapphire, steel blade.
	GoldTrimSword = modelled({
		id = "GoldTrimSword",
		displayName = "Sir Lupus' Broadsword",
		damage = 32,
		scaling = { Strength = "A", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.22, 1, 0.22),
			y = 0,
			color = WOOD,
			material = Enum.Material.Wood,
		},
		guard = {
			size = Vector3.new(1.2, 0.18, 0.32),
			y = 0.58,
			color = GOLD,
			material = Enum.Material.Metal,
		},
		blade = {
			size = Vector3.new(0.32, 3.05, 0.06),
			y = 2.195,
			color = METAL,
			material = Enum.Material.Metal,
			reflectance = 0.15,
		},
		tipY = 4.17,
		trail = Color3.fromRGB(150, 200, 255),
		sheath = { color = Color3.fromRGB(92, 58, 36), trim = GOLD },
	}),

	-- Wide blue blade with silver edges, spiky gold guard, arrowhead pommel.
	AzureSword = modelled({
		id = "AzureSword",
		displayName = "Duchess Lyra's Claymore",
		damage = 45,
		scaling = { Strength = "S", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.2, 1, 0.2),
			y = 0,
			color = Color3.fromRGB(95, 50, 60),
			material = Enum.Material.Fabric,
		},
		guard = {
			size = Vector3.new(0.8, 0.2, 0.2),
			y = 0.62,
			color = Color3.fromRGB(214, 170, 70),
			material = Enum.Material.Metal,
		},
		blade = {
			size = Vector3.new(0.38, 3.05, 0.08),
			y = 2.475,
			color = Color3.fromRGB(120, 165, 230),
			material = Enum.Material.Metal,
			reflectance = 0.1,
		},
		tipY = 4.55,
		trail = Color3.fromRGB(120, 190, 255),
		sheath = { color = Color3.fromRGB(34, 56, 115), trim = Color3.fromRGB(214, 170, 70) },
	}),

	-- Gold blade, horned guard with a blue cross, jewelled grip, crown pommel.
	GoldenSword = modelled({
		id = "GoldenSword",
		displayName = "Orion's Blade",
		damage = 60,
		scaling = { Strength = "S", Dexterity = "C" },
		handle = {
			size = Vector3.new(0.2, 1, 0.2),
			y = 0,
			color = Color3.fromRGB(232, 186, 48),
			material = Enum.Material.Metal,
		},
		guard = {
			size = Vector3.new(1.1, 0.2, 0.2),
			y = 0.68,
			color = Color3.fromRGB(232, 186, 48),
			material = Enum.Material.Metal,
		},
		blade = {
			size = Vector3.new(0.36, 3.1, 0.07),
			y = 2.39,
			color = Color3.fromRGB(232, 186, 48),
			material = Enum.Material.Metal,
			reflectance = 0.25,
		},
		tipY = 4.3,
		trail = Color3.fromRGB(255, 220, 120),
		sheath = { color = Color3.fromRGB(236, 232, 218), trim = Color3.fromRGB(232, 186, 48) },
	}),
}

for id, weapon in CATALOG do
	local hasHandle = false
	for _, part in weapon.parts do
		hasHandle = hasHandle or part.name == "Handle"
	end
	assert(weapon.id == id, `Weapons: entry {id} has id {weapon.id}`)
	assert(hasHandle, `Weapons: {id} needs a part named Handle`)
	assert(next(weapon.scaling), `Weapons: {id} needs a scaling rating`)
	table.freeze(weapon.scaling)
	table.freeze(weapon)
end
table.freeze(CATALOG)

-- Weapon each class starts with.
local STARTER: { [Types.ClassName]: string } = {
	Warrior = "TrainingSword",
}
table.freeze(STARTER)

local Weapons = {
	-- Names other code looks for inside a character.
	MODEL_NAME = "Weapon",
	ROOT_PART = "Handle",
	-- The animated grip part, and its Motor6D to RightHand. GRIP_PART is
	-- the sword part's name in the Moon Animator rig: rename both together.
	GRIP_PART = "Part",
	JOINT_NAME = "WeaponGrip",
	-- Welds on the Handle: one holds it in the hand, the other in the sheath.
	HAND_WELD = "HandWeld",
	SHEATH_WELD = "SheathWeld",
	SHEATH_MODEL = "Sheath",
	-- Attachment in a modelled sheath: where the Handle sits when put away.
	SHEATH_MOUNT = "SwordMount",
	TRAIL_NAME = "SwingTrail",
	-- Attachments on the trail's part at its two ends (`trail.base` and
	-- `trail.tip`): the swing effects (Client/Combat/SwingFx) find the point
	-- of the blade by them.
	TRAIL_BASE = "TrailBase",
	TRAIL_TIP = "TrailTip",

	-- Standard hold: the blade (Handle +Y) points out of the front of the
	-- fist, along the grip part's -Z, the way the sword points in the Moon
	-- Animator rig, turned a quarter turn about its length so the edge
	-- (Handle ±X) leads in swings and throws instead of the flat. The
	-- sheath and the thrown sword follow this, since both are placed from
	-- the hand weld.
	HOLD = CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, math.rad(90), 0),

	STARTER = STARTER,
}

function Weapons.get(id: string): Weapon?
	return CATALOG[id]
end

-- Every weapon id, sorted.
function Weapons.ids(): { string }
	local ids = {}
	for id in CATALOG do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

-- Looks up a weapon id ignoring case ("knightblade" -> "KnightBlade").
function Weapons.find(text: string): Weapon?
	local lower = text:lower()
	for id, weapon in CATALOG do
		if id:lower() == lower then
			return weapon
		end
	end
	return nil
end

table.freeze(Weapons)

return Weapons
