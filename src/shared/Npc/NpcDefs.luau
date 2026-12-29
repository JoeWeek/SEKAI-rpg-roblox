--!strict
-- Every NPC you can talk to: who they are, what they give you the first
-- time, what they teach, and what they say. The names and voices are
-- Joseph's (his "SEKAI NPC dialogue" sheet). What they say about quests is
-- in Shared/Quests/QuestTalks.
--
-- In the place, an NPC is a Model in Workspace.NPCs with an NpcId attribute
-- naming one of these entries, or named like one (NpcService gives it a
-- Talk prompt).
--
-- What they say (the server picks when you start talking):
--   first   the first time this character talks to them
--   lost    you've met, but you no longer have the tool they gave you or
--           any better one (they give another)
--   again   every time after, if there's nothing to say about a quest: one
--           of these at random. `menu` puts answers under it.
--
-- A line:
--   text     what they say, about 140 characters at most. <Dodge> and the
--            like turn into the player's key for that action. Of [click|tap]
--            only the first part shows, or only the second on a phone or a
--            tablet, where the buttons on the screen are Attack, Dodge...
--   id       a name other lines' choices can jump to
--   action   "gift": the server hands over the NPC's gift and lessons when
--            this line shows (only once; it re-checks everything)
--   choices  answer buttons under the text. `next` is the id of a line, or
--            "end" to stop talking; left out, the talk carries on. An
--            `action` runs when it's picked: "shop" and "forge" open the
--            store's and the forge's window (NpcService.action).
--   close    true: this conversation ends after this line (for branches)

local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)

export type Choice = {
	text: string,
	next: string?,
	action: string?,
}

export type Line = {
	text: string,
	id: string?,
	action: string?,
	choices: { Choice }?,
	close: boolean?,
}

export type NpcDef = {
	id: string,
	name: string, -- shown on the dialogue box and over their head
	title: string, -- their job, under the name
	at: Vector3, -- where they stand, if the server hasn't said
	gift: string?, -- item id given on the first talk
	giftTool: ItemTypes.ToolKind?, -- any tool of this kind means you don't need another
	lessons: { string }, -- what they teach (saved per character)
	first: { Line },
	lost: { Line }?,
	again: { string },
	menu: { Choice }?,
}

