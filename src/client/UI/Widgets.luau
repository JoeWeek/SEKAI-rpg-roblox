--!strict
-- Widgets: the building blocks every SEKAI screen is made from, in the
-- Theme's style. All plain Roblox UI objects (Frames, strokes, gradients),
-- so nothing needs uploading.
--
--   panel      a framed box: dark gradient, silver edge, inner line and
--              silver corner brackets (plus an optional diamond keystone)
--   titleRule  "◆ TITLE ────" section heading
--   bar        a framed bar with diamond end caps (the windows' bars)
--   gauge      the HUD's rounded bar: silver ring, section lines, optional
--              silver notches (health, mana, XP, the stamina line)
--   fader      fades a group of UI in and out together
--   slot       a square item/skill slot
--   keycap     a small key label ("E", "LMB")
--   namePlate  the little plate that names a hovered item

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Device = require(script.Parent.Device)
local Theme = require(script.Parent.Theme)

local PHONE_TEXT = 14 -- the smallest text on a phone (windows are drawn at 3/4)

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

-- The size to write `size` text in here.
function Widgets.textSize(size: number): number
	return if Device.PHONE then math.max(size, PHONE_TEXT) else size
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

-- (On a phone, windows shrink, so small print starts out bigger.)
function Widgets.label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	font: Font?
): TextLabel
	size = Widgets.textSize(size)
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
-- decorations. Give the box a fixed size; Content fills it. Pass
-- `brackets` = false for a box without the corner brackets.
function Widgets.panel(
	parent: Instance?,
	name: string,
	keystone: boolean?,
	brackets: boolean?
): (Frame, Frame)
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
	if brackets ~= false then
		Widgets.brackets(box)
	end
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

export type GaugeOptions = {
	text: boolean?, -- a number in the middle (health)
	trail: boolean?, -- a pale chip that drains behind the fill when it drops
	sections: number?, -- split into this many equal sections by thin lines
	notches: boolean?, -- a silver triangle on top of every section line
	vertical: boolean?, -- stands upright and fills from the bottom
}

-- The gauge's silver ring (light on top) and the near-black edge around it.
local RING_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("#f3ecdf")),
	ColorSequenceKeypoint.new(0.3, Color3.fromHex("#c3b9a7")),
	ColorSequenceKeypoint.new(0.65, Color3.fromHex("#7d7466")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("#4a443b")),
})
local GAUGE_EDGE = Color3.fromHex("#0b0907")
local NOTCH_COLOR = Color3.fromHex("#e2d9c8")
local NOTCH_SIZE = 8 -- side of the square the triangle is half of
local TRAIL_COLOR = Color3.fromHex("#f2e6d8")

-- The fill's colour from `top` to `bottom`, with a soft shine baked in:
-- a little lighter at the top, darker at the bottom.
local function gaugeFill(top: Color3, bottom: Color3): ColorSequence
	local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, top:Lerp(white, 0.2)),
		ColorSequenceKeypoint.new(0.38, top:Lerp(bottom, 0.38):Lerp(white, 0.06)),
		ColorSequenceKeypoint.new(0.52, top:Lerp(bottom, 0.52)),
		ColorSequenceKeypoint.new(1, bottom:Lerp(black, 0.3)),
	})
end

-- A rounded (pill-shaped) frame.
local function pill(parent: Instance, name: string, color: Color3, transparency: number?): Frame
	local frame = make("Frame", {
		Name = name,
		BackgroundColor3 = color,
		BackgroundTransparency = transparency or 0,
		BorderSizePixel = 0,
		Parent = parent,
	})
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	return frame
end

-- Hides the half of `target` nearest its top-left corner (a hard diagonal
-- cut). On a square turned 45 degrees that leaves a triangle pointing down.
local function halfCut(target: Instance)
	make("UIGradient", {
		Rotation = 45,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.499, 1),
			NumberSequenceKeypoint.new(0.501, 0),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = target,
	})
end

-- A small triangle that can point anywhere: point(0) is up, point(90) right.
-- Returns its frame (square, centred on its own position) and `point`.
function Widgets.arrow(
	parent: Instance,
	size: number,
	color: Color3
): (Frame, (degrees: number) -> ())
	local square = make("Frame", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	})
	halfCut(square)
	-- What the cut leaves points at the square's bottom right corner.
	local function point(degrees: number)
		square.Rotation = degrees - 135
	end
	point(0)
	return square, point
end

