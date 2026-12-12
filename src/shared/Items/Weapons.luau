--!strict
-- Weapon catalog: every weapon a character can hold is one entry here.
-- Shared so the client (and later the equipment menu) can read names and
-- looks; the server decides what each player actually holds.
--
-- How a weapon is held (see Server/Systems/EquipmentService/WeaponRig):
--   * It's a Model named "Weapon" inside the character. Its root part is
--     always called "Handle".
--   * A Motor6D named "WeaponGrip" joins RightHand (R15) or Right Arm (R6)
--     to Handle. Animations can move it, and because every weapon uses the
--     same part and joint names, one set of animations works for all of them.
--
-- Two ways to give a weapon a look:
--   parts  Built from parts, listed below. Offsets are from the centre of
--          the Handle, with the blade pointing up +Y.
--   asset  Name of a Model in ReplicatedStorage > Assets > Weapons (e.g. a
--          mesh made in Blender). It needs a part called "Handle", lined up
--          the same way (blade up +Y). If the model isn't there, `parts` is
--          used instead, so a weapon always shows up.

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

export type Weapon = {
	id: string,
	displayName: string,
	class: Types.ClassName, -- only this class can hold it
	parts: { WeaponPart }, -- must include one named "Handle"
	trail: WeaponTrail?,
	-- Handle's rotation in the hand, relative to the hand's grip point.
	-- Leave out for the standard sword hold (WeaponRig.DEFAULT_GRIP).
	grip: CFrame?,
	asset: string?,
}

local METAL = Color3.fromRGB(205, 210, 220)
local DARK_STEEL = Color3.fromRGB(120, 130, 150)
local GOLD = Color3.fromRGB(212, 166, 72)
local SILVER = Color3.fromRGB(190, 195, 205)
local WOOD = Color3.fromRGB(70, 45, 30)
local LEATHER = Color3.fromRGB(40, 32, 50)
local SAPPHIRE = Color3.fromRGB(70, 140, 255)

local CATALOG: { [string]: Weapon } = {
	-- The Warrior's starting sword.
	IronSword = {
		id = "IronSword",
		displayName = "Iron Sword",
		class = "Warrior",
		parts = {
			{
				name = "Handle",
				size = Vector3.new(0.22, 1, 0.22),
				offset = CFrame.identity,
				color = WOOD,
				material = Enum.Material.Wood,
			},
			{
				name = "Pommel",
				size = Vector3.new(0.34, 0.34, 0.34),
				offset = CFrame.new(0, -0.6, 0),
				color = GOLD,
				material = Enum.Material.Metal,
				shape = "Ball",
			},
			{
				name = "Guard",
				size = Vector3.new(1.2, 0.18, 0.32),
				offset = CFrame.new(0, 0.58, 0),
				color = GOLD,
				material = Enum.Material.Metal,
			},
			{
				name = "Blade",
				size = Vector3.new(0.32, 3.5, 0.08),
				offset = CFrame.new(0, 2.42, 0),
				color = METAL,
				material = Enum.Material.Metal,
				reflectance = 0.15,
			},
		},
		trail = {
			part = "Blade",
			base = Vector3.new(0, -1.4, 0),
			tip = Vector3.new(0, 1.75, 0),
			color = Color3.fromRGB(150, 200, 255),
		},
	},

	-- A bigger second sword, mainly to test swapping (/weapon KnightBlade).
	KnightBlade = {
		id = "KnightBlade",
		displayName = "Knight's Blade",
		class = "Warrior",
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
	},
}

for id, weapon in CATALOG do
	local hasHandle = false
	for _, part in weapon.parts do
		hasHandle = hasHandle or part.name == "Handle"
	end
	assert(weapon.id == id, `Weapons: entry {id} has id {weapon.id}`)
	assert(hasHandle, `Weapons: {id} needs a part named Handle`)
	table.freeze(weapon)
end
table.freeze(CATALOG)

-- Weapon each class starts with.
local STARTER: { [Types.ClassName]: string } = {
	Warrior = "IronSword",
}
table.freeze(STARTER)

local Weapons = {
	-- Names other code looks for inside a character.
	MODEL_NAME = "Weapon",
	ROOT_PART = "Handle",
	JOINT_NAME = "WeaponGrip",
	TRAIL_NAME = "SwingTrail",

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
