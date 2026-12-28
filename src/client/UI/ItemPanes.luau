--!strict
-- ItemPanes: the layout the Furnace, Forge and General Store windows share.
-- A list of items on the left; the chosen one on the right, big, with what
-- it does, how many, and the button.
--
--   local list, detail = ItemPanes.split(popup.body)
--   local row = ItemPanes.row(list, itemId, order, onPick)
--   row.set("8 each", "Can make 4", Theme.GOOD); row.choose(true)
--   local heading = ItemPanes.heading(detail)      icon, name, two lines
--   ItemPanes.line(parent, itemId, "3 / 6", color, order)
--   local stepper = ItemPanes.stepper(detail, "Max", function(step) end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemIcon = require(script.Parent.ItemIcon)
local ItemText = require(script.Parent.ItemText)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

local make = Widgets.make

export type Row = {
	frame: TextButton,
	set: (sub: string, status: string, color: Color3) -> (),
	choose: (on: boolean) -> (),
}

export type Heading = {
	frame: Frame,
	set: (itemId: string, info: string) -> (),
}

-- What a stepper button asks for: this many more, or as many as possible.
export type Step = number | "Most"

export type Stepper = {
	frame: Frame,
	set: (count: number) -> (),
}

local ItemPanes = {}

local PAD = 16
local LIST_WIDTH = 236
local ROW_HEIGHT = 66
local ICON = 76

-- Holding - or + down keeps going.
local HOLD_DELAY = 0.4
local HOLD_EVERY = 0.06

local function drawIcon(viewport: ViewportFrame, itemId: string)
	local def = ItemDefs.get(itemId)
	if def then
		ItemIcon.item(viewport, def)
	end
end

local function iconFrame(parent: Instance, size: number): ViewportFrame
	local viewport = make("ViewportFrame", {
		Name = "Icon",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.SLOT,
		Ambient = Color3.fromRGB(180, 170, 160),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -1),
		Parent = parent,
	})
	Widgets.corner(viewport, Theme.SLOT_RADIUS)
	Widgets.stroke(viewport, Theme.SILVER, 1, 0.7)
	return viewport
end

-- The scrolling list on the left and the empty space on the right.
function ItemPanes.split(body: Frame): (ScrollingFrame, Frame)
	local list = make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(PAD, PAD),
		Size = UDim2.new(0, LIST_WIDTH, 1, -2 * PAD),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.SILVER,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = body,
	})
	Widgets.list(list, Enum.FillDirection.Vertical, 8)
	-- Room for the rows' edges, which the list would cut off.
	make("UIPadding", {
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 2),
		PaddingLeft = UDim.new(0, 2),
		Parent = list,
	})
	make("Frame", {
		Name = "Divider",
		Position = UDim2.fromOffset(LIST_WIDTH + 28, PAD),
		Size = UDim2.new(0, 1, 1, -2 * PAD),
		BackgroundColor3 = Theme.SILVER,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Parent = body,
	})
	local detail = make("Frame", {
		Name = "Detail",
		Position = UDim2.fromOffset(LIST_WIDTH + 44, PAD),
		Size = UDim2.new(1, -(LIST_WIDTH + 44 + PAD), 1, -2 * PAD),
		BackgroundTransparency = 1,
		Parent = body,
	})
	return list, detail
end

-- One item in the list: icon, name, a quiet line and a status line.
function ItemPanes.row(list: ScrollingFrame, itemId: string, order: number, onPick: () -> ()): Row
	local frame = make("TextButton", {
		Name = itemId,
		Size = UDim2.new(1, -8, 0, ROW_HEIGHT),
		BackgroundColor3 = Theme.ROW,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Parent = list,
	})
	Widgets.corner(frame, 4)
	local stroke = Widgets.stroke(frame, Theme.ROW_EDGE, 1, 0)
	local icon = iconFrame(frame, 50)
	icon.Position = UDim2.fromOffset(8, 8)
	drawIcon(icon, itemId)
	local name = Widgets.label(frame, ItemText.name(itemId), 15, Theme.TITLE, Theme.FONT_TITLE)
	name.Position = UDim2.fromOffset(68, 8)
	name.Size = UDim2.new(1, -74, 0, 18)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local sub = Widgets.label(frame, "", 12, Theme.MUTED)
	sub.Position = UDim2.fromOffset(68, 27)
	sub.Size = UDim2.new(1, -74, 0, 15)
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	local status = Widgets.label(frame, "", 12, Theme.GOOD, Theme.FONT_BOLD)
	status.Position = UDim2.fromOffset(68, 44)
	status.Size = UDim2.new(1, -74, 0, 15)
	frame.MouseEnter:Connect(function()
		frame.BackgroundColor3 = Theme.SLOT_HOVER
		UiSounds.play("Hover")
	end)
	frame.MouseLeave:Connect(function()
		frame.BackgroundColor3 = Theme.ROW
	end)
	frame.Activated:Connect(onPick)
	return {
		frame = frame,
		set = function(subText, statusText, color)
			sub.Text = subText
			status.Text = statusText
			status.TextColor3 = color
		end,
		choose = function(on)
			stroke.Color = if on then Theme.ACCENT else Theme.ROW_EDGE
			stroke.Thickness = if on then 2 else 1
		end,
	}
end

