--!strict
-- PromptController: draws ProximityPrompts whose Style is Custom (talking
-- to NPCs, the furnace) in SEKAI's look: a small dark plate with a silver
-- edge, the key in a keycap, and what it does. A hold prompt fills a ruby
-- line under it as you hold. On a phone, tap the plate.
--
-- Prompts with the Default style keep Roblox's look.
--
-- It also gives every interact prompt (tagged Config.INTERACT.TAG by the
-- server) the player's own Interact key from Menu -> Controls. A prompt can
-- only have one keyboard key, so the second one (or a mouse button) presses
-- the prompt from here.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Theme", "Widgets", "HudEvents", "Keybinds" } do
	uiFolder:WaitForChild(name)
end
local Config = require(ReplicatedStorage.Shared.Config)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)

local make = Widgets.make

local player = Players.LocalPlayer

local PromptController = {}

local GAMEPAD_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.DPadRight] = "→",
	[Enum.KeyCode.DPadLeft] = "←",
	[Enum.KeyCode.DPadUp] = "↑",
	[Enum.KeyCode.DPadDown] = "↓",
}

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string?
	if inputType == Enum.ProximityPromptInputType.Touch then
		return nil
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD_NAMES[prompt.GamepadKeyCode] or prompt.GamepadKeyCode.Name
	end
	if prompt:HasTag(Config.INTERACT.TAG) then
		return Keybinds.textFor("Interact")
	end
	return Keybinds.text(prompt.KeyboardKeyCode)
end

local ACTION = "SekaiInteract"
-- What a prompt's own key is when Interact is on a mouse button or empty: a
-- key no keyboard has, since a prompt can't do without one.
local NO_KEY = Enum.KeyCode.F15

local shown: { ProximityPrompt } = {} -- interact prompts on screen, newest last
local pressed: ProximityPrompt? = nil -- held down from here

-- The one Interact key the prompts listen for themselves.
local function promptKey(): Enum.KeyCode
	for slot = 1, Keybinds.SLOTS do
		local key = Keybinds.key("Interact", slot)
		if key ~= Keybinds.NONE and not Keybinds.isMouse(key) then
			return key
		end
	end
	return NO_KEY
end

local function releasePressed()
	local prompt = pressed
	pressed = nil
	if prompt then
		prompt:InputHoldEnd()
	end
end

-- Binds the other Interact keys while there's a prompt to press.
local function bindOthers()
	ContextActionService:UnbindAction(ACTION)
	if #shown == 0 then
		releasePressed()
		return
	end
	local own = promptKey()
	local others = {}
	for _, key in Keybinds.inputs("Interact") do
		if key ~= own then
			table.insert(others, key)
		end
	end
	if #others == 0 then
		return
	end
	ContextActionService:BindActionAtPriority(
		ACTION,
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				local prompt = shown[#shown]
				if prompt and ProximityPromptService.Enabled then
					releasePressed()
					pressed = prompt
					prompt:InputHoldBegin()
				end
			elseif state ~= Enum.UserInputState.Change then
				releasePressed()
			end
			return Keybinds.sink(input)
		end,
		false,
		Enum.ContextActionPriority.High.Value - 1,
		table.unpack(others)
	)
end

-- The player's Interact key on one tagged prompt (a client-side change: the
-- server's copy keeps the default, and only this player's input uses it).
local function applyInteractKey(instance: Instance)
	if instance:IsA("ProximityPrompt") then
		instance.KeyboardKeyCode = promptKey()
	end
end

