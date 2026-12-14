--!strict
-- HudController: the character panel (character level and XP bar, class
-- AP, skill levels and XP bars, stats) and the XP and level-up popups.
-- Display only: it reads what the server publishes (Player attributes
-- CharXp, CharLevel, ClassAP, Xp_*, Stat_*, CharacterName/Class, and the
-- XpGained and CharXpGained remotes) and never changes game state.
--
-- Click/tap the panel header to collapse it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local LevelTags = require(ReplicatedStorage.Shared.Progression.LevelTags)

type SkillName = Types.SkillName
type StatName = Types.StatName

type SkillRow = {
	level: TextLabel,
	xp: TextLabel,
	fill: Frame,
	lastLevel: number,
}

local SKILL_COLORS: { [SkillName]: Color3 } = {
	Combat = Color3.fromRGB(229, 83, 75),
	Farming = Color3.fromRGB(87, 171, 90),
	Mining = Color3.fromRGB(108, 182, 255),
	Foraging = Color3.fromRGB(218, 170, 63),
	Artisanry = Color3.fromRGB(176, 131, 240),
}

local STAT_SHORT: { [StatName]: string } = {
	Damage = "DMG",
	Health = "HP",
	Defense = "DEF",
	Speed = "SPD",
	Intelligence = "INT",
}

local PANEL_BG = Color3.fromRGB(18, 20, 28)
local TEXT = Color3.fromRGB(235, 237, 245)
local MUTED = Color3.fromRGB(150, 156, 175)
local GOLD = Color3.fromRGB(255, 209, 102)
local FONT = Font.fromEnum(Enum.Font.GothamMedium)
local FONT_BOLD = Font.fromEnum(Enum.Font.GothamBold)

local player = Players.LocalPlayer

local HudController = {}

local screenGui: ScreenGui
local panel: Frame
local body: Frame
local headerName: TextLabel
local headerLevel: TextLabel
local charXpLabel: TextLabel
local apLabel: TextLabel
local charFill: Frame
local lastCharLevel = 0
local statsLabel: TextLabel
local popupList: Frame
local rows: { [SkillName]: SkillRow } = {}
local collapsed = false
local refreshQueued = false

local function formatNumber(value: number): string
	local text = tostring(math.floor(value))
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function formatStat(value: number): string
	if value == math.floor(value) then
		return tostring(value)
	end
	return string.format("%.1f", value)
end

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	font: Font?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.FontFace = font or FONT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function buildSkillRow(skill: SkillName, order: number): SkillRow
	local row = Instance.new("Frame")
	row.Name = skill
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 30)
	row.LayoutOrder = order
	row.Parent = body

	local name = label(row, skill, 14, TEXT)
	name.Size = UDim2.new(0.5, 0, 0, 16)

	local level = label(row, "Lv 0", 14, SKILL_COLORS[skill], FONT_BOLD)
	level.Size = UDim2.new(0.5, 0, 0, 16)
	level.Position = UDim2.fromScale(0.5, 0)
	level.TextXAlignment = Enum.TextXAlignment.Right

	-- XP numbers sit right-aligned, just left of the level.
	local xp = label(row, "", 11, MUTED)
	xp.Size = UDim2.new(1, -52, 0, 16)
	xp.TextXAlignment = Enum.TextXAlignment.Right

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundColor3 = Color3.fromRGB(45, 48, 62)
	bar.BorderSizePixel = 0
	bar.Position = UDim2.fromOffset(0, 20)
	bar.Size = UDim2.new(1, 0, 0, 6)
	bar.Parent = row
	corner(bar, 3)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = SKILL_COLORS[skill]
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = bar
	corner(fill, 3)

	return { level = level, xp = xp, fill = fill, lastLevel = 0 }
end

local function setCollapsed(value: boolean)
	collapsed = value
	body.Visible = not value
	statsLabel.Visible = not value
end

