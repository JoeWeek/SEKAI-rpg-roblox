--!strict
-- DialogueBox: the talking box along the bottom of the screen, in the HUD's
-- style. A name plate (name and job) sits on its top edge, the line types
-- itself out, and the Next button (or answer buttons) sits bottom right.
--
-- Drawing only: DialogueController decides what to show and when.
--
--   local box = DialogueBox.new()
--   box.show(name, title)          slides the box in
--   box.say(text)                  starts typing a line
--   box.isTyping() / box.finish()  skip to the whole line
--   box.choices({ "Yes", "No" })   answer buttons (empty list = Next)
--   box.hide()                     slides it away
--   box.next:connect(fn)           Next pressed
--   box.chose:connect(fn(index))   an answer button pressed

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage.Shared.Signal)
local Device = require(script.Parent.Device)
local Hotbar = require(script.Parent.Hotbar)
local Keybinds = require(script.Parent.Keybinds)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

local make = Widgets.make

-- Letters per second while a line types out.
local TYPE_SPEED = 45
local BUTTON_HEIGHT = if Device.TOUCH then 48 else 38
local BOX_WIDTH = 780
local BOX_HEIGHT = 130 + BUTTON_HEIGHT
local BOTTOM_GAP = if Device.PHONE then 8 else 34
local SLIDE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type DialogueBox = {
	gui: ScreenGui,
	show: (name: string, title: string) -> (),
	say: (text: string) -> (),
	isTyping: () -> boolean,
	finish: () -> (),
	choices: (options: { string }) -> (),
	hide: () -> (),
	next: Signal.Signal<()>,
	chose: Signal.Signal<number>,
}

local DialogueBox = {}

