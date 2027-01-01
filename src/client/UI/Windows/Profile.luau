--!strict
-- The Profile window (C): who you are and how far you've come.
--
--   Levels       character level and XP, the next unlock, your stats, and
--                every skill's level, XP and stat bonus
--                (this replaced the old skills panel on the left of the HUD)
--   Attributes   spending ability points (Attributes)
--   Collections  the collection log (CollectionLog; opens at level 5)
--
-- The Warrior's moves have their own window, Skills (K).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local LevelTags = require(ReplicatedStorage.Shared.Progression.LevelTags)
local Device = require(script.Parent.Parent.Device)
local ItemText = require(script.Parent.Parent.ItemText)
local PlayerStats = require(script.Parent.Parent.PlayerStats)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)
local Attributes = require(script.Parent.Attributes)
local CollectionLog = require(script.Parent.CollectionLog)
local WindowParts = require(script.Parent.WindowParts)

type SkillName = Types.SkillName
type StatName = Types.StatName

export type View = {
	root: Frame,
	refresh: () -> (),
	closed: () -> (),
}

type SkillRow = {
	level: TextLabel,
	bonus: TextLabel,
	xp: TextLabel,
	bar: Widgets.Bar,
}

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 1152
local HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y else 672
local GAP = if PHONE then 8 else 16
local BODY_TOP = WindowParts.HEADER_HEIGHT + GAP
local BODY_HEIGHT = HEIGHT - BODY_TOP
local PADDING = if PHONE then 14 else 18
local LEFT_WIDTH = if PHONE then 312 else 360
local CHARACTER_HEIGHT = if PHONE then 176 else 230
local STAT_ROW = if PHONE then 31 else 27

local TABS = {
	{ id = "Levels", label = "Levels" },
	{ id = "Attributes", label = "Attributes" },
	{ id = "Collections", label = "Collections" },
}

local player = Players.LocalPlayer

local Profile = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function formatNumber(value: number): string
	local text = tostring(math.floor(value))
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function nextUnlock(level: number): (string?, number)
	for at = level + 1, Config.MAX_CHAR_LEVEL do
		local unlocks = CharLevel.unlocksAt(at)
		if #unlocks > 0 then
			return unlocks[1], at
		end
	end
	return nil, 0
end

