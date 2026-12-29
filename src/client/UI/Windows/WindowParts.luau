--!strict
-- WindowParts: pieces the Inventory, Profile and Menu windows share (the
-- header boxes, close button, tab buttons, filter chips, toggles, sliders and
-- the item tooltip that follows the mouse).
--
-- On a phone every window is the same size (PHONE_SIZE), about 3/4 of which
-- shows on the screen, so its rows and buttons are made taller to stay easy
-- to tap. Roblox's own buttons cover the top left corner, so nothing goes in
-- a header's first ROBLOX_BUTTONS pixels.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Device = require(script.Parent.Parent.Device)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)

export type Header = {
	nameLabel: TextLabel,
	subLabel: TextLabel,
	initial: TextLabel,
	center: Frame,
	right: Frame,
}

export type Tooltip = {
	-- (`beside`: next to this instead of the mouse, as for a touch menu.)
	show: (
		lines: { { text: string, color: Color3, size: number?, title: boolean? } },
		beside: GuiObject?
	) -> (),
	hide: () -> (),
}

export type Tabs = {
	frame: Frame,
	select: (id: string) -> (),
	mark: (id: string, on: boolean) -> (), -- a stud on a tab with news
}

local WindowParts = {}

local PHONE = Device.PHONE

WindowParts.PHONE_SIZE = Vector2.new(880, 470)
WindowParts.HEADER_HEIGHT = if PHONE then 48 else 60
WindowParts.BUTTON_HEIGHT = if PHONE then 40 else 44 -- in the header
local ROBLOX_BUTTONS = 130

-- An X drawn from two bars, `size` across.
function WindowParts.cross(parent: Instance, size: number, color: Color3): Frame
	local holder = Widgets.make("Frame", {
		Name = "Cross",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	for _, angle in { 45, -45 } do
		Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1.25, 0, 0, 2),
			Rotation = angle,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = holder,
		})
	end
	return holder
end

-- The close button: [key] X. Modal, so it frees the mouse from camera lock
-- while its window is open.
-- `action` is the key that closes it too (its keycap follows the player's
-- Controls).
function WindowParts.closeButton(
	parent: Instance,
	action: Keybinds.Action,
	onClose: () -> ()
): TextButton
	local button = Widgets.make("TextButton", {
		Name = "Close",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, WindowParts.BUTTON_HEIGHT),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.7,
		AutoButtonColor = false,
		Text = "",
		Modal = true,
		Parent = parent,
	})
	Widgets.corner(button, 5)
	local stroke = Widgets.stroke(button, Theme.SILVER, 1, 0.7)
	Widgets.make("UIPadding", {
		-- (Wider without the keycap.)
		PaddingLeft = UDim.new(0, if Device.TOUCH then 20 else 10),
		PaddingRight = UDim.new(0, if Device.TOUCH then 20 else 12),
		Parent = button,
	})
	Widgets.list(button, Enum.FillDirection.Horizontal, 9, nil, Enum.VerticalAlignment.Center)
	local cap = Widgets.keycap(button, "")
	Keybinds.label(cap, action)
	cap.LayoutOrder = 1
	local x = WindowParts.cross(button, 13, Theme.TEXT)
	x.LayoutOrder = 2
	button.MouseEnter:Connect(function()
		stroke.Transparency = 0.2
	end)
	button.MouseLeave:Connect(function()
		stroke.Transparency = 0.7
	end)
	button.Activated:Connect(onClose)
	return button
end