local NPCS: { [string]: NpcDef } = {
	-- Serious, but inviting.
	CombatTrainer = {
		id = "CombatTrainer",
		name = "Tyson",
		title = "Combat Trainer",
		at = Vector3.new(-23.5, 7, 203.5),
		lessons = { "Combat" },
		first = {
			{
				text = "Stand up straight. Good. I'm Tyson. I train anyone in this village who's willing to put in the work.",
			},
			{
				text = "That's a practice stick you're carrying, so you're new. No shame in it. Every good sword arm started there.",
			},
		},
		again = {
			"Keep your guard up. Even on quiet days. Especially on quiet days.",
			"Practice isn't for beginners. It's for people who plan on coming back.",
			"Good stance. Relax your shoulders. There. Now you look like a fighter.",
			"Dodge first, swing second. The ones who do it the other way around don't visit me again.",
		},
	},

	-- Like a hillbilly, absent-minded, lighthearted.
	Farmer = {
		id = "Farmer",
		name = "Billy",
		title = "Farmer",
		at = Vector3.new(316, 7, 12),
		gift = "StarterSickle",
		giftTool = "Sickle",
		lessons = { "Farming" },
		first = {
			{
				text = "Well howdy! You're here about the... uh. Shoot, it was right on the tip o' my tongue. Name's Billy, anyhow.",
			},
			{
				text = "Help! That's what I was after. Here, take this sickle. Found it in my boot this mornin'.",
				action = "gift",
			},
			{
				text = "Hold it, mosey on up to the corn and [left-click|tap Attack]. Berries and apples come off the same way.",
			},
			{
				text = "Wheat's a mite stubborn, though. You'll want a copper sickle for that one.",
			},
		},
		lost = {
			{
				text = "Lost yer sickle? Don't you fret, I lose mine twice a day. Here, have this 'un.",
				action = "gift",
			},
		},
		again = {
			"Cut all ya like! It grows back quicker'n I can count it. Then again, I can't count all that high.",
			"You seen my hat? ... It's on my head, ain't it.",
			"Had a real good joke for ya. It'll come back to me. Swing by tomorrow.",
			"Them clouds look like rain. Or sheep. One o' the two.",
		},
	},

	-- Inviting and kind, because he wants you to do his job.
	Miner = {
		id = "Miner",
		name = "John",
		title = "Miner",
		at = Vector3.new(115, 67, -511),
		gift = "StarterPickaxe",
		giftTool = "Pickaxe",
		lessons = { "Mining" },
		first = {
			{
				text = "Ah, perfect timing! Come in, come in. I'm John. Has anyone ever told you how strong you look?",
			},
			{
				text = "I'd love to mine today, but my back, you see. So here's a pickaxe! A gift. No strings. Well, hardly any.",
				action = "gift",
			},
			{
				text = "Hold it and [left-click|tap Attack at] a rock with ore in it. A few swings and it pops loose. You'll be wonderful at this.",
			},
			{
				text = "Coal and copper are easy pickings. Iron only gives in to a copper pickaxe, so save that fun for later.",
			},
		},
		lost = {
			{
				text = "No pickaxe? Not to worry, friend, I have plenty. I'm certainly not using them.",
				action = "gift",
			},
		},
		again = {
			"Back for more? I love your enthusiasm. The rocks right over there are looking especially ripe.",
			"Don't mind me, I'm supervising. You're doing great.",
			"You swing a pickaxe so much better than I ever did. Please, don't stop on my account.",
			"I was about to start, I really was. But you're already here, so it'd be rude to get in your way.",
		},
	},

	-- Proud of his work, straight to the point, no bad intentions.
	Smith = {
		id = "Smith",
		name = "Smith",
		title = "Blacksmith",
		at = Vector3.new(39, 8, -108),
		gift = "SmithHammer",
		giftTool = "Hammer",
		lessons = { "Smelting", "Smithing" },
		first = {
			{
				text = "You're in my light. ... Hm. New face. I'm the Smith. Best metalwork in the region. That's not a boast. It's a fact.",
			},
			{
				text = "You want good gear, you make it here, with your own hands. Take this hammer. Treat it well.",
				action = "gift",
			},
			{
				text = "Ore goes in the furnace up by the mine. Two ore and one coal make one bar.",
			},
			{
				text = "Bring me bars and wood, and we'll forge something worth carrying.",
			},
		},
		lost = {
			{
				text = "You lost the hammer. ... Here. Don't make a habit of it.",
				action = "gift",
			},
		},
		again = {
			"What are we making?",
			"The forge is hot. What do you need?",
			"Speak up. The anvil's loud.",
		},
		menu = {
			{ text = "Use the forge.", action = "forge", next = "end" },
			{ text = "Nothing today.", next = "end" },
		} :: { Choice },
	},

	-- Kind, talks like a mentor, excited to teach.
	Lumberjack = {
		id = "Lumberjack",
		name = "Oliver",
		title = "Lumberjack",
		at = Vector3.new(-428, 33, -121),
		gift = "StarterAxe",
		giftTool = "Axe",
		lessons = { "Woodcutting" },
		first = {
			{
				text = "Ah, a new pair of hands! Welcome to the woods. I'm Oliver. I've been hoping all morning for someone to teach.",
			},
			{
				text = "First lesson, respect the tree. Second lesson, a sharp axe. This one's yours. I put a fresh edge on it.",
				action = "gift",
			},
			{
				text = "Hold it, find a small oak and [left-click|tap Attack]. Nice, even strokes. The old giants need a copper axe, so leave those for now.",
			},
			{
				text = "The stump grows back in time. The forest gives, as long as we're patient with it.",
			},
		},
		lost = {
			{
				text = "Lost your axe? Don't you worry. I went through three before I learned. Here, try again.",
				action = "gift",
			},
		},
		again = {
			"Good to see you, my student! Small oaks first, remember. Let the axe do the work.",
			"Look at those hands! Proper calluses. You're coming along nicely.",
			"The brambles and plum trees south of here are ripe. Pick those by hand, gently.",
			"Every tree you see was once small enough to step on. Keep that in mind on the hard days.",
		},
	},

	-- Patient, authentic.
	Fisherman = {
		id = "Fisherman",
		name = "Bobby",
		title = "Fisherman",
		at = Vector3.new(-288, 6, 566),
		gift = "StarterRod",
		giftTool = "Rod",
		lessons = { "Fishing" },
		first = {
			{
				text = "Evening. Or morning. I stop counting out here. I'm Bobby. Sit a while, if you like.",
			},
			{
				text = "Here, a spare rod. Cane and cork, nothing fancy. It's yours. The fish don't care what it cost.",
				action = "gift",
			},
			{
				text = "Hold [left-click|Attack], let go to cast, then wait. When the float dips, [click|tap]. Keep the fish in the green bar till it tires.",
			},
			{
				text = "Some days nothing bites. That's alright. That's fishing.",
			},
		},
		lost = {
			{
				text = "Rod went in the lake, huh. Happens. Here's another.",
				action = "gift",
			},
		},
		again = {
			"Water's calm. No rush.",
			"There's an old eel down there. Pale as the moon. I've seen it twice in my life.",
			"You don't catch fish by wanting it more. You catch them by staying.",
			"My father fished off this same pier. I still have his knots.",
		},
	},

	-- Warm, clearly trained for customer service.
	Storekeeper = {
		id = "Storekeeper",
		name = "Flynn",
		title = "General Store",
		at = Vector3.new(100, 8, -94),
		lessons = {},
		first = {
			{
				text = "Welcome in! I'm Flynn, and it's a pleasure to have you here today. How are we doing? Wonderful!",
			},
			{
				text = "We buy anything you fish, farm, forage, mine or win in a fight. And we stock what keeps you healthy on the road!",
				choices = {
					{ text = "Show me the store.", action = "shop", next = "end" },
					{ text = "Just looking around." },
				} :: { Choice },
			},
			{
				text = "Absolutely, take all the time you need! We're always happy to help.",
			},
		},
		again = {
			"Welcome back! So good to see you again. What can I do for you today?",
			"There's my favorite customer! Don't tell the others. What can I get you?",
			"Hi there! Thank you for choosing Flynn's. How may I help?",
		},
		menu = {
			{ text = "Show me the store.", action = "shop", next = "end" },
			{ text = "Goodbye, Flynn.", next = "end" },
		} :: { Choice },
	},
}

local function freezeLines(lines: { Line })
	for _, line in lines do
		if line.choices then
			for _, choice in line.choices do
				table.freeze(choice)
			end
			table.freeze(line.choices)
		end
		table.freeze(line)
	end
	table.freeze(lines)
end

for _, npc in NPCS do
	freezeLines(npc.first)
	if npc.lost then
		freezeLines(npc.lost)
	end
	if npc.menu then
		for _, choice in npc.menu do
			table.freeze(choice)
		end
		table.freeze(npc.menu)
	end
	table.freeze(npc.again)
	table.freeze(npc.lessons)
	table.freeze(npc)
end
table.freeze(NPCS)

local NpcDefs = {}

function NpcDefs.get(id: string): NpcDef?
	return NPCS[id]
end

function NpcDefs.all(): { [string]: NpcDef }
	return NPCS
end

return NpcDefs
