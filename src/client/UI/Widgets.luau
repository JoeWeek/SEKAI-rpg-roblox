--!strict
-- Widgets: the building blocks every SEKAI screen is made from, in the
-- Theme's style. All plain Roblox UI objects (Frames, strokes, gradients),
-- so nothing needs uploading.
--
--   panel      a framed box: dark gradient, silver edge, inner line and
--              silver corner brackets (plus an optional diamond keystone)
--   titleRule  "◆ TITLE ────" section heading
--   bar        a framed bar with diamond end caps (health, mana, XP...)
--   slot       a square item/skill slot
--   keycap     a small key label ("E", "LMB")
--   namePlate  the little plate that names a hovered item

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)

local Widgets = {}

export type Bar = {
	frame: Frame,
	fill: Frame,
	text: TextLabel?,
	set: (fraction: number, text: string?, instant: boolean?) -> (),
	flash: () -> (),
}

export type NamePlate = {
	frame: Frame,
	set: (text: string, color: Color3) -> (),
}

-- Creates `className` with `props` set, parented last.
function Widgets.make(className: string, props: { [string]: any }): any
	local instance = Instance.new(className)
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local make = Widgets.make

function Widgets.corner(parent: GuiObject, radius: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Widgets.stroke(
	parent: GuiObject,
	color: Color3,
	thickness: number,
	transparency: number
): UIStroke
	return make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

-- Top-to-bottom colour fade on a GuiObject whose BackgroundColor3 is white.
function Widgets.gradient(parent: GuiObject, top: Color3, bottom: Color3): UIGradient
	return make("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = 90,
		Parent = parent,
	})
end

function Widgets.padding(parent: GuiObject, x: number, y: number)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y),
		PaddingBottom = UDim.new(0, y),
		Parent = parent,
	})
end

function Widgets.list(
	parent: GuiObject,
	direction: Enum.FillDirection,
	gap: number,
	alignX: Enum.HorizontalAlignment?,
	alignY: Enum.VerticalAlignment?
): UIListLayout
	return make("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = alignX or Enum.HorizontalAlignment.Left,
		VerticalAlignment = alignY or Enum.VerticalAlignment.Top,
		Parent = parent,
	})
end

function Widgets.label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	font: Font?
): TextLabel
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		TextColor3 = color,
		FontFace = font or Theme.FONT_BODY,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, size + 4),
		Parent = parent,
	})
end

