--!strict
-- TrainingYard: Tyson's three practice dummies in the village's training
-- yard, for the first quest and for trying out moves. They stand still, never
-- hit back, heal when left alone and are up again a few seconds after they
-- fall. They pay next to no Combat XP, so ghosts are always the better
-- training.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local MobService = require(script.Parent.MobService)

local MOB = "YardDummy"
local GROUP = "TrainingYard"
local FACING = Vector3.new(-1, 0, 0) -- towards Tyson
local SPOTS = {
	Vector3.new(-4, 0, 194),
	Vector3.new(-4, 0, 204),
	Vector3.new(-4, 0, 214),
}

local TrainingYard = {}

function TrainingYard.init()
	MobService.register(MOB, {
		displayName = "Training Dummy",
		template = "TrainingDummy",
		model = "Dummy",
		maxHealth = 60,
		defense = 0,
		combatXp = 3,
		respawnTime = 4,
		regenDelay = 6,
	})
end

function TrainingYard.start()
	if Places.isDungeon() then
		return
	end
	local folder = Workspace:WaitForChild("NPCs", 10)
	if folder == nil then
		return -- not the village's map
	end
	for _, spot in SPOTS do
		local hit = Workspace:Raycast(spot + Vector3.new(0, 60, 0), Vector3.new(0, -120, 0))
		if hit then
			local ground = CFrame.lookAlong(hit.Position, FACING)
			MobService.spawn(MOB, ground, GROUP)
		end
	end
end

return TrainingYard
