--!strict
-- The Skills window (K): your class's moves.
--
--   Loadout   which key uses which skill, plus the slots still locked
--   Skills    every move with its key, what it does, damage, mana, stamina
--             and cooldown, and its level. Skills will level up on their
--             own (from use, capped by your Combat level); until that's
--             built every skill is level 1.
--
-- Character level, skill levels (Combat, Mining...) and stats are in the
-- Profile window.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Device = require(script.Parent.Parent.Device)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 1040
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 620
local GAP = if PHONE then 8 else 16
local BODY_TOP = WindowParts.HEADER_HEIGHT + GAP
local BODY_HEIGHT = HEIGHT - BODY_TOP
local PADDING = if PHONE then 14 else 18
local LEFT_WIDTH = if PHONE then 270 else 300
local LOADOUT_ROW = if PHONE then 44 else 52
local LOADOUT_GAP = if PHONE then 6 else 8
local SKILL_ROW = if PHONE then 64 else 82
local SKILL_GAP = if PHONE then 6 else 10
local LEVEL_WIDTH = if PHONE then 140 else 160
local LEVEL_ROOM = LEVEL_WIDTH + 100 -- what a skill's text leaves free
local NAME_TOP = if PHONE then 4 else 8 -- in a loadout row
local LOCKED_SLOTS = 2

type Skill = {
	action: WarriorKit.ActionName,
	key: Keybinds.Action,
	touch: string, -- its button on a phone (UI/TouchButtons)
	kind: string,
	note: string,
}

local SKILLS: { Skill } = {
	{
		action = "Light",
		key = "Attack",
		touch = "Attack",
		kind = "Basic",
		note = "Three-hit combo: Slash, Backslash, Chop",
	},
	{
		action = "Throw",
		key = "Throw",
		touch = "Throw",
		kind = "Skill",
		note = "Hold to aim, let go to throw; it flies back",
	},
	{
		action = "Skill",
		key = "Skill",
		touch = "Slam",
		kind = "Skill",
		note = "Slams the ground around you",
	},
	{
		action = "Ultimate",
		key = "Ultimate",
		touch = "Ult",
		kind = "Ultimate",
		note = "Needs a full charge from landing hits",
	},
	{
		action = "Dodge",
		key = "Dodge",
		touch = "Dodge",
		kind = "Movement",
		note = "Dash with a moment of invulnerability",
	},
}

local player = Players.LocalPlayer

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function formatNumber(value: number): string
	if value == math.floor(value) then
		return tostring(value)
	end
	return string.format("%.1f", value)
end

local function skillName(action: WarriorKit.ActionName): string
	return if action == "Light" then "Sword Combo" else WarriorKit.moveFor(action, 1).displayName
end

-- "120% damage · 25 mana · 6s cooldown"
local function facts(action: WarriorKit.ActionName): string
	local move = WarriorKit.moveFor(action, 1)
	local list = {}
	if action == "Light" then
		local parts = {}
		for _, id: WarriorKit.MoveId in WarriorKit.LIGHT_COMBO do
			table.insert(parts, `{formatNumber(WarriorKit.MOVES[id].multiplier * 100)}%`)
		end
		table.insert(list, `{table.concat(parts, " / ")} damage`)
	elseif move.multiplier > 0 then
		table.insert(list, `{formatNumber(WarriorKit.multiplierAt(move, 1) * 100)}% damage`)
	end
	if move.manaCost > 0 then
		table.insert(list, `{move.manaCost} mana`)
	end
	if action == "Dodge" then
		table.insert(list, `{Config.VITALS.DODGE_STAMINA_COST} stamina`)
	end
	if move.cooldown > 0 then
		table.insert(list, `{formatNumber(move.cooldown)}s cooldown`)
	end
	return table.concat(list, "  ·  ")
end

local Skills = {}

