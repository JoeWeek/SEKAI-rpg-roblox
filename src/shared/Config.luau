--!strict
-- Tunable game values. NOTE: this replicates to clients, so nothing secret
-- goes here, and the server never trusts a value a client reports back.

local Types = require(script.Parent.Types)

type SkillName = Types.SkillName
type StatName = Types.StatName
type ClassName = Types.ClassName
type AttributeName = Types.AttributeName

-- The stats each skill's levels raise (Fishing raises two).
local SKILL_STATS: { [SkillName]: { StatName } } = {
	Combat = { "Strength" },
	Farming = { "Health" },
	Mining = { "Defense" },
	Foraging = { "Speed" },
	Artisanry = { "Intelligence" }, -- provisional
	Fishing = { "CritDamage", "CritChance" },
}
for _, stats in SKILL_STATS do
	table.freeze(stats)
end
table.freeze(SKILL_STATS)

-- Skill list in display order.
local SKILLS: { SkillName } = { "Combat", "Farming", "Mining", "Foraging", "Artisanry", "Fishing" }
table.freeze(SKILLS)

-- Stat list in display order.
local STATS: { StatName } = {
	"Damage",
	"Strength",
	"Health",
	"Defense",
	"Mana",
	"Intelligence",
	"Speed",
	"CritChance",
	"CritDamage",
}
table.freeze(STATS)

-- Stat names as players read them (a stat not listed shows its id).
local STAT_LABELS: { [StatName]: string } = {
	CritChance = "Crit Chance",
	CritDamage = "Crit Damage",
}
table.freeze(STAT_LABELS)

-- The stats that are percentages. The others (Damage, Health, Mana) are
-- always flat numbers. Everything that raises a stat, flat or %, is simply
-- added to it. What the percentages do (see StatMath):
--   Strength      Damage is multiplied by 100% + Strength
--   Defense       Health lasts 100% + Defense as long: hits are divided by it
--   Intelligence  Mana is multiplied by 100% + Intelligence
--   Speed         WALK_SPEED is multiplied by 100% + Speed
--   CritChance    chance that a hit is a critical hit (at most 100)
--   CritDamage    extra damage a critical hit deals (50 = 1.5x)
local PERCENT_STATS: { [StatName]: boolean } = {
	Strength = true,
	Defense = true,
	Intelligence = true,
	Speed = true,
	CritChance = true,
	CritDamage = true,
}
table.freeze(PERCENT_STATS)

-- Classes a new character can pick.
local CLASSES: { ClassName } = { "Warrior" }
table.freeze(CLASSES)

-- The stats each class starts with. Skill levels, ability points and worn
-- gear add to them. A weapon's damage replaces this Damage (it's only for
-- bare hands), and Health also gets CHAR_HP_PER_LEVEL per character level.
local CLASS_BASE_STATS: { [ClassName]: Types.Stats } = {
	Warrior = {
		Damage = 10,
		Strength = 0,
		Health = 100,
		Defense = 10,
		Mana = 100,
		Intelligence = 0,
		Speed = 0,
		CritChance = 5,
		CritDamage = 50,
	},
}
table.freeze(CLASS_BASE_STATS)

-- What each level of a stat's linked skill adds to it.
local STAT_PER_SKILL_LEVEL: { [StatName]: number } = {
	Strength = 2.5, -- % from Combat
	Health = 5, -- HP from Farming, as much as a character level
	Defense = 1, -- % from Mining
	Speed = 0.5, -- % from Foraging; Foraging 100 walks at 24 * 1.5 = 36
	Intelligence = 2.5, -- % from Artisanry (provisional)
	CritDamage = 2.5, -- % from Fishing; Fishing 100 = 50 + 250 = 300% extra on a crit
	CritChance = 0.2, -- % from Fishing; Fishing 100 = 5 + 20 = 25% of hits crit
}
table.freeze(STAT_PER_SKILL_LEVEL)

-- What players spend ability points (AP) on, in display order.
local ATTRIBUTES: { AttributeName } =
	{ "Strength", "Vitality", "Agility", "Intelligence", "Dexterity" }
table.freeze(ATTRIBUTES)

