--!strict
-- MovementController: sprinting, and the running, sprinting and sword idle
-- animations.
--
--   Sprint  hold Left Shift (or the Sprint key from Menu -> Controls) /
--           click the left stick (L3) / "Run" on touch
--
-- Sprinting multiplies your walk speed (the Speed stat, which Foraging
-- raises) by Config.SPRINT_SPEED_MULTIPLIER and widens the camera a little.
-- It eases in and out over Config.SPRINT_RAMP_TIME and only runs while
-- you're moving. Left Shift is hold-to-sprint; L3 and the touch button
-- switch it on until you stop moving (or press again).
--
-- It never overrides combat (see Movement/MoveSpeed): while you aim or
-- throw the sword you can't walk, so sprint waits and picks up again if
-- you're still holding Shift; a swing's slow applies on top of it. Jumping
-- and dodging still cancel swings and aiming exactly as before.
--
-- Sprinting costs stamina (the server's VitalsService drains it while you
-- move and publishes the Stamina attribute). This tells the server when a
-- sprint starts and stops. Run dry and the sprint ends (a switched-on one
-- too); it can't start again until stamina is back up to
-- Config.VITALS.SPRINT_RESTART_STAMINA, and trying flashes the stamina line.
--
-- Also re-applies MoveSpeed every frame, so the server's own WalkSpeed
-- writes (stat changes, respawns) can't undo a sprint or a combat lock.
--
-- Moving plays Joseph's running animation, which blends into his sprinting
-- one as a sprint speeds up, and standing still with the sword drawn holds
-- his sword idle pose (see Movement/Locomotion).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
script.Parent.Parent:WaitForChild("Movement"):WaitForChild("MoveSpeed")
local MoveSpeed = require(script.Parent.Parent.Movement.MoveSpeed)
script.Parent.Parent.Movement:WaitForChild("Locomotion")
local Locomotion = require(script.Parent.Parent.Movement.Locomotion)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
uiFolder:WaitForChild("HudEvents")
uiFolder:WaitForChild("Keybinds")
uiFolder:WaitForChild("Settings")
uiFolder:WaitForChild("Theme")
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Settings = require(script.Parent.Parent.UI.Settings)
local Theme = require(script.Parent.Parent.UI.Theme)

local MOVING = 0.1 -- MoveDirection length that counts as moving
local TOGGLE_STOP_GRACE = 0.25 -- seconds standing still before a switched-on sprint ends

local player = Players.LocalPlayer

local MovementController = {}

local holdAction: InputAction
local toggled = false -- switched on with L3 or the touch button
local toggleMoved = false -- you've moved since switching it on
local stillFor = 0
local ramp = 0 -- 0 walking .. 1 full sprint (before easing)
local widened = false -- the camera is wider than normal for a sprint
local exhausted = false -- ran out of stamina; waiting for it to refill a bit
local wanted = false -- last frame you were trying to sprint
local sprintSent = false -- what the server was last told
local sprintRemote: RemoteEvent

local function typing(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function stamina(): number
	local value = player:GetAttribute("Stamina")
	return if typeof(value) == "number" then value else Config.VITALS.MAX_STAMINA
end

local function updateExhausted()
	local value = stamina()
	if value <= 0 then
		exhausted = true
	elseif value >= Config.VITALS.SPRINT_RESTART_STAMINA then
		exhausted = false
	end
end

local function bind(action: InputAction, name: string, key: Enum.KeyCode): InputBinding
	local binding = Instance.new("InputBinding")
	binding.Name = name
	binding.KeyCode = key
	binding.Parent = action
	return binding
end

local function buildTouchButton(): TextButton
	local gui = Instance.new("ScreenGui")
	gui.Name = "SekaiSprintButton"
	gui.ResetOnSpawn = false

	local button = Instance.new("TextButton")
	button.Name = "Run"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(1, -150, 1, -240)
	button.Size = UDim2.fromOffset(62, 62)
	button.BackgroundColor3 = Theme.PANEL_BOTTOM
	button.BackgroundTransparency = 0.25
	button.Text = "Run"
	button.TextSize = 16
	button.FontFace = Theme.FONT_BOLD
	button.TextColor3 = Theme.TEXT
	button.AutoButtonColor = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.SILVER
	stroke.Transparency = 0.5
	stroke.Thickness = 1.5
	stroke.Parent = button

	-- Accent ring while sprinting.
	RunService.Heartbeat:Connect(function()
		local on = toggled or ramp > 0
		stroke.Color = if on then Theme.ACCENT else Theme.SILVER
		stroke.Transparency = if on then 0 else 0.5
	end)

	local function updateVisible()
		gui.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateVisible)
	updateVisible()

	gui.Parent = player:WaitForChild("PlayerGui")
	return button
