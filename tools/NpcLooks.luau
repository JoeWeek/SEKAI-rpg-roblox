-- NpcLooks: SEKAI's NPCs as standard Roblox avatars. Studio build tool,
-- not synced by Rojo: paste it into ServerStorage.ItemKit.NpcLooks (next
-- to NpcKit) in the SEKAI place.
--
-- Each NPC is a blocky R15 body at standard scales, with Roblox-made hair,
-- hats, beards and glasses from the catalog, body colours for the clothes
-- (re-coloured per part, so hands, sleeves and boots can differ) and a few
-- part-built extras welded on: aprons, overall bibs, belts, straps,
-- buttons, collars, plaid and quilting lines, a pauldron.
--
--   local L = require(game.ServerStorage.ItemKit.NpcLooks)
--   L.build("Smith")       -> new Model (not parented)
--   L.replace("Smith")     -> swaps Workspace.NPCs.Smith for a new one on
--                            the same spot, facing the same way, with the
--                            same attributes (NpcId, Work, WorkPoint) and
--                            held item. The old model goes to
--                            ServerStorage.NPCBackup.Generated.
--   L.replaceAll()
--   L.classicHead(model) -> swaps a built NPC's head for the classic one
--                            (already done by build)
--
-- Change a look in LOOKS below, then run L.replace(name) again.

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local N = require(
	script.Parent:FindFirstChild("NpcKit") or game:GetService("ServerStorage").ItemKit.NpcKit
)

local L = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local SKIN = {
	light = rgb(236, 200, 166),
	fair = rgb(214, 168, 128),
	tan = rgb(184, 134, 96),
	brown = rgb(140, 96, 66),
	deep = rgb(104, 70, 50),
}

local BRASS = rgb(196, 160, 84)
local IRON = rgb(120, 118, 116)

-- Catalog ids (all made by Roblox).
local ITEMS = {
	strawHat = 116778296, -- Wide-brimmed Straw Cap
	brownHair = 62234425, -- Brown Hair
	miningHelmet = 1609609, -- Mining Helmet
	brownBeard = 158066137, -- Andrew's Beard
	mustache = 987022351, -- Master of Disguise Mustache
	beanie = 105332476, -- Boarder Beanie
	gingerBeard = 1513253960, -- Red Leprechaun Beard
	fishingHat = 1046283703, -- Fishing Lure Hat
	messyHair = 83013207, -- Charming Brown-haired Fellow
	shortBlackHair = 13655562, -- Brooding Black Hair
	sidePartHair = 12270145, -- Politician Hair
	glasses = 11884330, -- Nerd Glasses
	blackPonytail = 376527350, -- Black Ponytail
	charmerHair = 376548738, -- Brown Charmer Hair
	palHair = 63690008, -- Pal Hair
	auburnBun = 81688919, -- Auburn Messy Bun
	longBraid = 20259030, -- Long Braid
}

local FACES = {
	smile = 144075659, -- Smile
	joyful = 209995366, -- Joyful Smile
	notAmused = 7131886, -- I Am Not Amused
	toothy = 7075434, -- Toothy Grin
	stare = 8560971, -- Stare
	glee = 7074729, -- Glee
	chubs = 7076110, -- Chubs
}

type Look = {
	skin: Color3,
	face: number,
	hats: { number }?,
	hair: { number }?,
	faceAccessories: { number }?,
	shirt: Color3, -- UpperTorso
	sleeves: Color3, -- UpperArms
	cuffs: Color3?, -- LowerArms (default: sleeves)
	hands: Color3?, -- default: skin
	pants: Color3, -- LowerTorso, UpperLegs
	shins: Color3?, -- LowerLegs (default: pants)
	boots: Color3, -- Feet
	prop: string?, -- held in the right hand: an item in PlaceAssets.Items, or a weapon in Assets.Weapons
	extras: (model: Model, outfit: Model) -> (),
}

-- Part-built extras ------------------------------------------------------