-- The header row: a name box on the left (not on a phone, where Roblox's
-- buttons are), a centre slot (title plate or tabs) and a box on the right
-- that ends with the close button.
function WindowParts.header(parent: Instance, width: number): Header
	local row = Widgets.make("Frame", {
		Name = "Header",
		Size = UDim2.fromOffset(width, WindowParts.HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	local leftBox, left = Widgets.panel(row, "Who")
	leftBox.Size = UDim2.fromOffset(300, WindowParts.HEADER_HEIGHT)
	leftBox.Visible = not PHONE
	local badge = Widgets.make("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Color3.fromHex("#3a322b"),
		Parent = left,
	})
	Widgets.corner(badge, 20)
	Widgets.stroke(badge, Theme.ACCENT, 2, 0)
	local initial = Widgets.label(badge, "", 18, Theme.TITLE, Theme.FONT_TITLE)
	initial.Size = UDim2.fromScale(1, 1)
	initial.TextXAlignment = Enum.TextXAlignment.Center
	local nameLabel = Widgets.label(left, "", 16, Theme.TITLE, Theme.FONT_TITLE)
	nameLabel.Position = UDim2.fromOffset(64, 10)
	nameLabel.Size = UDim2.new(1, -76, 0, 20)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local subLabel = Widgets.label(left, "", 13, Theme.MUTED)
	subLabel.Position = UDim2.fromOffset(64, 32)
	subLabel.Size = UDim2.new(1, -76, 0, 16)

	local center = Widgets.make("Frame", {
		Name = "Center",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, -640, 1, 0),
		BackgroundTransparency = 1,
		Parent = row,
	})

	-- Just big enough for what's in it (often only the close button).
	local rightBox, right = Widgets.panel(row, "Actions")
	rightBox.AnchorPoint = Vector2.new(1, 0)
	rightBox.Position = UDim2.fromScale(1, 0)
	rightBox.Size = UDim2.fromOffset(0, WindowParts.HEADER_HEIGHT)
	rightBox.AutomaticSize = Enum.AutomaticSize.X
	right.Size = UDim2.fromScale(0, 1)
	right.AutomaticSize = Enum.AutomaticSize.X
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = right,
	})
	Widgets.list(
		right,
		Enum.FillDirection.Horizontal,
		12,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)

	return {
		nameLabel = nameLabel,
		subLabel = subLabel,
		initial = initial,
		center = center,
		right = right,
	}
end

-- Fills a header with the player's name, class and level.
function WindowParts.fillHeader(header: Header, level: number)
	local player = Players.LocalPlayer
	local name = player:GetAttribute("CharacterName")
	local class = player:GetAttribute("CharacterClass")
	local nameText = if typeof(name) == "string" then name else player.DisplayName
	header.nameLabel.Text = nameText:upper()
	header.initial.Text = nameText:sub(1, 1):upper()
	header.subLabel.Text =
		`{if typeof(class) == "string" then class else "Adventurer"} · Lv {level}`
end

-- A coin: the mark in front of every amount of money.
function WindowParts.coin(parent: Instance, size: number): Frame
	local coin = Widgets.make("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = parent,
	})
	Widgets.corner(coin, size // 2)
	Widgets.gradient(coin, Color3.fromHex("#e6bd63"), Color3.fromHex("#9a6a24"))
	Widgets.stroke(coin, Color3.fromHex("#5c3d14"), 1, 0)
	return coin
end

-- The coins your character has, kept up to date.
function WindowParts.purse(parent: Instance): Frame
	local purse = Widgets.make("Frame", {
		Name = "Coins",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Widgets.list(purse, Enum.FillDirection.Horizontal, 7, nil, Enum.VerticalAlignment.Center)
	Widgets.padding(purse, 6, 0)
	WindowParts.coin(purse, 16).LayoutOrder = 1
	local label = Widgets.label(purse, "0", 18, Theme.TEXT, Theme.FONT_BOLD)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 22)
	label.LayoutOrder = 2
	local player = Players.LocalPlayer
	local function show()
		local coins = player:GetAttribute("Coins")
		label.Text = Widgets.commas(if typeof(coins) == "number" then coins else 0)
	end
	player:GetAttributeChangedSignal("Coins"):Connect(show)
	show()
	return purse
end

-- "◆ TITLE ─────────── [key] X": the header of a window without tabs. Put
-- anything else that belongs up there in the frame it returns (it fills
-- from the right, before the close button).
function WindowParts.titleBar(
	parent: Instance,
	width: number,
	text: string,
	action: Keybinds.Action,
	onClose: () -> ()
): Frame
	local box, content = Widgets.panel(parent, "Header", true)
	box.Size = UDim2.fromOffset(width, WindowParts.HEADER_HEIGHT)
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, if PHONE then ROBLOX_BUTTONS else 22),
		PaddingRight = UDim.new(0, if PHONE then 4 else 8),
		Parent = content,
	})
	Widgets.list(content, Enum.FillDirection.Horizontal, 16, nil, Enum.VerticalAlignment.Center)
	local title = Widgets.titleRule(content, text, 1)
	title.Size = UDim2.fromOffset(0, 28)
	Widgets.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = title })
	local side = Widgets.make("Frame", {
		Name = "Side",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 44),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = content,
	})
	Widgets.list(
		side,
		Enum.FillDirection.Horizontal,
		14,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)
	WindowParts.closeButton(side, action, onClose).LayoutOrder = 100
	return side
