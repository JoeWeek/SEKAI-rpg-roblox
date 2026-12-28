--!strict
-- Every NPC you can talk to: who they are, what they give you the first
-- time, what they teach, and what they say.
--
-- THE TEXT IS PLACEHOLDER until Joseph's scripts arrive. Replace the
-- `text` of each line; keep the `action` lines where the gift should
-- happen.
--
-- In the place, an NPC is a Model in Workspace.NPCs with an NpcId attribute
-- naming one of these entries (NpcService gives it a Talk prompt).
--
-- Conversations (the server picks one when you start talking):
--   first   the first time this character talks to them
--   lost    you've met, but no longer have their gift (they give another)
--   again   every time after
--
-- A line:
--   text     what they say
--   id       a name other lines' choices can jump to
--   action   "gift": the server hands over the NPC's gift and lessons when
--            this line shows (only once; it re-checks everything)
--            "forge": opens the Smith's Forge window (ForgeService)
--            "shop": opens the General Store (StoreService)
--   choices  answer buttons under the text, e.g.
--              choices = {
--                { text = "Accept", next = "accepted" },
--                { text = "Decline", next = "declined" },
--              }
--            A choice may also carry an `action`. With no `next` the talk
--            carries on with the next line.
--   close    true: the conversation ends after this line (for branches)

export type Choice = {
	text: string,
	next: string?, -- a line id to jump to
	action: string?,
}

export type Line = {
	text: string,
	id: string?,
	action: string?,
	choices: { Choice }?,
	close: boolean?,
}

export type ConversationKey = "first" | "lost" | "again"

export type NpcDef = {
	id: string,
	name: string, -- shown on the dialogue box and over their head
	title: string, -- their job, under the name
	gift: string?, -- item id given on the first talk
	lessons: { string }, -- what they teach (saved per character)
	talk: { [ConversationKey]: { Line } }, -- "lost" only with a gift
}

local FORGE_CHOICES: { Choice } = {
	{ text = "Forge something", action = "forge" },
	{ text = "Not now" },
}
local SHOP_CHOICES: { Choice } = {
	{ text = "Buy and sell", action = "shop" },
	{ text = "Just looking" },
}

