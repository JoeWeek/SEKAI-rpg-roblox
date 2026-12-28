--!strict
-- The rules of quests, with no side effects: what's open, what's finished,
-- what an NPC has to say and where the marker goes. The server decides with
-- these (QuestService) and the client draws with the same ones, from the
-- same data (Types.QuestData).

local Types = require(script.Parent.Parent.Types)
local QuestDefs = require(script.Parent.QuestDefs)

type Quest = QuestDefs.Quest
type Quests = Types.QuestData

-- One part of a talk with an NPC (see Shared/Npc/Talk, which turns them
-- into lines): the NPC's own "first", "lost" or "again", or a quest's
-- "offer", "active" or "done". `pick` chooses between the "again" lines.
export type Segment = {
	part: "first" | "lost" | "again" | "offer" | "active" | "done",
	quest: string?,
	pick: number?,
}

-- One line of a quest on the tracker.
export type Line = {
	text: string,
	have: number,
	need: number,
	done: boolean,
}

local QuestLogic = {}

function QuestLogic.empty(): Quests
	return { active = {}, done = {}, tracked = "", jobDay = 0, jobs = {}, jobsDone = {} }
end

-- Whether every quest `quest` needs is finished (`also` counts too).
local function requirementsMet(quests: Quests, quest: Quest, also: { [string]: boolean }?): boolean
	for _, id in quest.requires do
		if not quests.done[id] and not (also and also[id]) then
			return false
		end
	end
	return true
end

-- Whether `quest` can be taken right now.
function QuestLogic.isOpen(quests: Quests, quest: Quest): boolean
	return not quests.done[quest.id]
		and quests.active[quest.id] == nil
		and requirementsMet(quests, quest)
end

function QuestLogic.isActive(quests: Quests, quest: Quest): boolean
	return quests.active[quest.id] ~= nil and not quests.done[quest.id]
end

function QuestLogic.lines(quests: Quests, quest: Quest): { Line }
	local progress = quests.active[quest.id] or {}
	local lines = {}
	for index, objective in quest.objectives do
		local have = math.min(progress[index] or 0, objective.count)
		table.insert(lines, {
			text = objective.text,
			have = have,
			need = objective.count,
			done = have >= objective.count,
		})
	end
	return lines
end

-- Whether everything `quest` asks for is done, so it can be handed in.
function QuestLogic.isReady(quests: Quests, quest: Quest): boolean
	if not QuestLogic.isActive(quests, quest) then
		return false
	end
	for _, line in QuestLogic.lines(quests, quest) do
		if not line.done then
			return false
		end
	end
	return true
end

-- The story quest you're on, or the next one to take. Nil once the story is
-- finished.
function QuestLogic.story(quests: Quests): Quest?
	for _, quest in QuestDefs.LIST do
		if quest.kind == "Story" and not quests.done[quest.id] then
			return quest
		end
	end
	return nil
end

-- The quest the marker follows: the one you chose while it's still going
-- (or waiting to be taken), else the story, else a side quest you're on.
function QuestLogic.tracked(quests: Quests): Quest?
	local chosen = QuestDefs.get(quests.tracked)
	if chosen and (QuestLogic.isActive(quests, chosen) or QuestLogic.isOpen(quests, chosen)) then
		return chosen
	end
	local story = QuestLogic.story(quests)
	if story then
		return story
	end
	for _, quest in QuestDefs.LIST do
		if QuestLogic.isActive(quests, quest) then
			return quest
		end
	end
	return nil
end

-- What the marker for `quest` points at (an NpcId or a Landmarks spot): the
-- giver until you take it, then the first thing left to do, then whoever
-- you hand it in to.
function QuestLogic.where(quests: Quests, quest: Quest): string
	if not QuestLogic.isActive(quests, quest) then
		return quest.giver
	end
	for index, line in QuestLogic.lines(quests, quest) do
		if not line.done then
			return quest.objectives[index].where
		end
	end
	return quest.turnIn
end

-- What `npcId` has to say about quests: every one you can hand in to them,
-- then one new one (the story first), or else a word about the one you're
-- still on.
function QuestLogic.talk(quests: Quests, npcId: string): { Segment }
	local segments: { Segment } = {}
	local handedIn: { [string]: boolean } = {}
	for _, quest in QuestDefs.LIST do
		if quest.turnIn == npcId and QuestLogic.isReady(quests, quest) then
			table.insert(segments, { part = "done", quest = quest.id })
			handedIn[quest.id] = true
		end
	end
	for _, quest in QuestDefs.LIST do
		if
			quest.giver == npcId
			and not quests.done[quest.id]
			and quests.active[quest.id] == nil
			and requirementsMet(quests, quest, handedIn)
		then
			table.insert(segments, { part = "offer", quest = quest.id })
			return segments
		end
	end
	if #segments == 0 then
		for _, quest in QuestDefs.LIST do
			if quest.giver == npcId and QuestLogic.isActive(quests, quest) then
				table.insert(segments, { part = "active", quest = quest.id })
				return segments
			end
		end
	end
	return segments
end

-- What floats over an NPC's head: "Ready" (a quest to hand in), "Story" or
-- "Side" (a new one), or nothing.
function QuestLogic.mark(quests: Quests, npcId: string): ("Ready" | "Story" | "Side")?
	local open: ("Story" | "Side")? = nil
	for _, quest in QuestDefs.LIST do
		if quest.turnIn == npcId and QuestLogic.isReady(quests, quest) then
			return "Ready"
		end
		if open == nil and quest.giver == npcId and QuestLogic.isOpen(quests, quest) then
			open = quest.kind
		end
	end
	return open
end

return QuestLogic
