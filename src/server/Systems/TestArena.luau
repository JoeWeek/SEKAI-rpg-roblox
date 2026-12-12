--!strict
-- TestArena: puts practice enemies near the spawn point so combat can be
-- tried in any place. Turn off with Config.TEST_ARENA = false once real
-- regions and mob spawners exist.
--
-- Layout, in front of the first SpawnLocation (or the world origin):
--   two Training Dummies (passive, heal when left alone)
--   one Stone Brute (slams the ground: watch for the red circle and dodge)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MobService = require(script.Parent.MobService)

local TestArena = {}

local LAYOUT: { { mob: string, offset: Vector3 } } = {
	{ mob = "TrainingDummy", offset = Vector3.new(-8, 0, -22) },
	{ mob = "TrainingDummy", offset = Vector3.new(0, 0, -22) },
	{ mob = "StoneBrute", offset = Vector3.new(14, 0, -30) },
}

local function findGround(position: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result =
		Workspace:Raycast(position + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), params)
	return if result then result.Position else position
end

function TestArena.start()
	if not Config.TEST_ARENA then
		return
	end
	local folder = MobService.folder
	if folder == nil or #folder:GetChildren() > 0 then
		return -- mobs already placed by hand
	end

	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local origin = if spawn and spawn:IsA("BasePart") then spawn.CFrame else CFrame.new()
	-- Face the spawn's forward direction, ignoring any tilt.
	local look = Vector3.new(origin.LookVector.X, 0, origin.LookVector.Z)
	local facing = CFrame.lookAt(
		origin.Position,
		origin.Position + (if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis * -1)
	)

	local ignore: { Instance } = { folder }
	if spawn then
		table.insert(ignore, spawn)
	end
	for _, entry in LAYOUT do
		local approx = facing:PointToWorldSpace(entry.offset)
		local ground = findGround(approx, ignore)
		-- Mobs face back toward the spawn.
		local toSpawn = Vector3.new(origin.Position.X - ground.X, 0, origin.Position.Z - ground.Z)
		local groundCFrame = if toSpawn.Magnitude > 0.1
			then CFrame.lookAt(ground, ground + toSpawn)
			else CFrame.new(ground)
		MobService.spawn(entry.mob, groundCFrame)
	end
end

return TestArena
