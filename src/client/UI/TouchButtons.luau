--!strict
-- TouchButtons: the round buttons around Roblox's jump button on phones and
-- tablets: attack, the skills, dodge and run. Whoever owns an action adds its
-- button and says what it does (CombatController, MovementController).
--
--   local slam = TouchButtons.add("Slam", {
--       press = function() ... end,
--       release = function() ... end,   -- optional: the finger lets go
--   })
--   slam.set(ready, share, note)   greyed out unless ready; `share` (0..1) of
--                                  it is dark (a cooldown running out), and
--                                  `note` stands where its name does
--   slam.light(true)               a ruby ring: it's on, or fully charged
--
-- Sliding the thumb that holds one turns the camera, as anywhere else on the
-- screen: that's how you aim a throw, or look round while you swing.
--
-- They show while you play by touch and no window is open, and Roblox's
-- thumbstick and jump button go with them.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Device = require(script.Parent.Device)
local HudEvents = require(script.Parent.HudEvents)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

export type ButtonName = "Attack" | "Throw" | "Slam" | "Ult" | "Dodge" | "Run"

export type Button = {
	set: (ready: boolean, share: number, note: string?) -> (),
	light: (on: boolean) -> (),
}

export type Actions = { press: () -> (), release: (() -> ())? }

-- Where each one sits from the middle of the jump button, and how big it is,
-- on a phone. An arc round the thumb: attack beside jump, the rest above.
local SPOTS: { [string]: { at: Vector2, size: number } } = {
	Attack = { at = Vector2.new(-88, -7), size = 76 },
	Dodge = { at = Vector2.new(-2, -77), size = 54 },
	Slam = { at = Vector2.new(-68, -87), size = 54 },
	Ult = { at = Vector2.new(-134, -73), size = 54 },
	Throw = { at = Vector2.new(-166, -11), size = 54 },
	Run = { at = Vector2.new(-2, -145), size = 46 },
}
-- The middle of Roblox's jump button from the screen's bottom right corner.
-- On a tablet it's bigger and further in, so ours grow with it.
local JUMP = if Device.PHONE then Vector2.new(-60, -55) else Vector2.new(-110, -150)
local SCALE = if Device.PHONE then 1 else 1.45

local TITLE_SIZE = 14
local NOTE_SIZE = 18
local SHADE = 0.35 -- how see-through the dark part of a cooldown is

local SLIDE_START = 8 -- pixels a thumb moves before it turns the camera
local TURN = Vector2.new(1, 0.66) * math.rad(1) -- a pixel, as Roblox's own camera
local MAX_PITCH = math.rad(80)

local player = Players.LocalPlayer

local TouchButtons = {}

-- How much of the screen's right side they take up, for the HUD to keep off.
TouchButtons.WIDTH = -JUMP.X + (-SPOTS.Throw.at.X + SPOTS.Throw.size / 2) * SCALE

local gui: ScreenGui? = nil
local releases: { () -> () } = {} -- lets go of every button
local slid = Vector2.zero -- pixels, since the last frame

-- Just before Roblox's camera, which goes on from the way it looks now.
local function turnCamera()
	local by = slid * TURN
	slid = Vector2.zero
	local camera = Workspace.CurrentCamera
	if by == Vector2.zero or camera == nil or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local pitch, yaw = camera.CFrame:ToOrientation()
	pitch = math.clamp(pitch - by.Y, -MAX_PITCH, MAX_PITCH)
	camera.CFrame = CFrame.new(camera.CFrame.Position)
		* CFrame.fromOrientation(pitch, yaw - by.X, 0)
end

local function refresh()
	local open = HudEvents.openWindow == nil
	GuiService.TouchControlsEnabled = open
	if gui then
		gui.Enabled = open and Device.byTouch() and player:GetAttribute("DataLoaded") == true
		if not gui.Enabled then
			for _, release in releases do
				release()
			end
		end
	end
