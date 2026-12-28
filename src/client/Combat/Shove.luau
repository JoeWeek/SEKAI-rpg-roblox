--!strict
-- Shove: moves your own character somewhere against its will, sliding over
-- the ground (a hook's pull, a slam's push, a swinging blade). Only the
-- client that owns a character can move it smoothly, so the server says when
-- and each client does its own.

local Players = game:GetService("Players")

local MoveSpeed = require(script.Parent.Parent.Movement.MoveSpeed)

local Shove = {}

local shoves = 0

-- Slides you to above or below `goal` in `seconds`. You can't walk until
-- then; walls still stop you, and you can still fall.
function Shove.to(goal: Vector3, seconds: number)
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local attachment = root:FindFirstChild("RootAttachment")
	if attachment == nil or not attachment:IsA("Attachment") then
		return
	end
	local offset = goal - root.Position
	local pull = Instance.new("LinearVelocity")
	pull.Attachment0 = attachment
	pull.RelativeTo = Enum.ActuatorRelativeTo.World
	pull.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	pull.MaxAxesForce = Vector3.new(1e5, 0, 1e5)
	pull.VectorVelocity = Vector3.new(offset.X, 0, offset.Z) / seconds
	pull.Parent = root
	shoves += 1
	local mine = shoves
	MoveSpeed.set("Hauled", 0)
	task.delay(seconds, function()
		pull:Destroy()
		if shoves == mine then
			MoveSpeed.set("Hauled", nil)
		end
	end)
end

return Shove
