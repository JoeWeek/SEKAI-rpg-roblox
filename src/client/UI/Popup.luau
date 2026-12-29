--!strict
-- Popup: a window that something in the world opens (the furnace, the quest
-- board), in the same look as the menu windows: a "◆ TITLE ◆" plate over a
-- framed body, and a close button.
--
--   local popup = Popup.new("Furnace", Vector2.new(620, 430), "Furnace")
--   -- build into popup.body (a Content frame inside the framed box)
--   popup.open(anchorPart)   shows it; it closes by itself if you walk
--                            more than `reach` studs from anchorPart, die,
--                            or press the close key (G / Backspace)
--   popup.openWhenClear(part)  the same, once whatever has the screen now is
--                            gone (the talk that led here is still closing)
--   popup.close()
--   popup.onClosed = function() ... end
--
-- On a phone it's never taller than PHONE_HEIGHT, so give what's in it sizes
-- that also fit in that.
--
-- While a popup is open it is HudEvents.openWindow, so the HUD hides,
-- prompts hide, the menus stay shut and clicks don't swing the sword. The
-- world isn't blurred, so you still see the furnace work.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Device = require(script.Parent.Device)
local HudEvents = require(script.Parent.HudEvents)
local Keybinds = require(script.Parent.Keybinds)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)
local WindowParts = require(script.Parent.Windows.WindowParts)