end

-- A list that scrolls up and down and fills its (padded) panel.
function WindowParts.scroll(parent: Instance): ScrollingFrame
	local list = Widgets.make("ScrollingFrame", {
		Name = "Scroll",
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.new(1, -20, 1, -28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.SILVER,
		ScrollBarImageTransparency = 0.5,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = parent,
	})
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 1),
		PaddingRight = UDim.new(0, 9),
		PaddingTop = UDim.new(0, 1),
		PaddingBottom = UDim.new(0, 1),
		Parent = list,
	})
	return list
end

-- "◆ TITLE ◆" plate.
function WindowParts.titlePlate(parent: Instance, text: string): Frame
	local box, content = Widgets.panel(parent, "TitlePlate", true)
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.fromScale(0.5, 0)
	box.Size = UDim2.fromOffset(300, WindowParts.HEADER_HEIGHT)
	Widgets.list(
		content,
		Enum.FillDirection.Horizontal,
		16,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	Widgets.diamond(content, 8, Theme.ACCENT).LayoutOrder = 1
	Widgets.title(content, text, 20).LayoutOrder = 2
	Widgets.diamond(content, 8, Theme.ACCENT).LayoutOrder = 3
	return box
end

-- A row of tab buttons in a framed box. `onPick(id)` runs on a click.
function WindowParts.tabs(
	parent: Instance,
	options: { { id: string, label: string } },
	onPick: (id: string) -> (),
	vertical: boolean?
): Tabs
	local box, content = Widgets.panel(parent, "Tabs", not vertical)
	local inset = if PHONE then 4 elseif vertical then 14 else 7
	local padding = if vertical then 14 elseif PHONE then 18 else 26 -- in a button
	local buttonHeight = if vertical then 44 else WindowParts.BUTTON_HEIGHT
	Widgets.padding(content, inset, inset)
	local layout = Widgets.list(
		content,
		if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
		if vertical then 6 else 4,
		nil,
		if vertical then nil else Enum.VerticalAlignment.Center
	)
	if not vertical then
		-- A row of tabs sizes its box to fit, centred in the parent.
		box.AnchorPoint = Vector2.new(0.5, 0)
		box.Position = UDim2.fromScale(0.5, 0)
		local function fit()
			-- AbsoluteContentSize is in screen pixels; undo any UIScale.
			local scale = box.AbsoluteSize.Y / WindowParts.HEADER_HEIGHT
			if scale <= 0 then
				scale = 1
			end
			box.Size = UDim2.fromOffset(
				layout.AbsoluteContentSize.X / scale + 2 * inset,
				WindowParts.HEADER_HEIGHT
			)
		end
		box.Size = UDim2.fromOffset(300, WindowParts.HEADER_HEIGHT)
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
		box:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end
	local buttons: { [string]: TextButton } = {}
	local selected = ""

	local function paint(id: string, hover: boolean)
		local button = buttons[id]
		local on = id == selected
		button.BackgroundColor3 = if on then Theme.ACCENT else Color3.new(1, 1, 1)
		button.BackgroundTransparency = if on then 0 elseif hover then 0.92 else 1
		local text = button:FindFirstChild("Text")
		if text and text:IsA("TextLabel") then
			text.TextColor3 = if on then Color3.new(1, 1, 1) else Theme.TEXT
		end
	end

	for index, option in options do
		local button = Widgets.make("TextButton", {
			Name = option.id,
			AutomaticSize = if vertical then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			Size = if vertical
				then UDim2.new(1, 0, 0, buttonHeight)
				else UDim2.fromOffset(0, buttonHeight),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = index,
			Parent = content,
		})
		Widgets.corner(button, 4)
		Widgets.make("UIPadding", {
			PaddingLeft = UDim.new(0, padding),
			PaddingRight = UDim.new(0, padding),
			Parent = button,
		})
		local text = Widgets.label(button, option.label:upper(), 15, Theme.TEXT, Theme.FONT_TITLE)
		text.Name = "Text"
		text.AutomaticSize = if vertical then Enum.AutomaticSize.None else Enum.AutomaticSize.X
		text.Size = if vertical then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 1)
		buttons[option.id] = button
		button.MouseEnter:Connect(function()
			paint(option.id, true)
		end)
		button.MouseLeave:Connect(function()
			paint(option.id, false)
		end)
		button.Activated:Connect(function()
			onPick(option.id)
		end)
	end

	return {
		frame = box,
		select = function(id: string)
			selected = id
			for otherId in buttons do
				paint(otherId, false)
			end
		end,
		mark = function(id: string, on: boolean)
			local button = buttons[id]
			local stud = button:FindFirstChild("Mark") :: GuiObject?
			if stud == nil then
				local made = Widgets.diamond(button, 7, Theme.TITLE)
				made.Name = "Mark"
				made.AnchorPoint = Vector2.new(0.5, 0.5)
				made.Position = UDim2.new(0, -13, 0.5, 0)
				stud = made
			end
			(stud :: GuiObject).Visible = on
		end,
	}
