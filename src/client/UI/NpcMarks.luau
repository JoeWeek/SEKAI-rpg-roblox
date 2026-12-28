--!strict
-- NpcMarks: the signs over NPCs' heads. "!" for someone with a quest for you
-- (ruby for the story, dark for a side quest), "?" for someone waiting for
-- you to come back.
--
--   NpcMarks.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local HudEvents = require(script.Parent.HudEvents)
local QuestState = require(script.Parent.QuestState)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

type Kind = "Ready" | "Story" | "Side"
type Mark = { gui: BillboardGui, kind: Kind, head: BasePart }

local LOOK_EVERY = 0.5 -- seconds between looks for NPCs that streamed in or out
local SIZE = 1.9 -- studs
local OFFSET = 2.7 -- studs over the head
local BOB = 0.18
local SEEN_FROM = 160

local LOOKS: { [Kind]: { sign: string, fill: Color3, edge: Color3, text: Color3 } } = {
	Ready = {
		sign = "?",
		fill = Theme.TITLE,
		edge = Theme.PANEL_BOTTOM,
		text = Theme.PANEL_BOTTOM,
	},
	Story = { sign = "!", fill = Theme.ACCENT, edge = Theme.TITLE, text = Color3.new(1, 1, 1) },
	Side = { sign = "!", fill = Theme.PANEL_TOP, edge = Theme.SILVER, text = Theme.TITLE },
}

local NpcMarks = {}

local marks: { [string]: Mark } = {}
local parent: Instance

local function headOf(id: string): BasePart?
	local folder = Workspace:FindFirstChild("NPCs")
	if folder == nil then
		return nil
	end
	for _, model in folder:GetChildren() do
		if (model:GetAttribute("NpcId") or model.Name) == id then
			local head = model:FindFirstChild("Head", true)
			return if head and head:IsA("BasePart") then head else nil
		end
	end
	return nil
end

local function build(head: BasePart, kind: Kind): BillboardGui
	local look = LOOKS[kind]
	local gui = Widgets.make("BillboardGui", {
		Name = "QuestMark",
		Adornee = head,
		Size = UDim2.fromScale(SIZE, SIZE),
		StudsOffsetWorldSpace = Vector3.new(0, OFFSET, 0),
		LightInfluence = 0,
		MaxDistance = SEEN_FROM,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = parent,
	})
	local gem = Widgets.make("Frame", {
		Name = "Gem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.66, 0.66),
		Rotation = 45,
		BackgroundColor3 = look.fill,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Widgets.stroke(gem, look.edge, 2, 0)
	Widgets.make("TextLabel", {
		Name = "Sign",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.7, 0.62),
		BackgroundTransparency = 1,
		Text = look.sign,
		TextColor3 = look.text,
		TextScaled = true,
		FontFace = Theme.FONT_TITLE,
		ZIndex = 2,
		Parent = gui,
	})
	return gui
end

local function refresh()
	local quests = QuestState.data()
	for id in NpcDefs.all() do
		local kind: Kind? = QuestLogic.mark(quests, id)
		local head = if kind then headOf(id) else nil
		local mark = marks[id]
		if mark and (mark.kind ~= kind or mark.head ~= head) then
			mark.gui:Destroy()
			marks[id] = nil
			mark = nil :: any
		end
		if mark == nil and kind and head then
			marks[id] = { gui = build(head, kind), kind = kind, head = head }
		end
	end
end

function NpcMarks.start()
	parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	QuestState.changed:connect(refresh)
	RunService.RenderStepped:Connect(function()
		local offset = Vector3.new(0, OFFSET + math.sin(os.clock() * 2.4) * BOB, 0)
		local visible = HudEvents.openWindow == nil
		for _, mark in marks do
			mark.gui.StudsOffsetWorldSpace = offset
			mark.gui.Enabled = visible
		end
	end)
	while true do
		refresh()
		task.wait(LOOK_EVERY)
	end
end

return NpcMarks
