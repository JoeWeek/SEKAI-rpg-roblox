--!strict
-- EnhancePopup: the box over the Inventory where a weapon, armour piece or
-- accessory is enhanced (Shared/Items/Enhance has the rules and prices).
--
--   Middle        the item, big
--   Top left      its name and kind
--   Bottom left   its level: a diamond for each one it can have
--   Top right     its stats now and, in green, what they'd become
--   Bottom right  what it costs and the Enhance button
--
--   local popup = EnhancePopup.build(root)   root: the Inventory's own frame
--   popup.open("CopperSword", 3, true)       the +3 sword you're wearing
--
-- The server charges and does it (InventoryService); once it answers, the
-- item flashes and the popup shows the next level. Press outside the box,
-- or its X, to go back to the Inventory.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Enhance = require(ReplicatedStorage.Shared.Items.Enhance)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local ItemPanes = require(script.Parent.Parent.ItemPanes)
local Device = require(script.Parent.Parent.Device)
local Items = require(script.Parent.Parent.Items)
local ItemText = require(script.Parent.Parent.ItemText)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

type StatName = Types.StatName

export type EnhancePopup = {
	open: (id: string, plus: number, worn: boolean) -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

-- The piece of gear on show.
type Shown = { def: ItemDefs.ItemDef, plus: number, worn: boolean }

local EnhancePopup = {}

local PHONE = Device.PHONE
local WIDTH = if PHONE then WindowParts.PHONE_SIZE.X else 1060
local BODY_TOP = WindowParts.HEADER_HEIGHT + (if PHONE then 8 else 10)
local BODY_HEIGHT = if PHONE then WindowParts.PHONE_SIZE.Y - BODY_TOP else 520
local PAD = if PHONE then 16 else 24
local SIDE_WIDTH = if PHONE then 282 else 300 -- the column on each side of the item
local PICTURE = if PHONE then 290 else 420
local GLOW = if PHONE then 220 else 330
local GLOW_CLEAR = 0.9 -- how see-through its light is
local ROW = if PHONE then 36 else 40
local ROW_GAP = 6
-- The item swings this far to each side, once every SWAY_TIME seconds.
local SWAY = math.rad(28)
local SWAY_TIME = 6
local PIP = 14
local PIP_GAP = if PHONE then 11 else 13
local PIP_ROW = 46 -- as tall as the Enhance button beside it
local AMBIENT = Color3.fromRGB(170, 160, 150)
local LIGHT = Color3.fromRGB(255, 244, 228)
-- A new level: the item's flash, and the rings and sparks round it.
local FLASH = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BURST = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SPARKS = 24
-- Seconds to wait for the server's answer before the button works again.
local ANSWER_WAIT = 3
-- Seconds after a new level before the button takes another press, so a
-- double click buys one level, not two.
local NEXT_WAIT = 0.35

local player = Players.LocalPlayer
local make = Widgets.make

local function coins(): number
	local value = player:GetAttribute("Coins")
	return if typeof(value) == "number" then value else 0
end

-- Whether you have everything `cost` asks for.
local function canPay(cost: Enhance.Cost): boolean
	for _, material in cost.materials do
		if Items.count(material.item) < material.count then
			return false
		end
	end
	return coins() >= cost.coins
end

function EnhancePopup.build(root: Frame): EnhancePopup
	-- Darkens the Inventory and keeps clicks off it.
	local shade = make("TextButton", {
		Name = "EnhanceShade",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6000, 6000), -- past every edge of the screen
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 40,
		Parent = root,
	})
	shade:SetAttribute("SilentClick", true)
	local frame = make("Frame", {
		Name = "Enhance",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, BODY_TOP + BODY_HEIGHT),
		BackgroundTransparency = 1,
		Active = true, -- a press on the box isn't one outside it
		Visible = false,
		ZIndex = 41,
		Parent = root,
	})
	local scale = make("UIScale", { Name = "Open", Parent = frame })
	WindowParts.titlePlate(frame, "Enhance")
	local box, body = Widgets.panel(frame, "Body")
	box.Position = UDim2.fromOffset(0, BODY_TOP)
	box.Size = UDim2.fromOffset(WIDTH, BODY_HEIGHT)
	box.BackgroundTransparency = 0

	local shown: Shown? = nil
	local waiting = 0 -- goes up with every press and every answer
	local isWaiting = false
	local readyAt = 0 -- os.clock() when the button takes presses again
	local refresh: () -> ()

	-- Middle: the item ---------------------------------------------------------

	local stage = make("Frame", {
		Name = "Item",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PICTURE, PICTURE),
		BackgroundTransparency = 1,
		Parent = body,
	})
	-- A round light in its colour behind it.
	local glow = make("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(GLOW, GLOW),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = GLOW_CLEAR,
		Parent = stage,
	})
	Widgets.corner(glow, GLOW / 2)
	local ring = make("Frame", {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 24, 1, 24),
		BackgroundTransparency = 1,
		Parent = glow,
	})
	Widgets.corner(ring, GLOW / 2 + 12)
	local ringLine = Widgets.stroke(ring, Theme.SILVER, 1, 0.8)
	local picture = make("ViewportFrame", {
		Name = "Picture",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = AMBIENT,
		LightColor = LIGHT,
		LightDirection = Vector3.new(-1, -1, -1),
		ZIndex = 2,
		Parent = stage,
	})

	-- Left: name, level ----------------------------------------------------------

	local about = make("Frame", {
		Name = "About",
		Position = UDim2.fromOffset(PAD, PAD),
		Size = UDim2.new(0, SIDE_WIDTH, 1, -2 * PAD),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local names = make("Frame", {
		Name = "Names",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = about,
	})
	Widgets.list(names, Enum.FillDirection.Vertical, 4)
	local name = Widgets.label(names, "", 26, Theme.TITLE, Theme.FONT_TITLE)
	name.AutomaticSize = Enum.AutomaticSize.Y
	name.Size = UDim2.new(1, 0, 0, 30)
	name.TextWrapped = true
	name.LayoutOrder = 1
	local kind = Widgets.label(names, "", 14, Theme.MUTED)
	kind.Size = UDim2.new(1, 0, 0, 18)
	kind.LayoutOrder = 2

	local levelBox = make("Frame", {
		Name = "Level",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = about,
	})
	Widgets.list(levelBox, Enum.FillDirection.Vertical, ROW_GAP)
	local levelTitle = Widgets.titleRule(levelBox, "Level", 0)
	local levels = Widgets.label(levelTitle, "", 16, Theme.TEXT, Theme.FONT_HEAVY)
	levels.AutomaticSize = Enum.AutomaticSize.X
	levels.Size = UDim2.fromOffset(0, 20)
	levels.RichText = true
	levels.LayoutOrder = 4
	local pipStrip = WindowParts.row(levelBox, PIP_ROW, 1)
	local pipRow = make("Frame", {
		Name = "Diamonds",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Enhance.MAX * PIP + (Enhance.MAX - 1) * PIP_GAP, PIP),
		BackgroundTransparency = 1,
		Parent = pipStrip,
	})
	local pips: { { frame: Frame, edge: UIStroke } } = {}
	for level = 1, Enhance.MAX do
		local pip = Widgets.diamond(pipRow, PIP, Theme.TRACK)
		pip.Position = UDim2.fromOffset((level - 1) * (PIP + PIP_GAP), 0)
		pips[level] = { frame = pip, edge = Widgets.stroke(pip, Theme.SILVER, 1, 0.5) }
	end

	-- Right: stats, cost, button -----------------------------------------------

	local detail = make("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, PAD),
		Size = UDim2.new(0, SIDE_WIDTH, 1, -2 * PAD),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local stats = make("Frame", {
		Name = "Stats",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = detail,
	})
	if PHONE then
		-- Over the level: the other side is too short for them and the cost.
		stats.AnchorPoint = Vector2.new(0, 1)
		stats.Position = UDim2.new(0, 0, 1, -(24 + ROW_GAP + PIP_ROW + 14))
		stats.Parent = about
	end
	Widgets.list(stats, Enum.FillDirection.Vertical, ROW_GAP)
	Widgets.titleRule(stats, "Stats", 0)
	local rows: { GuiObject } = {}

	local priceBox = make("Frame", {
		Name = "Cost",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -58),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = detail,
	})
	Widgets.list(priceBox, Enum.FillDirection.Vertical, ROW_GAP)
	Widgets.titleRule(priceBox, "Cost", 0)

	local button, setButton = ItemPanes.action(detail, "Enhance", function()
		local current = shown
		local cost = if current then Enhance.cost(current.def, current.plus) else nil
		if current == nil or cost == nil or isWaiting or os.clock() < readyAt then
			return
		end
		if not canPay(cost) then
			UiSounds.play("Error")
			return
		end
		waiting += 1
		isWaiting = true
		local press = waiting
		Items.enhance(current.def.id, current.plus, current.worn)
		refresh()
		task.delay(ANSWER_WAIT, function()
			if waiting == press then
				isWaiting = false
				refresh()
			end
		end)
	end)

	local function row(parent: Instance, order: number): Frame
		local line = WindowParts.row(parent, ROW, order)
		table.insert(rows, line)
		return line
	end

	local green = Theme.GOOD:ToHex()
	local arrow = `<font color="#{Theme.DIM:ToHex()}">›</font>`

	local function fillStats(def: ItemDefs.ItemDef, plus: number)
		local now = Enhance.stats(def, plus)
		local after = Enhance.stats(def, plus + 1)
		local isMax = plus >= Enhance.MAX
		levels.Text = if isMax
			then `+{plus}`
			else `+{plus} {arrow} <font color="#{green}">+{plus + 1}</font>`
		for index, stat: StatName in Config.STATS do
			local value = now[stat]
			if value == nil then
				continue
			end
			local line = row(stats, index)
			local label = Widgets.label(line, ItemText.stat(stat), 15, Theme.TEXT)
			label.Position = UDim2.fromOffset(12, 0)
			label.Size = UDim2.new(0.5, -12, 1, 0)
			local text = Widgets.label(line, "", 17, Theme.TEXT, Theme.FONT_HEAVY)
			text.AnchorPoint = Vector2.new(1, 0)
			text.Position = UDim2.new(1, -12, 0, 0)
			text.Size = UDim2.fromScale(0.6, 1)
			text.TextXAlignment = Enum.TextXAlignment.Right
			text.RichText = true
			local current = ItemText.value(stat, value)
			local better = ItemText.value(stat, after[stat])
			text.Text = if isMax
				then current
				else `{current} {arrow} <font color="#{green}">{better}</font>`
		end
	end

	local function fillCost(cost: Enhance.Cost)
		local have = coins()
		local line = row(priceBox, 1)
		local coin = WindowParts.coin(line, 18)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.Position = UDim2.new(0, 20, 0.5, 0)
		local label = Widgets.label(line, "Coins", 15, Theme.TEXT)
		label.Position = UDim2.fromOffset(46, 0)
		label.Size = UDim2.new(0.5, -46, 1, 0)
		local price = Widgets.label(
			line,
			`{Widgets.commas(have)} / {Widgets.commas(cost.coins)}`,
			15,
			if have >= cost.coins then Theme.GOOD else Theme.BAD,
			Theme.FONT_BOLD
		)
		price.AnchorPoint = Vector2.new(1, 0)
		price.Position = UDim2.new(1, -12, 0, 0)
		price.Size = UDim2.fromScale(0.7, 1)
		price.TextXAlignment = Enum.TextXAlignment.Right

		for index, material in cost.materials do
			local held = Items.count(material.item)
			table.insert(
				rows,
				ItemPanes.line(
					priceBox,
					material.item,
					`{held} / {material.count}`,
					if held >= material.count then Theme.GOOD else Theme.BAD,
					index + 1
				)
			)
		end
	end

	-- Showing it ---------------------------------------------------------------

	local sway: RBXScriptConnection? = nil

	local function close()
		if shown == nil then
			return
		end
		shown = nil
		waiting += 1
		isWaiting = false
		shade.Visible = false
		frame.Visible = false
		if sway then
			sway:Disconnect()
			sway = nil
		end
	end

	refresh = function()
		local current = shown
		if current == nil then
			return
		end
		local def, plus = current.def, current.plus
		if Bag.findGear(Items.data(), def.id, plus, current.worn) == nil then
			close() -- it's gone
			return
		end
		for _, line in rows do
			line:Destroy()
		end
		table.clear(rows)
		name.Text = Enhance.name(def, plus)
		for level, pip in pips do
			pip.frame.BackgroundColor3 = if level <= plus then Theme.ACCENT else Theme.TRACK
			local isNext = level == plus + 1
			pip.edge.Color = if isNext then Theme.GOOD else Theme.SILVER
			pip.edge.Transparency = if isNext then 0.1 else 0.5
		end
		fillStats(def, plus)

		local cost = Enhance.cost(def, plus)
		priceBox.Visible = cost ~= nil
		if cost == nil then
			setButton(false, "Fully enhanced")
			return
		end
		fillCost(cost)
		setButton(canPay(cost) and not isWaiting, "Enhance")
	end

	-- The new level: Ectoplasm's light flashes through the item, two rings
	-- burst outwards and sparks fly.
	local function celebrate(level: number)
		UiSounds.play(if level >= Enhance.MAX then "Reward" else "Confirm")
		Widgets.pop(picture)
		local pip = pips[level]
		if pip then
			Widgets.pop(pip.frame)
		end
		picture.Ambient = Color3.new(1, 1, 1)
		picture.LightColor = Theme.GHOSTLY
		TweenService:Create(picture, FLASH, { Ambient = AMBIENT, LightColor = LIGHT }):Play()
		local rest = glow.BackgroundColor3
		local flash = make("Frame", {
			Name = "Flash",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.GHOSTLY,
			BackgroundTransparency = 0.35,
			Parent = glow,
		})
		Widgets.corner(flash, GLOW / 2)
		TweenService:Create(flash, FLASH, { BackgroundTransparency = 1, BackgroundColor3 = rest })
			:Play()

		local burst = make("Frame", {
			Name = "Burst",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = stage,
		})
		for index = 1, 2 do
			local wave = make("Frame", {
				Name = "Wave",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(GLOW * 0.6, GLOW * 0.6),
				BackgroundTransparency = 1,
				Parent = burst,
			})
			local round = Widgets.corner(wave, 0)
			round.CornerRadius = UDim.new(0.5, 0)
			local line = Widgets.stroke(wave, Theme.GHOSTLY, if index == 1 then 6 else 2, 0)
			local info = TweenInfo.new(
				BURST.Time,
				BURST.EasingStyle,
				BURST.EasingDirection,
				0,
				false,
				(index - 1) * 0.08
			)
			local size = GLOW * (1.15 + index * 0.15)
			TweenService:Create(wave, info, { Size = UDim2.fromOffset(size, size) }):Play()
			TweenService:Create(line, info, { Transparency = 1, Thickness = 1 }):Play()
		end
		for index = 1, SPARKS do
			local angle = (index + math.random() * 0.8) / SPARKS * 2 * math.pi
			local out = Vector2.new(math.cos(angle), math.sin(angle))
			local near = GLOW * 0.2
			local far = GLOW * (0.45 + math.random() * 0.3)
			local color = if index % 3 == 0 then Theme.TITLE else Theme.GHOSTLY
			local spark = Widgets.diamond(burst, 4 + math.random() * 8, color)
			spark.AnchorPoint = Vector2.new(0.5, 0.5)
			spark.Position = UDim2.new(0.5, out.X * near, 0.5, out.Y * near)
			TweenService:Create(spark, BURST, {
				Position = UDim2.new(0.5, out.X * far, 0.5, out.Y * far),
				Size = UDim2.fromOffset(2, 2),
				BackgroundTransparency = 1,
				Rotation = 225,
			}):Play()
		end
		task.delay(BURST.Time + 0.1, function()
			burst:Destroy()
			flash:Destroy()
		end)
	end

	local function open(id: string, plus: number, worn: boolean)
		local def = ItemDefs.get(id)
		if def == nil or not Enhance.can(def) then
			return
		end
		shown = { def = def, plus = plus, worn = worn }
		isWaiting = false
		local color = Theme.RARITY_COLORS[def.rarity] or Theme.TEXT
		name.TextColor3 = if def.rarity == "Common" then Theme.TITLE else color
		local slotName = def.slot
		kind.Text = if slotName and def.kind ~= "Weapon"
			then `{def.rarity} {ItemDefs.SLOT_LABELS[slotName]}`
			else `{def.rarity} {ItemDefs.KIND_LABELS[def.kind]}`
		glow.BackgroundColor3 = color
		ringLine.Color = color
		ItemIcon.item(picture, def)
		refresh()
		if shown == nil then
			return
		end
		shade.Visible = true
		frame.Visible = true
		scale.Scale = 0.95
		TweenService:Create(scale, Theme.SMOOTH, { Scale = 1 }):Play()
		UiSounds.play("OpenMenu")

		-- Turn it slowly from side to side.
		if sway then
			sway:Disconnect()
		end
		local camera = picture.CurrentCamera
		if camera then
			local front = camera.CFrame
			local distance = (front.Position - camera.Focus.Position).Magnitude
			local center = CFrame.new(camera.Focus.Position)
			local began = os.clock()
			sway = RunService.RenderStepped:Connect(function()
				local turn = math.sin((os.clock() - began) / SWAY_TIME * 2 * math.pi) * SWAY
				camera.CFrame = center * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, distance)
			end)
		end
	end

	local function leave()
		if shown then
			UiSounds.play("Close")
			close()
		end
	end
	local x = make("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, WindowParts.HEADER_HEIGHT / 2),
		Size = UDim2.fromOffset(WindowParts.BUTTON_HEIGHT + 8, WindowParts.BUTTON_HEIGHT),
		BackgroundColor3 = Theme.PANEL_BOTTOM,
		AutoButtonColor = false,
		Text = "",
		Parent = frame,
	})
	Widgets.corner(x, 5)
	local xEdge = Widgets.stroke(x, Theme.SILVER, 1, 0.5)
	local cross = WindowParts.cross(x, 13, Theme.TEXT)
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	x.MouseEnter:Connect(function()
		xEdge.Transparency = 0.1
	end)
	x.MouseLeave:Connect(function()
		xEdge.Transparency = 0.5
	end)
	x.Activated:Connect(leave)
	shade.Activated:Connect(leave)

	Items.enhanced:connect(function(id, plus)
		local current = shown
		if current and current.def.id == id and plus == current.plus + 1 then
			current.plus = plus
			readyAt = os.clock() + NEXT_WAIT
			celebrate(plus)
		end
	end)
	Items.changed:connect(function()
		-- Whatever was asked for is answered.
		waiting += 1
		isWaiting = false
		refresh()
	end)
	player:GetAttributeChangedSignal("Coins"):Connect(refresh)
	button.Name = "Enhance"

	return {
		open = open,
		close = close,
		isOpen = function()
			return shown ~= nil
		end,
	}
end

return EnhancePopup
