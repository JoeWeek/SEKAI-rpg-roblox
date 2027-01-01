--!strict
-- The Attributes page of the Profile window: where ability points (AP) go.
--
-- One row per attribute with its points, what they add and the stats they
-- raise. - and + try points out: every number shows what it would become.
-- Confirm spends them (the SpendAP remote; CharacterLevelService checks).
-- What a point does is in Config.CLASS_ATTRIBUTES. Strength also shows what
-- you hit for, and Intelligence your mana bar.
--
-- Reset takes every spent point back out, once you've said yes to its price
-- (Config.AP_RESET; the ResetAP remote).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Device = require(script.Parent.Parent.Device)
local ItemText = require(script.Parent.Parent.ItemText)
local PlayerStats = require(script.Parent.Parent.PlayerStats)
local Popup = require(script.Parent.Parent.Popup)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

type AttributeName = Types.AttributeName
type StatName = Types.StatName

export type Page = {
	refresh: () -> (),
	left: () -> number, -- AP not spent or tried out yet
	drop: () -> (), -- forgets the points being tried out
}

type StatText = { name: TextLabel, value: TextLabel }

type Row = {
	bonus: TextLabel,
	stats: { StatText },
	count: TextLabel,
	less: TextButton,
	more: TextButton,
}

type Effect = { stat: StatName, each: number }
type Adding = { [StatName]: number }

local PHONE = Device.PHONE
local ROW_HEIGHT = if PHONE then 60 else 80
local ROW_GAP = if PHONE then 6 else 12
local STAT_LEFT = if PHONE then 318 else 410
local STAT_WIDTH = if PHONE then 118 else 170
local TEXT_LEFT = if PHONE then 70 else 84
local TILE = if PHONE then 44 else 52
-- Numbers beside an attribute.
local STAT_COLUMNS = 3
local BUTTON_HEIGHT = 46
-- Seconds between points while + or - is held down.
local HOLD_EVERY = 0.12
-- Seconds to wait for the server's answer before Confirm works again.
local ANSWER_WAIT = 3

local SHORT: { [AttributeName]: string } = {
	Strength = "STR",
	Vitality = "VIT",
	Agility = "AGI",
	Intelligence = "INT",
	Dexterity = "DEX",
}

local COLORS: { [AttributeName]: Color3 } = {
	Strength = Theme.STAT_COLORS.Strength,
	Vitality = Theme.STAT_COLORS.Health,
	Agility = Theme.STAT_COLORS.Speed,
	Intelligence = Theme.STAT_COLORS.Intelligence,
	Dexterity = Theme.STAT_COLORS.CritDamage,
}

local player = Players.LocalPlayer

local Attributes = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local points = PlayerStats.points

-- What a point in it adds for the player's class, in the stats' order.
local function effectsOf(attribute: AttributeName): { Effect }
	local class = player:GetAttribute("CharacterClass")
	local byStat = (Config.CLASS_ATTRIBUTES :: any)[class or "Warrior"][attribute]
	local effects: { Effect } = {}
	for _, stat: StatName in Config.STATS do
		if byStat[stat] then
			table.insert(effects, { stat = stat, each = byStat[stat] })
		end
	end
	return effects
end

type Shown = { name: string, now: string, after: string }

-- The numbers beside an attribute: the stats it raises, as they are and with
-- everything being tried out, then what they come to.
local function shownFor(attribute: AttributeName, adding: Adding): { Shown }
	local shown: { Shown } = {}
	for _, effect in effectsOf(attribute) do
		local stat: StatName = effect.stat
		local now = PlayerStats.get(stat)
		table.insert(shown, {
			name = ItemText.stat(stat),
			now = ItemText.value(stat, now),
			after = ItemText.value(stat, now + (adding[stat] or 0)),
		})
	end
	local total: ((Adding?) -> number)? = if attribute == "Strength"
		then PlayerStats.totalDamage
		elseif attribute == "Intelligence" then PlayerStats.totalMana
		else nil
	if total then
		table.insert(shown, {
			name = if attribute == "Strength" then "Total Damage" else "Total Mana",
			now = ItemText.number(total(nil)),
			after = ItemText.number(total(adding)),
		})
	end
	return shown
end

