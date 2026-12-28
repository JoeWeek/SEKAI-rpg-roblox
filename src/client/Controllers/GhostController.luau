--!strict
-- GhostController: brings the castle ghosts to life on this client. The
-- server moves them and decides their hits (MobService); this poses them
-- (GhostPoses) and shows their effects (GhostFx).
--
-- It follows every mob tagged "Mob" that has a set of ghost poses. What
-- they're up to comes from the server as
--   SpawnedAt   attribute: when it started to form
--   Chasing     attribute: it's after someone
--   Dead        attribute: it's beaten and coming apart
--   MobStrike   CombatEvent (model, ground, facing, startedAt): it swings

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GhostFx = require(script.Parent.Parent.Combat.GhostFx)
local GhostPoses = require(script.Parent.Parent.Combat.GhostPoses)
local RigPoser = require(script.Parent.Parent.Combat.RigPoser)

type Ghost = {
	model: Model,
	set: GhostPoses.Set,
	show: GhostFx.Show,
	poser: RigPoser.Poser?, -- only while it's close enough to see it move
	ambient: RigPoser.Ambient,
	busyUntil: number, -- os.clock: mid-swing, so it doesn't flinch
	dead: boolean,
	connections: { RBXScriptConnection },
}

local TAG = "Mob"
local POSE_RANGE = 180 -- studs from the camera
local CHECK_EVERY = 0.5

local GhostController = {}

local ghosts: { [Model]: Ghost } = {}

-- A server time as this client's os.clock.
local function toClock(serverTime: number): number
	return os.clock() + (serverTime - Workspace:GetServerTimeNow())
end

local function forget(model: Model)
	local ghost = ghosts[model]
	if ghost == nil then
		return
	end
	ghosts[model] = nil
	for _, connection in ghost.connections do
		connection:Disconnect()
	end
	ghost.show.destroy()
	if ghost.poser then
		ghost.poser.destroy()
	end
end

-- Poses it while it's near the camera.
local function updatePoser(ghost: Ghost)
	local camera = Workspace.CurrentCamera
	local near = camera ~= nil
		and (camera.CFrame.Position - ghost.model:GetPivot().Position).Magnitude < POSE_RANGE
	if near and ghost.poser == nil then
		ghost.poser = RigPoser.attach(ghost.model, ghost.ambient)
	elseif not near and ghost.poser then
		ghost.poser.destroy()
		ghost.poser = nil
	end
end

local function die(ghost: Ghost)
	if ghost.dead then
		return
	end
	ghost.dead = true
	if ghost.poser then
		ghost.poser.play(ghost.set.death, os.clock(), 1)
	end
	ghost.show.died()
end

local function follow(model: Model)
	if ghosts[model] or not model:IsDescendantOf(Workspace) then
		return
	end
	local typeName = model:GetAttribute("MobType")
	local set = if typeof(typeName) == "string" then GhostPoses.SETS[typeName] else nil
	-- (No joints: the place has no ghost model, so this is a stand-in.)
	if set == nil or model:FindFirstChildWhichIsA("Motor6D", true) == nil then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	local ghost: Ghost = {
		model = model,
		set = set,
		show = GhostFx.new(model, typeName :: string),
		poser = nil,
		ambient = GhostPoses.ambient(typeName :: string),
		busyUntil = 0,
		dead = false,
		connections = {},
	}
	ghosts[model] = ghost

	local health = humanoid.Health
	table.insert(
		ghost.connections,
		humanoid.HealthChanged:Connect(function(now)
			local lost = health - now
			health = now
			if lost <= 0 or now <= 0 or ghost.dead then
				return
			end
			ghost.show.hurt()
			if ghost.poser and os.clock() >= ghost.busyUntil then
				ghost.poser.play(set.flinch, os.clock(), 1)
			end
		end)
	)
	table.insert(
		ghost.connections,
		model:GetAttributeChangedSignal("Dead"):Connect(function()
			if model:GetAttribute("Dead") == true then
				die(ghost)
			end
		end)
	)
	table.insert(
		ghost.connections,
		model:GetAttributeChangedSignal("Chasing"):Connect(function()
			if model:GetAttribute("Chasing") == true then
				ghost.show.noticed()
			end
		end)
	)

	updatePoser(ghost)
	if model:GetAttribute("Dead") == true then
		die(ghost)
		return
	end
	local spawnedAt = model:GetAttribute(Ghosts.SPAWNED_AT)
	if typeof(spawnedAt) == "number" then
		ghost.show.appear(spawnedAt)
	end
end

local function onStrike(model: Model?, ground: Vector3, facing: Vector3, startedAt: number)
	local ghost = if model then ghosts[model] else nil
	if ghost == nil or ghost.dead then
		return -- too far away to have streamed in
	end
	local strike = Ghosts.STRIKES[ghost.model:GetAttribute("MobType") :: string]
	if strike == nil then
		return
	end
	local began = toClock(startedAt)
	ghost.busyUntil = began + strike.length
	if ghost.poser then
		ghost.poser.play(ghost.set.strike, began, 1)
	end
	ghost.show.strike(ground, facing, startedAt)
end

function GhostController.start()
	Remotes.get("CombatEvent").OnClientEvent:Connect(function(kind: string, ...: any)
		if kind == "MobStrike" then
			onStrike(...)
		end
	end)

	local function add(instance: Instance)
		if instance:IsA("Model") then
			follow(instance)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		if instance:IsA("Model") then
			forget(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end

	while true do
		task.wait(CHECK_EVERY)
		for _, ghost in ghosts do
			updatePoser(ghost)
		end
	end
end

return GhostController
