--!strict
-- NpcService: the NPCs you can talk to (Shared/Npc/NpcDefs).
--
-- Each NPC is a Model in Workspace.NPCs with an NpcId attribute. This
-- service gives it a Talk prompt (Config.INTERACT key), keeps it standing
-- with its idle animation, and runs conversations:
--
--   1. The prompt fires: the server picks the conversation ("first" until
--      you've met, "lost" if you've met but lost their gift, else "again")
--      and sends DialogueEvent ("open", npcId, key, npcModel). The NPC turns
--      to face you.
--   2. The client shows the lines. When a line with an action shows, it
--      sends DialogueRequest ("action", name). The server only does it if
--      that conversation really has it, once, while you're close by.
--      "gift" hands over the NPC's gift (InventoryService), saves that you
--      met, and saves their lessons (CharacterData.npcMet, .lessons). Any
--      other action goes out on NpcService.action for the system it belongs
--      to ("forge": ForgeService, "shop": StoreService).
--   3. The client sends DialogueRequest ("close") at the end; the NPC turns
--      back to its work.
--
-- The NPC model's attributes, for clients:
--   Talking   how many players are talking to it right now (0 = working)
--
-- A model with no NpcId is looked up by its name. If that isn't an NPC here
-- either, it's a character still waiting for its script (no prompt; it just
-- stands idle).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)

type NpcDef = NpcDefs.NpcDef

type Session = {
	npc: NpcDef,
	model: Model,
	key: NpcDefs.ConversationKey,
	done: { [string]: boolean },
}

local FOLDER_NAME = "NPCs"
local TALK_RANGE = 24 -- studs; actions are refused from further away
local TURN_TIME = 0.4

local NpcService = {}

-- (player, npcId, action) Fires for an action NpcService doesn't do itself,
-- once it's checked (the talk really has it and they're close by).
NpcService.action = Signal.new() :: Signal.Signal<Player, string, string>

local models: { [string]: Model } = {}
local homes: { [Model]: CFrame } = {}
local turnTweens: { [Model]: Tween } = {}
local sessions: { [Player]: Session } = {}

local dialogueEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function rootOf(model: Model): BasePart?
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Turns the NPC smoothly to `target` (a pivot).
local function turnTo(model: Model, target: CFrame)
	local old = turnTweens[model]
	if old then
		old:Cancel()
	end
	local value = Instance.new("CFrameValue")
	value.Value = model:GetPivot()
	value.Changed:Connect(function(cframe)
		model:PivotTo(cframe)
	end)
	local tween = TweenService:Create(
		value,
		TweenInfo.new(TURN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = target }
	)
	turnTweens[model] = tween
	tween.Completed:Connect(function()
		value:Destroy()
		if turnTweens[model] == tween then
			turnTweens[model] = nil
		end
	end)
	tween:Play()
end

local function facing(model: Model, position: Vector3): CFrame
	local home = homes[model] or model:GetPivot()
	local from = home.Position
	local flat = Vector3.new(position.X, from.Y, position.Z)
	if (flat - from).Magnitude < 0.1 then
		return home
	end
	return CFrame.lookAt(from, flat)
end

local function talkingCount(model: Model): number
	local count = 0
	for _, session in sessions do
		if session.model == model then
			count += 1
		end
	end
	return count
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function endSession(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	sessions[player] = nil
	local model = session.model
	local left = talkingCount(model)
	model:SetAttribute("Talking", left)
	if left == 0 then
		local home = homes[model]
		if home then
			turnTo(model, home)
		end
	end
	-- NPCs without a gift count as met once you've heard them out.
	if session.key == "first" and session.npc.gift == nil then
		local character = PlayerDataService.getActiveCharacter(player)
		if character then
			character.npcMet[session.npc.id] = true
			for _, lesson in session.npc.lessons do
				character.lessons[lesson] = true
			end
		end
	end
end

local function giveGift(player: Player, session: Session)
	local npc = session.npc
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return
	end
	local gift = npc.gift
	if gift then
		-- "lost" only gives a new one while you really have none.
		if session.key == "lost" and InventoryService.count(player, gift) > 0 then
			return
		end
		if not InventoryService.give(player, gift, 1) then
			noticeRemote:FireClient(player, "Your bag is full. Make room, then talk to them again.")
			return
		end
	end
	character.npcMet[npc.id] = true
	for _, lesson in npc.lessons do
		character.lessons[lesson] = true
	end
end

local function onPromptTriggered(player: Player, npc: NpcDef, model: Model)
	if sessions[player] or not PlayerDataService.isLoaded(player) then
		return
	end
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return
	end
	local key: NpcDefs.ConversationKey = "again"
	if not character.npcMet[npc.id] then
		key = "first"
	elseif npc.gift and InventoryService.count(player, npc.gift) == 0 then
		key = "lost"
	end
	sessions[player] = { npc = npc, model = model, key = key, done = {} }
	model:SetAttribute("Talking", talkingCount(model))
	local root = playerRoot(player)
	if root then
		turnTo(model, facing(model, root.Position))
	end
	dialogueEvent:FireClient(player, "open", npc.id, key, model)
end

local function onRequest(player: Player, kind: unknown, arg: unknown)
	if not RateLimiter.allow(player, "Dialogue", 6, 10) then
		return
	end
	local session = sessions[player]
	if session == nil then
		return
	end
	if kind == "close" then
		endSession(player)
	elseif kind == "action" and typeof(arg) == "string" then
		if session.done[arg] or not NpcDefs.hasAction(session.npc, session.key, arg) then
			return
		end
		local root = playerRoot(player)
		local npcRoot = rootOf(session.model)
		if
			root == nil
			or npcRoot == nil
			or (root.Position - npcRoot.Position).Magnitude > TALK_RANGE
		then
			return
		end
		session.done[arg] = true
		if arg == "gift" then
			giveGift(player, session)
		else
			NpcService.action:fire(player, session.npc.id, arg)
		end
	end
end

local function addPrompt(model: Model, npc: NpcDef)
	local root = rootOf(model)
	if root == nil then
		warn(`[NPC] {model:GetFullName()} has no HumanoidRootPart`)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Talk"
	prompt.ObjectText = npc.name
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	-- Beside the NPC at chest height, clear of the face and the name tag
	-- (PromptController reads this).
	prompt:SetAttribute("Offset", Vector3.new(2.6, 0.4, 0))
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		onPromptTriggered(player, npc, model)
	end)
