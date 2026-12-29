--!strict
-- This player as someone watching: they stand still, the HUD and every
-- control step aside, and the camera is the scene's until it's given back.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent.Parent:WaitForChild("UI")
for _, name in { "HudEvents", "Settings" } do
	uiFolder:WaitForChild(name)
end
local HudEvents = require(script.Parent.Parent.Parent.UI.HudEvents)
local Settings = require(script.Parent.Parent.Parent.UI.Settings)

export type Viewer = {
	-- Every frame: the scene's camera, and how much it has taken over from
	-- the player's own (0 to 1).
	look: (frame: CFrame, fov: number, share: number) -> (),
	release: () -> (),
}

local WINDOW = "Cutscene"
local CLOSE = 9 -- studs: a body this near the camera isn't drawn

local player = Players.LocalPlayer

local Viewer = {}

-- Nil if this player isn't standing within `reach` of `center`.
function Viewer.new(center: Vector3, reach: number): Viewer?
	local character = player.Character
	local found = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = Workspace.CurrentCamera
	if character == nil or found == nil or not found:IsA("BasePart") or camera == nil then
		return nil
	end
	local root: BasePart = found
	local offset = root.CFrame.Position - center
	if Vector3.new(offset.X, 0, offset.Z).Magnitude > reach or math.abs(offset.Y) > 40 then
		return nil
	end

	local savedFrame = camera.CFrame
	local savedType = camera.CameraType
	local wasAnchored = root.Anchored
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	camera.CameraType = Enum.CameraType.Scriptable
	HudEvents.openWindow = WINDOW
	HudEvents.windowChanged:fire(WINDOW)

	-- Everyone's body, to fade when a camera is in it.
	type Body = { root: BasePart, parts: { BasePart | Decal }, shown: boolean }
	local bodies: { Body } = {}
	for _, other in Players:GetPlayers() do
		local model = other.Character
		local middle = if model then model:FindFirstChild("HumanoidRootPart") else nil
		if model == nil or middle == nil or not middle:IsA("BasePart") then
			continue
		end
		local body: Body = { root = middle, parts = {}, shown = true }
		for _, piece in model:GetDescendants() do
			if piece:IsA("BasePart") or piece:IsA("Decal") then
				table.insert(body.parts, piece)
			end
		end
		table.insert(bodies, body)
	end
	local function fade(body: Body, shown: boolean)
		if shown and body.shown then
			return
		end
		body.shown = shown
		for _, piece in body.parts do
			(piece :: any).LocalTransparencyModifier = if shown then 0 else 1
		end
	end

	local released = false
	return {
		look = function(frame, fov, share)
			local current = Workspace.CurrentCamera
			if released or current == nil then
				return
			end
			-- The mouse stays free, even in camera lock.
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			local own = Settings.fieldOfView()
			current.CFrame = savedFrame:Lerp(frame, share)
			current.FieldOfView = own + (fov - own) * share
			for _, body in bodies do
				local distance = (body.root.CFrame.Position - current.CFrame.Position).Magnitude
				fade(body, distance > CLOSE or share < 0.5)
			end
		end,
		release = function()
			if released then
				return
			end
			released = true
			for _, body in bodies do
				fade(body, true)
			end
			local current = Workspace.CurrentCamera
			if current then
				current.CFrame = savedFrame
				current.FieldOfView = Settings.fieldOfView()
				current.CameraType = savedType
			end
			if not wasAnchored and root.Parent then
				root.Anchored = false
			end
			if HudEvents.openWindow == WINDOW then
				HudEvents.openWindow = nil
				HudEvents.windowChanged:fire(nil)
			end
		end,
	}
end

return Viewer
