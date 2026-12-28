--!strict
-- Every quest: who gives it, what to do, who to go back to and what it
-- pays. What the NPCs say about each one is in QuestTalks; the rules (what's
-- open, what's finished) are in QuestLogic; the server runs them in
-- QuestService.
--
-- Character XP isn't written here: a Story quest pays the StoryQuest
-- activity (a finale StoryFinale), a Side quest SideQuest, at the quest's
-- `level` (Shared/Progression/Activities).
--
-- An objective:
--   kind    Talk     meet an NPC                      ids = { NpcId }
--           Have     carry items (worn counts too)    ids = { itemId }
--           Gain     gather, make or catch that many since taking the quest
--                    (what's in your bag at the start counts)
--                                                     ids = any of these items
--           Kill     help beat mobs (5% of the damage)  ids = mob types
--           Visit    find a place                     ids = { landmark id }
--           Dungeon  clear it once                    ids = { dungeon id }
--   text    the line on the tracker
--   take    Have only: handed over when you finish the quest
--   where   what the marker points at: an NpcId or a Landmarks spot

export type ObjectiveKind = "Talk" | "Have" | "Gain" | "Kill" | "Visit" | "Dungeon"

export type Objective = {
	kind: ObjectiveKind,
	ids: { string },
	count: number,
	text: string,
	where: string,
	take: boolean?,
}

export type Quest = {
	id: string,
	kind: "Story" | "Side",
	title: string,
	giver: string, -- NpcId
	turnIn: string, -- NpcId
	requires: { string }, -- quests to finish first
	level: number,
	finale: boolean?,
	summary: string, -- the quest window and the quest board
	objectives: { Objective },
	coins: number,
	item: { id: string, count: number }?,
}

local LIST: { Quest } = {
	-- The story, in order ------------------------------------------------------
	{
		id = "LearnToFight",
		kind = "Story",
		title = "Learn to Fight",
		giver = "CombatTrainer",
		turnIn = "CombatTrainer",
		requires = {},
		level = 1,
		summary = "Tyson wants to see how you handle a sword before he trusts you with real trouble.",
		objectives = {
			{
				kind = "Kill",
				ids = { "YardDummy" },
				count = 3,
				text = "Beat training dummies",
				where = "Dummies",
			},
		},
		coins = 25,
	},
	{
		id = "CopperAndCoal",
		kind = "Story",
		title = "Copper and Coal",
		giver = "CombatTrainer",
		turnIn = "Miner",
		requires = { "LearnToFight" },
		level = 1,
		summary = "A practice stick won't stop a ghost. Learn the craft from the Smith, then dig what a real sword is made of.",
		objectives = {
			{
				kind = "Talk",
				ids = { "Smith" },
				count = 1,
				text = "Meet the Smith",
				where = "Smith",
			},
			{
				kind = "Talk",
				ids = { "Miner" },
				count = 1,
				text = "Meet John at the quarry",
				where = "Miner",
			},
			{
				kind = "Gain",
				ids = { "CopperOre" },
				count = 8,
				text = "Mine copper ore",
				where = "CopperRocks",
			},
			{
				kind = "Gain",
				ids = { "Coal" },
				count = 4,
				text = "Mine coal",
				where = "CopperRocks",
			},
		},
		coins = 50,
	},
	{
		id = "FireAndTimber",
		kind = "Story",
		title = "Fire and Timber",
		giver = "Miner",
		turnIn = "Smith",
		requires = { "CopperAndCoal" },
		level = 2,
		summary = "Turn the ore into bars at the furnace by the mine, then get wood for the grip from Oliver's oaks.",
		objectives = {
			{
				kind = "Gain",
				ids = { "CopperBar" },
				count = 4,
				text = "Smelt copper bars",
				where = "Furnace",
			},
			{
				kind = "Talk",
				ids = { "Lumberjack" },
				count = 1,
				text = "Meet Oliver in the west woods",
				where = "Lumberjack",
			},
			{
				kind = "Gain",
				ids = { "Logs" },
				count = 4,
				text = "Chop oak logs",
				where = "Oaks",
			},
		},
		coins = 50,
	},
	{
		id = "TheCopperSword",
		kind = "Story",
		title = "The Copper Sword",
		giver = "Smith",
		turnIn = "CombatTrainer",
		requires = { "FireAndTimber" },
		level = 2,
		summary = "Four bars, two logs and your own two hands. Forge your first real sword at the Smith.",
		objectives = {
			{
				kind = "Have",
				ids = { "CopperSword" },
				count = 1,
				text = "Forge a Copper Sword",
				where = "Smith",
			},
		},
		coins = 75,
		item = { id = "HealthPotion", count = 3 },
	},
	{
		id = "GhostsAtTheGate",
		kind = "Story",
		title = "Ghosts at the Gate",
		giver = "CombatTrainer",
		turnIn = "CombatTrainer",
		requires = { "TheCopperSword" },
		level = 3,
		summary = "The ghosts in the ruined castle are getting bold. Stock up at Flynn's, then push them back.",
		objectives = {
			{
				kind = "Talk",
				ids = { "Storekeeper" },
				count = 1,
				text = "Visit Flynn's General Store",
				where = "Storekeeper",
			},
			{
				kind = "Kill",
				ids = { "Ghost" },
				count = 5,
				text = "Beat ghosts at the castle",
				where = "Ghosts",
			},
		},
		coins = 150,
		item = { id = "HealthPotion", count = 3 },
	},
	{
		id = "TheOldGuard",
		kind = "Story",
		title = "The Old Guard",
		giver = "CombatTrainer",
		turnIn = "CombatTrainer",
		requires = { "GhostsAtTheGate" },
		level = 5,
		summary = "Elite ghosts still guard the castle yards. Beat two of them, then find out what they're guarding.",
		objectives = {
			{
				kind = "Kill",
				ids = { "EliteGhost" },
				count = 2,
				text = "Beat elite ghosts",
				where = "EliteGhosts",
			},
			{
				kind = "Visit",
				ids = { "SummitGate" },
				count = 1,
				text = "Find the gate at the summit",
				where = "SummitGate",
			},
		},
		coins = 300,
		item = { id = "HealthPotion", count = 5 },
	},
	{
		id = "TheCastellan",
		kind = "Story",
		title = "The Castellan",
		giver = "CombatTrainer",
		turnIn = "CombatTrainer",
		requires = { "TheOldGuard" },
		level = 8,
		finale = true,
		summary = "Behind the summit gate, Castellan Morvane still gives the orders. End it, alone or with friends.",
		objectives = {
			{
				kind = "Dungeon",
				ids = { "CastleDungeon" },
				count = 1,
				text = "Clear the castle dungeon",
				where = "SummitGate",
			},
		},
		coins = 1000,
	},

	-- Side quests ----------------------------------------------------------------
	{
		id = "HungryCritters",
		kind = "Side",
		title = "Hungry Critters",
		giver = "Farmer",
		turnIn = "Farmer",
		requires = {},
		level = 1,
		summary = "Billy forgot to feed the animals. Twice. They'd like some corn.",
		objectives = {
			{
				kind = "Have",
				ids = { "Corn" },
				count = 10,
				text = "Bring corn to Billy",
				where = "CornField",
				take = true,
			},
		},
		coins = 60,
	},
	{
		id = "FlourForTheInn",
		kind = "Side",
		title = "Flour for the Inn",
		giver = "Farmer",
		turnIn = "Farmer",
		requires = { "HungryCritters", "TheCopperSword" },
		level = 4,
		summary = "The inn is out of flour, and wheat only gives in to a copper sickle.",
		objectives = {
			{
				kind = "Have",
				ids = { "CopperSickle" },
				count = 1,
				text = "Make a Copper Sickle at the Smith",
				where = "Smith",
			},
			{
				kind = "Have",
				ids = { "Wheat" },
				count = 12,
				text = "Bring wheat to Billy",
				where = "WheatField",
				take = true,
			},
		},
		coins = 150,
	},
	{
		id = "KeepTheHearthWarm",
		kind = "Side",
		title = "Keep the Hearth Warm",
		giver = "Lumberjack",
		turnIn = "Lumberjack",
		requires = {},
		level = 1,
		summary = "The inn burns through firewood faster than Oliver can swing. He'd love a student to help.",
		objectives = {
			{
				kind = "Have",
				ids = { "Logs" },
				count = 10,
				text = "Bring logs to Oliver",
				where = "Oaks",
				take = true,
			},
		},
		coins = 120,
	},
	{
		id = "WhatTheWoodsGive",
		kind = "Side",
		title = "What the Woods Give",
		giver = "Lumberjack",
		turnIn = "Lumberjack",
		requires = { "KeepTheHearthWarm" },
		level = 3,
		summary = "Oliver's next lesson is everything that grows between the trees. Pick it by hand.",
		objectives = {
			{
				kind = "Have",
				ids = { "Blackberries" },
				count = 6,
				text = "Pick blackberries",
				where = "Blackberries",
				take = true,
			},
			{
				kind = "Have",
				ids = { "WildPlum" },
				count = 3,
				text = "Pick wild plums",
				where = "WildPlums",
				take = true,
			},
			{
				kind = "Have",
				ids = { "Elderberries" },
				count = 4,
				text = "Pick elderberries",
				where = "Elderberries",
				take = true,
			},
		},
		coins = 120,
	},
	{
		id = "FirstCatch",
		kind = "Side",
		title = "First Catch",
		giver = "Fisherman",
		turnIn = "Fisherman",
		requires = {},
		level = 1,
		summary = "Three fish. Any three. Bobby isn't in a hurry.",
		objectives = {
			{
				kind = "Gain",
				ids = { "Perch", "BrookTrout", "SilverPike", "MossbackCarp", "GhostfinEel" },
				count = 3,
				text = "Catch fish at the lake",
				where = "Lake",
			},
		},
		coins = 60,
	},
	{
		id = "SomethingDeeper",
		kind = "Side",
		title = "Something Deeper",
		giver = "Fisherman",
		turnIn = "Fisherman",
		requires = { "FirstCatch" },
		level = 4,
		summary = "Pike, carp, or the pale eel. One of the lake's big ones, on your own line.",
		objectives = {
			{
				kind = "Gain",
				ids = { "SilverPike", "MossbackCarp", "GhostfinEel" },
				count = 1,
				text = "Land a pike, carp or eel",
				where = "Lake",
			},
		},
		coins = 150,
	},
	{
		id = "IronInTheRock",
		kind = "Side",
		title = "Iron in the Rock",
		giver = "Miner",
		turnIn = "Miner",
		requires = { "TheCopperSword" },
		level = 4,
		summary = "John's quarry needs iron, and John needs someone wonderful to dig it up.",
		objectives = {
			{
				kind = "Have",
				ids = { "CopperPickaxe" },
				count = 1,
				text = "Make a Copper Pickaxe at the Smith",
				where = "Smith",
			},
			{
				kind = "Have",
				ids = { "IronOre" },
				count = 8,
				text = "Bring iron ore to John",
				where = "IronRocks",
				take = true,
			},
		},
		coins = 200,
	},
	{
		id = "ToolsOfTheTrade",
		kind = "Side",
		title = "Tools of the Trade",
		giver = "Smith",
		turnIn = "Smith",
		requires = { "TheCopperSword" },
		level = 4,
		summary = "A sword opens doors. Tools keep you fed. Make the full copper set.",
		objectives = {
			{
				kind = "Have",
				ids = { "CopperPickaxe" },
				count = 1,
				text = "Make a Copper Pickaxe",
				where = "Smith",
			},
			{
				kind = "Have",
				ids = { "CopperAxe" },
				count = 1,
				text = "Make a Copper Axe",
				where = "Smith",
			},
			{
				kind = "Have",
				ids = { "CopperSickle" },
				count = 1,
				text = "Make a Copper Sickle",
				where = "Smith",
			},
		},
		coins = 150,
	},
	{
		id = "StockingTheShelves",
		kind = "Side",
		title = "Stocking the Shelves",
		giver = "Storekeeper",
		turnIn = "Storekeeper",
		requires = {},
		level = 2,
		summary = "Flynn's fresh produce shelf is looking a little empty, and his customers deserve better.",
		objectives = {
			{
				kind = "Have",
				ids = { "Berries" },
				count = 6,
				text = "Bring berries to Flynn",
				where = "BerryBushes",
				take = true,
			},
			{
				kind = "Have",
				ids = { "Apple" },
				count = 6,
				text = "Bring apples to Flynn",
				where = "AppleTrees",
				take = true,
			},
		},
		coins = 100,
	},
}

local byId: { [string]: Quest } = {}
for _, quest in LIST do
	for _, objective in quest.objectives do
		table.freeze(objective.ids)
		table.freeze(objective)
	end
	table.freeze(quest.objectives)
	table.freeze(quest.requires)
	table.freeze(quest)
	byId[quest.id] = quest
end
table.freeze(LIST)

local QuestDefs = {
	-- Every quest: the story in order, then the side quests.
	LIST = LIST,
}

function QuestDefs.get(id: string): Quest?
	return byId[id]
end

return QuestDefs