local function part(
	outfit: Model,
	base: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = base.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = p
	weld.Parent = p
	p.Parent = outfit
	return p
end

local function get(model: Model, name: string): BasePart
	return model:FindFirstChild(name) :: BasePart
end

-- Front of a body part is its -Z side.
local function front(base: BasePart, thickness: number): number
	return -(base.Size.Z / 2 + thickness / 2)
end

local function back(base: BasePart, thickness: number): number
	return base.Size.Z / 2 + thickness / 2
end

local function belt(model: Model, outfit: Model, color: Color3, buckle: Color3)
	local lt = get(model, "LowerTorso")
	local s = lt.Size
	part(
		outfit,
		lt,
		"Belt",
		Vector3.new(s.X + 0.08, 0.24, s.Z + 0.08),
		CFrame.new(0, 0.06, 0),
		color
	)
	part(
		outfit,
		lt,
		"Buckle",
		Vector3.new(0.34, 0.24, 0.06),
		CFrame.new(0, 0.06, front(lt, 0.06) - 0.04),
		buckle,
		Enum.Material.Metal
	)
end

-- Two straps over the shoulders, front and back.
local function straps(model: Model, outfit: Model, color: Color3, frontHeight: number?)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	local h = frontHeight or s.Y
	for _, x in { -0.45, 0.45 } do
		part(
			outfit,
			ut,
			"StrapFront",
			Vector3.new(0.18, h, 0.05),
			CFrame.new(x, s.Y / 2 - h / 2, front(ut, 0.05)),
			color
		)
		part(
			outfit,
			ut,
			"StrapBack",
			Vector3.new(0.18, s.Y, 0.05),
			CFrame.new(x, 0, back(ut, 0.05)),
			color
		)
		part(
			outfit,
			ut,
			"StrapTop",
			Vector3.new(0.18, 0.05, s.Z + 0.1),
			CFrame.new(x, s.Y / 2 + 0.025, 0),
			color
		)
	end
end

local function buttons(model: Model, outfit: Model, color: Color3, count: number, x: number?)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	for i = 1, count do
		local y = s.Y / 2 - 0.3 - (i - 1) * (s.Y - 0.5) / math.max(count - 1, 1)
		part(
			outfit,
			ut,
			"Button",
			Vector3.new(0.12, 0.12, 0.04),
			CFrame.new(x or 0, y, front(ut, 0.04) - 0.03),
			color,
			Enum.Material.Metal
		)
	end
end

local function collar(model: Model, outfit: Model, color: Color3)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	part(
		outfit,
		ut,
		"Collar",
		Vector3.new(1.15, 0.14, s.Z * 0.8),
		CFrame.new(0, s.Y / 2 + 0.07, 0),
		color
	)
end

-- Overalls: a bib on the chest with straps and brass buttons.
local function overalls(model: Model, outfit: Model, color: Color3)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	local bibH = s.Y * 0.6
	part(
		outfit,
		ut,
		"Bib",
		Vector3.new(1.2, bibH, 0.06),
		CFrame.new(0, -s.Y / 2 + bibH / 2, front(ut, 0.06)),
		color
	)
	straps(model, outfit, color, s.Y - bibH + 0.1)
	for _, x in { -0.45, 0.45 } do
		part(
			outfit,
			ut,
			"Button",
			Vector3.new(0.14, 0.14, 0.04),
			CFrame.new(x, -s.Y / 2 + bibH - 0.12, front(ut, 0.06) - 0.05),
			BRASS,
			Enum.Material.Metal
		)
	end
end

-- An apron: a skirt from the waist to the knees, and (full) a bib with
-- neck straps.
local function apron(model: Model, outfit: Model, color: Color3, full: boolean)
	local lt = get(model, "LowerTorso")
	local ut = get(model, "UpperTorso")
	local skirtH = 1.7
	part(
		outfit,
		lt,
		"ApronSkirt",
		Vector3.new(1.7, skirtH, 0.06),
		CFrame.new(0, lt.Size.Y / 2 - skirtH / 2, front(lt, 0.06) - 0.03),
		color
	)
	part(
		outfit,
		lt,
		"ApronTie",
		Vector3.new(lt.Size.X + 0.06, 0.16, lt.Size.Z + 0.06),
		CFrame.new(0, lt.Size.Y / 2 - 0.08, 0),
		color:Lerp(Color3.new(0, 0, 0), 0.25)
	)
	if full then
		local s = ut.Size
		local bibH = s.Y * 0.72
		part(
			outfit,
			ut,
			"ApronBib",
			Vector3.new(1.3, bibH, 0.06),
			CFrame.new(0, -s.Y / 2 + bibH / 2, front(ut, 0.06)),
			color
		)
		for _, x in { -0.5, 0.5 } do
			part(
				outfit,
				ut,
				"ApronStrap",
				Vector3.new(0.12, s.Y - bibH + 0.05, 0.05),
				CFrame.new(x, s.Y / 2 - (s.Y - bibH) / 2, front(ut, 0.05)),
				color
			)
		end
		-- a pocket
		part(
			outfit,
			ut,
			"ApronPocket",
			Vector3.new(0.6, 0.35, 0.05),
			CFrame.new(0, -s.Y / 2 + 0.35, front(ut, 0.06) - 0.05),
			color:Lerp(Color3.new(0, 0, 0), 0.15)
		)
	end
end

-- Thin lines across the shirt, front and back (plaid or quilting).
local function lines(
	model: Model,
	outfit: Model,
	color: Color3,
	rows: { number },
	columns: { number }
)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	for _, z in { front(ut, 0.02), back(ut, 0.02) } do
		for _, y in rows do
			part(
				outfit,
				ut,
				"Line",
				Vector3.new(s.X + 0.02, 0.07, 0.02),
				CFrame.new(0, y * s.Y / 2, z),
				color
			)
		end
		for _, x in columns do
			part(
				outfit,
				ut,
				"Line",
				Vector3.new(0.07, s.Y, 0.02),
				CFrame.new(x * s.X / 2, 0, z),
				color
			)
		end
	end
end

-- An open waistcoat over a shirt: the shirt shows down the middle.
local function waistcoat(model: Model, outfit: Model, shirt: Color3)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	part(
		outfit,
		ut,
		"Shirt",
		Vector3.new(0.42, s.Y, 0.03),
		CFrame.new(0, 0, front(ut, 0.03)),
		shirt
	)
	collar(model, outfit, shirt)
	for i = 1, 3 do
		part(
			outfit,
			ut,
			"Button",
			Vector3.new(0.1, 0.1, 0.04),
			CFrame.new(0.3, s.Y / 2 - 0.45 - (i - 1) * 0.38, front(ut, 0.04) - 0.01),
			BRASS,
			Enum.Material.Metal
		)
	end
end

local function pauldron(model: Model, outfit: Model, color: Color3, trim: Color3)
	local arm = get(model, "RightUpperArm")
	local s = arm.Size
	part(
		outfit,
		arm,
		"Pauldron",
		Vector3.new(s.X + 0.2, 0.36, s.Z + 0.2),
		CFrame.new(0.05, s.Y / 2 - 0.08, 0),
		color
	)
	part(
		outfit,
		arm,
		"PauldronTrim",
		Vector3.new(s.X + 0.24, 0.1, s.Z + 0.24),
		CFrame.new(0.05, s.Y / 2 - 0.28, 0),
		trim,
		Enum.Material.Metal
	)
end

-- A coat that runs past the hips.
local function coatHem(model: Model, outfit: Model, color: Color3)
	local lt = get(model, "LowerTorso")
	local s = lt.Size
	part(
		outfit,
		lt,
		"CoatHem",
		Vector3.new(s.X + 0.1, 0.9, s.Z + 0.1),
		CFrame.new(0, s.Y / 2 - 0.45, 0),
		color
	)
end

-- A cloth headscarf over the top and back of the head, knotted behind.
local function headscarf(model: Model, outfit: Model, color: Color3)
	local head = get(model, "Head")
	local cap = part(
		outfit,
		head,
		"Headscarf",
		Vector3.new(1.32, 0.8, 1.32),
		CFrame.new(0, 0.3, 0.06),
		color,
		Enum.Material.Fabric
	)
	local round = Instance.new("SpecialMesh") -- (a Ball part would be round)
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = cap
	part(
		outfit,
		head,
		"HeadscarfTail",
		Vector3.new(0.7, 0.9, 0.12),
		CFrame.new(0, -0.15, back(head, 0.12) - 0.02) * CFrame.Angles(math.rad(-10), 0, 0),
		color,
		Enum.Material.Fabric
	)
	local knot = part(
		outfit,
		head,
		"HeadscarfKnot",
		Vector3.new(0.3, 0.3, 0.3),
		CFrame.new(0, 0.2, back(head, 0.3) - 0.08),
		color:Lerp(Color3.new(0, 0, 0), 0.2),
		Enum.Material.Fabric
	)
	knot.Shape = Enum.PartType.Ball
end

-- A shawl round the shoulders, falling to a point at the front.
local function shawl(model: Model, outfit: Model, color: Color3)
	local ut = get(model, "UpperTorso")
	local s = ut.Size
	part(
		outfit,
		ut,
		"Shawl",
		Vector3.new(s.X + 0.12, 0.45, s.Z + 0.12),
		CFrame.new(0, s.Y / 2 - 0.2, 0),
		color,
		Enum.Material.Fabric
	)
	part(
		outfit,
		ut,
		"ShawlPoint",
		Vector3.new(0.75, 0.75, 0.06),
		CFrame.new(0, s.Y / 2 - 0.45, front(ut, 0.06)) * CFrame.Angles(0, 0, math.rad(45)),
		color,
		Enum.Material.Fabric
	)
end

-- A long skirt over the legs (shoes show under it).
local function skirt(model: Model, outfit: Model, color: Color3)
	local lt = get(model, "LowerTorso")
	part(
		outfit,
		lt,
		"Skirt",
		Vector3.new(2.1, 0.9, 1.12),
		CFrame.new(0, -0.2, 0),
		color,
		Enum.Material.Fabric
	)
	part(
		outfit,
		lt,
		"SkirtHem",
		Vector3.new(2.3, 1.25, 1.3),
		CFrame.new(0, -1.25, 0),
		color,
		Enum.Material.Fabric
	)
	part(
		outfit,
		lt,
		"SkirtBand",
		Vector3.new(2.32, 0.12, 1.32),
		CFrame.new(0, -1.82, 0),
		color:Lerp(Color3.new(0, 0, 0), 0.25),
		Enum.Material.Fabric
	)
end

-- The NPCs -----------------------------------------------------------------

local LOOKS: { [string]: Look } = {
	Farmer = {
		skin = SKIN.fair,
		face = FACES.joyful,
		hats = { ITEMS.strawHat },
		hair = { ITEMS.brownHair },
		shirt = rgb(214, 200, 168),
		sleeves = rgb(214, 200, 168),
		cuffs = SKIN.fair, -- rolled-up sleeves
		pants = rgb(86, 104, 128),
		boots = rgb(84, 62, 44),
		prop = "StarterSickle",
		extras = function(model, outfit)
			overalls(model, outfit, rgb(86, 104, 128))
		end,
	},
	Miner = {
		skin = SKIN.brown,
		face = FACES.smile,
		hats = { ITEMS.miningHelmet },
		faceAccessories = { ITEMS.brownBeard },
		shirt = rgb(98, 106, 118),
		sleeves = rgb(98, 106, 118),
		pants = rgb(96, 78, 60),
		boots = rgb(52, 44, 38),
		prop = "StarterPickaxe",
		extras = function(model, outfit)
			straps(model, outfit, rgb(66, 48, 34))
			belt(model, outfit, rgb(66, 48, 34), IRON)
		end,
	},
	Smith = {
		skin = SKIN.tan,
		face = FACES.notAmused,
		faceAccessories = { ITEMS.mustache },
		shirt = rgb(62, 58, 54),
		sleeves = rgb(62, 58, 54),
		cuffs = SKIN.tan, -- bare forearms
		hands = rgb(80, 58, 40), -- leather gloves
		pants = rgb(50, 46, 44),
		boots = rgb(36, 32, 30),
		prop = "SmithHammer",
		extras = function(model, outfit)
			apron(model, outfit, rgb(110, 76, 48), true)
		end,
	},
	Lumberjack = {
		skin = SKIN.light,
		face = FACES.toothy,
		hats = { ITEMS.beanie },
		faceAccessories = { ITEMS.gingerBeard },
		shirt = rgb(142, 62, 52),
		sleeves = rgb(142, 62, 52),
		pants = rgb(66, 72, 84),
		boots = rgb(92, 64, 40),
		prop = "StarterAxe",
		extras = function(model, outfit)
			lines(model, outfit, rgb(96, 38, 34), { -0.4, 0.35 }, { -0.5, 0.5 })
			straps(model, outfit, rgb(60, 44, 32))
			belt(model, outfit, rgb(60, 44, 32), IRON)
		end,
	},
	Fisherman = {
		skin = SKIN.fair,
		face = FACES.chubs,
		hats = { ITEMS.fishingHat },
		hair = { ITEMS.messyHair },
		shirt = rgb(184, 150, 70),
		sleeves = rgb(184, 150, 70),
		pants = rgb(52, 62, 84),
		shins = rgb(46, 50, 44), -- rubber boots
		boots = rgb(46, 50, 44),
		prop = "StarterRod",
		extras = function(model, outfit)
			coatHem(model, outfit, rgb(184, 150, 70))
			collar(model, outfit, rgb(160, 128, 58))
			buttons(model, outfit, rgb(60, 52, 40), 3)
		end,
	},
	CombatTrainer = {
		skin = SKIN.deep,
		face = FACES.stare,
		hair = { ITEMS.shortBlackHair },
		shirt = rgb(150, 128, 92),
		sleeves = rgb(150, 128, 92),
		cuffs = rgb(96, 68, 44), -- leather bracers
		pants = rgb(70, 56, 44),
		boots = rgb(44, 36, 30),
		prop = "TrainingSword",
		extras = function(model, outfit)
			lines(model, outfit, rgb(122, 102, 72), { -0.55, -0.15, 0.25 }, {})
			pauldron(model, outfit, rgb(96, 68, 44), IRON)
			belt(model, outfit, rgb(60, 44, 32), BRASS)
		end,
	},
	Storekeeper = {
		skin = SKIN.light,
		face = FACES.glee,
		hair = { ITEMS.sidePartHair },
		faceAccessories = { ITEMS.glasses },
		shirt = rgb(70, 92, 64), -- green waistcoat
		sleeves = rgb(222, 210, 182),
		pants = rgb(104, 84, 64),
		boots = rgb(60, 46, 36),
		extras = function(model, outfit)
			waistcoat(model, outfit, rgb(222, 210, 182))
			apron(model, outfit, rgb(204, 190, 156), false)
		end,
	},
}

-- Market folk: the vendors behind the market stalls and the people
-- shopping there (no prompts; they just stand idle). MarketKit places
-- them; L.vendor(i) builds look i.
local VENDORS: { Look } = {
	{ -- baker
		skin = SKIN.fair,
		face = FACES.joyful,
		hair = { ITEMS.auburnBun },
		shirt = rgb(222, 210, 182),
		sleeves = rgb(222, 210, 182),
		cuffs = SKIN.fair,
		pants = rgb(110, 76, 58),
		boots = rgb(70, 52, 40),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(110, 76, 58))
			apron(model, outfit, rgb(232, 226, 210), true)
		end,
	},
	{ -- greengrocer
		skin = SKIN.tan,
		face = FACES.smile,
		hats = { ITEMS.strawHat },
		hair = { ITEMS.brownHair },
		faceAccessories = { ITEMS.brownBeard },
		shirt = rgb(106, 110, 66),
		sleeves = rgb(106, 110, 66),
		pants = rgb(86, 72, 56),
		boots = rgb(66, 50, 38),
		extras = function(model, outfit)
			apron(model, outfit, rgb(150, 120, 86), false)
			belt(model, outfit, rgb(66, 48, 34), BRASS)
		end,
	},
	{ -- potter
		skin = SKIN.brown,
		face = FACES.stare,
		hair = { ITEMS.shortBlackHair },
		shirt = rgb(156, 90, 54),
		sleeves = rgb(156, 90, 54),
		cuffs = SKIN.brown,
		pants = rgb(70, 62, 56),
		boots = rgb(52, 44, 38),
		extras = function(model, outfit)
			apron(model, outfit, rgb(168, 130, 100), true)
		end,
	},
	{ -- cloth merchant
		skin = SKIN.light,
		face = FACES.glee,
		hair = { ITEMS.blackPonytail },
		shirt = rgb(106, 70, 94),
		sleeves = rgb(106, 70, 94),
		pants = rgb(64, 78, 106),
		boots = rgb(60, 46, 36),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(64, 78, 106))
			shawl(model, outfit, rgb(178, 138, 72))
		end,
	},
	{ -- herbalist
		skin = SKIN.light,
		face = FACES.notAmused,
		hats = { ITEMS.beanie },
		faceAccessories = { ITEMS.mustache, ITEMS.glasses },
		shirt = rgb(84, 104, 70),
		sleeves = rgb(84, 104, 70),
		pants = rgb(96, 84, 66),
		boots = rgb(66, 50, 38),
		extras = function(model, outfit)
			waistcoat(model, outfit, rgb(206, 192, 162))
		end,
	},
	{ -- butcher
		skin = SKIN.fair,
		face = FACES.toothy,
		faceAccessories = { ITEMS.gingerBeard },
		shirt = rgb(206, 192, 162),
		sleeves = rgb(206, 192, 162),
		cuffs = SKIN.fair,
		pants = rgb(66, 60, 56),
		boots = rgb(44, 38, 34),
		extras = function(model, outfit)
			apron(model, outfit, rgb(196, 178, 160), true)
			lines(model, outfit, rgb(142, 64, 52), { -0.5 }, {})
		end,
	},
	{ -- fishwife
		skin = SKIN.tan,
		face = FACES.chubs,
		shirt = rgb(64, 78, 106),
		sleeves = rgb(64, 78, 106),
		pants = rgb(86, 80, 70),
		shins = rgb(46, 50, 44),
		boots = rgb(46, 50, 44),
		extras = function(model, outfit)
			headscarf(model, outfit, rgb(62, 104, 100))
			skirt(model, outfit, rgb(86, 80, 70))
			apron(model, outfit, rgb(176, 160, 128), false)
		end,
	},
	{ -- potion seller
		skin = SKIN.deep,
		face = FACES.smile,
		hair = { ITEMS.longBraid },
		shirt = rgb(62, 104, 100),
		sleeves = rgb(62, 104, 100),
		pants = rgb(106, 70, 94),
		boots = rgb(52, 40, 36),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(106, 70, 94))
			belt(model, outfit, rgb(60, 44, 32), BRASS)
		end,
	},
	{ -- grain seller
		skin = SKIN.brown,
		face = FACES.joyful,
		hats = { ITEMS.strawHat },
		shirt = rgb(206, 192, 162),
		sleeves = rgb(206, 192, 162),
		cuffs = SKIN.brown,
		pants = rgb(140, 110, 70),
		boots = rgb(84, 62, 44),
		extras = function(model, outfit)
			overalls(model, outfit, rgb(140, 110, 70))
		end,
	},
	{ -- chandler
		skin = SKIN.light,
		face = FACES.glee,
		hair = { ITEMS.palHair },
		shirt = rgb(178, 138, 72),
		sleeves = rgb(178, 138, 72),
		pants = rgb(70, 62, 56),
		boots = rgb(60, 46, 36),
		extras = function(model, outfit)
			belt(model, outfit, rgb(66, 48, 34), BRASS)
			collar(model, outfit, rgb(150, 116, 60))
		end,
	},
	{ -- flower seller
		skin = SKIN.fair,
		face = FACES.joyful,
		hair = { ITEMS.charmerHair },
		shirt = rgb(206, 192, 162),
		sleeves = rgb(206, 192, 162),
		pants = rgb(142, 64, 52),
		boots = rgb(70, 52, 40),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(142, 64, 52))
			shawl(model, outfit, rgb(84, 104, 70))
		end,
	},
	{ -- cheesemonger
		skin = SKIN.light,
		face = FACES.chubs,
		shirt = rgb(176, 160, 128),
		sleeves = rgb(176, 160, 128),
		cuffs = SKIN.light,
		pants = rgb(84, 104, 70),
		boots = rgb(60, 46, 36),
		extras = function(model, outfit)
			headscarf(model, outfit, rgb(206, 192, 162))
			skirt(model, outfit, rgb(84, 104, 70))
			apron(model, outfit, rgb(232, 226, 210), false)
		end,
	},
	{ -- shopper: traveller
		skin = SKIN.tan,
		face = FACES.stare,
		hair = { ITEMS.messyHair },
		shirt = rgb(96, 84, 66),
		sleeves = rgb(96, 84, 66),
		pants = rgb(66, 72, 84),
		boots = rgb(92, 64, 40),
		extras = function(model, outfit)
			coatHem(model, outfit, rgb(96, 84, 66))
			straps(model, outfit, rgb(60, 44, 32))
		end,
	},
	{ -- shopper: townswoman
		skin = SKIN.deep,
		face = FACES.glee,
		hair = { ITEMS.blackPonytail },
		shirt = rgb(142, 64, 52),
		sleeves = rgb(142, 64, 52),
		pants = rgb(70, 62, 56),
		boots = rgb(52, 40, 36),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(70, 62, 56))
		end,
	},
	{ -- shopper: old man
		skin = SKIN.fair,
		face = FACES.notAmused,
		hair = { ITEMS.sidePartHair },
		faceAccessories = { ITEMS.brownBeard },
		shirt = rgb(64, 78, 106),
		sleeves = rgb(64, 78, 106),
		pants = rgb(86, 72, 56),
		boots = rgb(52, 44, 38),
		extras = function(model, outfit)
			waistcoat(model, outfit, rgb(176, 160, 128))
		end,
	},
	{ -- shopper: farm girl
		skin = SKIN.light,
		face = FACES.smile,
		hair = { ITEMS.palHair },
		shirt = rgb(106, 110, 66),
		sleeves = rgb(222, 210, 182),
		pants = rgb(150, 120, 86),
		boots = rgb(84, 62, 44),
		extras = function(model, outfit)
			skirt(model, outfit, rgb(150, 120, 86))
			headscarf(model, outfit, rgb(178, 138, 72))
		end,
	},
}
L.VENDORS = VENDORS

