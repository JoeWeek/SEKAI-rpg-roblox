--!strict
-- Puts the camera behind your character, looking the way it faces: for when
-- the screen comes back after a trip.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local BACK = 14
local UP = Vector3.new(0, 6, 0)
local LOOK_UP = Vector3.new(0, 2, 0)

return function()
	local camera = Workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if camera and root and root:IsA("BasePart") then
		local from = root.Position - root.CFrame.LookVector * BACK + UP
		camera.CFrame = CFrame.lookAt(from, root.Position + LOOK_UP)
	end
end