export type Popup = {
	gui: ScreenGui,
	root: Frame,
	body: Frame,
	reach: number,
	onClosed: (() -> ())?,
	open: (anchor: BasePart?) -> (),
	openWhenClear: (anchor: BasePart?) -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

local player = Players.LocalPlayer

local Popup = {}

local PHONE_HEIGHT = WindowParts.PHONE_SIZE.Y

local TITLE_HEIGHT = WindowParts.HEADER_HEIGHT
local GAP = if Device.PHONE then 8 else 10
local MARGIN = if Device.PHONE then 12 else 60
local CLEAR_WAIT = 3 -- seconds openWhenClear waits before giving up
-- holdButton: seconds before it starts repeating, and between repeats.
local HOLD_DELAY = 0.4
local HOLD_EVERY = 0.06

function Popup.new(name: string, size: Vector2, title: string): Popup
	if Device.PHONE then
		size = Vector2.new(size.X, math.min(size.Y, PHONE_HEIGHT))
	end
	local gui = Widgets.make("ScreenGui", {
		Name = `Sekai{name}`,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 11,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	local root = Widgets.make("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local fit = Widgets.make("UIScale", { Name = "Fit", Parent = root })

	WindowParts.titlePlate(root, title)
	local box, body = Widgets.panel(root, "Body")
	box.Position = UDim2.fromOffset(0, TITLE_HEIGHT + GAP)
	box.Size = UDim2.new(1, 0, 1, -(TITLE_HEIGHT + GAP))

	local popup: Popup
	local anchor: BasePart? = nil
	local watch: RBXScriptConnection? = nil
	local shown = false

	local function close()
		if not shown then
			return
		end
		shown = false
		gui.Enabled = false
		anchor = nil
		if watch then
			watch:Disconnect()
			watch = nil
		end
		ContextActionService:UnbindAction(`SekaiClose{name}`)
		if HudEvents.openWindow == name then
			HudEvents.openWindow = nil
			HudEvents.windowChanged:fire(nil)
		end
		UiSounds.play("Close")
		local onClosed = popup.onClosed
		if onClosed then
			onClosed()
		end
	end

	local closeButton = WindowParts.closeButton(root, "Interact", close)
	closeButton.AnchorPoint = Vector2.new(1, 0.5)
	closeButton.Position = UDim2.new(1, 0, 0, TITLE_HEIGHT / 2)

	local function rescale()
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local viewport = camera.ViewportSize
		fit.Scale = math.clamp(
			math.min(viewport.X / (size.X + MARGIN), viewport.Y / (size.Y + MARGIN)),
			0.4,
			1
		)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	local function open(at: BasePart?)
		if HudEvents.openWindow ~= nil and HudEvents.openWindow ~= name then
			return -- something else has the screen
		end
		anchor = at
		if not shown then
			shown = true
			rescale()
			local target = fit.Scale
			fit.Scale = target * 0.95
			TweenService:Create(fit, Theme.SMOOTH, { Scale = target }):Play()
			gui.Enabled = true
			UiSounds.play("OpenMenu")
			HudEvents.openWindow = name
			HudEvents.windowChanged:fire(name)
			ContextActionService:BindActionAtPriority(
				`SekaiClose{name}`,
				function(_, state)
					if state == Enum.UserInputState.Begin then
						close()
					end
					return Enum.ContextActionResult.Sink
				end,
				false,
				Enum.ContextActionPriority.High.Value + 1,
				Enum.KeyCode.Backspace,
				Enum.KeyCode.ButtonB,
				table.unpack(Keybinds.inputs("Interact"))
			)
		end
		if watch == nil then
			watch = RunService.Heartbeat:Connect(function()
				local character = player.Character
				local humanoid = if character
					then character:FindFirstChildOfClass("Humanoid")
					else nil
				local rootPart = if character
					then character:FindFirstChild("HumanoidRootPart")
					else nil
				if humanoid == nil or humanoid.Health <= 0 or rootPart == nil then
					close()
					return
				end
				local where = anchor
				if
					where
					and rootPart:IsA("BasePart")
					and (rootPart.Position - where.Position).Magnitude > popup.reach
				then
					close()
				end
			end)
		end
	end

	local waiting = 0
	local function openWhenClear(at: BasePart?)
		waiting += 1
		if HudEvents.openWindow == nil or HudEvents.openWindow == name then
			open(at)
			return
		end
		local ticket = waiting
		local stopWaiting: () -> ()
		stopWaiting = HudEvents.windowChanged:connect(function(window)
			if window == nil then
				stopWaiting()
				-- Deferred, so everyone else hears that the last window
				-- closed before they hear that this one opened.
				task.defer(function()
					if ticket == waiting then
						open(at)
					end
				end)
			end
		end)
		task.delay(CLEAR_WAIT, stopWaiting)
	end

	popup = {
		gui = gui,
		root = root,
		body = body,
		reach = Config.INTERACT.DISTANCE + 8,
		onClosed = nil,
		open = open,
		openWhenClear = openWhenClear,
		close = close,
		isOpen = function()
			return shown
		end,
	}
	gui.Parent = player:WaitForChild("PlayerGui")
	return popup
end

-- A plain button in the window style. `accent` fills it with the accent
-- colour (the main action).
function Popup.button(parent: Instance, text: string, accent: boolean?): TextButton
	local button = Widgets.make("TextButton", {
		Name = text,
		Size = UDim2.fromOffset(120, 40),
		BackgroundColor3 = if accent then Theme.ACCENT else Theme.ROW,
		AutoButtonColor = false,
		Text = text:upper(),
		TextSize = 15,
		FontFace = Theme.FONT_TITLE,
		TextColor3 = Theme.TITLE,
		Parent = parent,
	})
	Widgets.corner(button, 5)
	local stroke = Widgets.stroke(button, Theme.SILVER, 1, if accent then 0.35 else 0.6)
	local idle = stroke.Transparency
	button.MouseEnter:Connect(function()
		stroke.Transparency = 0.05
		UiSounds.play("Hover")
	end)
	button.MouseLeave:Connect(function()
		stroke.Transparency = idle
	end)
	button.Activated:Connect(function()
		Widgets.pop(button)
	end)
	return button
end

-- A plain button for - and +: `onStep` runs on a press, and again and again
-- while it's held down, every `every` seconds.
function Popup.holdButton(
	parent: Instance,
	text: string,
	onStep: () -> (),
	every: number?
): TextButton
	local button = Popup.button(parent, text)
	button.TextSize = 24
	button.FontFace = Theme.FONT_HEAVY
	local held = 0 -- goes up on every press and release
	local repeated = false
	button.Activated:Connect(function()
		if not repeated then
			onStep()
		end
	end)
	button.MouseButton1Down:Connect(function()
		held += 1
		repeated = false
		local press = held
		task.delay(HOLD_DELAY, function()
			while held == press and button:IsDescendantOf(game) do
				repeated = true
				onStep()
				task.wait(every or HOLD_EVERY)
			end
		end)
	end)
	local function release()
		held += 1
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
	return button
end

return Popup
