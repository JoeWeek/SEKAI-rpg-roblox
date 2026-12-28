--!strict
-- The Skills window (K): your class's moves.
--
--   Loadout   which key uses which skill, plus the slots still locked
--   Skills    every move with its key, what it does, damage, stamina and
--             cooldown, and its level. Skills will level up on their own
--             (from use, capped by your Combat level); until that's built
--             every skill is level 1 and spending AP on them waits.
--
-- Character level, skill levels (Combat, Mining...) and stats are in the
-- Profile window.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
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

local WIDTH = 1040
local HEIGHT = 620
local BODY_TOP = WindowParts.HEADER_HEIGHT + 16
local BODY_HEIGHT = HEIGHT - BODY_TOP
local LEFT_WIDTH = 300
local LOADOUT_ROW = 52
local SKILL_ROW = 82
local LOCKED_SLOTS = 2

local SKILLS: { { action: WarriorKit.ActionName, key: Keybinds.Action, kind: string, note: string } } =
	{
		{
			action = "Light",
			key = "Attack",
			kind = "Basic",
			note = "Three-hit combo: Slash, Backslash, Chop",
		},
		{
			action = "Throw",
			key = "Throw",
			kind = "Skill",
			note = "Hold to aim, let go to throw; it flies back",
		},
		{ action = "Skill", key = "Skill", kind = "Skill", note = "Slams the ground around you" },
		{
			action = "Ultimate",
			key = "Ultimate",
			kind = "Ultimate",
			note = "Needs a full charge from landing hits",
		},
		{
			action = "Dodge",
			key = "Dodge",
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

-- "120% damage · 25 stamina · 6s cooldown"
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
	local apLabel = Widgets.label(header.right, "", 14, Theme.TEXT, Theme.FONT_BOLD)
	apLabel.AutomaticSize = Enum.AutomaticSize.X
	apLabel.Size = UDim2.fromOffset(0, 20)
	apLabel.LayoutOrder = 1
	local closeButton = WindowParts.closeButton(header.right, "Skills", close)
	closeButton.LayoutOrder = 2

	-- Left: the loadout, key by key.
	local loadoutBox, loadout = Widgets.panel(root, "Loadout")
	loadoutBox.Position = UDim2.fromOffset(0, BODY_TOP)
	loadoutBox.Size = UDim2.fromOffset(LEFT_WIDTH, BODY_HEIGHT)
	Widgets.padding(loadout, 18, 18)
	Widgets.list(loadout, Enum.FillDirection.Vertical, 8)
	Widgets.titleRule(loadout, "Loadout", 0)

	local rows: { [string]: Frame } = {}
	for index, info in SKILLS do
		local row = WindowParts.row(loadout, LOADOUT_ROW, index)
		local key = Widgets.keycap(row, "")
		Keybinds.label(key, info.key)
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.Position = UDim2.new(0, 30, 0.5, 0)
		local name = Widgets.label(row, skillName(info.action), 15, Theme.TITLE, Theme.FONT_TITLE)
		name.Position = UDim2.fromOffset(60, 8)
		name.Size = UDim2.new(1, -70, 0, 19)
		local kind = Widgets.label(row, info.kind, 12, Theme.MUTED)
		kind.Position = UDim2.fromOffset(60, 28)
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
		text.Position = UDim2.fromOffset(60, 8)
		text.Size = UDim2.new(1, -70, 0, 19)
		local sub = Widgets.label(row, "Opens with Combat levels", 12, Theme.DIM)
		sub.Position = UDim2.fromOffset(60, 28)
		sub.Size = UDim2.new(1, -70, 0, 16)
	end

	-- Right: every skill in full.
	local listBox, list = Widgets.panel(root, "SkillList", true)
	listBox.Position = UDim2.fromOffset(LEFT_WIDTH + 16, BODY_TOP)
	listBox.Size = UDim2.fromOffset(WIDTH - LEFT_WIDTH - 16, BODY_HEIGHT)
	Widgets.padding(list, 22, 18)
	Widgets.list(list, Enum.FillDirection.Vertical, 10)
	local class = player:GetAttribute("CharacterClass")
	local listTitle = Widgets.titleRule(
		list,
		`{if typeof(class) == "string" then class else "Warrior"} Skills`,
		0
	)
	local apNote = Widgets.label(listTitle, "", 12, Theme.MUTED)
	apNote.AutomaticSize = Enum.AutomaticSize.X
	apNote.Size = UDim2.fromOffset(0, 16)
	apNote.LayoutOrder = 4

	for index, info in SKILLS do
		local row = WindowParts.row(list, SKILL_ROW, index)
		local key = Widgets.keycap(row, "")
		Keybinds.label(key, info.key)
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.Position = UDim2.new(0, 34, 0.5, 0)

		local name = Widgets.title(row, skillName(info.action), 16)
		name.Position = UDim2.fromOffset(70, 12)
		name.Size = UDim2.new(1, -260, 0, 20)
		local note = Widgets.label(row, info.note, 13, Theme.MUTED)
		note.Position = UDim2.fromOffset(70, 34)
		note.Size = UDim2.new(1, -260, 0, 17)
		local factLine = Widgets.label(row, facts(info.action), 13, Theme.TEXT)
		factLine.Position = UDim2.fromOffset(70, 54)
		factLine.Size = UDim2.new(1, -260, 0, 17)

		-- Level and its XP bar (filled in once skills level up).
		local level = Widgets.label(row, "LV 1", 18, Theme.TITLE, Theme.FONT_TITLE)
		level.AnchorPoint = Vector2.new(1, 0)
		level.Position = UDim2.new(1, -18, 0, 12)
		level.Size = UDim2.fromOffset(160, 24)
		level.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Widgets.bar(row, "Xp", { Theme.SKILL_COLORS.Combat, Theme.ACCENT }, 8)
		bar.frame.AnchorPoint = Vector2.new(1, 0)
		bar.frame.Position = UDim2.new(1, -18, 0, 42)
		bar.frame.Size = UDim2.fromOffset(160, 8)
		bar.set(0, nil, true)
		local caption = Widgets.label(row, "Skill XP comes later", 11, Theme.DIM)
		caption.AnchorPoint = Vector2.new(1, 0)
		caption.Position = UDim2.new(1, -18, 0, 54)
		caption.Size = UDim2.fromOffset(160, 14)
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
		local ap = getNumber("ClassAP")
		apLabel.Text = if ap == 1 then "1 AP" else `{ap} AP`
		apLabel.TextColor3 = if ap > 0 then Theme.TEXT else Theme.MUTED
		apNote.Text = "Spending AP on skills comes with skill levels"
	end

	return {
		root = root,
		refresh = refresh,
		closed = function() end,
	}
end

return Skills
