--!strict
-- Turns the parts of a talk (Quests/QuestLogic Segments) into the steps the
-- dialogue box shows, one after the other. The client shows them; the
-- server builds the same steps to know which actions that talk really has.
--
-- Actions a step or an answer can carry:
--   gift            the NPC's gift and lessons
--   accept:<quest>  take the quest
--   turnin:<quest>  hand it in
--   anything else   whatever the NPC's `menu` says ("shop", "forge")

local NpcDefs = require(script.Parent.NpcDefs)
local QuestLogic = require(script.Parent.Parent.Quests.QuestLogic)
local QuestTalks = require(script.Parent.Parent.Quests.QuestTalks)

type Line = NpcDefs.Line
type Segment = QuestLogic.Segment

-- `to`: the step that comes next, 0 to end the talk.
export type Answer = {
	text: string,
	action: string?,
	to: number,
}

export type Step = {
	text: string,
	action: string?,
	answers: { Answer }?,
	to: number,
}

local Talk = {}

-- The lines of one segment, in NpcDefs' form.
local function linesOf(npc: NpcDefs.NpcDef, segment: Segment): { Line }
	local questId = segment.quest
	if questId then
		local talk = QuestTalks[questId]
		if talk == nil then
			return {}
		end
		local lines: { Line } = {}
		if segment.part == "offer" then
			for index, text in talk.offer do
				if index < #talk.offer then
					table.insert(lines, { text = text })
				else
					table.insert(lines, {
						text = text,
						choices = {
							{ text = talk.yes, next = "accepted", action = `accept:{questId}` },
							{ text = talk.no, next = "declined" },
						} :: { NpcDefs.Choice },
					})
				end
			end
			table.insert(lines, { text = talk.accepted, id = "accepted", close = true })
			table.insert(lines, { text = talk.declined, id = "declined", close = true })
		elseif segment.part == "active" then
			if talk.active then
				table.insert(lines, { text = talk.active })
			end
		elseif segment.part == "done" then
			for index, text in talk.done do
				table.insert(lines, {
					text = text,
					action = if index == 1 then `turnin:{questId}` else nil,
				})
			end
		end
		return lines
	elseif segment.part == "first" then
		return npc.first
	elseif segment.part == "lost" then
		return npc.lost or {}
	end
	local text = npc.again[((segment.pick or 1) - 1) % #npc.again + 1]
	return { { text = text, choices = npc.menu } }
end

function Talk.steps(npcId: string, segments: { Segment }): { Step }
	local steps: { Step } = {}
	local npc = NpcDefs.get(npcId)
	if npc == nil then
		return steps
	end
	-- Steps that carry on with whatever segment comes after theirs.
	local waiting: { { to: number } } = {}
	for _, segment in segments do
		local lines = linesOf(npc, segment)
		if #lines == 0 then
			continue
		end
		local base = #steps
		for _, open in waiting do
			open.to = base + 1
		end
		table.clear(waiting)
		local ids: { [string]: number } = {}
		for index, line in lines do
			if line.id then
				ids[line.id] = base + index
			end
		end
		for index, line in lines do
			local last = index == #lines
			local step: Step = { text = line.text, action = line.action, to = base + index + 1 }
			if line.choices then
				local answers: { Answer } = {}
				for _, choice in line.choices do
					local answer: Answer = { text = choice.text, action = choice.action, to = 0 }
					if choice.next ~= "end" then
						answer.to = if choice.next then ids[choice.next] or 0 else base + index + 1
						if choice.next == nil and last then
							table.insert(waiting, answer)
							answer.to = 0
						end
					end
					table.insert(answers, answer)
				end
				step.answers = answers
			end
			if last or line.close then
				step.to = 0
				table.insert(waiting, step)
			end
			table.insert(steps, step)
		end
	end
	return steps
end

-- Every action in `steps`.
function Talk.actions(steps: { Step }): { [string]: boolean }
	local actions = {}
	for _, step in steps do
		if step.action then
			actions[step.action] = true
		end
		if step.answers then
			for _, answer in step.answers do
				if answer.action then
					actions[answer.action] = true
				end
			end
		end
	end
	return actions
end

return Talk