function Profile.build(parent: Instance, close: () -> ()): View
	local root = Widgets.make("Frame", {
		Name = "Profile",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})

	local header = WindowParts.header(root, WIDTH)
	local apLabel = Widgets.label(header.right, "", 14, Theme.TEXT, Theme.FONT_BOLD)
	apLabel.AutomaticSize = Enum.AutomaticSize.X
	apLabel.Size = UDim2.fromOffset(0, 20)
	apLabel.LayoutOrder = 1
	Widgets.make("UIPadding", { PaddingLeft = UDim.new(0, 10), Parent = apLabel })
	local closeButton = WindowParts.closeButton(header.right, "Profile", close)
	closeButton.LayoutOrder = 2

	local pages: { [string]: Frame } = {}
	local function page(id: string): Frame
		local frame = Widgets.make("Frame", {
			Name = id,
			Position = UDim2.fromOffset(0, BODY_TOP),
			Size = UDim2.fromOffset(WIDTH, BODY_HEIGHT),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = root,
		})
		pages[id] = frame
		return frame
	end

	local tabs: WindowParts.Tabs
	local function show(id: string)
		for pageId, frame in pages do
			frame.Visible = pageId == id
		end
		tabs.select(id)
	end
	tabs = WindowParts.tabs(header.center, TABS, show)

	---------------------------------------------------------------- Levels tab
	local skillsPage = page("Levels")

	local charBox, char = Widgets.panel(skillsPage, "Character")
	charBox.Size = UDim2.fromOffset(LEFT_WIDTH, CHARACTER_HEIGHT)
	Widgets.padding(char, PADDING, PADDING)
	Widgets.titleRule(char, "Character")

	-- Level in a diamond badge.
	local badge = Widgets.make("Frame", {
		Name = "LevelBadge",
		Position = UDim2.fromOffset(0, if PHONE then 28 else 38),
		Size = UDim2.fromOffset(72, 72),
		BackgroundTransparency = 1,
		Parent = char,
	})
	local gem = Widgets.diamond(badge, 50, Theme.PANEL_BOTTOM, Theme.SILVER)
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.fromScale(0.5, 0.5)
	local gemInner = Widgets.diamond(gem, 42, Theme.PANEL_BOTTOM, Theme.ACCENT)
	gemInner.Rotation = 0
	gemInner.AnchorPoint = Vector2.new(0.5, 0.5)
	gemInner.Position = UDim2.fromScale(0.5, 0.5)
	local lvSmall = Widgets.label(badge, "LV", 10, Theme.MUTED, Theme.FONT_BOLD)
	lvSmall.Position = UDim2.fromOffset(0, 17)
	lvSmall.Size = UDim2.new(1, 0, 0, 12)
	lvSmall.TextXAlignment = Enum.TextXAlignment.Center
	local lvNumber = Widgets.label(badge, "0", 22, Color3.new(1, 1, 1), Theme.FONT_TITLE)
	lvNumber.Position = UDim2.fromOffset(0, 29)
	lvNumber.Size = UDim2.new(1, 0, 0, 26)
	lvNumber.TextXAlignment = Enum.TextXAlignment.Center

	local xpCaption = Widgets.label(char, "Character XP", 12, Theme.MUTED)
	local captionTop = if PHONE then 32 else 44
	xpCaption.Position = UDim2.fromOffset(90, captionTop)
	xpCaption.Size = UDim2.new(1, -90, 0, 16)
	local xpNumbers = Widgets.label(char, "", 12, Theme.MUTED)
	xpNumbers.Position = UDim2.fromOffset(90, captionTop)
	xpNumbers.Size = UDim2.new(1, -90, 0, 16)
	xpNumbers.TextXAlignment = Enum.TextXAlignment.Right
	local charBar = Widgets.bar(char, "XpBar", Theme.XP, 10)
	charBar.frame.Position = UDim2.fromOffset(94, captionTop + 22)
	charBar.frame.Size = UDim2.new(1, -98, 0, 10)
	local tagLabel = Widgets.label(char, "", 12, Theme.MUTED)
	tagLabel.RichText = true
	tagLabel.Position = UDim2.fromOffset(90, captionTop + 40)
	tagLabel.Size = UDim2.new(1, -90, 0, 16)

	local unlockRow = WindowParts.row(char, 38, 1)
	unlockRow.AnchorPoint = Vector2.new(0, 1)
	unlockRow.Position = UDim2.fromScale(0, 1)
	local unlockLabel = Widgets.label(unlockRow, "", 13, Theme.TEXT)
	unlockLabel.RichText = true
	unlockLabel.Position = UDim2.fromOffset(12, 0)
	unlockLabel.Size = UDim2.new(1, -24, 1, 0)

	local statsBox: Frame, statsContent: GuiObject = Widgets.panel(skillsPage, "Stats")
	statsBox.Position = UDim2.fromOffset(0, CHARACTER_HEIGHT + GAP)
	statsBox.Size = UDim2.fromOffset(LEFT_WIDTH, BODY_HEIGHT - CHARACTER_HEIGHT - GAP)
	if PHONE then
		statsContent = WindowParts.scroll(statsContent)
	else
		Widgets.padding(statsContent, PADDING, PADDING)
	end
	-- Nine rows: 24 (title) + 9 * 27 + 9 * 5 (gaps) = 312 of the 314 there.
	Widgets.list(statsContent, Enum.FillDirection.Vertical, 5)
	Widgets.titleRule(statsContent, "Stats", 0)
	local statValues: { [string]: TextLabel } = {}
	local statTotals: { [string]: TextLabel } = {}
	for index, stat: StatName in Config.STATS do
		local row = WindowParts.row(statsContent, STAT_ROW, index)
		local dot = Widgets.diamond(row, 7, Theme.STAT_COLORS[stat])
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.new(0, 16, 0.5, 0)
		local name =
			Widgets.label(row, Config.STAT_LABELS[stat] or stat, 13, Theme.TEXT, Theme.FONT_BOLD)
		name.AnchorPoint = Vector2.new(0, 0.5)
		name.Position = UDim2.new(0, 28, 0.5, 0)
		name.Size = UDim2.fromOffset(120, 18)
		local total = Widgets.label(row, "", 12, Theme.MUTED)
		total.AnchorPoint = Vector2.new(1, 0.5)
		total.Position = UDim2.new(1, -76, 0.5, 0)
		total.Size = UDim2.fromOffset(100, 16)
		total.TextXAlignment = Enum.TextXAlignment.Right
		local value = Widgets.label(row, "", 17, Theme.TEXT, Theme.FONT_HEAVY)
		value.AnchorPoint = Vector2.new(1, 0.5)
		value.Position = UDim2.new(1, -12, 0.5, 0)
		value.Size = UDim2.fromOffset(60, 20)
		value.TextXAlignment = Enum.TextXAlignment.Right
		statValues[stat] = value
		statTotals[stat] = total
	end

	local skillsBox, skillsContent = Widgets.panel(skillsPage, "Skills", true)
	skillsBox.Position = UDim2.fromOffset(LEFT_WIDTH + GAP, 0)
	skillsBox.Size = UDim2.fromOffset(WIDTH - LEFT_WIDTH - GAP, BODY_HEIGHT)
	Widgets.padding(skillsContent, PADDING + 2, PADDING)
	Widgets.list(skillsContent, Enum.FillDirection.Vertical, if PHONE then 6 else 12)
	if not PHONE then
		Widgets.titleRule(skillsContent, "Skills", 0)
	end
	-- A phone's rows are lower: the bonus goes under the name.
	local rowHeight = if PHONE then 59 else 70
	local textLeft = if PHONE then 66 else 76

	local skillRows: { [string]: SkillRow } = {}
	for index, skill: SkillName in Config.SKILLS do
		local color = Theme.SKILL_COLORS[skill]
		local row = WindowParts.row(skillsContent, rowHeight, index)
		local tile = Widgets.make("Frame", {
			Name = "Tile",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(46, 46),
			BackgroundColor3 = Theme.SLOT,
			Parent = row,
		})
		Widgets.corner(tile, Theme.SLOT_RADIUS)
		Widgets.stroke(tile, color, 1, 0)
		local initial = Widgets.label(tile, skill:sub(1, 1), 22, color, Theme.FONT_TITLE)
		initial.Size = UDim2.fromScale(1, 1)
		initial.TextXAlignment = Enum.TextXAlignment.Center

		-- "COMBAT  +35% Strength" on one line.
		local nameLine = Widgets.make("Frame", {
			Name = "NameLine",
			Position = UDim2.fromOffset(textLeft, if PHONE then 5 else 10),
			Size = UDim2.new(1, -350, 0, 22),
			BackgroundTransparency = 1,
			Parent = row,
		})
		Widgets.list(
			nameLine,
			Enum.FillDirection.Horizontal,
			10,
			nil,
			Enum.VerticalAlignment.Center
		)
		local name = Widgets.title(nameLine, skill, 15)
		name.LayoutOrder = 1
		local bonus = Widgets.label(nameLine, "", 12, Theme.MUTED)
		bonus.AutomaticSize = Enum.AutomaticSize.X
		bonus.Size = UDim2.fromOffset(0, 16)
		bonus.LayoutOrder = 2
		if PHONE then
			bonus.Position = UDim2.fromOffset(textLeft, 26)
			bonus.Parent = row
		end
		local xp = Widgets.label(row, "", 12, Theme.MUTED)
		xp.AnchorPoint = Vector2.new(1, 0)
		xp.Position = UDim2.new(1, -96, 0, if PHONE then 8 else 14)
		xp.Size = UDim2.fromOffset(160, 16)
		xp.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Widgets.bar(row, "Bar", { color, color:Lerp(Color3.new(0, 0, 0), 0.35) }, 9)
		bar.frame.Position = UDim2.fromOffset(textLeft, if PHONE then 46 else 42)
		bar.frame.Size = UDim2.new(1, -textLeft - 100, 0, if PHONE then 8 else 9)
		local level = Widgets.label(row, "", 18, color, Theme.FONT_TITLE)
		level.AnchorPoint = Vector2.new(1, 0.5)
		level.Position = UDim2.new(1, -14, 0.5, 0)
		level.Size = UDim2.fromOffset(72, 24)
		level.TextXAlignment = Enum.TextXAlignment.Right
		skillRows[skill] = { level = level, bonus = bonus, xp = xp, bar = bar }
	end

	------------------------------------------------------------ Attributes tab
	local attributes: Attributes.Page
	local function refreshAp()
		local ap = attributes.left()
		apLabel.Text = `{ap} AP to spend`
		apLabel.TextColor3 = if ap > 0 then Theme.TEXT else Theme.MUTED
		tabs.mark("Attributes", ap > 0)
	end
	attributes = Attributes.build(page("Attributes"), refreshAp)

	----------------------------------------------------------- Collections tab
	local collectionsPage = page("Collections")
	local collectionsBox, collections = Widgets.panel(collectionsPage, "Collections", true)
	collectionsBox.Size = UDim2.fromOffset(WIDTH, BODY_HEIGHT)
	Widgets.padding(collections, if PHONE then 14 else 24, if PHONE then 12 else 20)
	local refreshLog = CollectionLog.build(collections)

	show("Levels")

	local function refresh()
		refreshLog()
		local charLevel, into, needed = CharLevel.progress(getNumber("CharXp"))
		WindowParts.fillHeader(header, charLevel)
		attributes.refresh()
		refreshAp()

		lvNumber.Text = tostring(charLevel)
		xpNumbers.Text = if needed > 0
			then `{formatNumber(into)} / {formatNumber(needed)}`
			else "MAX"
		charBar.set(if needed > 0 then into / needed else 1, nil, true)
		local tag = LevelTags.forLevel(charLevel)
		tagLabel.Text = `Level tag: <font color="#{tag.colors[1]:ToHex()}"><b>{tag.name}</b></font>`
		local feature, at = nextUnlock(charLevel)
		unlockLabel.Text = if feature
			then `Next unlock: <b>{feature}</b> at Lv {at}`
			else "Everything is unlocked"

		for _, stat: StatName in Config.STATS do
			statValues[stat].Text = ItemText.value(stat, PlayerStats.get(stat))
		end
		statTotals.Damage.Text = `Total {ItemText.number(PlayerStats.totalDamage())}`
		statTotals.Mana.Text = `Total {ItemText.number(PlayerStats.totalMana())}`

		for _, skill: SkillName in Config.SKILLS do
			local row = skillRows[skill]
			local level, skillInto, skillNeeded = SkillMath.progress(getNumber(`Xp_{skill}`))
			row.level.Text = `LV {level}`
			local bonuses = {}
			for _, stat: StatName in Config.SKILL_STATS[skill] do
				table.insert(
					bonuses,
					ItemText.bonus(stat, level * Config.STAT_PER_SKILL_LEVEL[stat])
				)
			end
			row.bonus.Text = table.concat(bonuses, ", ")
			row.xp.Text = if skillNeeded > 0
				then `{formatNumber(skillInto)} / {formatNumber(skillNeeded)} XP`
				else "MAX"
			row.bar.set(if skillNeeded > 0 then skillInto / skillNeeded else 1, nil, true)
		end
	end

	return {
		root = root,
		refresh = refresh,
		closed = attributes.drop,
	}
end

return Profile