end

local function screen(): ScreenGui
	local existing = gui
	if existing then
		return existing
	end
	local made: ScreenGui = Widgets.make("ScreenGui", {
		Name = "SekaiTouchButtons",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	gui = made
	HudEvents.windowChanged:connect(refresh)
	Device.changed:connect(refresh)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(refresh)
	RunService:BindToRenderStep("SekaiTouchTurn", Enum.RenderPriority.Camera.Value - 1, turnCamera)
	made.Parent = player:WaitForChild("PlayerGui")
	refresh()
	return made
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

function TouchButtons.add(name: ButtonName, actions: Actions): Button
	local spot = SPOTS[name]
	local at = JUMP + spot.at * SCALE
	local button = Widgets.make("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, at.X, 1, at.Y),
		Size = UDim2.fromOffset(spot.size * SCALE, spot.size * SCALE),
		BackgroundColor3 = Theme.PANEL_BOTTOM,
		BackgroundTransparency = 0.25,
		AutoButtonColor = false,
		Text = "",
		Parent = screen(),
	})
	button:SetAttribute("SilentClick", true)
	Widgets.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = button })
	local edge = Widgets.stroke(button, Theme.SILVER, 1.5, 0.5)

	-- The dark part of a cooldown, from the top down. Its clear part is a
	-- gradient's, so it follows the round edge.
	local shade = Widgets.make("Frame", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		Visible = false,
		Parent = button,
	})
	Widgets.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = shade })
	local cut: UIGradient = Widgets.make("UIGradient", { Rotation = 90, Parent = shade })

	local label = Widgets.label(button, name, TITLE_SIZE * SCALE, Theme.TEXT, Theme.FONT_BOLD)
	label.Size = UDim2.fromScale(1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.6
	label.ZIndex = 2

	local held: InputObject? = nil
	local last = Vector2.zero -- where the thumb was
	local sliding = false
	local function letGo()
		if held then
			held = nil
			button.BackgroundColor3 = Theme.PANEL_BOTTOM
			if actions.release then
				actions.release()
			end
		end
	end
	table.insert(releases, letGo)
	button.InputBegan:Connect(function(input: InputObject)
		if held == nil and isPress(input) then
			held = input
			last = Vector2.new(input.Position.X, input.Position.Y)
			sliding = false
			button.BackgroundColor3 = Theme.SLOT_HOVER
			Widgets.pop(button)
			actions.press()
		end
	end)
	-- (Not the button's own events: a thumb that slides off is still down.)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input ~= held then
			return
		end
		local at = Vector2.new(input.Position.X, input.Position.Y)
		if sliding or (at - last).Magnitude >= SLIDE_START then
			if sliding then
				slid += at - last
			end
			sliding = true
			last = at
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == held then
			letGo()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(letGo)

	local shown = -1
	return {
		set = function(ready, share, note)
			label.Text = note or name
			label.TextSize = (if note then NOTE_SIZE else TITLE_SIZE) * SCALE
			label.TextColor3 = if ready then Theme.TEXT else Theme.DIM
			share = math.clamp(math.floor(share * 100) / 100, 0, 1)
			if share ~= shown then
				shown = share
				shade.Visible = share > 0
				cut.Transparency = if share >= 1
					then NumberSequence.new(SHADE)
					elseif share <= 0 then NumberSequence.new(1)
					else NumberSequence.new({
						NumberSequenceKeypoint.new(0, SHADE),
						NumberSequenceKeypoint.new(math.max(share - 0.001, 0.0005), SHADE),
						NumberSequenceKeypoint.new(share, 1),
						NumberSequenceKeypoint.new(1, 1),
					})
			end
		end,
		light = function(on)
			edge.Color = if on then Theme.ACCENT else Theme.SILVER
			edge.Transparency = if on then 0 else 0.5
			edge.Thickness = if on then 2.5 else 1.5
		end,
	}
end

return TouchButtons