end

WindowParts.CHIP_HEIGHT = if PHONE then 40 else 36

-- A row of small buttons that choose what a list shows, starting on the first.
-- `onPick(index)` runs on a click. With `fill` they share the row's width.
function WindowParts.chips(
	parent: Instance,
	labels: { string },
	onPick: (index: number) -> (),
	fill: boolean?
): Frame
	local row = Widgets.make("Frame", {
		Name = "Filters",
		Size = UDim2.new(1, 0, 0, WindowParts.CHIP_HEIGHT),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	if not fill then
		Widgets.list(row, Enum.FillDirection.Horizontal, if PHONE then 5 else 6)
	end
	local chips: { { button: TextButton, stroke: UIStroke } } = {}
	local selected = 1
	local hovered: number? = nil

	-- The chosen one is filled with the accent; the one under the mouse lights
	-- up like a slot does.
	local function paint()
		for index, chip in chips do
			local on = index == selected
			local over = index == hovered
			chip.button.BackgroundColor3 = if on
				then Theme.ACCENT
				elseif over then Theme.SLOT_HOVER
				else Color3.new(0, 0, 0)
			chip.button.BackgroundTransparency = if on then 0 elseif over then 0.1 else 0.7
			chip.button.TextColor3 = if on or over then Color3.new(1, 1, 1) else Theme.TEXT
			chip.stroke.Color = if over then Theme.ACCENT else Theme.SILVER
			chip.stroke.Transparency = if over then 0 else 0.75
		end
	end

	for index, label in labels do
		local button = Widgets.make("TextButton", {
			Name = label,
			AutomaticSize = if fill then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, WindowParts.CHIP_HEIGHT),
			AutoButtonColor = false,
			Text = label,
			TextSize = Widgets.textSize(13),
			FontFace = Theme.FONT_BOLD,
			LayoutOrder = index,
			Parent = row,
		})
		if fill then
			-- Placed by their middles, so growing under the mouse moves no other.
			local gap = 8
			local lost = gap * (#labels - 1) / #labels
			local shift = (index - 1) * gap - (index - 0.5) * lost
			button.AnchorPoint = Vector2.new(0.5, 0)
			button.Position = UDim2.new((index - 0.5) / #labels, shift, 0, 0)
			button.Size = UDim2.new(1 / #labels, -lost, 1, 0)
		else
			Widgets.make("UIPadding", {
				PaddingLeft = UDim.new(0, if PHONE then 9 else 14),
				PaddingRight = UDim.new(0, if PHONE then 9 else 14),
				Parent = button,
			})
		end
		Widgets.corner(button, 4)
		chips[index] = { button = button, stroke = Widgets.stroke(button, Theme.SILVER, 1, 0.75) }
		Widgets.hoverBounce(button)
		button.MouseEnter:Connect(function()
			hovered = index
			paint()
			UiSounds.play("Hover")
		end)
		button.MouseLeave:Connect(function()
			if hovered == index then
				hovered = nil
				paint()
			end
		end)
		button.Activated:Connect(function()
			selected = index
			paint()
			onPick(index)
		end)
	end
	paint()
	return row
end

-- An on/off switch with a diamond knob. Also returns a function that sets it
-- without calling onChange.
function WindowParts.toggle(
	parent: Instance,
	on: boolean,
	onChange: (boolean) -> ()
): (TextButton, (boolean) -> ())
	local button = Widgets.make("TextButton", {
		Name = "Toggle",
		Size = if PHONE then UDim2.fromOffset(64, 34) else UDim2.fromOffset(52, 28),
		BackgroundColor3 = Theme.TRACK,
		AutoButtonColor = false,
		Text = "",
		Parent = parent,
	})
	Widgets.corner(button, 4)
	Widgets.stroke(button, Theme.SILVER, 1, 0.5)
	local knob = Widgets.diamond(button, 14, Theme.TITLE)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	local state = on
	local function paint()
		button.BackgroundColor3 = if state then Theme.ACCENT else Theme.TRACK
		knob.Position = UDim2.new(if state then 1 else 0, if state then -14 else 14, 0.5, 0)
	end
	paint()
	button.Activated:Connect(function()
		state = not state
		paint()
		onChange(state)
	end)
	return button, function(now: boolean)
		state = now
		paint()
	end
end

-- A 0..1 slider: framed track, accent fill and a diamond knob. Also returns
-- a function that sets it without calling onChange.
function WindowParts.slider(
	parent: Instance,
	value: number,
	onChange: (number) -> ()
): (Frame, (number) -> ())
	local track = Widgets.make("Frame", {
		Name = "Slider",
		Size = UDim2.new(1, 0, 0, 10),
		BackgroundColor3 = Theme.TRACK,
		Parent = parent,
	})
	Widgets.corner(track, 3)
	Widgets.stroke(track, Theme.SILVER, 1, 0.5)
	local fill = Widgets.make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(value, 1),
		BackgroundColor3 = Theme.ACCENT,
		BorderSizePixel = 0,
		Parent = track,
	})
	Widgets.corner(fill, 3)
	local knob = Widgets.diamond(track, 14, Theme.TITLE, Theme.PANEL_BOTTOM)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(value, 0.5)
	knob.ZIndex = 2

	local dragging = false
	local function draw(fraction: number)
		fill.Size = UDim2.fromScale(fraction, 1)
		knob.Position = UDim2.fromScale(fraction, 0.5)
	end
	local function setFromX(x: number)
		local width = math.max(track.AbsoluteSize.X, 1)
		local fraction = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
		fraction = math.floor(fraction * 20 + 0.5) / 20 -- steps of 5%
		draw(fraction)
		onChange(fraction)
	end
	-- The track is thin: a press a little above or below it counts too.
	local reach = Widgets.make("Frame", {
		Name = "Reach",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 16, 0, if PHONE then 40 else 28),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 3,
		Parent = track,
	})
	reach.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)
	return track, draw