-- The HUD's bar: a rounded track in a silver ring, the fill (rounded at
-- both ends), and thin lines that split it into `sections`. `thickness` is
-- its height (its width when vertical). Same interface as Widgets.bar.
function Widgets.gauge(
	parent: Instance,
	name: string,
	colors: { Color3 },
	thickness: number,
	options: GaugeOptions?
): Bar
	local opts: GaugeOptions = options or {}
	local vertical = opts.vertical == true
	local sections = opts.sections or 1
	local ringWidth = if thickness >= 16 then 2 else 1
	local inset = ringWidth + 1 -- ring plus the dark rim inside it
	local inner = thickness - 2 * inset -- the track's thickness
	local radius = inner // 2

	local holder = make("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = if vertical then UDim2.new(0, thickness, 1, 0) else UDim2.new(1, 0, 0, thickness),
		Parent = parent,
	})
	local ring = pill(holder, "Ring", Color3.new(1, 1, 1))
	ring.Size = UDim2.fromScale(1, 1)
	make("UIGradient", {
		Color = RING_COLORS,
		Rotation = if vertical then 0 else 90,
		Parent = ring,
	})
	Widgets.stroke(ring, GAUGE_EDGE, 1, 0)
	local rim = pill(ring, "Rim", GAUGE_EDGE)
	rim.Position = UDim2.fromOffset(ringWidth, ringWidth)
	rim.Size = UDim2.new(1, -2 * ringWidth, 1, -2 * ringWidth)
	local track = pill(rim, "Track", Theme.TRACK)
	track.Position = UDim2.fromOffset(1, 1)
	track.Size = UDim2.new(1, -2, 1, -2)

	-- Fill and trail never get shorter than they are thick, so their round
	-- ends always sit inside the track's.
	local minSize = if vertical then Vector2.new(0, inner) else Vector2.new(inner, 0)
	local function along(fraction: number): UDim2
		return if vertical then UDim2.fromScale(1, fraction) else UDim2.fromScale(fraction, 1)
	end
	local function growFromStart(frame: Frame)
		if vertical then
			frame.AnchorPoint = Vector2.new(0, 1)
			frame.Position = UDim2.fromScale(0, 1)
		end
		frame.Size = along(1)
		make("UISizeConstraint", { MinSize = minSize, Parent = frame })
	end

	local trail: Frame? = nil
	if opts.trail then
		local chip = pill(track, "Trail", TRAIL_COLOR, 0.45)
		growFromStart(chip)
		trail = chip
	end
	local fill = pill(track, "Fill", Color3.new(1, 1, 1))
	growFromStart(fill)
	make("UIGradient", {
		Color = gaugeFill(colors[1], colors[2]),
		Rotation = if vertical then 0 else 90,
		Parent = fill,
	})
	-- A thin highlight along the fill's straight top (left, upright) edge.
	make("Frame", {
		Name = "Shine",
		Position = if vertical then UDim2.fromOffset(0, radius) else UDim2.fromOffset(radius, 0),
		Size = if vertical
			then UDim2.new(0, 1, 1, -2 * radius)
			else UDim2.new(1, -2 * radius, 0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		Parent = fill,
	})

	-- Section lines: a dark groove with a faint light edge after it.
	for i = 1, sections - 1 do
		local at = i / sections
		local strong = i % 2 == 0
		for _, part in
			{ { -1, 0, if strong then 0.3 else 0.5 }, { 0, 1, if strong then 0.8 else 0.88 } }
		do
			local offset, white, transparency = part[1], part[2], part[3]
			make("Frame", {
				Name = "Line",
				Position = if vertical
					then UDim2.new(0, 0, at, offset)
					else UDim2.new(at, offset, 0, 0),
				Size = if vertical then UDim2.new(1, 0, 0, 1) else UDim2.new(0, 1, 1, 0),
				BackgroundColor3 = Color3.new(white, white, white),
				BackgroundTransparency = transparency,
				BorderSizePixel = 0,
				ZIndex = 3,
				Parent = track,
			})
		end
	end

	-- Notches: a silver triangle hanging from the top edge over each line,
	-- its tip on the line's groove. They sit in a frame laid exactly over
	-- the track, so "at" means the same spot as for the lines.
	if opts.notches and not vertical and sections > 1 then
		local layer = make("Frame", {
			Name = "Notches",
			Position = UDim2.fromOffset(inset, 0),
			Size = UDim2.new(1, -2 * inset, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 4,
			Parent = holder,
		})
		for i = 1, sections - 1 do
			local notch = make("Frame", {
				Name = "Notch",
				-- Centre half a pixel left of the line's position: the
				-- groove is the pixel just before it.
				AnchorPoint = Vector2.new((NOTCH_SIZE / 2 + 0.5) / NOTCH_SIZE, 0.5),
				Position = UDim2.fromScale(i / sections, 0),
				Size = UDim2.fromOffset(NOTCH_SIZE, NOTCH_SIZE),
				Rotation = 45,
				BackgroundColor3 = NOTCH_COLOR,
				BorderSizePixel = 0,
				ZIndex = 4,
				Parent = layer,
			})
			halfCut(notch)
			halfCut(Widgets.stroke(notch, GAUGE_EDGE, 1, 0))
		end
	end

	local flashFrame = pill(track, "Flash", Color3.new(1, 1, 1), 1)
	flashFrame.Size = UDim2.fromScale(1, 1)
	flashFrame.ZIndex = 5
	flashFrame:SetAttribute("NoFade", true) -- flash() animates it on its own

	local text: TextLabel? = nil
	if opts.text then
		text = make("TextLabel", {
			Name = "Value",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = math.max(11, inner - 5),
			FontFace = Theme.FONT_HEAVY,
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.55,
			ZIndex = 6,
			Parent = holder,
		})
	end

	local current = 1
	local fillTween: Tween? = nil
	return {
		frame = holder,
		fill = fill,
		text = text,
		set = function(fraction: number, newText: string?, instant: boolean?)
			fraction = math.clamp(fraction, 0, 1)
			local dropped = fraction < current
			current = fraction
			local target = along(fraction)
			if fillTween then
				fillTween:Cancel()
				fillTween = nil
			end
			fill.Visible = fraction > 0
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
						local now = if vertical then chip.Size.Y.Scale else chip.Size.X.Scale
						if current <= 0 then
							chip.Visible = false -- nothing left to drain toward
						elseif now > current then
							TweenService:Create(
								chip,
								TweenInfo.new(0.4, Enum.EasingStyle.Quad),
								{ Size = along(current) }
							):Play()
						end
					end)
				elseif instant then
					chip.Size = target
				else
					-- Rising: keep pace with the fill, so no pale band leads it.
					TweenService:Create(chip, Theme.SMOOTH, { Size = target }):Play()
				end
				chip.Visible = fraction > 0 or (dropped and not instant)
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
end

-- Fades `root` and everything in it as one (like a CanvasGroup, which
-- BillboardGuis can't always use): remembers each part's own transparency
-- and returns a function that scales them all by `alpha` (0 = gone, 1 =
-- as built). Build everything first; parts added later aren't faded, nor
-- parts with the attribute NoFade (ones that animate their own
-- transparency).
function Widgets.fader(root: GuiObject): (alpha: number) -> ()
	local entries: { { instance: Instance, property: string, base: number } } = {}
	local function remember(instance: Instance, property: string)
		table.insert(entries, {
			instance = instance,
			property = property,
			base = (instance :: any)[property],
		})
	end
	local function scan(instance: Instance)
		if instance:GetAttribute("NoFade") == true then
			return
		end
		if instance:IsA("GuiObject") then
			remember(instance, "BackgroundTransparency")
		end
		if instance:IsA("TextLabel") or instance:IsA("TextButton") then
			remember(instance, "TextTransparency")
			remember(instance, "TextStrokeTransparency")
		elseif instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
			remember(instance, "ImageTransparency")
		elseif instance:IsA("UIStroke") then
			remember(instance, "Transparency")
		end
	end
	scan(root)
	for _, descendant in root:GetDescendants() do
		scan(descendant)
	end
	return function(alpha: number)
		for _, entry in entries do
			(entry.instance :: any)[entry.property] = 1 - (1 - entry.base) * alpha
		end
	end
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
Widgets.HUD_MIN_SCALE = if Device.PHONE then 0.8 else 0.6

-- Grows `gui` a little with a springy bounce while the mouse is over it,
-- and eases it back after.
function Widgets.hoverBounce(gui: GuiObject, grow: number?)
	local scale = make("UIScale", { Name = "HoverScale", Parent = gui })
	local bigger = grow or 1.08
	gui.MouseEnter:Connect(function()
		if not Device.byTouch() then
			TweenService:Create(scale, Theme.POP, { Scale = bigger }):Play()
		end
	end)
	gui.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.SMOOTH, { Scale = 1 }):Play()
	end)
end

-- Short "pop" on press.
function Widgets.pop(gui: GuiObject)
	-- (Only one UIScale counts, so it shares hoverBounce's.)
	local scale = gui:FindFirstChild("HoverScale") or gui:FindFirstChild("PopScale")
	if scale == nil then
		scale = make("UIScale", { Name = "PopScale", Parent = gui })
	end
	local s = scale :: UIScale
	s.Scale = 1.12
	TweenService:Create(s, Theme.POP, { Scale = 1 }):Play()
end

-- 15274 -> "15,274"
function Widgets.commas(value: number): string
	local text = tostring(math.floor(value + 0.5))
	while true do
		local longer, changed = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
		text = longer
		if changed == 0 then
			return text
		end
	end
end

return Widgets