end

local function buildInputs()
	local context = Instance.new("InputContext")
	context.Name = "SekaiMovement"
	context.Priority = 1000
	context.Sink = false -- don't block anything else on these keys

	-- Hold to sprint.
	local hold = Instance.new("InputAction")
	hold.Name = "SprintHold"
	hold.Type = Enum.InputActionType.Bool
	hold.Parent = context
	-- Players can move sprint off Shift (Menu -> Controls).
	local holdKeys = {
		bind(hold, "KeyboardBinding", Keybinds.key("Sprint", 1)),
		bind(hold, "SecondBinding", Keybinds.key("Sprint", 2)),
	}
	Keybinds.changed:connect(function()
		for slot, binding in holdKeys do
			binding.KeyCode = Keybinds.key("Sprint", slot)
		end
	end)

	-- Press to switch sprint on (or off).
	local toggle = Instance.new("InputAction")
	toggle.Name = "SprintToggle"
	toggle.Type = Enum.InputActionType.Bool
	toggle.Parent = context
	bind(toggle, "GamepadBinding", Enum.KeyCode.ButtonL3)
	local touch = Instance.new("InputBinding")
	touch.Name = "TouchBinding"
	touch.UIButton = buildTouchButton()
	touch.Parent = toggle

	toggle.Pressed:Connect(function()
		if typing() then
			return
		end
		if not toggled and exhausted then
			HudEvents.notEnough:fire("Stamina")
			return
		end
		toggled = not toggled
		toggleMoved = false
		stillFor = 0
	end)

	context.Parent = script
	holdAction = hold
end

local function updateCamera(amount: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	if amount > 0 then
		widened = true
		camera.FieldOfView = Settings.fieldOfView() + Config.SPRINT_FOV_BOOST * amount
	elseif widened then
		widened = false
		camera.FieldOfView = Settings.fieldOfView()
	end
end

local function onHeartbeat(dt: number)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local moving = humanoid ~= nil
		and humanoid.Health > 0
		and humanoid.MoveDirection.Magnitude > MOVING

	-- A switched-on sprint ends once you stop after moving.
	if toggled then
		if moving then
			toggleMoved = true
			stillFor = 0
		elseif toggleMoved then
			stillFor += dt
			if stillFor >= TOGGLE_STOP_GRACE then
				toggled = false
			end
		end
	end

	local held = holdAction:GetState() == true and not typing()
	local wants = (held or toggled) and moving and not MoveSpeed.isRooted()
	local wasExhausted = exhausted
	updateExhausted()
	if wants and exhausted and (not wanted or not wasExhausted) then
		-- Ran dry mid-sprint, or tried to sprint with too little stamina.
		toggled = false
		HudEvents.notEnough:fire("Stamina")
	end
	wanted = wants
	local sprinting = wants and not exhausted
	if sprinting ~= sprintSent then
		sprintSent = sprinting
		sprintRemote:FireServer(sprinting)
	end

	local step = dt / math.max(Config.SPRINT_RAMP_TIME, 0.01)
	ramp = math.clamp(ramp + (if sprinting then step else -step), 0, 1)
	local amount = (1 - math.cos(ramp * math.pi)) / 2 -- ease in and out

	-- Also applies every other multiplier and the current Speed stat.
	MoveSpeed.set("Sprint", 1 + (Config.SPRINT_SPEED_MULTIPLIER - 1) * amount)
	updateCamera(amount)
	Locomotion.update(dt, amount)
end

function MovementController.start()
	sprintRemote = Remotes.get("SprintState")
	buildInputs()
	-- The player's field of view (Menu -> Graphics).
	local function applyFov()
		local camera = Workspace.CurrentCamera
		if camera then
			camera.FieldOfView = Settings.fieldOfView()
		end
	end
	applyFov()
	Settings.changed:connect(function(key)
		if key == "fieldOfView" then
			applyFov()
		end
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
	player.CharacterAdded:Connect(function()
		toggled = false
		ramp = 0
	end)
end

return MovementController
