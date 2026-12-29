--!strict
-- MainMenu: the screen you join on. SEKAI's name and your characters on the
-- left, your avatar in the village on the right (Stage), and Play.
--
--   local menu = MainMenu.new({ play = ..., create = ..., ... })
--   menu.show()             the scene and the name, still loading
--   menu.setAccount(...)    fills it in; with no characters yet it opens on
--                           making one
--   menu.addSlot(...)       the same characters, with a slot more
--   menu.setSlotPrice(199)  puts the next slot on sale
--   menu.say(problem)       why something was refused
--   menu.hide()
--
-- MainMenuController decides when, and talks to the server.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

for _, name in { "CharacterList", "CreateForm", "DeleteForm", "Parts", "Stage" } do
	script:WaitForChild(name)
end
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterList = require(script.CharacterList)
local CreateForm = require(script.CreateForm)
local DeleteForm = require(script.DeleteForm)
local HudEvents = require(script.Parent.HudEvents)
local Parts = require(script.Parts)
local Popup = require(script.Parent.Popup)
local Stage = require(script.Stage)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

export type Actions = {
	play: (characterId: string) -> (),
	create: (class: Types.ClassName, name: string) -> (),
	delete: (characterId: string, typed: string) -> (),
	buySlot: () -> (),
	settings: (() -> ())?,
}

export type MainMenu = {
	show: () -> (),
	hide: () -> (),
	setAccount: (account: Types.AccountSummary) -> (),
	addSlot: (account: Types.AccountSummary) -> (),
	setSlotPrice: (robux: number) -> (),
	say: (problem: string) -> (),
	-- The avatar is there to be seen.
	isReady: () -> boolean,
}

local make = Widgets.make

-- The size it's drawn for; smaller screens shrink it, bigger ones grow it.
local DESIGN = Vector2.new(1150, 760)
local MIN_SCALE, MAX_SCALE = 0.48, 1.4
-- A phone is low, so there the column may fill the height, as long as that
-- doesn't make it bigger than this.
local PHONE_SCALE = 0.8
local COLUMN_HEIGHT = 515
-- What the column holds besides the characters: the name, Settings and gaps.
local COLUMN_REST = 210
local SIDE = 72 -- from the screen's left edge
local DISPLAY_ORDER = 5 -- under the windows (the settings open over it)

local MainMenu = {}

local function scaleFor(size: Vector2): number
	local wide = size.X / DESIGN.X
	local scale = math.min(wide, size.Y / DESIGN.Y)
	if scale < PHONE_SCALE then
		scale = math.min(wide, size.Y / COLUMN_HEIGHT, PHONE_SCALE)
	end
	return math.clamp(scale, MIN_SCALE, MAX_SCALE)
end

-- "SEKAI" over a thin line with a stud in the middle.
local function buildTitle(parent: Instance)
	local holder = make("Frame", {
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 122),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = parent,
	})
	local title = Widgets.label(holder, "SEKAI", 96, Theme.TITLE, Theme.FONT_TITLE)
	title.Size = UDim2.new(1, 0, 0, 100)
	title.Position = UDim2.fromOffset(-4, 0)
	make("UIStroke", {
		Color = Color3.new(),
		Thickness = 2,
		Transparency = 0.55,
		Parent = title,
	})
	local line = make("Frame", {
		Name = "Line",
		Position = UDim2.fromOffset(18, 111),
		Size = UDim2.new(1, -18, 0, 2), -- (thinner, a small screen drops it)
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = holder,
	})
	make("UIGradient", {
		Color = ColorSequence.new(Theme.SILVER),
		Transparency = NumberSequence.new(0.2, 1),
		Parent = line,
	})
	local stud = Widgets.diamond(holder, 9, Theme.ACCENT)
	stud.Position = UDim2.fromOffset(1, 107)
end