-- `onChange` runs whenever points are tried out or taken back.
function Attributes.build(parent: Frame, onChange: () -> ()): Page
	local spendRemote = Remotes.get("SpendAP")
	local resetRemote = Remotes.get("ResetAP")
	local box, content = Widgets.panel(parent, "Attributes", true)
	box.Size = UDim2.fromScale(1, 1)
	Widgets.padding(content, if PHONE then 14 else 24, if PHONE then 12 else 20)
	local list = Widgets.make("Frame", {
		Name = "List",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = content,
	})
	Widgets.list(list, Enum.FillDirection.Vertical, ROW_GAP)
	if not PHONE then
		Widgets.titleRule(list, "Attributes", 0)
	end

	local rows: { [AttributeName]: Row } = {}
	local trying: { [AttributeName]: number } = {} -- points not confirmed yet
	-- Points each attribute has once the server has spent what was confirmed.
	local waitingFor: { [AttributeName]: number }? = nil
	local asking = false -- "Take back 12 points?" is up
	local resetting = 0 -- counts presses on Reset; 0 is none on its way
	local refresh: () -> ()

	local function drop()
		for _, attribute: AttributeName in Config.ATTRIBUTES do
			trying[attribute] = 0
		end
	end
	drop()

	local function tried(): number
		local total = 0
		for _, amount in trying do
			total += amount
		end
		return total
	end

	local function spent(): number
		local total = 0
		for _, attribute: AttributeName in Config.ATTRIBUTES do
			total += points(attribute)
		end
		return total
	end

	local function left(): number
		return getNumber("ClassAP") - tried()
	end

	local function try(attribute: AttributeName, step: number)
		local amount = trying[attribute] + step
		if waitingFor or resetting > 0 or amount < 0 or step > left() then
			return
		end
		trying[attribute] = amount
		asking = false
		refresh()
		onChange()
	end

	for index, attribute: AttributeName in Config.ATTRIBUTES do
		local color = COLORS[attribute]
		local frame = WindowParts.row(list, ROW_HEIGHT, index)
		frame.Name = attribute

		local tile = Widgets.make("Frame", {
			Name = "Tile",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
			Size = UDim2.fromOffset(TILE, TILE),
			BackgroundColor3 = Theme.SLOT,
			Parent = frame,
		})
		Widgets.corner(tile, Theme.SLOT_RADIUS)
		Widgets.stroke(tile, color, 1, 0)
		local short = Widgets.label(tile, SHORT[attribute], 17, color, Theme.FONT_TITLE)
		short.Size = UDim2.fromScale(1, 1)
		short.TextXAlignment = Enum.TextXAlignment.Center

		local name = Widgets.title(frame, attribute, 17)
		name.Position = UDim2.fromOffset(TEXT_LEFT, if PHONE then 8 else 17)
		local bonus = Widgets.label(frame, "", 13, Theme.MUTED)
		bonus.Name = "Bonus"
		bonus.Position = UDim2.fromOffset(TEXT_LEFT, if PHONE then 33 else 43)
		bonus.Size = UDim2.fromOffset(STAT_LEFT - TEXT_LEFT - 10, 18)

		local stats: { StatText } = {}
		for column = 1, STAT_COLUMNS do
			local x = STAT_LEFT + (column - 1) * STAT_WIDTH
			local statName = Widgets.label(frame, "", 12, Theme.MUTED, Theme.FONT_BOLD)
			statName.Position = UDim2.fromOffset(x, if PHONE then 9 else 17)
			statName.Size = UDim2.fromOffset(STAT_WIDTH - 10, 16)
			local size = if PHONE then 17 else 20
			local value = Widgets.label(frame, "", size, Theme.TEXT, Theme.FONT_HEAVY)
			value.Name = `Stat{column}`
			value.RichText = true
			value.Position = UDim2.fromOffset(x, if PHONE then 28 else 37)
			value.Size = UDim2.fromOffset(STAT_WIDTH - 10, 26)
			table.insert(stats, { name = statName, value = value })
		end

		local controls = Widgets.make("Frame", {
			Name = "Controls",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -16, 0.5, 0),
			Size = UDim2.fromOffset(160, 42),
			BackgroundTransparency = 1,
			Parent = frame,
		})
		local less = Popup.holdButton(controls, "-", function()
			try(attribute, -1)
		end, HOLD_EVERY)
		less.Name = "Less"
		less.Size = UDim2.fromOffset(42, 42)
		local count = Widgets.label(controls, "0", 22, Theme.TEXT, Theme.FONT_HEAVY)
		count.Name = "Count"
		count.Position = UDim2.fromOffset(42, 0)
		count.Size = UDim2.new(1, -84, 1, 0)
		count.TextXAlignment = Enum.TextXAlignment.Center
		local more = Popup.holdButton(controls, "+", function()
			try(attribute, 1)
		end, HOLD_EVERY)
		more.Name = "More"
		more.AnchorPoint = Vector2.new(1, 0)
		more.Position = UDim2.fromScale(1, 0)
		more.Size = UDim2.fromOffset(42, 42)

		rows[attribute] = { bonus = bonus, stats = stats, count = count, less = less, more = more }
	end

	-- Under the rows: Reset and its price at the left, Confirm at the right,
	-- or "Take back 12 points?" in their place.
	local function footer(name: string): Frame
		return Widgets.make("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
			BackgroundTransparency = 1,
			Parent = content,
		})
	end
	-- A line of things from the left, and a text in one.
	local function line(name: string, row: Frame): Frame
		local frame = Widgets.make("Frame", {
			Name = name,
			Size = UDim2.fromScale(0.6, 1),
			BackgroundTransparency = 1,
			Parent = row,
		})
		Widgets.list(frame, Enum.FillDirection.Horizontal, 9, nil, Enum.VerticalAlignment.Center)
		return frame
	end
	local function words(row: Frame, color: Color3, order: number): TextLabel
		local label = Widgets.label(row, "", 17, color, Theme.FONT_BOLD)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 23)
		label.LayoutOrder = order
		return label
	end

	local usual = footer("Buttons")
	local offer = line("Offer", usual)
	local reset = Popup.button(offer, "Reset points")
	reset.Name = "Reset"
	reset.Size = UDim2.fromOffset(180, BUTTON_HEIGHT)
	local offerCoin = WindowParts.coin(offer, 16)
	offerCoin.LayoutOrder = 2
	local offerPrice = words(offer, Theme.TEXT, 3)
	offerPrice.Name = "Price"

	local question = footer("Question")
	question.Visible = false
	local asks = line("Asks", question)
	local askText = words(asks, Theme.TITLE, 1)
	local askCoin = WindowParts.coin(asks, 16)
	askCoin.LayoutOrder = 2
	local askPrice = words(asks, Theme.TITLE, 3)
	local yes = Popup.button(question, "Reset", true)
	yes.Name = "Yes"
	yes.AnchorPoint = Vector2.new(1, 0)
	yes.Position = UDim2.fromScale(1, 0)
	yes.Size = UDim2.fromOffset(160, BUTTON_HEIGHT)
	local no = Popup.button(question, "Keep")
	no.AnchorPoint = Vector2.new(1, 0)
	no.Position = UDim2.new(1, -172, 0, 0)
	no.Size = UDim2.fromOffset(160, BUTTON_HEIGHT)

	-- What taking every point back costs now.
	local function price(): number
		return CharLevel.apResetCost(getNumber("CharLevel"), spent())
	end
	local function canReset(): boolean
		return waitingFor == nil
			and resetting == 0
			and spent() > 0
			and getNumber("Coins") >= price()
	end
	reset.Activated:Connect(function()
		if canReset() then
			asking = true
			drop()
			refresh()
			onChange()
		elseif spent() > 0 and getNumber("Coins") < price() then
			UiSounds.play("Error")
		end
	end)
	no.Activated:Connect(function()
		asking = false
		refresh()
	end)
	local presses = 0
	yes.Activated:Connect(function()
		if not asking or not canReset() then
			return
		end
		presses += 1
		local press = presses
		resetting = press
		resetRemote:FireServer(price())
		task.delay(ANSWER_WAIT, function()
			if resetting == press then
				resetting = 0
				refresh()
			end
		end)
		refresh()
	end)

	local confirm = Popup.button(usual, "Confirm", true)
	confirm.AnchorPoint = Vector2.new(1, 1)
	confirm.Position = UDim2.fromScale(1, 1)
	confirm.Size = UDim2.fromOffset(220, BUTTON_HEIGHT)
	confirm.Activated:Connect(function()
		if waitingFor or resetting > 0 or tried() == 0 then
			return
		end
		local target: { [AttributeName]: number } = {}
		local spend: { [AttributeName]: number } = {}
		for attribute: AttributeName, amount in trying do
			if amount > 0 then
				target[attribute] = points(attribute) + amount
				spend[attribute] = amount
			end
		end
		waitingFor = target
		spendRemote:FireServer(spend)
		task.delay(ANSWER_WAIT, function()
			if waitingFor == target then
				waitingFor = nil
				refresh()
			end
		end)
		refresh()
	end)

	local function light(button: TextButton, on: boolean)
		button.TextColor3 = if on then Theme.TITLE else Theme.DIM
	end

	function refresh()
		local target = waitingFor
		if target then
			local done = true
			for attribute: AttributeName, amount in target do
				done = done and points(attribute) >= amount
			end
			if done then
				waitingFor = nil
				for attribute: AttributeName in target do
					Widgets.pop(rows[attribute].count)
				end
				drop()
				UiSounds.play("Confirm")
			end
		end
		if spent() == 0 then
			asking = false
			if resetting > 0 then
				resetting = 0
				for _, row in rows do
					Widgets.pop(row.count)
				end
				UiSounds.play("Confirm")
			end
		end
		if waitingFor == nil and left() < 0 then
			drop() -- they were spent or taken some other way
		end

		-- What everything tried out adds to each stat: two attributes can
		-- raise the same one.
		local adding: Adding = {}
		for _, attribute: AttributeName in Config.ATTRIBUTES do
			for _, effect in effectsOf(attribute) do
				adding[effect.stat] = (adding[effect.stat] or 0) + trying[attribute] * effect.each
			end
		end

		local rest = left()
		for _, attribute: AttributeName in Config.ATTRIBUTES do
			local row = rows[attribute]
			local extra = trying[attribute]
			local total = points(attribute) + extra
			local hex = COLORS[attribute]:ToHex()
			row.count.Text = tostring(total)
			row.count.TextColor3 = if extra > 0 then COLORS[attribute] else Theme.TEXT
			light(row.less, extra > 0)
			light(row.more, rest > 0)

			local bonuses = {}
			for _, effect in effectsOf(attribute) do
				table.insert(bonuses, ItemText.bonus(effect.stat, total * effect.each))
			end
			local shown = shownFor(attribute, adding)
			for column, text in row.stats do
				local stat = shown[column]
				text.name.Text = if stat then stat.name:upper() else ""
				text.value.Text = if stat == nil
					then ""
					elseif
						extra > 0
					then `{stat.now} <font color="#{Theme.DIM:ToHex()}">›</font> <font color="#{hex}">{stat.after}</font>`
					else stat.now
			end
			row.bonus.Text = table.concat(bonuses, ", ")
			row.bonus.TextColor3 = if extra > 0 then COLORS[attribute] else Theme.MUTED
		end
		local ready = waitingFor == nil and tried() > 0
		confirm.BackgroundColor3 = if ready then Theme.ACCENT else Theme.ROW
		light(confirm, ready)

		local cost = price()
		local affords = getNumber("Coins") >= cost
		light(reset, canReset())
		offerCoin.Visible = spent() > 0 and cost > 0
		offerPrice.Text = if spent() == 0
			then ""
			elseif cost == 0 then `Free until level {Config.AP_RESET.FREE_BELOW}`
			else Widgets.commas(cost)
		offerPrice.TextColor3 = if cost == 0
			then Theme.MUTED
			elseif affords then Theme.TEXT
			else Theme.BAD
		if asking and not affords then
			asking = false -- the coins went somewhere else
		end
		usual.Visible = not asking
		question.Visible = asking
		if asking then
			local what = if spent() == 1 then "your 1 point" else `all {spent()} points`
			askText.Text = if cost > 0 then `Take back {what} for` else `Take back {what}?`
			askCoin.Visible = cost > 0
			askPrice.Text = if cost > 0 then `{Widgets.commas(cost)}?` else ""
			light(yes, canReset())
		end
	end

	return {
		refresh = refresh,
		left = left,
		drop = function()
			asking = false
			if waitingFor == nil then
				drop()
			end
			refresh()
		end,
	}
end

return Attributes