L.LOOKS = LOOKS

local function ids(list: { number }?): string
	if list == nil then
		return ""
	end
	local out = {}
	for _, id in list do
		table.insert(out, tostring(id))
	end
	return table.concat(out, ",")
end

local function paint(model: Model, names: { string }, color: Color3)
	for _, name in names do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = color
		end
	end
end

-- Swaps the model's head for the classic Roblox head (a Part with a Head
-- SpecialMesh). The avatar's default head is a dynamic-head mesh whose UV
-- layout isn't the classic one, so a classic face decal on it comes out
-- stretched and wrapped round the sides. Classic faces are drawn for this
-- head. Attachments, joints and the face move across; the WrapTarget and
-- FaceControls (dynamic-head only) are dropped. Returns the new head.
function L.classicHead(model: Model): BasePart
	local old = model:FindFirstChild("Head") :: BasePart
	if old:IsA("Part") and old:FindFirstChildOfClass("SpecialMesh") then
		return old
	end
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2, 1, 1)
	head.CFrame = old.CFrame
	head.Color = old.Color
	head.Material = old.Material
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth
	head.CanCollide = old.CanCollide
	head.CanQuery = old.CanQuery
	head.CanTouch = old.CanTouch
	head.Massless = old.Massless
	head.Anchored = old.Anchored
	head.CastShadow = old.CastShadow
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	for _, child in old:GetChildren() do
		if child:IsA("BaseWrap") or child:IsA("FaceControls") then
			child:Destroy()
		else
			child.Parent = head
		end
	end
	head.Parent = model
	for _, d in model:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("NoCollisionConstraint") then
			if d.Part0 == old then
				d.Part0 = head
			end
			if d.Part1 == old then
				d.Part1 = head
			end
		end
	end
	old:Destroy()
	return head
