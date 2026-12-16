--!strict
-- CameraController: camera lock on Left Alt (or the key the player picked
-- in Menu -> Controls), and an upward chevron (^) in place of its crosshair
-- cursor.
--
-- Camera lock is Roblox's own Shift Lock (the camera sits over your
-- shoulder and your character turns with it). Left Shift is sprint now, so
-- we move the default player scripts' MouseLockSwitchAction from Shift to
-- Left Alt. Players still turn on Shift Lock Switch in Roblox's settings
-- menu (it's on by default), as before.
--
-- While camera lock is on (or Roblox's camera-toggle mode), Roblox swaps
-- the mouse cursor for a crosshair. We hide the cursor then and draw a thin
-- white ^ with a soft shadow at the mouse instead, built from Path2D lines
-- so there's no image to upload.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Keybinds")
local Keybinds = require(script.Parent.Parent.UI.Keybinds)

local FIND_TIMEOUT = 15 -- seconds to wait for Roblox's player scripts

-- The crosshairs Roblox's camera scripts put on the mouse.
local CROSSHAIRS = {
	["rbxasset://textures/MouseLockedCursor.png"] = true, -- camera lock
	["rbxasset://textures/Cursors/CrossMouseIcon.png"] = true, -- camera-toggle mode
}

-- The chevron, centred on the mouse: each arm runs 45 degrees down from
-- the tip, ARM_SPAN to the side.
local ARM_SPAN = 13
local LINE = 2.25 -- white line thickness
local WHITE = Color3.new(1, 1, 1)
local SHADOW = Color3.new(0, 0, 0)
-- Shadow layers under the line, faintest first: extra thickness,
-- transparency. Stacked, they fade out like a soft drop shadow.
local SHADOW_LAYERS: { { extra: number, transparency: number } } = {
	{ extra = 6.5, transparency = 0.9 },
	{ extra = 4.5, transparency = 0.75 },
	{ extra = 2, transparency = 0.5 },
}

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local CameraController = {}

local mouseLockModule: Instance? = nil -- the PlayerModule's MouseLockController
local cursorGui: ScreenGui
local cursor: Frame
local showing = false

-- Waits for `root`.a.b.c..., giving up after FIND_TIMEOUT.
local function waitForPath(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, name in path do
		if current == nil then
			return nil
		end
		current = current:WaitForChild(name, FIND_TIMEOUT)
	end
	return current
end

-- Roblox's default player scripts live in PlayerScripts or, newer, in
-- StarterPlayer on the client.
local function findPlayerModule(): Instance?
	local deadline = os.clock() + FIND_TIMEOUT
	repeat
		local playerScripts = player:FindFirstChild("PlayerScripts")
		local found = (if playerScripts then playerScripts:FindFirstChild("PlayerModule") else nil)
			or StarterPlayer:FindFirstChild("PlayerModule")
		if found then
			return found
		end
		task.wait(0.2)
	until os.clock() > deadline
	return nil
end

-- Moves camera lock from Shift to Left Alt (the player's CameraLock key),
-- and follows them when they change it.
local function rebindCameraLock(playerModule: Instance)
	local action =
		waitForPath(playerModule, { "InputContexts", "CameraContext", "MouseLockSwitchAction" })
	if action == nil then
		warn("[SEKAI] camera lock action not found; it stays on Shift")
		return
	end
	local keyBinding: InputBinding? = nil
	for _, binding in action:GetChildren() do
		if binding:IsA("InputBinding") then
			if binding.KeyCode == Enum.KeyCode.LeftShift then
				keyBinding = binding
			elseif binding.KeyCode == Enum.KeyCode.RightShift then
				binding.KeyCode = Enum.KeyCode.None
			end
		end
	end
	local found = keyBinding
	if found == nil then
		return
	end
	found.KeyCode = Keybinds.get("CameraLock")
	Keybinds.changed:connect(function()
		found.KeyCode = Keybinds.get("CameraLock")
	end)
end

-- One stroke of the chevron. `extra` thickens it and lengthens the arms to
-- match, for the shadow layers.
local function chevronLine(
	color: Color3,
	thickness: number,
	extra: number,
	transparency: number,
	z: number
)
	-- Lines end square, so a shadow layer's arms run extra/2 further along
	-- their 45 degree slope to wrap around the white line's ends.
	local reach = ARM_SPAN + extra / 2 / math.sqrt(2)
	local half = ARM_SPAN / 2 -- the tip sits this far above the mouse
	local function point(x: number, y: number): Path2DControlPoint
		return Path2DControlPoint.new(UDim2.fromOffset(x, y))
	end
	local line = Instance.new("Path2D")
	line.Color3 = color
	line.Thickness = thickness + extra
	line.ZIndex = z
	line:SetControlPoints({
		point(-reach, -half + reach),
		point(0, -half),
		point(reach, -half + reach),
	})
	if transparency > 0 then
		local fade = Instance.new("UIGradient")
		fade.Color = ColorSequence.new(color)
		fade.Transparency = NumberSequence.new(transparency)
		fade.Parent = line
	end
	line.Parent = cursor
end

local function buildCursor()
	cursorGui = Instance.new("ScreenGui")
	cursorGui.Name = "SekaiCursor"
	cursorGui.ResetOnSpawn = false
	cursorGui.IgnoreGuiInset = true -- same space as GetMouseLocation()
	cursorGui.DisplayOrder = 100
	cursorGui.Enabled = false

	cursor = Instance.new("Frame")
	cursor.Name = "Chevron"
	cursor.BackgroundTransparency = 1
	cursor.Size = UDim2.fromOffset(0, 0)
	cursor.Parent = cursorGui

	for index, layer in SHADOW_LAYERS do
		chevronLine(SHADOW, LINE, layer.extra, layer.transparency, index)
	end
	chevronLine(WHITE, LINE, 0, 0, #SHADOW_LAYERS + 1)

	cursorGui.Parent = player:WaitForChild("PlayerGui")
end

local function isCrosshair(icon: string): boolean
	if CROSSHAIRS[icon] then
		return true
	end
	-- A custom camera-lock cursor set on the MouseLockController.
	local custom = if mouseLockModule then mouseLockModule:FindFirstChild("CursorImage") else nil
	return icon ~= "" and custom ~= nil and custom:IsA("StringValue") and custom.Value == icon
end

local function refresh()
	local show = isCrosshair(mouse.Icon) and not GuiService.MenuIsOpen
	if show == showing then
		return
	end
	showing = show
	cursorGui.Enabled = show
	UserInputService.MouseIconEnabled = not show
end

function CameraController.start()
	buildCursor()
	mouse:GetPropertyChangedSignal("Icon"):Connect(refresh)
	GuiService.MenuOpened:Connect(refresh)
	GuiService.MenuClosed:Connect(refresh)
	RunService.RenderStepped:Connect(function()
		if showing then
			local at = UserInputService:GetMouseLocation()
			cursor.Position = UDim2.fromOffset(at.X, at.Y)
		end
	end)

	local playerModule = findPlayerModule()
	if playerModule == nil then
		warn("[SEKAI] Roblox player scripts not found; camera lock stays on Shift")
		return
	end
	mouseLockModule = waitForPath(playerModule, { "CameraModule", "MouseLockController" })
	rebindCameraLock(playerModule)
	refresh()
end

return CameraController
