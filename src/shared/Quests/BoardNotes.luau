--!strict
-- The notices pinned to the village quest board (Client QuestBoardController
-- shows them when you read the board).
--
-- PLACEHOLDER TEXT until Joseph writes the quests. There are no quests
-- behind these yet: each note is only something to read. Keep one entry
-- per paper on the board (8); `title` shows on the pinned paper, the rest
-- when you open it.

export type Note = {
	id: string,
	title: string,
	from: string, -- the signature under the note
	text: string,
}

local NOTES: { Note } = {
	{
		id = "Notice1",
		title = "Notice to all",
		from = "The Town Hall",
		text = "Quests will be posted on this board soon. Check back when the bell rings.",
	},
	{
		id = "Notice2",
		title = "Lost goat",
		from = "The barn",
		text = "Grey, one bent horn, answers to Bramble (sometimes). Last seen heading for the woods.",
	},
	{
		id = "Notice3",
		title = "Wood wanted",
		from = "The sawpit",
		text = "Good oak logs bought at fair prices. The old oaks in the deep woods give the most.",
	},
	{
		id = "Notice4",
		title = "Fish biting",
		from = "The pier",
		text = "The fish are biting at the lake. Rods on the rack at the pier, take one if you need it.",
	},
	{
		id = "Notice5",
		title = "Furnace hours",
		from = "The smith",
		text = "The furnace by the quarry burns all day. Bring your own coal and ore.",
	},
	{
		id = "Notice6",
		title = "Berries for sale",
		from = "A forager",
		text = "Blackberries, elderberries and plums, picked fresh in the woods. Ask around.",
	},
	{
		id = "Notice7",
		title = "Guild recruiting",
		from = "The Guild Hall",
		text = "Strong arms wanted. Details to follow on this board.",
	},
	{
		id = "Notice8",
		title = "Reward",
		from = "Unsigned",
		text = "A reward is offered. More will be said when the time is right.",
	},
}

for _, note in NOTES do
	table.freeze(note)
end
table.freeze(NOTES)

return NOTES
