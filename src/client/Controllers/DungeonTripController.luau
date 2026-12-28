--!strict
-- DungeonTripController: going into the castle dungeon and coming back, on
-- this client. Shows the group gathering at the gate, and keeps the screen
-- black for the trip, whether that's to another place (a teleport) or to
-- the copy in this server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
uiFolder:WaitForChild("Curtain")
uiFolder:WaitForChild("GatherPanel")
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Curtain = require(script.Parent.Parent.UI.Curtain)
local GatherPanel = require(script.Parent.Parent.UI.GatherPanel)
local Fx = require(script.Parent.Parent.Combat.Fx)

local STUCK_TIME = 75 -- seconds of black at most, whatever happens
local ARRIVE_TIME = 12 -- seconds to wait for your character and save on arrival

local player = Players.LocalPlayer

local DungeonTripController = {}

local trip = 0

local function level(): number
	local xp = player:GetAttribute("CharXp")
	return if typeof(xp) == "number" then CharLevel.levelFromXp(xp) else 0
end

-- The camera behind you, looking the way you face.
local function faceForward()
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if camera and root and root:IsA("BasePart") then
		local look = root.CFrame.LookVector
		local from = root.Position - look * 14 + Vector3.new(0, 6, 0)
		camera.CFrame = CFrame.lookAt(from, root.Position + Vector3.new(0, 2, 0))
	end
end

local function depart(title: string?)
	trip += 1
	local this = trip
	Curtain.close(title)
	Fx.sound("GhostForm", nil, 0.7, 0.6)
	-- What Roblox shows while a teleport loads.
	pcall(function()
		TeleportService:SetTeleportGui(Curtain.copy(title or "") :: any)
	end)
	task.delay(STUCK_TIME, function()
		if trip == this then
			trip += 1
			Curtain.open()
		end
	end)
end

local function arrived()
	trip += 1
	faceForward()
	Curtain.open()
end

-- Came here by a teleport: black until there's something to see.
local function afterTeleport()
	local gui = TeleportService:GetArrivingTeleportGui()
	if gui == nil then
		return
	end
	local label = gui:FindFirstChildWhichIsA("TextLabel", true)
	Curtain.close(if label then label.Text else nil, true)
	gui:Destroy()
	local waitUntil = os.clock() + ARRIVE_TIME
	while
		os.clock() < waitUntil
		and (player.Character == nil or player:GetAttribute("DataLoaded") ~= true)
	do
		task.wait(0.1)
	end
	task.wait(1) -- the server puts you where you belong
	arrived()
end

function DungeonTripController.start()
	task.spawn(afterTeleport)
	local panel = GatherPanel.new(level)
	local handlers: { [string]: (...any) -> () } = {
		Gather = function(userIds: { number }, goAt: number)
			panel.show(userIds, goAt)
		end,
		GatherEnd = panel.hide,
		Depart = depart,
		Arrived = arrived,
	}
	Remotes.get("DungeonEvent").OnClientEvent:Connect(function(kind: string, ...: any)
		local handler = handlers[kind]
		if handler then
			handler(...)
		end
	end)
end

return DungeonTripController