end

function L.buildLook(name: string, look: Look): Model
	local desc = Instance.new("HumanoidDescription")
	-- Standard Roblox proportions: the default blocky body at scale 1.
	desc.HeightScale = 1
	desc.WidthScale = 1
	desc.DepthScale = 1
	desc.HeadScale = 1
	desc.BodyTypeScale = 0
	desc.ProportionScale = 0
	desc.HeadColor = look.skin
	desc.TorsoColor = look.shirt
	desc.LeftArmColor = look.sleeves
	desc.RightArmColor = look.sleeves
	desc.LeftLegColor = look.pants
	desc.RightLegColor = look.pants
	desc.Face = look.face
	desc.HatAccessory = ids(look.hats)
	desc.HairAccessory = ids(look.hair)
	desc.FaceAccessory = ids(look.faceAccessories)
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = name
	model:SetAttribute("NpcLook", true) -- built here (see replace)

	-- The default head is a dynamic head with its face modelled in: swap it
	-- for the classic head and put the classic face decal on that.
	local head = L.classicHead(model)
	local faceAsset = InsertService:LoadAsset(look.face)
	local decal = faceAsset:FindFirstChildWhichIsA("Decal", true)
	if decal then
		decal.Name = "face"
		decal.Face = Enum.NormalId.Front
		decal.Parent = head
	end
	faceAsset:Destroy()

	paint(model, { "LeftLowerArm", "RightLowerArm" }, look.cuffs or look.sleeves)
	paint(model, { "LeftHand", "RightHand" }, look.hands or look.skin)
	paint(model, { "LeftLowerLeg", "RightLowerLeg" }, look.shins or look.pants)
	paint(model, { "LeftFoot", "RightFoot" }, look.boots)

	local outfit = Instance.new("Model")
	outfit.Name = "Outfit"
	look.extras(model, outfit)
	outfit.Parent = model
	return model
