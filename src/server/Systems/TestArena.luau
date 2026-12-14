--!strict
-- TestArena: practice enemies for trying out combat in any place.
--
-- Off by default (Config.TEST_ARENA = false) so playtests start with an
-- empty world to build in. In Studio, the /arena chat command spawns them in
-- front of you and /arena off removes them (see DevCommands). Set
-- Config.TEST_ARENA = true to spawn them in front of the first SpawnLocation
-- every playtest instead.
--
-- Only mobs are spawned, into Workspace.Mobs: no floor or other parts.
-- Layout, in front of the origin:
--   two Training Dummies (passive, heal when left alone)
--   one Stone Brute (slams the ground: watch for the red circle and dodge)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MobService = require(script.Parent.MobService)

local TestArena = {}

local GROUP = "TestArena"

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

-- Removes the arena's mobs. Returns how many were removed.
function TestArena.clear(): number
	return MobService.despawnGroup(GROUP)
end

-- Spawns the arena in front of `origin` (its position and facing), replacing
-- any arena already spawned. `ignore` is skipped when looking for the ground,
-- e.g. the character standing at the origin.
function TestArena.spawnAt(origin: CFrame, ignore: { Instance }?): number
	local folder = MobService.folder
	if folder == nil then
		return 0
	end
	TestArena.clear()

	-- Face the origin's forward direction, ignoring any tilt.
	local look = Vector3.new(origin.LookVector.X, 0, origin.LookVector.Z)
	local facing = CFrame.lookAt(
		origin.Position,
		origin.Position + (if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis * -1)
	)

	local skip: { Instance } = { folder }
	if ignore then
		for _, instance in ignore do
			table.insert(skip, instance)
		end
	end
	local count = 0
	for _, entry in LAYOUT do
		local approx = facing:PointToWorldSpace(entry.offset)
		local ground = findGround(approx, skip)
		-- Mobs face back toward the origin.
		local toOrigin = Vector3.new(origin.Position.X - ground.X, 0, origin.Position.Z - ground.Z)
		local groundCFrame = if toOrigin.Magnitude > 0.1
			then CFrame.lookAt(ground, ground + toOrigin)
			else CFrame.new(ground)
		if MobService.spawn(entry.mob, groundCFrame, GROUP) then
			count += 1
		end
	end
	return count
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
	TestArena.spawnAt(origin, if spawn then { spawn } else nil)
end

return TestArena