local function buildPanel()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SekaiHud"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Enabled = false

	panel = Instance.new("Frame")
	panel.Name = "SkillsPanel"
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 12, 0.5, 0)
	panel.Size = UDim2.fromOffset(260, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = PANEL_BG
	panel.BackgroundTransparency = 0.15
	panel.Parent = screenGui
	corner(panel, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(70, 74, 95)
	stroke.Transparency = 0.4
	stroke.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = panel

	-- Scale the whole panel down on small screens.
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else 900
		scale.Scale = math.clamp(height / 900, 0.65, 1)
	end
	rescale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	-- Header (click to collapse).
	local header = Instance.new("TextButton")
	header.Name = "Header"
	header.Text = ""
	header.AutoButtonColor = false
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 20)
	header.LayoutOrder = 1
	header.Parent = panel
	header.Activated:Connect(function()
		setCollapsed(not collapsed)
	end)

	headerName = label(header, "", 15, TEXT, FONT_BOLD)
	headerName.Size = UDim2.fromScale(0.6, 1)
	headerName.TextTruncate = Enum.TextTruncate.AtEnd

	headerLevel = label(header, "", 15, GOLD, FONT_BOLD)
	headerLevel.Size = UDim2.fromScale(0.4, 1)
	headerLevel.Position = UDim2.fromScale(0.6, 0)
	headerLevel.TextXAlignment = Enum.TextXAlignment.Right

	-- Character XP bar, with unspent class AP on the right.
	local charRow = Instance.new("Frame")
	charRow.Name = "CharacterXp"
	charRow.BackgroundTransparency = 1
	charRow.Size = UDim2.new(1, 0, 0, 26)
	charRow.LayoutOrder = 2
	charRow.Parent = panel

	charXpLabel = label(charRow, "", 11, MUTED)
	charXpLabel.Size = UDim2.new(0.7, 0, 0, 14)

	apLabel = label(charRow, "", 11, MUTED, FONT_BOLD)
	apLabel.Size = UDim2.new(0.3, 0, 0, 14)
	apLabel.Position = UDim2.fromScale(0.7, 0)
	apLabel.TextXAlignment = Enum.TextXAlignment.Right

	local charBar = Instance.new("Frame")
	charBar.Name = "Bar"
	charBar.BackgroundColor3 = Color3.fromRGB(45, 48, 62)
	charBar.BorderSizePixel = 0
	charBar.Position = UDim2.fromOffset(0, 17)
	charBar.Size = UDim2.new(1, 0, 0, 8)
	charBar.Parent = charRow
	corner(charBar, 4)

	charFill = Instance.new("Frame")
	charFill.Name = "Fill"
	charFill.BackgroundColor3 = GOLD
	charFill.BorderSizePixel = 0
	charFill.Size = UDim2.fromScale(0, 1)
	charFill.Parent = charBar
	corner(charFill, 4)

	body = Instance.new("Frame")
	body.Name = "Skills"
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromScale(1, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 3
	body.Parent = panel

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 4)
	bodyLayout.Parent = body

	for index, skill: SkillName in Config.SKILLS do
		rows[skill] = buildSkillRow(skill, index)
	end

	statsLabel = label(panel, "", 12, MUTED)
	statsLabel.RichText = true
	statsLabel.TextWrapped = true
	statsLabel.Size = UDim2.fromScale(1, 0)
	statsLabel.AutomaticSize = Enum.AutomaticSize.Y
	statsLabel.LayoutOrder = 4

	-- XP popups stack to the right of the panel.
	popupList = Instance.new("Frame")
	popupList.Name = "XpPopups"
	popupList.BackgroundTransparency = 1
	popupList.AnchorPoint = Vector2.new(0, 0.5)
	popupList.Position = UDim2.new(0, 284, 0.5, 0)
	popupList.Size = UDim2.fromOffset(220, 200)
	popupList.Parent = screenGui

	local popupLayout = Instance.new("UIListLayout")
	popupLayout.SortOrder = Enum.SortOrder.LayoutOrder
	popupLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	popupLayout.Padding = UDim.new(0, 2)
	popupLayout.Parent = popupList

	-- Phones: start collapsed so the panel doesn't cover the screen.
	setCollapsed(UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)

	screenGui.Parent = player:WaitForChild("PlayerGui")
end

local function refresh()
	refreshQueued = false
	local name = player:GetAttribute("CharacterName")
	local class = player:GetAttribute("CharacterClass")
	headerName.Text = `{if typeof(name) == "string" then name else "..."} · {if typeof(class)
			== "string"
		then class
		else ""}`
	local charLevel, charInto, charNeeded = CharLevel.progress(getNumber("CharXp"))
	headerLevel.Text = `Lv {charLevel}`
	charXpLabel.Text = if charNeeded > 0
		then `XP {formatNumber(charInto)} / {formatNumber(charNeeded)}`
		else "XP MAX"
	local ap = getNumber("ClassAP")
	apLabel.Text = `AP {ap}`
	apLabel.TextColor3 = if ap > 0 then GOLD else MUTED
	local charTarget = UDim2.fromScale(if charNeeded > 0 then charInto / charNeeded else 1, 1)
	if charLevel ~= lastCharLevel then
		charFill.Size = charTarget
		lastCharLevel = charLevel
	else
		TweenService
			:Create(charFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = charTarget })
			:Play()
	end

	for _, skill: SkillName in Config.SKILLS do
		local row = rows[skill]
		local level, into, needed = SkillMath.progress(getNumber(`Xp_{skill}`))
		row.level.Text = `Lv {level}`
		row.xp.Text = if needed > 0 then `{formatNumber(into)} / {formatNumber(needed)}` else "MAX"
		local target = UDim2.fromScale(if needed > 0 then into / needed else 1, 1)
		if level ~= row.lastLevel then
			row.fill.Size = target -- bar wrapped around; don't animate backwards
			row.lastLevel = level
		else
			TweenService
				:Create(row.fill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = target })
				:Play()
		end
	end

	local parts = {}
	for _, stat: StatName in Config.STATS do
		table.insert(
			parts,
			`<font color="#EBEDF5">{STAT_SHORT[stat]}</font> {formatStat(getNumber(`Stat_{stat}`))}`
		)
	end
	statsLabel.Text = table.concat(parts, "   ")

	screenGui.Enabled = player:GetAttribute("DataLoaded") == true
