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
	talk: { [ConversationKey]: { Line } },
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
					text = "Smelting first: take your ore to the furnace by the mine, with coal to burn. Two ores and some coal make one bar.",
				},
				{
					text = "Refining is finer work: bring me your gear, some coin and grinding material, and we'll make it stronger.",
				},
				{ text = "Now, back to work. This blade won't shape itself." },
			},
			lost = {
				{
					text = "Lost your hammer? I've a spare. Try not to drop this one in the forge.",
					action = "gift",
				},
			},
			again = {
				{ text = "Bring me ore and coin and we'll talk. Mind the sparks." },
			},
		},
	},
}

for _, npc in NPCS do
	for _, lines in npc.talk do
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