-- A heading in the title font, upper case (Roblox text has no letter
-- spacing, so capitals stand in for the mockup's spaced-out titles).
function Widgets.title(parent: Instance, text: string, size: number): TextLabel
	local l = Widgets.label(parent, text:upper(), size, Theme.TITLE, Theme.FONT_TITLE)
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromOffset(0, size + 6)
	return l
end

-- A diamond (a square turned 45 degrees).
function Widgets.diamond(parent: Instance, size: number, color: Color3, edge: Color3?): Frame
	local d = make("Frame", {
		Name = "Diamond",
		Size = UDim2.fromOffset(size, size),
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	})
	if edge then
		Widgets.stroke(d, edge, 1, 0)
	end
	return d
end

-- Silver L-shaped brackets on the four corners of `box`.
function Widgets.brackets(box: GuiObject, size: number?)
	local s = size or 12
	local corners: { { anchor: Vector2, position: UDim2 } } = {
		{ anchor = Vector2.new(0, 0), position = UDim2.fromOffset(-2, -2) },
		{ anchor = Vector2.new(1, 0), position = UDim2.new(1, 2, 0, -2) },
		{ anchor = Vector2.new(0, 1), position = UDim2.new(0, -2, 1, 2) },
		{ anchor = Vector2.new(1, 1), position = UDim2.new(1, 2, 1, 2) },
	}
	for index, info in corners do
		local anchor, position = info.anchor, info.position
		local holder = make("Frame", {
			Name = `Bracket{index}`,
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.fromOffset(s, s),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = box,
		})
		make("Frame", { -- across
			AnchorPoint = Vector2.new(0, anchor.Y),
			Position = UDim2.fromScale(0, anchor.Y),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = Theme.SILVER,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = holder,
		})
		make("Frame", { -- down
			AnchorPoint = Vector2.new(anchor.X, 0),
			Position = UDim2.fromScale(anchor.X, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundColor3 = Theme.SILVER,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = holder,
		})
	end
end

-- A diamond stud sitting on the middle of `box`'s top edge.
function Widgets.keystone(box: GuiObject)
	local d = Widgets.diamond(box, 9, Theme.PANEL_BOTTOM, Theme.SILVER)
	d.Name = "Keystone"
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = UDim2.fromScale(0.5, 0)
	d.ZIndex = 3
end

-- A framed box. Returns the box and its Content frame: put children (and
-- any padding or layout) in Content, so layouts never move the box's own
-- decorations. Give the box a fixed size; Content fills it.
function Widgets.panel(parent: Instance?, name: string, keystone: boolean?): (Frame, Frame)
	local box = make("Frame", {
		Name = name,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = Theme.PANEL_TRANSPARENCY,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Widgets.gradient(box, Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	Widgets.corner(box, Theme.RADIUS)
	Widgets.stroke(box, Theme.SILVER, 1, 0.55)
	local inner = make("Frame", {
		Name = "InnerLine",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundTransparency = 1,
		Parent = box,
	})
	Widgets.corner(inner, Theme.RADIUS - 2)
	Widgets.stroke(inner, Theme.SILVER, 1, 0.86)
	Widgets.brackets(box)
	if keystone then
		Widgets.keystone(box)
	end
	local content = make("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = box,
	})
	return box, content
end

-- "◆ TITLE ─────" heading row that fills its parent's width.
function Widgets.titleRule(parent: Instance, text: string, order: number?): Frame
	local row = make("Frame", {
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Widgets.list(row, Enum.FillDirection.Horizontal, 10, nil, Enum.VerticalAlignment.Center)
	local d = Widgets.diamond(row, 7, Theme.ACCENT)
	d.LayoutOrder = 1
	local t = Widgets.title(row, text, 16)
	t.LayoutOrder = 2
	local line = make("Frame", {
		Name = "Rule",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 1),
		LayoutOrder = 3,
		Parent = row,
	})
	-- The rule stretches over whatever room the title leaves.
	make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill, Parent = line })
	make("UIGradient", {
		Color = ColorSequence.new(Theme.SILVER),
		Transparency = NumberSequence.new(0.5, 0.96),
		Parent = line,
	})
	return row
end

function Widgets.keycap(parent: Instance, text: string): TextLabel
	local cap = make("TextLabel", {
		Name = "Key",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(14, 15),
		BackgroundColor3 = Theme.TRACK,
		Text = text,
		TextSize = 11,
		FontFace = Theme.FONT_BOLD,
		TextColor3 = Theme.TEXT,
		ZIndex = 6,
		Parent = parent,
	})
	Widgets.corner(cap, 3)
	Widgets.stroke(cap, Theme.SILVER, 1, 0.5)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
		Parent = cap,
	})
	return cap
end

-- A framed bar. `colors` = { top, bottom } of the fill. `withText` puts a
-- number on it; `withTrail` adds a pale chip that drains behind the fill
-- when the value drops (for health).
function Widgets.bar(
	parent: Instance,
	name: string,
	colors: { Color3 },
	height: number,
	withText: boolean?,
	withTrail: boolean?
): Bar
	local holder = make("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		Parent = parent,
	})
	local track = make("Frame", {
		Name = "Track",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.TRACK,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = holder,
	})
	Widgets.corner(track, 3)
	Widgets.stroke(track, Theme.SILVER, 1, 0.45)
	local inside = make("Frame", {
		Name = "Inside",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundTransparency = 1,
		Parent = track,
	})
	local trail: Frame? = nil
	if withTrail then
		trail = make("Frame", {
			Name = "Trail",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromHex("#f2e6d8"),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Parent = inside,
		})
	end
	local fill = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = inside,
	})
	Widgets.corner(fill, 1)
	Widgets.gradient(fill, colors[1], colors[2])
	local shine = make("Frame", { -- thin highlight along the top
		Name = "Shine",
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Parent = fill,
	})
	shine.ZIndex = 2
	local flashFrame = make("Frame", {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = track,
	})
	for _, x in { 0, 1 } do
		local cap = Widgets.diamond(holder, 8, Theme.PANEL_BOTTOM, Theme.SILVER)
		cap.AnchorPoint = Vector2.new(0.5, 0.5)
		cap.Position = UDim2.fromScale(x, 0.5)
		cap.ZIndex = 4
	end
	local text: TextLabel? = nil
	if withText then
		local t = make("TextLabel", {
			Name = "Value",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = math.max(11, height - 7),
			FontFace = Theme.FONT_BOLD,
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.55,
			ZIndex = 5,
			Parent = holder,
		})
		text = t
	end

	local current = 1
	local fillTween: Tween? = nil
	local bar: Bar
	bar = {
		frame = holder,
		fill = fill,
		text = text,
		set = function(fraction: number, newText: string?, instant: boolean?)
			fraction = math.clamp(fraction, 0, 1)
			local dropped = fraction < current
			current = fraction
			local target = UDim2.fromScale(fraction, 1)
			if fillTween then
				fillTween:Cancel()
				fillTween = nil
			end
			if instant then
				fill.Size = target
			else
				local tween = TweenService:Create(fill, Theme.SMOOTH, { Size = target })
				fillTween = tween
				tween:Play()
			end
			local chip = trail
			if chip then
				if dropped and not instant then
					-- Hold the lost part for a moment, then let it drain.
					task.delay(0.35, function()
						if chip.Size.X.Scale > current then
							TweenService:Create(
								chip,
								TweenInfo.new(0.4, Enum.EasingStyle.Quad),
								{ Size = UDim2.fromScale(current, 1) }
							):Play()
						end
					end)
				else
					chip.Size = target
				end
			end
			if text and newText then
				text.Text = newText
			end
		end,
		flash = function()
			flashFrame.BackgroundTransparency = 0.35
			TweenService:Create(flashFrame, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
				:Play()
		end,
	}
	return bar
end

-- A square slot (a button, so it can be hovered and clicked).
function Widgets.slot(parent: Instance, name: string, size: number): (TextButton, UIStroke)
	local button = make("TextButton", {
		Name = name,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.SLOT,
		AutoButtonColor = false,
		Text = "",
		Parent = parent,
	})
	Widgets.corner(button, Theme.SLOT_RADIUS)
	local stroke = Widgets.stroke(button, Theme.SILVER, 1, 0.7)
	-- A faint lighter lip at the bottom, like a bevel.
	make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(205, 205, 205), Color3.new(1, 1, 1)),
		Rotation = 90,
		Parent = button,
	})
	return button, stroke