end

function L.build(name: string): Model
	local look = LOOKS[name]
	assert(look, `no look for {name}`)
	return L.buildLook(name, look)
end

local function generatedBackup(): Folder
	local root = ServerStorage:FindFirstChild("NPCBackup")
	if root == nil then
		root = Instance.new("Folder")
		root.Name = "NPCBackup"
		root.Parent = ServerStorage
	end
	local folder = root:FindFirstChild("Generated")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "Generated"
		folder.Parent = root
	end
	return folder :: Folder
end

-- Feet bottom of a rig (its body parts only).
local function feet(model: Model): number
	local lowest = math.huge
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
		end
	end
	return lowest
end

-- Welds the item (or weapon) `id` into the right hand.
local function holdProp(model: Model, id: string)
	local items = ReplicatedStorage.PlaceAssets.Items
	if items:FindFirstChild(id) then
		N.hold(model, id)
		return
	end
	local weapon = ReplicatedStorage.Assets.Weapons:FindFirstChild(id)
	if weapon == nil then
		warn(`[NpcLooks] no item or weapon {id}`)
		return
	end
	-- NpcKit.hold reads PlaceAssets.Items: lend it a copy for a moment.
	local temp = weapon:Clone() :: Model
	temp.PrimaryPart = temp.PrimaryPart or temp:FindFirstChild("Handle") :: BasePart
	temp.Parent = items
	N.hold(model, id)
	temp:Destroy()