-- Three studs that light up in turn while the save loads.
local function buildLoading(parent: Instance): Frame
	local row = make("Frame", {
		Name = "Loading",
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Widgets.padding(row, 6, 0)
	Widgets.list(row, Enum.FillDirection.Horizontal, 16, nil, Enum.VerticalAlignment.Center)
	for index = 1, 3 do
		local stud = Widgets.diamond(row, 10, Theme.SILVER)
		stud.BackgroundTransparency = 0.8
		TweenService:Create(
			stud,
			TweenInfo.new(
				0.5,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				-1,
				true,
				index * 0.17
			),
			{ BackgroundTransparency = 0 }
		):Play()
	end
	return row
end

function MainMenu.new(actions: Actions): MainMenu
	local gui = make("ScreenGui", {
		Name = "SekaiMainMenu",
		ResetOnSpawn = false,
		-- Clear of notches and round corners; the shade still covers all.
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ClipToDeviceSafeArea = false,
		DisplayOrder = DISPLAY_ORDER,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	}) :: ScreenGui
	local shade = make("Frame", {
		Name = "Shade",
		Position = UDim2.fromOffset(-200, -200),
		Size = UDim2.new(0.62, 200, 1, 400),
		BackgroundColor3 = Color3.fromHex("#0b0907"),
		BorderSizePixel = 0,
		Parent = gui,
	})
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.5, 0.42),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shade,
	})

	local column = make("Frame", {
		Name = "Column",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, SIDE, 0.5, 0),
		Size = UDim2.fromOffset(Parts.WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.list(column, Enum.FillDirection.Vertical, 22)
	local columnScale = make("UIScale", { Name = "Fit", Parent = column })
	buildTitle(column)

	local account: Types.AccountSummary? = nil
	-- "Loading", "List", "Create" and "Delete": one at a time.
	local views: { [string]: Frame } = {}
	local setView: (view: string) -> ()

	-- Play, under the avatar.
	local play = Popup.button(gui, "Play", true)
	play.AnchorPoint = Vector2.new(0.5, 1)
	play.Size = UDim2.fromOffset(290, 72)
	play.TextSize = 30
	play.Modal = true -- frees the mouse from the camera lock
	play:SetAttribute("SilentClick", true)
	local playHolder = make("Frame", {
		Name = "PlayPlace",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(290, 72),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	play.Parent = playHolder
	play.Position = UDim2.fromScale(0.5, 1)
	Widgets.hoverBounce(play, 1.05)
	local playScale = make("UIScale", { Name = "Fit", Parent = playHolder })

	local list
	list = CharacterList.new(column, function(character)
		if list and list.frame.Visible then
			Stage.dress(character.weapon, character.worn)
		end
	end, function()
		setView("Create")
	end, function()
		setView("Delete")
	end, actions.buySlot)

	local form = CreateForm.new(
		column,
		function(class)
			Stage.dress(Weapons.STARTER[class], {})
		end,
		actions.create,
		function()
			setView("List")
		end
	)
	local delete = DeleteForm.new(column, function(character, typed)
		actions.delete(character.id, typed)
	end, function()
		setView("List")
	end)
	views.Loading = buildLoading(column)
	views.List = list.frame
	views.Create = form.frame
	views.Delete = delete.frame
	for _, frame in views do
		frame.LayoutOrder = 2
		frame.Visible = false
	end

	local settings: TextButton? = nil
	local openSettings = actions.settings
	if openSettings then
		local button = Popup.button(column, "Settings")
		button.Size = UDim2.fromOffset(150, 44)
		button.LayoutOrder = 3
		Widgets.hoverBounce(button, 1.05)
		button.Activated:Connect(function()
			openSettings()
		end)
		settings = button
	end

	play.Activated:Connect(function()
		local character = list.picked()
		if character then
			UiSounds.play("Confirm")
			actions.play(character.id)
		end
	end)

	setView = function(view)
		for name, frame in views do
			frame.Visible = name == view
		end
		local character = list.picked()
		playHolder.Visible = view == "List" and character ~= nil
		if settings then
			settings.Visible = view == "List" or view == "Loading"
		end
		local main: GuiButton = play
		if view == "Create" then
			form.reset(account ~= nil and #account.characters > 0)
			main = form.main
		elseif view == "Delete" and character then
			delete.reset(character)
			main = delete.back
		elseif view == "List" then
			if character then
				Stage.dress(character.weapon, character.worn)
			else
				Stage.dress(nil, {})
			end
		end
		-- A gamepad needs something picked to start from.
		if UserInputService:GetLastInputType().Name:find("^Gamepad") and view ~= "Loading" then
			GuiService.SelectedObject = main
		end
	end

	-- Sizes, and room for a phone's keyboard under the name.
	local function layOut()
		local size = gui.AbsoluteSize
		local scale = scaleFor(size)
		columnScale.Scale = scale
		playScale.Scale = scale
		list.setRoom(size.Y / scale - COLUMN_REST)
		column.Position = UDim2.new(0, math.min(SIDE * scale, size.X * 0.05), 0.5, 0)
		playHolder.Position = UDim2.new(0.74, 0, 1, -math.floor(size.Y * 0.075))
		if UserInputService.OnScreenKeyboardVisible then
			local box = UserInputService:GetFocusedTextBox()
			if box and box:IsDescendantOf(column) then
				local bottom = box.AbsolutePosition.Y + box.AbsoluteSize.Y * 1.6
				local over = bottom - UserInputService.OnScreenKeyboardPosition.Y
				if over > 0 then
					column.Position -= UDim2.fromOffset(0, over)
				end
			end
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layOut)
	UserInputService:GetPropertyChangedSignal("OnScreenKeyboardVisible"):Connect(layOut)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	return {
		show = function()
			setView("Loading")
			gui.Enabled = true
			layOut()
			Stage.show()
		end,
		hide = function()
			gui.Enabled = false
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
				GuiService.SelectedObject = nil
			end
			Stage.hide()
		end,
		setAccount = function(now)
			account = now
			list.set(now)
			setView(if #now.characters == 0 then "Create" else "List")
		end,
		addSlot = function(now)
			account = now
			list.addSlot(now)
		end,
		setSlotPrice = list.setPrice,
		say = function(problem)
			if form.frame.Visible then
				form.say(problem)
			else
				HudEvents.toast:fire(problem)
			end
		end,
		isReady = Stage.isReady,
	}
end

return MainMenu