local NPCS: { [string]: NpcDef } = {
	Farmer = {
		id = "Farmer",
		name = "Farmer",
		title = "Farmer",
		gift = "StarterSickle",
		lessons = { "Farming" },
		talk = {
			first = {
				{ text = "Ho there, traveller! Come to see the fields? Mind the furrows." },
				{
					text = "If you want to lend a hand, you'll need a sickle. Here, this old one still cuts true.",
					action = "gift",
				},
				{
					text = "Pick it from your hotbar with its number key, walk up to the wheat or the corn, and left-click to cut.",
				},
				{
					text = "Whatever you cut comes right to you. The crops grow back on their own, so there's always more.",
				},
				{
					text = "Berries in the woods and apples in the orchard take a sickle too. Off you go!",
				},
			},
			lost = {
				{
					text = "Lost your sickle already? Ha! Take another, and keep a better eye on it.",
					action = "gift",
				},
			},
			again = {
				{ text = "Fields are looking good today. Cut all you like, they'll grow back." },
			},
		},
	},

	Miner = {
		id = "Miner",
		name = "Miner",
		title = "Miner",
		gift = "StarterPickaxe",
		lessons = { "Mining" },
		talk = {
			first = {
				{ text = "Careful where you step, the quarry floor's uneven. New around here?" },
				{
					text = "Can't mine with bare hands. Take this pickaxe, it's seen a few seasons but it'll do.",
					action = "gift",
				},
				{
					text = "Hold it from your hotbar and left-click a rock with ore in it. A few good swings and it breaks loose.",
				},
				{
					text = "Copper's soft enough for anyone. Iron takes a bit more practice. The ore grows back in the rock after a while.",
				},
				{
					text = "Take your ore to the Smith on North Street if you want it turned into something useful.",
				},
			},
			lost = {
				{
					text = "No pickaxe? Here, I keep a spare. Don't leave this one in the mine.",
					action = "gift",
				},
			},
			again = {
				{ text = "The rocks by the quarry wall have fresh ore. Swing true." },
			},
		},
	},

	Smith = {
		id = "Smith",
		name = "Smith",
		title = "Blacksmith",
		gift = "SmithHammer",
		lessons = { "Smelting", "Refining" },
		talk = {
			first = {
				{ text = "Hm? Oh, a customer. Give me a moment, the iron's still hot." },
				{
					text = "You've the look of someone who wants to learn the trade. Take this hammer, every smith starts with one.",
					action = "gift",
				},
				{
					text = "Smelting first: take your ore to the furnace by the mine, with coal to burn. Two ores and a lump of coal make one bar.",
				},
				{
					text = "Bring me the bars and some good wood, and I'll forge you tools and a blade of your own. I don't sell them. I make them.",
					choices = FORGE_CHOICES,
				},
			},
			lost = {
				{
					text = "Lost your hammer? I've a spare. Try not to drop this one in the forge.",
					action = "gift",
					choices = FORGE_CHOICES,
				},
			},
			again = {
				{
					text = "The fire's hot and the anvil's free. What are we making?",
					choices = FORGE_CHOICES,
				},
			},
		},
	},

	Storekeeper = {
		id = "Storekeeper",
		name = "Storekeeper",
		title = "General Store",
		lessons = {},
		talk = {
			first = {
				{
					text = "Welcome in! Ore, crops, logs, fish, whatever you haul back, I'll pay a fair price for it.",
				},
				{
					text = "And I keep bread, tea and a few potions behind the counter. You'll want some before you go near that castle.",
					choices = SHOP_CHOICES,
				},
			},
			again = {
				{ text = "Back again! What have you got for me?", choices = SHOP_CHOICES },
			},
		},
	},

	Lumberjack = {
		id = "Lumberjack",
		name = "Lumberjack",
		title = "Lumberjack",
		gift = "StarterAxe",
		lessons = { "Woodcutting" },
		talk = {
			first = {
				{
					text = "Stand clear of that oak, friend, it's coming down. ... There. What brings you to the woods?",
				},
				{
					text = "Want to try your hand at felling? You'll need an axe. Take this one, the edge is fresh.",
					action = "gift",
				},
				{
					text = "Hold it from your hotbar and left-click a grown tree. A few good chops and down she goes, logs and all.",
				},
				{
					text = "A felled tree leaves a stump, and a sapling sprouts from it in time. Leave the young ones be until they're grown.",
				},
				{ text = "Bigger oaks take a steadier arm. Work your way up." },
			},
			lost = {
				{
					text = "Lost your axe in the brush? Happens to the best of us. Here's another.",
					action = "gift",
				},
			},
			again = {
				{ text = "Plenty of grown trees around the cabin. Mind where they fall." },
			},
		},
	},

	Fisherman = {
		id = "Fisherman",
		name = "Fisherman",
		title = "Fisherman",
		gift = "StarterRod",
		lessons = { "Fishing" },
		talk = {
			first = {
				{
					text = "Shh, you'll scare the fish. ... Ah, never mind, they weren't biting anyway. Fancy a go?",
				},
				{
					text = "Here, take this rod. Cane and cork, nothing fancy, but it's landed plenty.",
					action = "gift",
				},
				{
					text = "Hold it from your hotbar, hold left click to wind up and let go to cast. Watch the float.",
				},
				{
					text = "When it dips, click quick to hook it. Then hold to lift the green bar and keep the fish inside it until it tires.",
				},
				{
					text = "Perch and trout are easy. The pale eel from the deep water, though, that's a catch worth bragging about.",
				},
			},
			lost = {
				{
					text = "Dropped your rod in the lake? Ha! Take my spare, and hold on tight this time.",
					action = "gift",
				},
			},
			again = {
				{ text = "Water's calm today. Good fishing weather." },
			},
		},
	},
}

for _, npc in NPCS do
	for _, lines in npc.talk do
		for _, line in lines do
			if line.choices and not table.isfrozen(line.choices) then
				for _, choice in line.choices do
					table.freeze(choice)
				end
				table.freeze(line.choices)
			end
			table.freeze(line)
		end
		table.freeze(lines)
	end
	table.freeze(npc.talk)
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

-- True if any line (or choice) of the conversation carries `action`.
function NpcDefs.hasAction(npc: NpcDef, key: ConversationKey, action: string): boolean
	local lines = npc.talk[key]
	if lines == nil then
		return false
	end
	for _, line in lines do
		if line.action == action then
			return true
		end
		if line.choices then
			for _, choice in line.choices do
				if choice.action == action then
					return true
				end
			end
		end
	end
	return false
end

return NpcDefs