-- `action`: the key that presses it too, or a gamepad button's name.
local function button(
	parent: Instance,
	text: string,
	action: Keybinds.Action?,
	order: number,
	gamepad: string?
): TextButton
	local b = make("TextButton", {
		Name = "Button",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, BUTTON_HEIGHT),
		BackgroundColor3 = Theme.ROW,
		BackgroundTransparency = 0.1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		-- A visible Modal button frees the mouse from camera lock.
		Modal = true,
		ZIndex = 4,
		Parent = parent,
	})
	Widgets.corner(b, 5)
	local stroke = Widgets.stroke(b, Theme.SILVER, 1, 0.55)
	Widgets.padding(b, if Device.TOUCH then 22 else 14, 0)
	Widgets.list(b, Enum.FillDirection.Horizontal, 9, nil, Enum.VerticalAlignment.Center)
	if gamepad or action then
		local cap = Widgets.keycap(b, gamepad or "")
		if gamepad == nil and action then
			Keybinds.label(cap, action)
		end
		cap.LayoutOrder = 1
	end
	local label = Widgets.label(b, text, 16, Theme.TEXT, Theme.FONT_BOLD)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 20)
	label.LayoutOrder = 2
	label.ZIndex = 5
	b.MouseEnter:Connect(function()
		UiSounds.play("Hover")
		TweenService:Create(stroke, Theme.FAST, { Transparency = 0, Color = Theme.ACCENT }):Play()
		TweenService:Create(b, Theme.FAST, { BackgroundColor3 = Theme.SLOT_HOVER }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(stroke, Theme.FAST, { Transparency = 0.55, Color = Theme.SILVER })
			:Play()
		TweenService:Create(b, Theme.FAST, { BackgroundColor3 = Theme.ROW }):Play()
	end)
	return b
end

function DialogueBox.new(): DialogueBox
	local player = Players.LocalPlayer
	local nextSignal = Signal.new() :: Signal.Signal<()>
	local choseSignal = Signal.new() :: Signal.Signal<number>

	local gui = make("ScreenGui", {
		Name = "SekaiDialogue",
		ResetOnSpawn = false,
		DisplayOrder = 8,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	-- Bottom-anchored holder, scaled like the HUD.
	local holder = make("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP),
		Size = UDim2.fromOffset(BOX_WIDTH, BOX_HEIGHT),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(holder, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local fade = make("CanvasGroup", {
		Name = "Fade",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = holder,
	})

	local box, content = Widgets.panel(fade, "Box", true)
	box.Position = UDim2.fromOffset(0, 18)
	box.Size = UDim2.new(1, 0, 1, -18)
	Widgets.padding(content, 30, 0)

	-- Name plate on the top edge: name, a diamond, their job.
	local plate = make("Frame", {
		Name = "NamePlate",
		Position = UDim2.fromOffset(26, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		BackgroundColor3 = Color3.fromHex("#100d0b"),
		ZIndex = 6,
		Parent = fade,
	})
	Widgets.corner(plate, 4)
	Widgets.stroke(plate, Theme.SILVER, 1, 0.2)
	Widgets.padding(plate, 16, 0)
	Widgets.list(plate, Enum.FillDirection.Horizontal, 10, nil, Enum.VerticalAlignment.Center)
	local nameLabel = Widgets.label(plate, "", 19, Theme.TITLE, Theme.FONT_TITLE)
	nameLabel.AutomaticSize = Enum.AutomaticSize.X
	nameLabel.Size = UDim2.fromOffset(0, 24)
	nameLabel.LayoutOrder = 1
	nameLabel.ZIndex = 7
	local gem = Widgets.diamond(plate, 7, Theme.ACCENT)
	gem.LayoutOrder = 2
	gem.ZIndex = 7
	local titleLabel = Widgets.label(plate, "", 14, Theme.MUTED, Theme.FONT_BOLD)
	titleLabel.AutomaticSize = Enum.AutomaticSize.X
	titleLabel.Size = UDim2.fromOffset(0, 18)
	titleLabel.LayoutOrder = 3
	titleLabel.ZIndex = 7

	-- The line itself.
	local text = make("TextLabel", {
		Name = "Text",
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 1, -(46 + BUTTON_HEIGHT)),
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 20,
		LineHeight = 1.15,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Theme.TEXT,
		FontFace = Theme.FONT_BODY,
		MaxVisibleGraphemes = 0,
		ZIndex = 3,
		Parent = content,
	})

	-- Bottom-right row: Next, or the answers.
	local row = make("Frame", {
		Name = "Buttons",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -14),
		Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = content,
	})
	Widgets.list(
		row,
		Enum.FillDirection.Horizontal,
		10,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)

	local gamepadOnly = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled
	local nextButton = button(row, "Next", "Jump", 100, if gamepadOnly then "A" else nil)
	nextButton.Activated:Connect(function()
		nextSignal:fire()
	end)

	-- A ruby gem on Next glows once the line has finished typing.
	local arrow = Widgets.diamond(nextButton, 7, Theme.ACCENT)
	arrow.LayoutOrder = 3
	arrow.ZIndex = 5
	arrow.Visible = false

	local answerButtons: { TextButton } = {}
	local typing = false
	local typed = 0
	local shown = false
	local slideTween: Tween? = nil
	local typeConnection: RBXScriptConnection? = nil

	local function stopTyping()
		typing = false
		if typeConnection then
			typeConnection:Disconnect()
			typeConnection = nil
		end
	end

	local function finish()
		stopTyping()
		text.MaxVisibleGraphemes = -1
		arrow.Visible = #answerButtons == 0
	end

	local function say(line: string)
		stopTyping()
		text.Text = line
		text.MaxVisibleGraphemes = 0
		arrow.Visible = false
		typed = 0
		typing = true
		local total = utf8.len(line) or #line
		typeConnection = RunService.RenderStepped:Connect(function(dt: number)
			typed += dt * TYPE_SPEED
			local count = math.floor(typed)
			if count >= total then
				finish()
			else
				text.MaxVisibleGraphemes = count
			end
		end)
	end

	local function choices(options: { string })
		for _, old in answerButtons do
			old:Destroy()
		end
		table.clear(answerButtons)
		nextButton.Visible = #options == 0
		for index, option in options do
			local b = button(row, option, Hotbar.ACTIONS[index], index)
			b.Activated:Connect(function()
				choseSignal:fire(index)
			end)
			table.insert(answerButtons, b)
		end
		arrow.Visible = not typing and #options == 0
	end

	local function show(name: string, title: string)
		nameLabel.Text = name
		titleLabel.Text = title:upper()
		titleLabel.Visible = title ~= "" and title ~= name
		gem.Visible = titleLabel.Visible
		text.Text = ""
		gui.Enabled = true
		shown = true
		if slideTween then
			slideTween:Cancel()
		end
		holder.Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP + 30)
		fade.GroupTransparency = 1
		slideTween =
			TweenService:Create(holder, SLIDE, { Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP) })
		TweenService:Create(fade, SLIDE, { GroupTransparency = 0 }):Play()
		local tween = slideTween :: Tween
		tween:Play()
	end

	local function hide()
		stopTyping()
		shown = false
		if slideTween then
			slideTween:Cancel()
		end
		slideTween = TweenService:Create(
			holder,
			SLIDE,
			{ Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP + 30) }
		)
		local fadeTween = TweenService:Create(fade, SLIDE, { GroupTransparency = 1 })
		fadeTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and not shown then
				gui.Enabled = false
				choices({})
			end
		end)
		local tween = slideTween :: Tween
		tween:Play()
		fadeTween:Play()
	end

	-- Pulse the gem.
	RunService.RenderStepped:Connect(function()
		if arrow.Visible and gui.Enabled then
			arrow.BackgroundTransparency = 0.45 - math.sin(os.clock() * 5) * 0.45
		end
	end)

	gui.Parent = player:WaitForChild("PlayerGui")

	return {
		gui = gui,
		show = show,
		say = say,
		isTyping = function()
			return typing
		end,
		finish = finish,
		choices = choices,
		hide = hide,
		next = nextSignal,
		chose = choseSignal,
	}
end

return DialogueBox
