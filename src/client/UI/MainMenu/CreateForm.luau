--!strict
-- CreateForm: making a character in the main menu: its class and its name.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterNames = require(ReplicatedStorage.Shared.CharacterNames)
local Config = require(ReplicatedStorage.Shared.Config)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterList = require(script.Parent.CharacterList)
local Parts = require(script.Parent.Parts)
local Popup = require(script.Parent.Parent.Popup)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)

export type CreateForm = {
	frame: Frame,
	box: TextBox,
	main: TextButton,
	-- Starts over. `canGoBack`: there are characters to go back to.
	reset: (canGoBack: boolean) -> (),
	say: (problem: string) -> (),
	-- The class picked.
	class: () -> Types.ClassName,
}

local PAD = 20
local BUTTON_HEIGHT = 50

local CreateForm = {}

-- Their Roblox name if it makes a fine character name.
local function suggestion(): string
	local name = CharacterNames.check(CharacterNames.strip(Players.LocalPlayer.DisplayName))
	return name or ""
end

function CreateForm.new(
	parent: Instance,
	onClass: (class: Types.ClassName) -> (),
	onCreate: (class: Types.ClassName, name: string) -> (),
	onBack: () -> ()
): CreateForm
	local box, content = Widgets.panel(parent, "NewCharacter")
	box.Size = UDim2.new(1, 0, 0, 320)
	Widgets.padding(content, PAD, PAD - 2)
	Widgets.list(content, Enum.FillDirection.Vertical, 14)
	Widgets.titleRule(content, "New character", 1)

	local class: Types.ClassName = Config.CLASSES[1]
	local cards: { [string]: Parts.Card } = {}
	local function pickClass(id: Types.ClassName)
		class = id
		for other, card in cards do
			card.pick(other == id)
		end
		onClass(id)
	end
	for _, id: Types.ClassName in Config.CLASSES do
		local card = Parts.card(content, id)
		card.name.Text = id
		card.name.Position = UDim2.fromOffset(92, 30)
		card.note.Visible = false
		card.button.LayoutOrder = 2
		CharacterList.picture(card.slot, Weapons.STARTER[id])
		card.button.Activated:Connect(function()
			pickClass(id)
		end)
		cards[id] = card
	end
	box.Size += UDim2.fromOffset(0, (#Config.CLASSES - 1) * (Parts.CARD_HEIGHT + 14))

	local field: Parts.Field
	local function create()
		local name, problem = CharacterNames.check(field.box.Text)
		if name then
			onCreate(class, name)
		else
			field.say(problem or "")
		end
	end
	field = Parts.field(content, "Name", CharacterNames.strip, create);
	(field.box.Parent :: Frame).LayoutOrder = 3

	local buttons = Widgets.make("Frame", {
		Name = "Buttons",
		Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = content,
	})
	local back = Popup.button(buttons, "Back")
	back.Size = UDim2.fromOffset(118, BUTTON_HEIGHT)
	Widgets.hoverBounce(back, 1.04)
	local main = Popup.button(buttons, "Create", true)
	main.AnchorPoint = Vector2.new(1, 0)
	main.Position = UDim2.fromScale(1, 0)
	main.TextSize = 19
	Widgets.hoverBounce(main, 1.04)
	back.Activated:Connect(onBack)
	main.Activated:Connect(create)

	local function paint()
		local ok = CharacterNames.check(field.box.Text) ~= nil
		main.BackgroundColor3 = if ok then Theme.ACCENT else Theme.ROW
		main.TextTransparency = if ok then 0 else 0.45
	end
	field.box:GetPropertyChangedSignal("Text"):Connect(paint)

	return {
		frame = box,
		box = field.box,
		main = main,
		reset = function(canGoBack)
			field.box.Text = suggestion()
			field.say("")
			back.Visible = canGoBack
			main.Size = if canGoBack
				then UDim2.new(1, -130, 0, BUTTON_HEIGHT)
				else UDim2.new(1, 0, 0, BUTTON_HEIGHT)
			paint()
			pickClass(Config.CLASSES[1])
		end,
		say = field.say,
		class = function()
			return class
		end,
	}
end

return CreateForm