end

-- A few choices side by side in one frame, one of them on. Also returns a
-- function that picks one without calling onPick (nil for none).
function WindowParts.choice(
	parent: Instance,
	options: { { id: string, label: string } },
	onPick: (string) -> ()
): (Frame, (string?) -> ())
	local frame = Widgets.make("Frame", {
		Name = "Choice",
		Size = UDim2.new(1, 0, 0, if PHONE then 38 else 28),
		BackgroundColor3 = Theme.TRACK,
		Parent = parent,
	})
	Widgets.corner(frame, 4)
	Widgets.stroke(frame, Theme.SILVER, 1, 0.5)
	Widgets.padding(frame, 2, 2)
	Widgets.list(frame, Enum.FillDirection.Horizontal, 2)
	local buttons: { [string]: TextButton } = {}
	local picked: string? = nil
	local function paint(id: string, hover: boolean)
		local button = buttons[id]
		local on = id == picked
		button.BackgroundColor3 = if on then Theme.ACCENT else Color3.new(1, 1, 1)
		button.BackgroundTransparency = if on then 0 elseif hover then 0.9 else 1
		button.TextColor3 = if on then Color3.new(1, 1, 1) else Theme.MUTED
	end
	for index, option in options do
		local button = Widgets.make("TextButton", {
			Name = option.id,
			Size = UDim2.new(1 / #options, -2, 1, 0),
			AutoButtonColor = false,
			Text = option.label,
			TextSize = Widgets.textSize(13),
			FontFace = Theme.FONT_BOLD,
			LayoutOrder = index,
			Parent = frame,
		})
		Widgets.corner(button, 3)
		buttons[option.id] = button
		paint(option.id, false)
		button.MouseEnter:Connect(function()
			paint(option.id, true)
		end)
		button.MouseLeave:Connect(function()
			paint(option.id, false)
		end)
		button.Activated:Connect(function()
			onPick(option.id)
		end)
	end
	return frame,
		function(id: string?)
			picked = id
			for other in buttons do
				paint(other, false)
			end
		end
end

-- The item tooltip: a framed card that follows the mouse. Parent it to a
-- ScreenGui with IgnoreGuiInset on, so screen and mouse positions match.
function WindowParts.tooltip(gui: ScreenGui): Tooltip
	local card = Widgets.make("Frame", {
		Name = "Tooltip",
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromOffset(250, 0),
		BackgroundColor3 = Color3.fromHex("#140f0c"),
		BackgroundTransparency = 0.03,
		Visible = false,
		ZIndex = 50,
		Parent = gui,
	})
	Widgets.corner(card, 4)
	local edge = Widgets.stroke(card, Theme.SILVER, 1, 0)
	Widgets.padding(card, 14, 12)
	Widgets.list(card, Enum.FillDirection.Vertical, 3)
	local follow: RBXScriptConnection? = nil
	local neighbour: GuiObject? = nil

	local function place()
		local other = neighbour
		if other then
			local corner, screen = other.Position, gui.AbsoluteSize
			local width, height = card.Size.X.Offset, card.AbsoluteSize.Y
			local x = corner.X.Offset + other.Size.X.Offset + 8
			if x + width > screen.X - 8 then
				x = corner.X.Offset - 8 - width
			end
			local y = math.clamp(corner.Y.Offset, 8, math.max(8, screen.Y - height - 8))
			card.Position = UDim2.fromOffset(x, y)
			return
		end
		local mouse = UserInputService:GetMouseLocation()
		local viewport = gui.AbsoluteSize
		local x = mouse.X + 18
		if x + card.AbsoluteSize.X > viewport.X - 8 then
			x = mouse.X - 18 - card.AbsoluteSize.X
		end
		local y = math.clamp(mouse.Y - 10, 8, math.max(8, viewport.Y - card.AbsoluteSize.Y - 8))
		card.Position = UDim2.fromOffset(x, y)
	end

	return {
		show = function(lines, beside)
			neighbour = beside
			for _, child in card:GetChildren() do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			for index, line in lines do
				local l = Widgets.label(
					card,
					line.text,
					line.size or 13,
					line.color,
					if line.title then Theme.FONT_TITLE else Theme.FONT_BODY
				)
				l.LayoutOrder = index
				l.TextWrapped = true
				l.AutomaticSize = Enum.AutomaticSize.Y
				l.ZIndex = 51
			end
			edge.Color = lines[1] and lines[1].color or Theme.SILVER
			card.Visible = true
			place()
			if beside then
				task.defer(place) -- once its lines have given it its height
			elseif follow == nil then
				follow = UserInputService.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseMovement then
						place()
					end
				end)
			end
		end,
		hide = function()
			card.Visible = false
			if follow then
				follow:Disconnect()
				follow = nil
			end
		end,
	}