end

-- The plate that names a hovered item. Parent it to the slot; it sits
-- centred above it.
function Widgets.namePlate(slot: GuiObject): NamePlate
	local plate = make("Frame", {
		Name = "NamePlate",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -14),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		BackgroundColor3 = Color3.fromHex("#100d0b"),
		BackgroundTransparency = 0.03,
		Visible = false,
		ZIndex = 20,
		Parent = slot,
	})
	Widgets.corner(plate, 4)
	local edge = Widgets.stroke(plate, Theme.SILVER, 1, 0)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		Parent = plate,
	})
	local text = make("TextLabel", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextSize = 14,
		FontFace = Theme.FONT_TITLE,
		TextColor3 = Theme.TITLE,
		ZIndex = 21,
		Parent = plate,
	})
	local pointer = Widgets.diamond(plate, 8, Color3.fromHex("#100d0b"))
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.fromScale(0.5, 1)
	pointer.ZIndex = 20
	local pointerEdge = Widgets.stroke(pointer, Theme.SILVER, 1, 0)
	return {
		frame = plate,
		set = function(newText: string, color: Color3)
			text.Text = newText
			text.TextColor3 = color
			edge.Color = color
			pointerEdge.Color = color
		end,
	}
end

-- Scales `gui` with the screen height: 1 at `designHeight` pixels and up,
-- never below `minimum`. Returns the UIScale.
function Widgets.autoScale(gui: GuiObject, designHeight: number, minimum: number): UIScale
	local scale = make("UIScale", { Parent = gui })
	local function rescale()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else designHeight
		scale.Scale = math.clamp(height / designHeight, minimum, 1)
	end
	rescale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	return scale
end

-- The HUD's scale (bottom bars, hotbar, skill bar, menu buttons all match).
Widgets.HUD_DESIGN_HEIGHT = 900
Widgets.HUD_MIN_SCALE = 0.6

-- Short "pop" on press.
-- Grows `gui` a little with a springy bounce while the mouse is over it,
-- and eases it back after.
function Widgets.hoverBounce(gui: GuiObject, grow: number?)
	local scale = make("UIScale", { Name = "HoverScale", Parent = gui })
	local bigger = grow or 1.08
	gui.MouseEnter:Connect(function()
		TweenService:Create(scale, Theme.POP, { Scale = bigger }):Play()
	end)
	gui.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.SMOOTH, { Scale = 1 }):Play()
	end)
end

function Widgets.pop(gui: GuiObject)
	local scale = gui:FindFirstChild("PopScale")
	if scale == nil then
		scale = make("UIScale", { Name = "PopScale", Parent = gui })
	end
	local s = scale :: UIScale
	s.Scale = 1.12
	TweenService:Create(s, Theme.POP, { Scale = 1 }):Play()
end

return Widgets