end

function L.replace(name: string): Model
	local old = workspace.NPCs:FindFirstChild(name) :: Model
	assert(old, `Workspace.NPCs.{name} not found`)
	local oldRoot = old:FindFirstChild("HumanoidRootPart") :: BasePart
	local model = L.build(name)
	N.place(model, {
		name = name,
		cframe = oldRoot.CFrame,
		groundY = feet(old),
	})
	local prop = LOOKS[name].prop
	if prop then
		holdProp(model, prop)
	end
	for key, value in old:GetAttributes() do
		if key ~= "NpcLook" then
			model:SetAttribute(key, value)
		end
	end
	if old:GetAttribute("NpcLook") then
		old:Destroy() -- an earlier build of this tool
	else
		old.Parent = generatedBackup()
	end
	return model
end

-- Market folk (VENDORS[i]) standing at `cframe` (facing its look
-- direction) on the ground at `groundY`, optionally holding an item, in
-- Workspace.NPCs with MarketFolk = true (and no NpcId: they only idle).
function L.placeFolk(i: number, name: string, cframe: CFrame, groundY: number, prop: string?): Model
	local look = VENDORS[(i - 1) % #VENDORS + 1]
	local model = L.buildLook(name, look)
	N.place(model, { name = name, cframe = cframe, groundY = groundY })
	if prop then
		holdProp(model, prop)
	end
	model:SetAttribute("MarketFolk", true)
	return model
end

function L.replaceAll(): { string }
	local done = {}
	for name in LOOKS do
		if workspace.NPCs:FindFirstChild(name) then
			L.replace(name)
			table.insert(done, name)
		end
	end
	return done
end

return L