-- The chosen item at the top of the detail: its icon, its name in its
-- rarity's colour, what it gives and a quiet line.
function ItemPanes.heading(detail: Frame): Heading
	local frame = make("Frame", {
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, ICON),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	local icon = iconFrame(frame, ICON)
	local text = make("Frame", {
		Name = "Text",
		Position = UDim2.fromOffset(ICON + 14, 0),
		Size = UDim2.new(1, -(ICON + 14), 1, 0),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Widgets.list(text, Enum.FillDirection.Vertical, 2, nil, Enum.VerticalAlignment.Center)
	local name = Widgets.label(text, "", 20, Theme.TITLE, Theme.FONT_TITLE)
	name.LayoutOrder = 1
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local effect = Widgets.label(text, "", 14, Theme.TEXT, Theme.FONT_BOLD)
	effect.LayoutOrder = 2
	local info = Widgets.label(text, "", 13, Theme.MUTED)
	info.LayoutOrder = 3
	local shown = ""
	return {
		frame = frame,
		set = function(itemId, infoText)
			local def = ItemDefs.get(itemId)
			if shown ~= itemId then
				shown = itemId
				drawIcon(icon, itemId)
				name.Text = ItemText.name(itemId):upper()
				name.TextColor3 = if def and def.rarity ~= "Common"
					then Theme.RARITY_COLORS[def.rarity]
					else Theme.TITLE
				effect.Text = if def then table.concat(ItemText.effects(def), " · ") else ""
				effect.Visible = effect.Text ~= ""
			end
			info.Text = infoText
		end,
	}
end

-- One line with a small icon, an item's name and a text on the right.
function ItemPanes.line(
	parent: Instance,
	itemId: string,
	text: string,
	color: Color3,
	order: number
): Frame
	local line = make("Frame", {
		Name = itemId,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = Theme.ROW,
		LayoutOrder = order,
		Parent = parent,
	})
	Widgets.corner(line, 4)
	Widgets.stroke(line, Theme.ROW_EDGE, 1, 0)
	local icon = iconFrame(line, 32)
	icon.Position = UDim2.fromOffset(4, 4)
	drawIcon(icon, itemId)
	local label = Widgets.label(line, ItemText.name(itemId), 15, Theme.TEXT)
	label.Position = UDim2.fromOffset(46, 10)
	label.Size = UDim2.new(1, -140, 0, 20)
	local value = Widgets.label(line, text, 15, color, Theme.FONT_BOLD)
	value.AnchorPoint = Vector2.new(1, 0)
	value.Position = UDim2.new(1, -12, 0, 10)
	value.Size = UDim2.fromOffset(90, 20)
	value.TextXAlignment = Enum.TextXAlignment.Right
	return line
end

-- How many: [-] n [+] [Max]. `onStep` gets -1, 1 or "Most".
function ItemPanes.stepper(parent: Instance, mostText: string, onStep: (step: Step) -> ()): Stepper
	local frame = make("Frame", {
		Name = "Amount",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Widgets.list(frame, Enum.FillDirection.Horizontal, 8, nil, Enum.VerticalAlignment.Center)
	local howMany = Widgets.label(frame, "HOW MANY", 13, Theme.MUTED, Theme.FONT_BOLD)
	howMany.Size = UDim2.fromOffset(84, 20)
	howMany.LayoutOrder = 1

	local function stepButton(text: string, step: number, order: number)
		local button = Popup.button(frame, text)
		button.Size = UDim2.fromOffset(36, 36)
		button.LayoutOrder = order
		local held = 0 -- goes up on every press and release
		button.Activated:Connect(function()
			onStep(step)
		end)
		button.MouseButton1Down:Connect(function()
			held += 1
			local press = held
			task.delay(HOLD_DELAY, function()
				while held == press and button:IsDescendantOf(game) do
					onStep(step)
					task.wait(HOLD_EVERY)
				end
			end)
		end)
		local function release()
			held += 1
		end
		button.MouseButton1Up:Connect(release)
		button.MouseLeave:Connect(release)
	end

	stepButton("-", -1, 2)
	local count = make("TextLabel", {
		Name = "Count",
		Size = UDim2.fromOffset(52, 36),
		BackgroundColor3 = Theme.TRACK,
		Text = "1",
		TextSize = 18,
		FontFace = Theme.FONT_HEAVY,
		TextColor3 = Theme.TEXT,
		LayoutOrder = 3,
		Parent = frame,
	})
	Widgets.corner(count, 4)
	Widgets.stroke(count, Theme.SILVER, 1, 0.6)
	stepButton("+", 1, 4)
	local most = Popup.button(frame, mostText)
	most.Size = UDim2.fromOffset(64, 36)
	most.LayoutOrder = 5
	most.Activated:Connect(function()
		onStep("Most")
	end)
	return {
		frame = frame,
		set = function(value)
			count.Text = tostring(value)
		end,
	}
end

-- The big button across the bottom of the detail. The returned function
-- lights it up or greys it out, and changes its text.
function ItemPanes.action(
	detail: Frame,
	text: string,
	onPress: () -> ()
): (TextButton, (ready: boolean, text: string?) -> ())
	local button = Popup.button(detail, text, true)
	button.AnchorPoint = Vector2.new(0, 1)
	button.Position = UDim2.fromScale(0, 1)
	button.Size = UDim2.new(1, 0, 0, 46)
	button.Activated:Connect(onPress)
	return button,
		function(ready, newText)
			button.BackgroundColor3 = if ready then Theme.ACCENT else Theme.ROW
			button.TextColor3 = if ready then Theme.TITLE else Theme.DIM
			if newText then
				button.Text = newText:upper()
			end
		end
end

return ItemPanes
