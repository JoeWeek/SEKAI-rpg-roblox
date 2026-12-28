--!strict
-- DeleteForm: deleting a character for good, once its name is typed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterNames = require(ReplicatedStorage.Shared.CharacterNames)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterList = require(script.Parent.CharacterList)
local Parts = require(script.Parent.Parts)
local Popup = require(script.Parent.Parent.Popup)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)

export type DeleteForm = {
	frame: Frame,
	box: TextBox,
	back: TextButton,
	reset: (character: Types.CharacterSummary) -> (),
}

local PAD = 20
local BUTTON_HEIGHT = 50

local DeleteForm = {}

function DeleteForm.new(
	parent: Instance,
	onDelete: (character: Types.CharacterSummary, typed: string) -> (),
	onBack: () -> ()
): DeleteForm
	local box, content = Widgets.panel(parent, "DeleteCharacter")
	box.Size = UDim2.new(1, 0, 0, 282)
	Widgets.padding(content, PAD, PAD - 2)
	Widgets.list(content, Enum.FillDirection.Vertical, 14)
	Widgets.titleRule(content, "Delete for good", 1)

	local who = Widgets.make("Frame", {
		Name = "Who",
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = content,
	})
	local name = Widgets.label(who, "", 24, Theme.TITLE, Theme.FONT_TITLE)
	name.Size = UDim2.new(1, 0, 0, 28)
	local note = Widgets.label(who, "", 16, Theme.MUTED, Theme.FONT_BOLD)
	note.Position = UDim2.fromOffset(0, 30)

	local character: Types.CharacterSummary? = nil
	local field: Parts.Field
	local function matches(): boolean
		local now = character
		return now ~= nil and field.box.Text:lower() == now.name:lower()
	end
	local function delete()
		local now = character
		if now and matches() then
			onDelete(now, field.box.Text)
		end
	end
	field = Parts.field(content, "", function(text)
		-- The name shown can be a Roblox one, with digits and longer.
		return if utf8.len(text) then text:sub(1, CharacterNames.MAX * 4) else ""
	end, delete);
	(field.box.Parent :: Frame).LayoutOrder = 3

	local buttons = Widgets.make("Frame", {
		Name = "Buttons",
		Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = content,
	})
	local back = Popup.button(buttons, "Keep")
	back.Size = UDim2.new(0.5, -6, 0, BUTTON_HEIGHT)
	Widgets.hoverBounce(back, 1.04)
	local main = Popup.button(buttons, "Delete", true)
	main.AnchorPoint = Vector2.new(1, 0)
	main.Position = UDim2.fromScale(1, 0)
	main.Size = UDim2.new(0.5, -6, 0, BUTTON_HEIGHT)
	Widgets.hoverBounce(main, 1.04)
	back.Activated:Connect(onBack)
	main.Activated:Connect(delete)

	local function paint()
		local ok = matches()
		main.BackgroundColor3 = if ok then Theme.ACCENT else Theme.ROW
		main.TextTransparency = if ok then 0 else 0.45
	end
	field.box:GetPropertyChangedSignal("Text"):Connect(paint)

	return {
		frame = box,
		box = field.box,
		back = back,
		reset = function(who_)
			character = who_
			name.Text = who_.name
			note.Text = CharacterList.describe(who_)
			field.box.PlaceholderText = `Type {who_.name}`
			field.box.Text = ""
			paint()
		end,
	}
end

return DeleteForm
