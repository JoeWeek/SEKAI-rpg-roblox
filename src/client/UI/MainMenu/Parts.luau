--!strict
-- Parts: small pieces the main menu's screens share.

local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)

local make = Widgets.make

local Parts = {}

Parts.WIDTH = 430 -- of the column at the left
Parts.CARD_HEIGHT = 88

local LINE = 1.8 -- how thick the icons' lines are

-- A line drawing on a 24x24 grid: each stroke goes from point to point.
-- (Made of Frames: when a Path2D is destroyed, Roblox loses track of where
-- the buttons made after it are, and they can't be clicked.)
local function icon(
	parent: Instance,
	name: string,
	size: number,
	color: Color3?,
	strokes: { { Vector2 } }
): Frame
	local holder = make("Frame", {
		Name = name,
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	for _, points in strokes do
		for index = 2, #points do
			local from, to = points[index - 1], points[index]
			local middle, along = (from + to) / 2, to - from
			make("Frame", {
				Name = "Line",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(middle.X / 24, middle.Y / 24),
				Size = UDim2.fromOffset(along.Magnitude / 24 * size + LINE, LINE),
				Rotation = math.deg(math.atan2(along.Y, along.X)),
				BackgroundColor3 = color or Theme.TEXT,
				BorderSizePixel = 0,
				Parent = holder,
			})
		end
	end
	return holder
end

function Parts.bin(parent: Instance, size: number, color: Color3?): Frame
	return icon(parent, "Bin", size, color, {
		{ Vector2.new(4, 7), Vector2.new(20, 7) },
		{ Vector2.new(9, 7), Vector2.new(9, 4), Vector2.new(15, 4), Vector2.new(15, 7) },
		{ Vector2.new(6, 7), Vector2.new(7, 20), Vector2.new(17, 20), Vector2.new(18, 7) },
		{ Vector2.new(10, 11), Vector2.new(10, 16) },
		{ Vector2.new(14, 11), Vector2.new(14, 16) },
	})
end

function Parts.lock(parent: Instance, size: number, color: Color3?): Frame
	return icon(parent, "Lock", size, color, {
		{
			Vector2.new(5, 11),
			Vector2.new(19, 11),
			Vector2.new(19, 21),
			Vector2.new(5, 21),
			Vector2.new(5, 11),
		},
		{
			Vector2.new(8, 11),
			Vector2.new(8, 6),
			Vector2.new(10, 3.5),
			Vector2.new(14, 3.5),
			Vector2.new(16, 6),
			Vector2.new(16, 11),
		},
		{ Vector2.new(12, 14.5), Vector2.new(12, 17.5) },
	})
end

export type Card = {
	button: TextButton,
	-- The square at the left, for a picture.
	slot: Frame,
	name: TextLabel,
	note: TextLabel,
	-- Marks it as the one picked.
	pick: (on: boolean) -> (),
}

-- A wide card with a picture, a name and a line under it.
function Parts.card(parent: Instance, name: string): Card
	local button = make("TextButton", {
		Name = name,
		Size = UDim2.new(1, 0, 0, Parts.CARD_HEIGHT),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = Theme.PANEL_TRANSPARENCY,
		AutoButtonColor = false,
		Text = "",
		Parent = parent,
	})
	local fill = Widgets.gradient(button, Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	Widgets.corner(button, Theme.RADIUS)
	local edge = Widgets.stroke(button, Theme.SILVER, 1, 0.55)
	local slot = make("Frame", {
		Name = "Slot",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(64, 64),
		BackgroundColor3 = Theme.SLOT,
		Parent = button,
	})
	Widgets.corner(slot, Theme.SLOT_RADIUS)
	Widgets.stroke(slot, Theme.SILVER, 1, 0.75)
	local title = Widgets.label(button, "", 23, Theme.TITLE, Theme.FONT_TITLE)
	title.Name = "Name"
	title.Position = UDim2.fromOffset(92, 17)
	title.Size = UDim2.new(1, -150, 0, 28)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local note = Widgets.label(button, "", 16, Theme.MUTED, Theme.FONT_BOLD)
	note.Name = "Note"
	note.Position = UDim2.fromOffset(92, 48)
	note.Size = UDim2.new(1, -110, 0, 20)

	local picked = false
	local over = false
	local function paint()
		edge.Color = if picked then Theme.ACCENT else Theme.SILVER
		edge.Thickness = if picked then 2.5 else 1
		edge.Transparency = if picked then 0 elseif over then 0.05 else 0.55
		fill.Color = if picked or over
			then ColorSequence.new(Color3.fromHex("#3a3027"), Color3.fromHex("#1e1813"))
			else ColorSequence.new(Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	end
	button.MouseEnter:Connect(function()
		over = true
		paint()
		UiSounds.play("Hover")
	end)
	button.MouseLeave:Connect(function()
		over = false
		paint()
	end)
	Widgets.hoverBounce(button, 1.02)
	return {
		button = button,
		slot = slot,
		name = title,
		note = note,
		pick = function(on)
			picked = on
			paint()
		end,
	}
end

export type Field = {
	box: TextBox,
	-- What's wrong with it, under the box ("" for nothing).
	say: (problem: string) -> (),
}

-- A text box with room under it for what's wrong. `fix` turns whatever is
-- typed into what it may hold.
function Parts.field(
	parent: Instance,
	placeholder: string,
	fix: (text: string) -> string,
	onEnter: () -> ()
): Field
	local holder = make("Frame", {
		Name = "Field",
		Size = UDim2.new(1, 0, 0, 78),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local box = make("TextBox", {
		Name = "Box",
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = Theme.TRACK,
		ClearTextOnFocus = false,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.DIM,
		Text = "",
		TextSize = 22,
		TextColor3 = Theme.TITLE,
		FontFace = Theme.FONT_TITLE,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClipsDescendants = true,
		Parent = holder,
	})
	Widgets.corner(box, Theme.SLOT_RADIUS)
	Widgets.padding(box, 16, 0)
	local edge = Widgets.stroke(box, Theme.SILVER, 1, 0.5)
	local problem = Widgets.label(holder, "", 15, Theme.BAD, Theme.FONT_BOLD)
	problem.Name = "Problem"
	problem.Position = UDim2.fromOffset(2, 57)

	box.Focused:Connect(function()
		edge.Color = Theme.ACCENT
		edge.Transparency = 0
	end)
	box.FocusLost:Connect(function(enter)
		edge.Color = Theme.SILVER
		edge.Transparency = 0.5
		if enter then
			onEnter()
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		problem.Text = ""
		local fixed = fix(box.Text)
		if fixed ~= box.Text then
			box.Text = fixed
		end
	end)
	return {
		box = box,
		say = function(text)
			problem.Text = text
		end,
	}
end

return Parts
