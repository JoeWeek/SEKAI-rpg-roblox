--!strict
-- NpcAnimController: what NPCs do while nobody is talking to them.
--
-- An NPC model in Workspace.NPCs with the attribute Work = "Hammer" (the
-- Smith) hammers at his anvil: a few strikes, a pause to turn the piece,
-- again. Each strike throws sparks at the model's WorkPoint attribute (a
-- Vector3 on the anvil) and rings Config.NPC_ANIMATIONS.ANVIL_SOUND_ID if
-- one is set. When someone talks to him (the server sets Talking above 0)
-- he stops and faces them.
--
-- Until Joseph's animation exists the arm moves in code (MoveAnimator
-- "SmithStrike"). Put its id in Config.NPC_ANIMATIONS.SMITH_HAMMER_ID and it
-- plays instead, looped; add a keyframe marker named "Strike" where the
-- hammer lands for the sparks.
--
-- Display only, run by each client for the NPCs streamed in near it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local combatFolder = script.Parent.Parent:WaitForChild("Combat")
combatFolder:WaitForChild("Fx")
combatFolder:WaitForChild("MoveAnimator")
local Fx = require(script.Parent.Parent.Combat.Fx)
local MoveAnimator = require(script.Parent.Parent.Combat.MoveAnimator)

local STRIKE_TIME = 0.48 -- when the code swing lands (see MoveAnimator)
local STRIKE_GAP = 0.85
local STRIKES = 3
local PAUSE = 1.6
local NEAR = 140 -- studs from the camera; further away nobody sees it
local SPARK_COLOR = Color3.fromRGB(255, 196, 110)

local NpcAnimController = {}

local working: { [Model]: boolean } = {}

local function talking(model: Model): boolean
	local count = model:GetAttribute("Talking")
	return typeof(count) == "number" and count > 0
end

local function near(model: Model): boolean
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	return (model:GetPivot().Position - camera.CFrame.Position).Magnitude < NEAR
end

local function strikeEffects(model: Model)
	local point = model:GetAttribute("WorkPoint")
	if typeof(point) ~= "Vector3" then
		return
	end
	Fx.sparks(point, SPARK_COLOR, 10)
	local id = Config.NPC_ANIMATIONS.ANVIL_SOUND_ID
	if id ~= "" then
		local head = model:FindFirstChild("Head")
		Fx.sound(id, head, 0.35)
	end
end

-- Joseph's animation, looped while he works.
local function loadTrack(model: Model): AnimationTrack?
	local id = Config.NPC_ANIMATIONS.SMITH_HAMMER_ID
	if id == "" then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if animator == nil then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok then
		warn(`[NPC] couldn't load the hammer animation {id}`)
		return nil
	end
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
	track:GetMarkerReachedSignal("Strike"):Connect(function()
		strikeEffects(model)
	end)
	return track
end

local function hammerLoop(model: Model)
	local track = loadTrack(model)
	while model.Parent and working[model] do
		local busy = talking(model) or not near(model)
		if track then
			if busy and track.IsPlaying then
				track:Stop(0.3)
			elseif not busy and not track.IsPlaying then
				track:Play(0.3)
			end
			task.wait(0.25)
		elseif busy then
			task.wait(0.25)
		else
			for _ = 1, STRIKES do
				if not working[model] or talking(model) then
					break
				end
				MoveAnimator.play(model, "SmithStrike")
				task.delay(STRIKE_TIME, function()
					if not talking(model) then
						strikeEffects(model)
					end
				end)
				task.wait(STRIKE_GAP)
			end
			MoveAnimator.stop(model)
			task.wait(PAUSE)
		end
	end
	if track then
		track:Stop()
		track:Destroy()
	end
	MoveAnimator.stop(model)
end

local function watch(model: Instance)
	if not model:IsA("Model") or working[model] then
		return
	end
	if model:GetAttribute("Work") ~= "Hammer" then
		return
	end
	working[model] = true
	task.spawn(hammerLoop, model)
end

local function unwatch(model: Instance)
	if model:IsA("Model") then
		working[model] = nil
	end
end

function NpcAnimController.start()
	local folder = Workspace:WaitForChild("NPCs", 30)
	if folder == nil then
		return
	end
	folder.ChildAdded:Connect(watch)
	folder.ChildRemoved:Connect(unwatch)
	for _, model in folder:GetChildren() do
		watch(model)
	end
end

return NpcAnimController