end

-- One choice in a context menu. `blocked` greys it out with a reason
-- ("Needs Combat 15") instead of running it.
export type MenuOption = {
	label: string,
	run: () -> (),
	danger: boolean?,
	blocked: string?,
}

export type ContextMenu = {
	frame: Frame,
	open: (title: string, color: Color3, options: { MenuOption }, at: Vector2) -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

local MENU_WIDTH = 200
local MENU_ROW = if Device.TOUCH then 40 else 32

-- Where the mouse (or a touch) is, in pixels from the top-left corner of
-- the whole screen: the space Position offsets use in a ScreenGui with
-- IgnoreGuiInset on, so things placed there sit right at the pointer.
function WindowParts.pointer(input: InputObject?): Vector2
	if input and input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
	end
	return UserInputService:GetMouseLocation()
end

-- True if screen point `at` (from WindowParts.pointer) is over `gui`.
-- AbsolutePosition doesn't count from the top of the screen but from
-- under Roblox's top bar (an IgnoreGuiInset ScreenGui sits at (0, -58)),
-- so the point is moved into that space first, using `screen`, the
-- ScreenGui `gui` is in. Comparing the two directly put every drop one
-- slot too low.
function WindowParts.isOver(screen: ScreenGui, gui: GuiObject, at: Vector2): boolean
	local point = at + screen.AbsolutePosition
	local corner, size = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= corner.X
		and point.X <= corner.X + size.X
		and point.Y >= corner.Y
		and point.Y <= corner.Y + size.Y
end

-- The small menu that opens where you click an item: the item's name, then
-- one row per choice. Clicking anywhere else closes it. Parent it to a
-- ScreenGui with IgnoreGuiInset on (positions are screen pixels). `onClose`
-- runs whenever it goes away.
function WindowParts.contextMenu(gui: ScreenGui, onClose: (() -> ())?): ContextMenu
	local box = Widgets.make("Frame", {
		Name = "ContextMenu",
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromOffset(MENU_WIDTH, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.02,
		Visible = false,
		ZIndex = 80,
		Parent = gui,
	})
	Widgets.gradient(box, Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	Widgets.corner(box, Theme.RADIUS)
	local edge = Widgets.stroke(box, Theme.SILVER, 1, 0.3)
	Widgets.brackets(box, 9)
	-- The rows go in a frame of their own, so the list layout doesn't
	-- line the corner brackets up with them.
	local body = Widgets.make("Frame", {
		Name = "Body",
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		Parent = box,
	})
	Widgets.make("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		Parent = body,
	})
	Widgets.list(body, Enum.FillDirection.Vertical, 2)

	local titleLabel = Widgets.label(body, "", 14, Theme.TITLE, Theme.FONT_TITLE)
	titleLabel.Name = "Title"
	titleLabel.LayoutOrder = 1
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		Parent = titleLabel,
	})
	Widgets.make("Frame", {
		Name = "Rule",
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.SILVER,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		LayoutOrder = 2,
		Parent = body,
	})

	local rows: { Instance } = {}
	local shown = false

	local function close()
		if not shown then
			return
		end
		shown = false
		box.Visible = false
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		if onClose then
			onClose()
		end
	end

	local function contains(at: Vector2): boolean
		return WindowParts.isOver(gui, box, at)
	end

	local function open(title: string, color: Color3, options: { MenuOption }, at: Vector2)
		close()
		titleLabel.Text = title
		titleLabel.TextColor3 = color
		edge.Color = color
		for index, option in options do
			local row = Widgets.make("TextButton", {
				Name = option.label,
				Size = UDim2.new(1, 0, 0, MENU_ROW),
				BackgroundColor3 = Theme.SLOT_HOVER,
				BackgroundTransparency = 1,
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = 2 + index,
				Parent = body,
			})
			Widgets.corner(row, 4)
			local text = Widgets.label(
				row,
				option.label,
				14,
				if option.blocked then Theme.DIM elseif option.danger then Theme.BAD else Theme.TEXT,
				Theme.FONT_BOLD
			)
			text.Position = UDim2.fromOffset(10, 0)
			text.Size = UDim2.new(1, -20, 1, 0)
			if option.blocked then
				local why = Widgets.label(row, option.blocked, 11, Theme.BAD)
				why.AnchorPoint = Vector2.new(1, 0)
				why.Position = UDim2.new(1, -8, 0, 0)
				why.Size = UDim2.fromScale(0.6, 1)
				why.TextXAlignment = Enum.TextXAlignment.Right
				why.TextTruncate = Enum.TextTruncate.AtEnd
			end
			row.MouseEnter:Connect(function()
				if option.blocked == nil then
					row.BackgroundTransparency = 0
				end
			end)
			row.MouseLeave:Connect(function()
				row.BackgroundTransparency = 1
			end)
			row.Activated:Connect(function()
				if option.blocked then
					return
				end
				close()
				option.run()
			end)
			table.insert(rows, row)
		end
		shown = true
		box.Visible = true
		-- Next to the pointer, kept on screen.
		local screen = gui.AbsoluteSize
		local height = 10 + 8 + 20 + 7 + #options * (MENU_ROW + 2)
		local x = math.clamp(at.X + 6, 8, math.max(8, screen.X - MENU_WIDTH - 8))
		local y = math.clamp(at.Y + 6, 8, math.max(8, screen.Y - height - 8))
		box.Position = UDim2.fromOffset(x, y)
		Widgets.pop(box)
	end

	-- A press anywhere else closes it.
	UserInputService.InputBegan:Connect(function(input)
		if not shown then
			return
		end
		local kind = input.UserInputType
		if
			kind == Enum.UserInputType.MouseButton1
			or kind == Enum.UserInputType.MouseButton2
			or kind == Enum.UserInputType.Touch
		then
			if not contains(WindowParts.pointer(input)) then
				close()
			end
		end
	end)

	return {
		frame = box,
		open = open,
		close = close,
		isOpen = function()
			return shown
		end,
	}
end

-- A list row: dark inset strip.
function WindowParts.row(parent: Instance, height: number, order: number): Frame
	local row = Widgets.make("Frame", {
		Name = `Row{order}`,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.ROW,
		LayoutOrder = order,
		Parent = parent,
	})
	Widgets.corner(row, 4)
	Widgets.stroke(row, Theme.ROW_EDGE, 1, 0)
	return row
end

return WindowParts