function Skills.build(parent: Instance, close: () -> ()): View
	local root = Widgets.make("Frame", {
		Name = "Skills",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})

	local header = WindowParts.header(root, WIDTH)
	WindowParts.titlePlate(header.center, "Skills")
	WindowParts.closeButton(header.right, "Skills", close)

	-- Left: the loadout, key by key.
	local loadoutBox, loadout = Widgets.panel(root, "Loadout")
	loadoutBox.Position = UDim2.fromOffset(0, BODY_TOP)
	loadoutBox.Size = UDim2.fromOffset(LEFT_WIDTH, BODY_HEIGHT)
	Widgets.padding(loadout, PADDING, PADDING)
	Widgets.list(loadout, Enum.FillDirection.Vertical, LOADOUT_GAP)
	Widgets.titleRule(loadout, "Loadout", 0)

	local rows: { [string]: Frame } = {}
	for index, info in SKILLS do
		local row = WindowParts.row(loadout, LOADOUT_ROW, index)
		local key = Widgets.keycap(row, "")
		Keybinds.label(key, info.key, info.touch)
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.Position = UDim2.new(0, 30, 0.5, 0)
		local name = Widgets.label(row, skillName(info.action), 15, Theme.TITLE, Theme.FONT_TITLE)
		name.Position = UDim2.fromOffset(60, NAME_TOP)
		name.Size = UDim2.new(1, -70, 0, 19)
		local kind = Widgets.label(row, info.kind, 12, Theme.MUTED)
		kind.Position = UDim2.fromOffset(60, NAME_TOP + 20)
		kind.Size = UDim2.new(1, -70, 0, 16)
		if info.kind == "Ultimate" then
			kind.TextColor3 = Theme.ACCENT
		end
		rows[info.action] = row
	end
	for index = 1, LOCKED_SLOTS do
		local row = WindowParts.row(loadout, LOADOUT_ROW, #SKILLS + index)
		row.BackgroundTransparency = 0.5
		local lock = Widgets.diamond(row, 12, Color3.new(0, 0, 0), Theme.DIM)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.new(0, 30, 0.5, 0)
		local text = Widgets.label(row, "Locked", 15, Theme.DIM, Theme.FONT_TITLE)
		text.Position = UDim2.fromOffset(60, NAME_TOP)
		text.Size = UDim2.new(1, -70, 0, 19)
		local sub = Widgets.label(row, "Opens with Combat levels", 12, Theme.DIM)
		sub.Position = UDim2.fromOffset(60, NAME_TOP + 20)
		sub.Size = UDim2.new(1, -70, 0, 16)
	end

	-- Right: every skill in full.
	local listBox, list = Widgets.panel(root, "SkillList", true)
	listBox.Position = UDim2.fromOffset(LEFT_WIDTH + GAP, BODY_TOP)
	listBox.Size = UDim2.fromOffset(WIDTH - LEFT_WIDTH - GAP, BODY_HEIGHT)
	Widgets.padding(list, PADDING + 4, PADDING)
	Widgets.list(list, Enum.FillDirection.Vertical, SKILL_GAP)
	local class = player:GetAttribute("CharacterClass")
	Widgets.titleRule(list, `{if typeof(class) == "string" then class else "Warrior"} Skills`, 0)

	for index, info in SKILLS do
		local row = WindowParts.row(list, SKILL_ROW, index)
		local key = Widgets.keycap(row, "")
		Keybinds.label(key, info.key, info.touch)
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.Position = UDim2.new(0, 34, 0.5, 0)

		local top = if PHONE then 4 else 12
		local line = if PHONE then 19 else 21 -- from one line to the next
		local name = Widgets.title(row, skillName(info.action), 16)
		name.Position = UDim2.fromOffset(70, top)
		name.Size = UDim2.new(1, -LEVEL_ROOM, 0, 20)
		local note = Widgets.label(row, info.note, 13, Theme.MUTED)
		note.Position = UDim2.fromOffset(70, top + line + 1)
		note.Size = UDim2.new(1, -LEVEL_ROOM, 0, 17)
		local factLine = Widgets.label(row, facts(info.action), 13, Theme.TEXT)
		factLine.Position = UDim2.fromOffset(70, top + 2 * line)
		factLine.Size = UDim2.new(1, -LEVEL_ROOM, 0, 17)

		-- Level and its XP bar (filled in once skills level up).
		local level = Widgets.label(row, "LV 1", 18, Theme.TITLE, Theme.FONT_TITLE)
		level.AnchorPoint = Vector2.new(1, 0)
		level.Position = UDim2.new(1, -18, 0, top)
		level.Size = UDim2.fromOffset(LEVEL_WIDTH, 24)
		level.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Widgets.bar(row, "Xp", { Theme.SKILL_COLORS.Combat, Theme.ACCENT }, 8)
		bar.frame.AnchorPoint = Vector2.new(1, 0)
		bar.frame.Position = UDim2.new(1, -18, 0, top + 30)
		bar.frame.Size = UDim2.fromOffset(LEVEL_WIDTH, 8)
		bar.set(0, nil, true)
		local caption = Widgets.label(row, "Skill XP comes later", 11, Theme.DIM)
		caption.AnchorPoint = Vector2.new(1, 0)
		caption.Position = UDim2.new(1, -18, 0, top + 42)
		caption.Size = UDim2.fromOffset(LEVEL_WIDTH, 14)
		caption.TextXAlignment = Enum.TextXAlignment.Right

		-- Hovering a skill lights up its loadout key.
		row.MouseEnter:Connect(function()
			UiSounds.play("Hover")
			local slot = rows[info.action]
			local stroke = if slot then slot:FindFirstChildOfClass("UIStroke") else nil
			if stroke then
				stroke.Color = Theme.ACCENT
			end
		end)
		row.MouseLeave:Connect(function()
			local slot = rows[info.action]
			local stroke = if slot then slot:FindFirstChildOfClass("UIStroke") else nil
			if stroke then
				stroke.Color = Theme.ROW_EDGE
			end
		end)
	end

	local function refresh()
		WindowParts.fillHeader(header, CharLevel.levelFromXp(getNumber("CharXp")))
	end

	return {
		root = root,
		refresh = refresh,
		closed = function() end,
	}
end

return Skills