end

local function playIdle(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		local made = Instance.new("Animator")
		made.Parent = humanoid
		animator = made
	end
	local id = Config.NPC_ANIMATIONS.IDLE_ID
	if id == "" or animator == nil then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Idle
		track:Play()
		-- start each at its own point in the loop, so a crowd (the market
		-- folk) doesn't breathe in step
		-- (the length is 0 until the animation has loaded)
		local playing = track :: AnimationTrack
		task.spawn(function()
			local waited = 0
			while playing.Length == 0 and waited < 5 do
				waited += task.wait(0.25)
			end
			if playing.Length > 0 then
				playing.TimePosition = Random.new():NextNumber(0, playing.Length)
			end
		end)
	end
end

local function setup(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local id = model:GetAttribute("NpcId")
	if id == nil and NpcDefs.get(model.Name) then
		id = model.Name
	end
	if id == nil then
		-- A character waiting for their script (the Combat Trainer). They
		-- just stand idle.
		playIdle(model)
		return
	end
	local npc = if typeof(id) == "string" then NpcDefs.get(id) else nil
	if npc == nil then
		warn(`[NPC] {model:GetFullName()} has no valid NpcId attribute`)
		return
	end
	models[npc.id] = model
	homes[model] = model:GetPivot()
	model:SetAttribute("Talking", 0)
	addPrompt(model, npc)
	-- Everyone idles, the Smith too: the generated NPC models rest in a
	-- T-pose, so without it his arms would stick out. His work loop
	-- (Client/Controllers/NpcAnimController) swings the arm on top.
	playIdle(model)
end

-- The NPC model for an id, if it's in the world.
function NpcService.getModel(id: string): Model?
	return models[id]
end

-- That NPC's root part, if it's in the world: where to measure reach from.
function NpcService.rootOf(id: string): BasePart?
	local model = models[id]
	return if model then rootOf(model) else nil
end

-- True if the player's character has learned `lesson` from an NPC.
function NpcService.knows(player: Player, lesson: string): boolean
	local character = PlayerDataService.getActiveCharacter(player)
	return character ~= nil and character.lessons[lesson] == true
end

-- Forgets every NPC and lesson for the active character (testing).
function NpcService.forget(player: Player)
	local character = PlayerDataService.getActiveCharacter(player)
	if character then
		table.clear(character.npcMet)
		table.clear(character.lessons)
	end
end

function NpcService.init()
	dialogueEvent = Remotes.get("DialogueEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("DialogueRequest").OnServerEvent:Connect(onRequest)
end

function NpcService.start()
	Players.PlayerRemoving:Connect(endSession)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterRemoving:Connect(function()
			endSession(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterRemoving:Connect(function()
			endSession(player)
		end)
	end
	-- A character switch (/char) mid-talk ends the talk too.
	PlayerDataService.activeCharacterChanged:connect(function(player)
		endSession(player)
	end)

	local folder = Workspace:WaitForChild(FOLDER_NAME, 10)
	if folder == nil then
		warn("[NPC] Workspace.NPCs not found; no NPCs to talk to")
		return
	end
	folder.ChildAdded:Connect(setup)
	for _, model in folder:GetChildren() do
		setup(model)
	end
end

return NpcService