local function build(
	prompt: ProximityPrompt,
	inputType: Enum.ProximityPromptInputType,
	gui: Folder
): () -> ()
	local billboard = make("BillboardGui", {
		Name = "Prompt",
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(240, 60),
		-- Above the part, unless the prompt says where (Offset attribute,
		-- in screen-facing studs: NPCs put it beside them).
		StudsOffset = if typeof(prompt:GetAttribute("Offset")) == "Vector3"
			then prompt:GetAttribute("Offset") :: Vector3
			else Vector3.new(0, 2.2, 0),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		Parent = gui,
	})
	billboard.Adornee = prompt.Parent :: Instance
	-- The plate, and the hold line under it, in one holder that sizes to
	-- the plate.
	local holder = make("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 1,
		Parent = billboard,
	})
	local scale = make("UIScale", { Scale = 0.6, Parent = holder })
	local plate = make("TextButton", {
		Name = "Plate",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = Color3.fromHex("#100d0b"),
		BackgroundTransparency = 0.08,
		AutoButtonColor = false,
		Text = "",
		Parent = holder,
	})
	Widgets.corner(plate, 5)
	local edge = Widgets.stroke(plate, Theme.SILVER, 1, 0.35)
	Widgets.padding(plate, 12, 0)
	Widgets.list(plate, Enum.FillDirection.Horizontal, 10, nil, Enum.VerticalAlignment.Center)

	local key = keyText(prompt, inputType)
	if key then
		local cap = Widgets.keycap(plate, key)
		cap.Size = UDim2.fromOffset(20, 22)
		cap.TextSize = 14
		cap.LayoutOrder = 1
	end
	local words = make("Frame", {
		Name = "Words",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = plate,
	})
	Widgets.list(words, Enum.FillDirection.Vertical, 0, nil, Enum.VerticalAlignment.Center)
	local object = Widgets.label(words, prompt.ObjectText:upper(), 11, Theme.MUTED, Theme.FONT_BOLD)
	object.AutomaticSize = Enum.AutomaticSize.X
	object.Size = UDim2.fromOffset(0, 13)
	object.Visible = prompt.ObjectText ~= ""
	object.LayoutOrder = 1
	local action = Widgets.label(words, prompt.ActionText, 16, Theme.TEXT, Theme.FONT_BOLD)
	action.AutomaticSize = Enum.AutomaticSize.X
	action.Size = UDim2.fromOffset(0, 19)
	action.LayoutOrder = 2

	-- The hold line along the bottom edge.
	local track = make("Frame", {
		Name = "Hold",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -1),
		Size = UDim2.new(1, -10, 0, 2),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = prompt.HoldDuration > 0,
		ZIndex = 3,
		Parent = holder,
	})
	local fill = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.ACCENT,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = track,
	})

	local connections: { RBXScriptConnection } = {}
	local holdTween: Tween? = nil

	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			if holdTween then
				holdTween:Cancel()
			end
			fill.Size = UDim2.fromScale(0, 1)
			holdTween = TweenService:Create(
				fill,
				TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
				{ Size = UDim2.fromScale(1, 1) }
			)
			local tween = holdTween :: Tween
			tween:Play()
			TweenService:Create(edge, Theme.FAST, { Color = Theme.ACCENT, Transparency = 0 }):Play()
		end)
	)
	table.insert(
		connections,
		prompt.PromptButtonHoldEnded:Connect(function()
			if holdTween then
				holdTween:Cancel()
			end
			TweenService:Create(fill, Theme.FAST, { Size = UDim2.fromScale(0, 1) }):Play()
			TweenService:Create(edge, Theme.FAST, { Color = Theme.SILVER, Transparency = 0.35 })
				:Play()
		end)
	)
	table.insert(
		connections,
		prompt.Triggered:Connect(function()
			Widgets.pop(plate)
		end)
	)
	-- Phones: hold (or tap) the plate itself.
	if inputType == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt then
		table.insert(
			connections,
			plate.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			connections,
			plate.InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldEnd()
				end
			end)
		)
	end

	TweenService:Create(scale, Theme.POP, { Scale = 1 }):Play()

	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		if holdTween then
			holdTween:Cancel()
		end
		billboard:Destroy()
	end
end

function PromptController.start()
	for _, prompt in CollectionService:GetTagged(Config.INTERACT.TAG) do
		applyInteractKey(prompt)
	end
	CollectionService:GetInstanceAddedSignal(Config.INTERACT.TAG):Connect(applyInteractKey)
	Keybinds.changed:connect(function()
		for _, prompt in CollectionService:GetTagged(Config.INTERACT.TAG) do
			applyInteractKey(prompt)
		end
		bindOthers()
	end)

	-- A plain Folder: a BillboardGui inside a ScreenGui is never drawn.
	local gui = make("Folder", {
		Name = "SekaiPrompts",
		Parent = player:WaitForChild("PlayerGui"),
	})

	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt:HasTag(Config.INTERACT.TAG) then
			table.insert(shown, prompt)
			bindOthers()
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		local index = table.find(shown, prompt)
		if index then
			table.remove(shown, index)
			if pressed == prompt then
				releasePressed()
			end
			bindOthers()
		end
	end)

	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		local cleanup = build(prompt, inputType, gui)
		local hidden: RBXScriptConnection? = nil
		hidden = prompt.PromptHidden:Connect(function()
			if hidden then
				hidden:Disconnect()
			end
			cleanup()
		end)
	end)

	-- No prompts while a window or a talk is open.
	HudEvents.windowChanged:connect(function(name)
		ProximityPromptService.Enabled = name == nil
	end)
end

return PromptController