-- What each point adds to the character's stats. Each class has its own.
-- Strength is a Warrior's best way to hit harder. Dexterity only makes crits
-- more frequent and bigger: on average it does about 6 to 13% less damage than
-- the same points in Strength up to character level 30, and catches up around
-- 50 (sim/scaling.py in the project's balance files).
local CLASS_ATTRIBUTES: { [ClassName]: { [AttributeName]: { [StatName]: number } } } = {
	Warrior = {
		Strength = { Strength = 2 },
		Vitality = { Health = 3 },
		Agility = { Speed = 1 },
		Intelligence = { Intelligence = 3 },
		Dexterity = { CritChance = 0.5, CritDamage = 1 },
	},
}
for _, attributes in CLASS_ATTRIBUTES do
	for _, stats in attributes do
		table.freeze(stats)
	end
	table.freeze(attributes)
end
table.freeze(CLASS_ATTRIBUTES)

-- AP from character levels: +1 for every level up to PER_LEVEL_UNTIL,
-- plus 1 bonus AP at each BONUS_AT level (55 AP by level 50).
local CHAR_AP: { PER_LEVEL_UNTIL: number, BONUS_AT: { number } } = {
	PER_LEVEL_UNTIL = 50,
	BONUS_AT = { 10, 20, 30, 40, 50 },
}
table.freeze(CHAR_AP.BONUS_AT)
table.freeze(CHAR_AP)

-- Taking every spent AP back out of the attributes, to spend it again. Free
-- while the character is below level FREE_BELOW; from then on it costs
-- COINS_PER_POINT for each point (1,100 coins at level 10, 5,500 at 50; a
-- repeat dungeon clear pays 5,000).
local AP_RESET: { FREE_BELOW: number, COINS_PER_POINT: number } = {
	FREE_BELOW = 10,
	COINS_PER_POINT = 100,
}
table.freeze(AP_RESET)

-- What's sold for Robux: developer product ids from the Creator Dashboard
-- (Monetization > Developer Products > ... > Copy Asset ID). They must belong
-- to this game. 0 = not made yet, so not for sale.
local PRODUCTS: { CharacterSlot: number } = {
	CharacterSlot = 3754835820, -- one more character slot, for good
}
table.freeze(PRODUCTS)

-- Rules for activity XP (see Shared/Progression/Activities).
local CHAR_XP_RULES: {
	OUTLEVEL_GAP: number,
	OUTLEVEL_PENALTY_PER_LEVEL: number,
	OUTLEVEL_FLOOR: number,
	PARTY_BONUS_PER_MEMBER: number,
	PARTY_BONUS_MAX: number,
} =
	{
		-- Content more than OUTLEVEL_GAP levels below the player loses
		-- OUTLEVEL_PENALTY_PER_LEVEL of its XP per extra level, down to OUTLEVEL_FLOOR.
		OUTLEVEL_GAP = 10,
		OUTLEVEL_PENALTY_PER_LEVEL = 0.1,
		OUTLEVEL_FLOOR = 0.1,
		-- +10% per extra party member, at most +30% (a party of 4).
		PARTY_BONUS_PER_MEMBER = 0.1,
		PARTY_BONUS_MAX = 0.3,
	}
table.freeze(CHAR_XP_RULES)

-- Character level each feature unlocks at.
local UNLOCK_LEVELS: { [Types.Feature]: number } = {
	DailyQuests = 5,
	CollectionLog = 5,
	Parties = 8,
	Bazaar = 10,
	AuctionHouse = 15,
	WorldBosses = 35,
	HardModeDungeons = 50,
}
table.freeze(UNLOCK_LEVELS)

-- Stamina and mana. The mana bar's size is the Mana stat times 100% +
-- Intelligence, so Artisanry and Intelligence points make it bigger.
-- What each ability costs is its manaCost in Combat/WarriorKit.
local VITALS = {
	MAX_STAMINA = 100,
	STAMINA_REGEN = 25, -- per second, once STAMINA_REGEN_DELAY has passed
	STAMINA_REGEN_DELAY = 0.8, -- seconds after spending any stamina
	SPRINT_STAMINA_PER_SECOND = 12, -- a full bar lasts about 8 seconds
	-- Run dry and you can't sprint again until stamina is back up to this.
	SPRINT_RESTART_STAMINA = 20,
	DODGE_STAMINA_COST = 25,
	MAX_MANA = 100, -- until the character's stats are worked out
	-- % of the bar per second, so any bar fills in 17 s: 6 mana a second for a
	-- new character.
	MANA_REGEN_PERCENT = 6,
}
table.freeze(VITALS)

-- Joseph's running, sprinting and sword idle animations (Moon Animator 2),
-- played on your own character (see Client/Movement/Locomotion).
local LOCOMOTION_ANIMATIONS = {
	RUN_ID = "rbxassetid://73216431558542",
	SPRINT_ID = "rbxassetid://106260198067641",
	-- Pose held while you stand still with the sword drawn. Export it with
	-- Looped on: Roblox doesn't send a Looped change made in code to other
	-- players, so a one-shot pose would snap back to Roblox's idle for them.
	SWORD_IDLE_ID = "rbxassetid://118039052263965",
	-- The walk speed each one plays at its normal speed at: SEKAI's walk and
	-- sprint at Foraging 0. Faster or slower than that (Foraging, a swing's
	-- slow, a half-tilted thumbstick) it plays faster or slower to match,
	-- within MIN_RATE and MAX_RATE times its normal speed.
	RUN_SPEED = 24,
	SPRINT_SPEED = 40,
	MIN_RATE = 0.5,
	MAX_RATE = 1.5,
	-- Where the sprint's cycle is (0..1) when the run's is at its start, so
	-- the legs line up while one blends into the other. Both lift the left
	-- knee highest there: the run at the start, the sprint halfway through.
	SPRINT_PHASE_OFFSET = 0.5,
	-- Seconds to blend between standing, moving and the air: the run in
	-- and out, and the sword idle pose in and out.
	FADE_TIME = 0.15,
}
table.freeze(LOCOMOTION_ANIMATIONS)

-- Items and the bag (see Shared/Items and InventoryService).
local ITEMS = {
	BAG_SLOTS = 60, -- the Inventory shows them as 10 x 6
	HOTBAR_SLOTS = 10, -- keys 1-9 and 0; slot 1 is always the weapon
	-- Most of one item a bag slot holds, unless the item says otherwise.
	-- Gear and tools never stack.
	DEFAULT_STACK = 99,
	-- Dropped items lie on the ground for DROP_LIFETIME seconds. For the
	-- first DROP_PRIVATE_TIME only the player who dropped them can pick
	-- them up (so a slip of the mouse isn't a gift to a passer-by).
	DROP_PRIVATE_TIME = 60,
	DROP_LIFETIME = 180,
	DROP_PICKUP_DISTANCE = 10, -- studs
}
table.freeze(ITEMS)

-- Character level each region opens at. Region 1 is the starting village.
local REGION_LEVELS: { number } = { 0, 15, 30, 45, 60, 75 }
table.freeze(REGION_LEVELS)

-- Tool tiers: the gear ladder for gathering tools. A tool of tier N breaks
-- resources of tier N + GATHERING.TIER_REACH and below, so the NPCs' starter
-- tools (tier 0) break tier 0 and I resources, copper tools (tier I) break
-- up to tier II, and so on. Nothing is locked behind a skill level: a
-- tougher resource needs a stronger tool instead. Alloys will add stronger
-- metals later. Index = tier, value = the metal's name for messages.
local TOOL_TIERS: { [number]: string } = {
	[0] = "Starter",
	[1] = "Copper",
	[2] = "Bronze",
	[3] = "Iron",
	[4] = "Gold",
}
table.freeze(TOOL_TIERS)

-- Gathering nodes (GatheringService). Every node is shared by the whole
-- server: hold the right tool from your hotbar and left-click it. The swing
-- that breaks it sends its items flying into that player's bag, the node
-- vanishes for everyone, and it grows back `regrow` seconds later.
--
--   tool    the Tool kind that works on it (the item's `tool` in ItemDefs)
--   skill   the skill it trains
--   tier    how tough it is: the held tool's tier must reach it (see
--           TOOL_TIERS). Hand-picked forage ignores it.
--   hits    swings it takes to break
--   item    what it gives, `amount` = { min, max }
--   parts   name of the parts that vanish ("Ore" on the ore rocks, "Crop"
--           on crops); nil = the whole model vanishes
--   growsUp true: it grows back up out of the ground (crops); otherwise
--           the parts swell back in place (ore, berries, apples)
--   regrowMax  if set, each regrow takes a random time between `regrow`
--           and this
--   vanish  true: when it breaks the WHOLE node goes (every part, not just
--           `parts`) and stops colliding until it grows back (every ore rock)
--   youngAt crops: share of the regrow time after which a young, unripe
--           plant shows where it was cut (the node's "Young" attribute;
--           Client CropController draws it). It can't be harvested until
--           it's full grown again.
--   box     name of the part whose box counts for reach and aim (a tree's
--           "Collider", the invisible cylinder in its trunk, so neither its
--           canopy nor its branches count); nil = the whole model
--   tool "Hand"  picked by hand with the interact key (a "Pick" prompt)
--           instead of swung at
--   chop    fruit trees: they can also be chopped down with an axe (see
--           ChopSpec). The felling swing gives the logs and whatever fruit
--           is still on the tree, and it grows back in stages like an oak.
--   stages  trees: after the swing that fells it, the node goes through
--           these stages (each lasting `seconds`) and is full grown again
--           after the last one. Its "Stage" attribute names the current
--           stage ("Mature" when it can be chopped); Client TreeController
--           draws them. Some trees start the server part-grown.
--
-- XP is balanced by time, not by node: steady work at any skill's first
-- resources pays roughly 13,000 to 20,000 XP an hour, so skill level 10
-- takes about an hour. Crops fall in one quick cut, so each pays little.
--
-- In the place, a node is a Model with the CollectionService tag
-- "GatherNode" and a NodeType attribute naming one of these.
export type GatherNodeType = {
	label: string,
	tool: string,
	skill: SkillName,
	tier: number,
	hits: number,
	xp: number,
	item: string,
	amount: { number },
	regrow: number,
	parts: string?,
	growsUp: boolean?,
	regrowMax: number?,
	vanish: boolean?,
	youngAt: number?,
	box: string?,
	stages: { GrowthStage }?,
	chop: ChopSpec?,
}

export type GrowthStage = {
	name: string,
	seconds: number,
}

-- Chopping down a tree that's gathered some other way (fruit trees): the
-- tool and tier it needs, the swings it takes, what it gives (on top of the
-- fruit still on it) and the stages it grows back through.
export type ChopSpec = {
	tool: string,
	tier: number,
	hits: number,
	skill: SkillName,
	xp: number,
	item: string,
	amount: { number },
	stages: { GrowthStage },
}

-- Felled trees: a stump, then a sapling, then a young tree, then full grown.
local TREE_STAGES: { GrowthStage } = {
	{ name = "Stump", seconds = 60 },
	{ name = "Sapling", seconds = 120 },
	{ name = "Young", seconds = 180 },
}
for _, stage in TREE_STAGES do
	table.freeze(stage)
end
table.freeze(TREE_STAGES)

-- Fruit trees come down to a copper axe (tier I) or better.
local FRUIT_TREE_CHOP: ChopSpec = {
	tool = "Axe",
	tier = 2,
	hits = 4,
	skill = "Foraging",
	xp = 24,
	item = "Logs",
	amount = { 1, 2 },
	stages = TREE_STAGES,
}
table.freeze(FRUIT_TREE_CHOP.amount)
table.freeze(FRUIT_TREE_CHOP)

local GATHER_NODES: { [string]: GatherNodeType } = {
	CopperRock = {
		label = "Copper Rock",
		tool = "Pickaxe",
		skill = "Mining",
		tier = 1,
		hits = 3,
		xp = 25,
		item = "CopperOre",
		amount = { 1, 2 },
		regrow = 30,
		parts = "Ore",
		vanish = true,
	},
	CoalRock = {
		label = "Coal Rock",
		tool = "Pickaxe",
		skill = "Mining",
		tier = 0,
		hits = 3,
		xp = 20,
		item = "Coal",
		amount = { 1, 3 },
		regrow = 30,
		parts = "Ore",
		vanish = true,
	},
	-- Only in the mine cave (Workspace.MineCave.IronVeins), one vein per far
	-- pocket.
	IronRock = {
		label = "Iron Vein",
		tool = "Pickaxe",
		skill = "Mining",
		tier = 2,
		hits = 4,
		xp = 45,
		item = "IronOre",
		amount = { 1, 2 },
		regrow = 40,
		parts = "Ore",
		vanish = true,
	},
	Wheat = {
		label = "Wheat",
		tool = "Sickle",
		skill = "Farming",
		tier = 2,
		hits = 1,
		xp = 5,
		item = "Wheat",
		amount = { 1, 2 },
		regrow = 45,
		parts = "Crop",
		growsUp = true,
		youngAt = 0.5,
	},
	Corn = {
		label = "Corn",
		tool = "Sickle",
		skill = "Farming",
		tier = 1,
		hits = 1,
		xp = 4,
		item = "Corn",
		amount = { 1, 2 },
		regrow = 45,
		parts = "Crop",
		growsUp = true,
		youngAt = 0.5,
	},
	BerryBush = {
		label = "Berry Bush",
		tool = "Sickle",
		skill = "Foraging",
		tier = 0,
		hits = 2,
		xp = 12,
		item = "Berries",
		amount = { 2, 4 },
		regrow = 40,
		parts = "Berry",
	},
	AppleTree = {
		label = "Apple Tree",
		tool = "Sickle",
		skill = "Farming",
		tier = 0,
		hits = 2,
		xp = 12,
		item = "Apple",
		amount = { 1, 3 },
		regrow = 60,
		parts = "Fruit",
		chop = FRUIT_TREE_CHOP,
	},
	-- Trees (the axe), all over the map. The small oaks are the soft wood
	-- the starter axe can cut (tier I); old oaks need a copper axe.
	Oak = {
		label = "Oak Tree",
		tool = "Axe",
		skill = "Foraging",
		tier = 1,
		hits = 4,
		xp = 26,
		item = "Logs",
		amount = { 1, 3 },
		regrow = 0,
		box = "Collider",
		stages = TREE_STAGES,
	},
	OldOak = {
		label = "Old Oak",
		tool = "Axe",
		skill = "Foraging",
		tier = 2,
		hits = 7,
		xp = 50,
		item = "Logs",
		amount = { 3, 5 },
		regrow = 0,
		box = "Collider",
		stages = TREE_STAGES,
	},
	-- Picked by hand in the woods (the interact key).
	BlackberryBramble = {
		label = "Blackberry Bramble",
		tool = "Hand",
		skill = "Foraging",
		tier = 0,
		hits = 1,
		xp = 15,
		item = "Blackberries",
		amount = { 2, 4 },
		regrow = 120,
		regrowMax = 240,
		parts = "Berry",
	},
	ElderberryShrub = {
		label = "Elderberry Shrub",
		tool = "Hand",
		skill = "Foraging",
		tier = 0,
		hits = 1,
		xp = 25,
		item = "Elderberries",
		amount = { 2, 3 },
		regrow = 150,
		regrowMax = 240,
		parts = "Berry",
	},
	WildPlumTree = {
		label = "Wild Plum Tree",
		tool = "Hand",
		skill = "Foraging",
		tier = 0,
		hits = 1,
		xp = 15,
		item = "WildPlum",
		amount = { 1, 3 },
		regrow = 120,
		regrowMax = 240,
		parts = "Fruit",
		chop = FRUIT_TREE_CHOP,
	},
}
for _, node in GATHER_NODES do
	table.freeze(node.amount)
	table.freeze(node)
end
table.freeze(GATHER_NODES)

-- Joseph's swing animation for each tool kind (Moon Animator 2, Dec 16).
-- The tool lands on the animation's HIT_EVENT (a keyframe or marker of
-- that name, any case), and holding the button swings again once the
-- animation ends. They move the whole body, so you walk at SWING_SLOW of
-- your speed while one plays (feet would slide otherwise). A tool kind not listed
-- swings with the arm swing made in code (Client/Combat/MoveAnimator
-- "ToolSwing"), landing HIT_DELAY after the click, every SWING_COOLDOWN.
-- Where each tool sits in the hand for these: Shared/Items/ToolGrips.
local SWING_ANIMATIONS: { [string]: string } = {
	Sickle = "rbxassetid://96525865074076", -- harvesting (crops, bushes, fruit)
	Axe = "rbxassetid://125724730349984", -- cutting trees
	Pickaxe = "rbxassetid://119427127647589", -- mining
}
table.freeze(SWING_ANIMATIONS)

local GATHERING = {
	NODES = GATHER_NODES,
	SWING_COOLDOWN = 0.6, -- seconds between code-made tool swings (hold left click to keep swinging)
	HIT_DELAY = 0.2, -- seconds from the click to a code-made swing landing
	-- How close you must be: studs from your character to the node's edge.
	REACH = 6,
	-- A node nobody has hit for this many seconds heals back to full hits.
	HEAL_AFTER = 10,
	-- A tool breaks resources up to this many tiers above its own.
	TIER_REACH = 1,
	-- Joseph's tool swing animation (Moon Animator 2). Empty = the arm swing
	-- made in code (Client/Combat/MoveAnimator "ToolSwing").
	SWING_ANIMATION_ID = "",
	SWING_ANIMATIONS = SWING_ANIMATIONS,
	HIT_EVENT = "hit",
	SWING_SLOW = 0.3,
}
table.freeze(GATHERING)

-- Making things: ore into bars at the furnace, bars into gear at the Smith.
-- Making one takes `seconds`, uses up its `inputs` when it's done and gives
-- Artisanry XP.
export type CraftRecipe = {
	item: string, -- what it makes (one of it)
	inputs: { { item: string, count: number } },
	xp: number,
	seconds: number,
}

-- Smelting at the furnace by the mine (the Smelter's FurnaceMouth). Hold
-- the interact key there to open the Furnace window, then pick a bar and
-- how many. Needs the Smith's lesson. Every bar takes 1 coal.
local SMELTING: { CraftRecipe } = {
	{
		item = "CopperBar",
		inputs = { { item = "CopperOre", count = 2 }, { item = "Coal", count = 1 } },
		xp = 30,
		seconds = 2,
	},
	{
		item = "IronBar",
		inputs = { { item = "IronOre", count = 2 }, { item = "Coal", count = 1 } },
		xp = 60,
		seconds = 3,
	},
}

-- Forging at the Smith's anvil: he makes things out of what you bring and
-- never sells anything. In the order his window lists them.
local FORGING: { CraftRecipe } = {
	-- The first Warrior build: the Copper Sword and the leather set. The
	-- leather comes from the castle's ghosts, so the set is what you make
	-- between your first fights there and the dungeon.
	{
		item = "CopperSword",
		inputs = { { item = "CopperBar", count = 4 }, { item = "Logs", count = 2 } },
		xp = 120,
		seconds = 4,
	},
	{
		item = "LeatherCap",
		inputs = { { item = "Leather", count = 3 }, { item = "CopperBar", count = 1 } },
		xp = 60,
		seconds = 4,
	},
	{
		item = "LeatherTunic",
		inputs = { { item = "Leather", count = 5 }, { item = "CopperBar", count = 1 } },
		xp = 100,
		seconds = 4,
	},
	{
		item = "LeatherLeggings",
		inputs = { { item = "Leather", count = 4 }, { item = "CopperBar", count = 1 } },
		xp = 80,
		seconds = 4,
	},
	{
		item = "LeatherBoots",
		inputs = { { item = "Leather", count = 3 }, { item = "CopperBar", count = 1 } },
		xp = 60,
		seconds = 4,
	},
	-- Tools, then everything else.
	{
		item = "CopperPickaxe",
		inputs = { { item = "CopperBar", count = 3 }, { item = "Logs", count = 2 } },
		xp = 100,
		seconds = 4,
	},
	{
		item = "CopperAxe",
		inputs = { { item = "CopperBar", count = 3 }, { item = "Logs", count = 2 } },
		xp = 100,
		seconds = 4,
	},
	{
		item = "CopperSickle",
		inputs = { { item = "CopperBar", count = 2 }, { item = "Logs", count = 1 } },
		xp = 80,
		seconds = 4,
	},
	{
		item = "CopperRing",
		inputs = { { item = "CopperBar", count = 3 }, { item = "Ectoplasm", count = 5 } },
		xp = 90,
		seconds = 4,
	},
	{
		item = "WoodenBuckler",
		inputs = { { item = "Logs", count = 6 }, { item = "IronBar", count = 1 } },
		xp = 100,
		seconds = 4,
	},
	{
		item = "SteelLongsword", -- the Iron Sword
		inputs = { { item = "IronBar", count = 6 }, { item = "Logs", count = 2 } },
		xp = 240,
		seconds = 6,
	},
	{
		item = "IronHelm",
		inputs = { { item = "IronBar", count = 4 } },
		xp = 180,
		seconds = 6,
	},
}

for _, recipes in { SMELTING, FORGING } do
	for _, recipe in recipes do
		for _, input in recipe.inputs do
			table.freeze(input)
		end
		table.freeze(recipe.inputs)
		table.freeze(recipe)
	end
	table.freeze(recipes)
end

local FURNACE = {
	MAX_BATCH = 50, -- most bars one press of Smelt can queue
	-- Studs from the furnace you can be and keep smelting. Walk further and
	-- the batch stops. Nothing is lost: a bar only uses its ore when done.
	REACH = 18,
}
table.freeze(FURNACE)

local FORGE = {
	REACH = 18, -- studs from the Smith, the same way
}
table.freeze(FORGE)

-- Fishing (FishingService, Client/Controllers/FishingController). Hold a
-- rod from your hotbar, hold left click to wind up and let go to cast; the
-- bobber has to land on water. After BITE_WAIT seconds a fish bites: click
-- within HOOK_WINDOW to hook it. Then the catch minigame (Shared/Fishing/
-- Minigame): hold the button to lift the catch bar, let go and it sinks.
-- The catch meter fills while the fish is inside the bar and drains while
-- it's out. Full = caught, empty = it got away.
--
-- The lake's fish (the item ids are in Items/Catalog/Fish). Each region's
-- water will get its own list; in this one the Ghostfin Eel is the rarest
-- and most valuable catch.
--   weight   its share of the bites, in % (they add up to 100)
--   xp       Fishing XP for landing it
--   speed    how fast it can swim up and down the meter (meters per second;
--            the meter is 1 tall)
--   dart     how often it darts to a new spot (times per second)
--   pull     how quickly the catch meter fills while it's in the bar (1 = normal;
--            stubborn fish take longer)
export type FishType = {
	item: string,
	weight: number,
	xp: number,
	speed: number,
	dart: number,
	pull: number,
}

local FISH: { FishType } = {
	{ item = "Perch", weight = 50, xp = 45, speed = 0.45, dart = 0.35, pull = 1.15 },
	{ item = "BrookTrout", weight = 25, xp = 60, speed = 0.7, dart = 0.6, pull = 1 },
	{ item = "SilverPike", weight = 15, xp = 100, speed = 1.0, dart = 1.1, pull = 0.95 },
	{ item = "MossbackCarp", weight = 7, xp = 150, speed = 0.6, dart = 0.5, pull = 0.6 },
	{ item = "GhostfinEel", weight = 3, xp = 300, speed = 1.35, dart = 1.8, pull = 0.85 },
}
for _, fish in FISH do
	table.freeze(fish)
end
table.freeze(FISH)

local FISHING = {
	FISH = FISH,
	BITE_WAIT = { 3, 10 }, -- seconds from the bobber landing to a bite
	HOOK_WINDOW = 1.0, -- seconds to click once a fish bites
	-- How far the bobber flies: from a quick tap to a full wind-up.
	CAST_MIN = 8,
	CAST_MAX = 28,
	CAST_WINDUP = 0.9, -- seconds to wind up fully
	-- The catch bar's height as a share of the meter: BAR_BASE at Fishing 0,
	-- + BAR_PER_LEVEL per level, at most BAR_MAX.
	BAR_BASE = 0.22,
	BAR_PER_LEVEL = 0.0018,
	BAR_MAX = 0.42,
	-- The catch meter starts at PROGRESS_START, fills at PROGRESS_GAIN per
	-- second (times the fish's pull) and drains at PROGRESS_DRAIN.
	PROGRESS_START = 0.3,
	PROGRESS_GAIN = 0.28,
	PROGRESS_DRAIN = 0.2,
	-- Walk this far from your bobber and the line is reeled in.
	LINE_LENGTH = 40,
}
table.freeze(FISHING)

-- NPCs and other things you walk up to (and dropped items): the key that
-- talks, uses or picks up (E is the Warrior's Slam and F the Throw). D-pad
-- right on a gamepad. G is only the default: players can change it in
-- Menu -> Controls, so every such prompt carries TAG and the client swaps
-- in the player's own key (PromptController).
local INTERACT = {
	KEY = Enum.KeyCode.G,
	TAG = "InteractPrompt",
	GAMEPAD_KEY = Enum.KeyCode.DPadRight,
	DISTANCE = 10, -- studs
}
table.freeze(INTERACT)

-- NPC animations. Empty = made in code until Joseph animates them.
local NPC_ANIMATIONS = {
	-- The Smith's hammering loop at the anvil (Looped on).
	SMITH_HAMMER_ID = "",
	-- Standing idle for every NPC (Roblox's own R15 idle until then).
	IDLE_ID = "rbxassetid://507766666",
	-- The idle while someone talks to them: Roblox's calm one, which keeps
	-- their eyes on you (the one above looks around).
	TALK_ID = "rbxassetid://507766388",
}
table.freeze(NPC_ANIMATIONS)

local Config = {
	SKILLS = SKILLS,
	-- Which stat each skill boosts.
	SKILL_STATS = SKILL_STATS,
	STATS = STATS,
	STAT_LABELS = STAT_LABELS,
	PERCENT_STATS = PERCENT_STATS,
	CLASSES = CLASSES,
	ATTRIBUTES = ATTRIBUTES,
	CLASS_ATTRIBUTES = CLASS_ATTRIBUTES,

	-- Skills and stats
	MAX_SKILL_LEVEL = 100,
	-- Skills start at level 0. XP to go from level L to L + 1 =
	-- XP_CURVE_BASE * (L + 1) ^ XP_CURVE_EXPONENT
	XP_CURVE_BASE = 100,
	XP_CURVE_EXPONENT = 1.5,
	CLASS_BASE_STATS = CLASS_BASE_STATS,
	STAT_PER_SKILL_LEVEL = STAT_PER_SKILL_LEVEL,
	-- Studs a second with 0% Speed (Roblox's default is 16).
	WALK_SPEED = 24,

	-- Character level: its own progression, separate from skills.
	MAX_CHAR_LEVEL = 200, -- for now; may rise if the game turns out too easy
	-- Characters start at level 0. XP to go from level L to L + 1 =
	-- CHAR_XP_BASE * (L + 1) ^ CHAR_XP_EXPONENT
	CHAR_XP_BASE = 100,
	CHAR_XP_EXPONENT = 1.5,
	-- Activity XP = activity base * (content level) ^ CHAR_REWARD_GROWTH
	CHAR_REWARD_GROWTH = 0.5,
	CHAR_XP_RULES = CHAR_XP_RULES,
	-- Each skill level-up gives SKILL_LEVEL_UP_CHAR_XP * sqrt(new skill level)
	-- character XP. Reaching the max skill level also gives
	-- SKILL_MASTERY_CHAR_LEVELS whole levels' worth, so maxing a skill
	-- always levels the character up.
	SKILL_LEVEL_UP_CHAR_XP = 400,
	SKILL_MASTERY_CHAR_LEVELS = 1,
	CHAR_HP_PER_LEVEL = 5, -- flat HP per character level
	CHAR_AP = CHAR_AP,
	AP_RESET = AP_RESET,
	UNLOCK_LEVELS = UNLOCK_LEVELS,
	REGION_LEVELS = REGION_LEVELS,

	-- Sprint (Left Shift). Multiplies the Speed stat's walk speed, so it
	-- grows with Foraging. Sprint = 2.5x Roblox's default walk (16), which
	-- is 2.5 / 1.5 of SEKAI's walk: 24 -> 40 at Foraging 0, 36 -> 60 at
	-- Foraging 100. Sprinting costs stamina (see VITALS).
	SPRINT_SPEED_MULTIPLIER = 2.5 / 1.5,
	SPRINT_FOV_BOOST = 10, -- the camera widens by this many degrees (70 -> 80)
	SPRINT_RAMP_TIME = 0.5, -- seconds to speed up to a sprint, and to slow back down
	-- Running, sprinting and sword idle animations. The run blends into the
	-- sprint over SPRINT_RAMP_TIME as you speed up, and back as you slow down.
	LOCOMOTION_ANIMATIONS = LOCOMOTION_ANIMATIONS,

	-- Stamina and mana (VitalsService). Both refill on their own. Stamina
	-- pays for sprinting and dodging, mana for abilities.
	VITALS = VITALS,

	-- Bag size, stacking and dropped items.
	ITEMS = ITEMS,
	-- Gathering, smelting, forging, NPCs (see the tables above).
	GATHERING = GATHERING,
	TOOL_TIERS = TOOL_TIERS,
	SMELTING = SMELTING,
	FURNACE = FURNACE,
	FORGING = FORGING,
	FORGE = FORGE,
	FISHING = FISHING,
	INTERACT = INTERACT,
	NPC_ANIMATIONS = NPC_ANIMATIONS,

	-- true: spawn practice enemies in front of the spawn point every
	-- playtest (see TestArena). Off so the world stays clear for building;
	-- in Studio, type /arena in chat to spawn them on demand.
	TEST_ARENA = false,

	PRODUCTS = PRODUCTS,

	-- Saving
	FREE_CHARACTER_SLOTS = 2,
	MAX_CHARACTER_SLOTS = 10, -- hard cap, including bought slots
	AUTOSAVE_INTERVAL = 60, -- seconds
	-- DataStore that holds every account. Studio playtests use a separate
	-- "<name>_Studio" store so testing can't touch real players' saves.
	DATASTORE_NAME = "SEKAI_Accounts",
}
table.freeze(Config)

return Config