end

local function queueRefresh()
	if not refreshQueued then
		refreshQueued = true
		task.defer(refresh)
	end
end

local function showXpPopup(text: string, color: Color3)
	local popup = label(popupList, text, 15, color, FONT_BOLD)
	popup.Size = UDim2.new(1, 0, 0, 18)
	popup.TextStrokeTransparency = 0.6
	popup.LayoutOrder = os.clock() * 1000 // 1
	task.delay(1.2, function()
		local fade = TweenService:Create(
			popup,
			TweenInfo.new(0.5),
			{ TextTransparency = 1, TextStrokeTransparency = 1 }
		)
		fade:Play()
		fade.Completed:Wait()
		popup:Destroy()
	end)
	-- Keep the stack short.
	local popups = popupList:GetChildren()
	if #popups > 7 then
		for _, child in popups do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
end

-- A big title with up to two lines under it, popping in at `height`
-- (fraction of the screen) and fading out.
local function showBanner(titleText: string, color: Color3, lines: { string }, height: number)
	local banner = Instance.new("Frame")
	banner.Name = "LevelUp"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, height)
	banner.Size = UDim2.fromOffset(420, 92)
	banner.BackgroundTransparency = 1
	banner.Parent = screenGui

	local title = label(banner, titleText, 30, color, FONT_BOLD)
	title.Size = UDim2.new(1, 0, 0, 36)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextStrokeTransparency = 0.4

	local subs = {}
	for index, text in lines do
		if index > 2 then
			break
		end
		local sub = label(banner, text, 16, GOLD, FONT_BOLD)
		sub.Size = UDim2.new(1, 0, 0, 20)
		sub.Position = UDim2.fromOffset(0, 18 + 22 * index)
		sub.TextXAlignment = Enum.TextXAlignment.Center
		sub.TextStrokeTransparency = 0.6
		table.insert(subs, sub)
	end

	local pop = Instance.new("UIScale")
	pop.Scale = 0.4
	pop.Parent = banner
	TweenService:Create(
		pop,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	task.delay(2.4, function()
		local info = TweenInfo.new(0.6)
		local fade =
			TweenService:Create(title, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
		fade:Play()
		for _, sub in subs do
			TweenService:Create(sub, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
		fade.Completed:Wait()
		banner:Destroy()
	end)
end

local function showSkillLevelUp(skill: SkillName, newLevel: number, levelsGained: number)
	local stat: StatName = Config.SKILL_STATS[skill]
	local gain = levelsGained * Config.STAT_PERCENT_PER_SKILL_LEVEL[stat]
	showBanner(
		`{skill:upper()} LEVEL {newLevel}`,
		SKILL_COLORS[skill],
		{ `+{formatStat(gain)}% {stat}` },
		0.24
	)
end

local function showCharLevelUp(newLevel: number, oldLevel: number)
	local gained = newLevel - oldLevel
	local rewards = { `+{formatNumber(gained * Config.CHAR_HP_PER_LEVEL)} HP` }
	local ap = CharLevel.apEarned(newLevel) - CharLevel.apEarned(oldLevel)
	if ap > 0 then
		table.insert(rewards, `+{ap} AP`)
	end

	local news = {}
	for level = oldLevel + 1, newLevel do
		for _, unlock in CharLevel.unlocksAt(level) do
			table.insert(news, `{unlock} unlocked`)
		end
	end
	if LevelTags.forLevel(newLevel).from > oldLevel then
		table.insert(news, `New level tag: {LevelTags.forLevel(newLevel).name}`)
	end

	local lines = { table.concat(rewards, "  ·  ") }
	if #news > 0 then
		table.insert(lines, table.concat(news, "  ·  "))
	end
	showBanner(`LEVEL {newLevel}`, GOLD, lines, 0.12)
end

local function onXpGained(rawSkill: unknown, rawAmount: unknown, rawTotal: unknown)
	if
		typeof(rawSkill) ~= "string"
		or typeof(rawAmount) ~= "number"
		or typeof(rawTotal) ~= "number"
	then
		return
	end
	if not table.find(Config.SKILLS, rawSkill :: any) then
		return
	end
	local skill: SkillName = rawSkill :: any
	showXpPopup(`+{formatNumber(rawAmount)} {skill} XP`, SKILL_COLORS[skill])
	local oldLevel = SkillMath.levelFromXp(rawTotal - rawAmount)
	local newLevel = SkillMath.levelFromXp(rawTotal)
	if newLevel > oldLevel then
		showSkillLevelUp(skill, newLevel, newLevel - oldLevel)
	end
end

local function onCharXpGained(rawAmount: unknown, rawTotal: unknown, rawReason: unknown)
	if typeof(rawAmount) ~= "number" or typeof(rawTotal) ~= "number" then
		return
	end
	-- "DungeonClear" -> "Dungeon Clear"
	local reason = if typeof(rawReason) == "string"
		then (rawReason:gsub("(%l)(%u)", "%1 %2"))
		else ""
	showXpPopup(`+{formatNumber(rawAmount)} XP  {reason}`, GOLD)
	local oldLevel = CharLevel.levelFromXp(rawTotal - rawAmount)
	local newLevel = CharLevel.levelFromXp(rawTotal)
	if newLevel > oldLevel then
		showCharLevelUp(newLevel, oldLevel)
	end
end

function HudController.start()
	buildPanel()
	player.AttributeChanged:Connect(queueRefresh)
	refresh()
	Remotes.get("XpGained").OnClientEvent:Connect(onXpGained)
	Remotes.get("CharXpGained").OnClientEvent:Connect(onCharXpGained)
end

return HudController
