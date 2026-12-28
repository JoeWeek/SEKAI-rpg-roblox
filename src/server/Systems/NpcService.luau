--!strict
-- NpcService: the NPCs you can talk to (Shared/Npc/NpcDefs).
--
-- Each NPC is a Model in Workspace.NPCs with an NpcId attribute (or simply
-- named like an NpcDefs entry). This service gives it a Talk prompt
-- (Config.INTERACT key), keeps it standing with its idle animation, and
-- runs conversations:
--
--   1. The prompt fires: the server picks what they talk about, as a list
--      of segments (Quests/QuestLogic): their greeting the first time, a new
--      tool if you lost theirs, any quest business (QuestService answers
--      `questTalk`), or else small talk. NPCs with a `menu` (the Smith's
--      forge, Flynn's store) end on it once you've met. It sends
--      DialogueEvent ("open", npcId, segments, npcModel), and the NPC turns
--      to face you.
--   2. The client shows the lines (Shared/Npc/Talk). When a line or an
--      answer with an action comes up, it sends DialogueRequest ("action",
--      name). The server only does it if that talk really has it, once,
--      while you're close by. "gift" hands over the NPC's gift
--      (InventoryService), saves that you met, and saves their lessons
--      (CharacterData.npcMet, .lessons). Every other action goes out on
--      NpcService.action for the system it belongs to.
--   3. The client sends DialogueRequest ("close") at the end; the NPC turns
--      back to its work.
--
-- The NPC model's attributes, for clients:
--   Talking   how many players are talking to it right now (0 = working)
-- and Workspace.NPCs has "At_<NpcId>" (a Vector3) for where each one stands,
-- so quest markers know it even while the NPC isn't streamed in.
--
-- Any other model in the folder (the market folk) just stands idle.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local Talk = require(ReplicatedStorage.Shared.Npc.Talk)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)

type NpcDef = NpcDefs.NpcDef
type Segment = QuestLogic.Segment

type Session = {
	npc: NpcDef,
	model: Model,
	meeting: boolean, -- the first talk
	actions: { [string]: boolean }, -- what this talk can do
	done: { [string]: boolean },
}

local FOLDER_NAME = "NPCs"
local TALK_RANGE = 24 -- studs; actions are refused from further away
local TURN_TIME = 0.4

local NpcService = {}

-- (player, npcId, action) An answer or line with an action NpcService
-- doesn't handle itself came up ("shop", "forge", "accept:<quest>",
-- "turnin:<quest>"). Already checked: that talk has it, and the player is
-- standing there.
NpcService.action = Signal.new() :: Signal.Signal<Player, string, string>
-- (player, npcId) A character has met an NPC for the first time.
NpcService.met = Signal.new() :: Signal.Signal<Player, string>
-- Set by QuestService: what an NPC has to say about quests. Kept as a hook
-- to avoid a circular require.
NpcService.questTalk = nil :: ((player: Player, npcId: string) -> { Segment })?

local random = Random.new()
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

-- Saves that the player's character has met `npc` and learned from them.
local function meet(player: Player, npc: NpcDef)
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return
	end
	local new = not character.npcMet[npc.id]
	character.npcMet[npc.id] = true
	for _, lesson in npc.lessons do
		character.lessons[lesson] = true
	end
	if new then
		NpcService.met:fire(player, npc.id)
	end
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
	if session.meeting and session.npc.gift == nil and PlayerDataService.isLoaded(player) then
		meet(player, session.npc)
	end
end

-- Whether the player has nothing left to do `npc`'s work with: not their
-- gift, nor any other tool of its kind.
local function lostGift(player: Player, npc: NpcDef): boolean
	if npc.gift == nil or InventoryService.count(player, npc.gift) > 0 then
		return false
	end
	return npc.giftTool == nil or InventoryService.findTool(player, npc.giftTool) == nil
end

local function giveGift(player: Player, session: Session)
	local npc = session.npc
	local gift = npc.gift
	if gift and (session.meeting or lostGift(player, npc)) then
		if not InventoryService.give(player, gift, 1) then
			noticeRemote:FireClient(player, "Your bag is full. Make room, then talk to them again.")
			return
		end
	end
	meet(player, npc)
end

-- What `npc` will say to the player now.
local function planTalk(player: Player, npc: NpcDef, meeting: boolean): { Segment }
	local segments: { Segment } = {}
	if meeting then
		table.insert(segments, { part = "first" })
	elseif npc.lost and lostGift(player, npc) then
		table.insert(segments, { part = "lost" })
	end
	local questTalk = NpcService.questTalk
	if questTalk then
		for _, segment in questTalk(player, npc.id) do
			table.insert(segments, segment)
		end
	end
	if #segments == 0 or (npc.menu and not meeting) then
		table.insert(segments, { part = "again", pick = random:NextInteger(1, #npc.again) })
	end
	return segments
end

local function onPromptTriggered(player: Player, npc: NpcDef, model: Model)
	if sessions[player] or not PlayerDataService.isLoaded(player) then
		return
	end
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return
	end
	local meeting = not character.npcMet[npc.id]
	local segments = planTalk(player, npc, meeting)
	sessions[player] = {
		npc = npc,
		model = model,
		meeting = meeting,
		actions = Talk.actions(Talk.steps(npc.id, segments)),
		done = {},
	}
	model:SetAttribute("Talking", talkingCount(model))
	local root = playerRoot(player)
	if root then
		turnTo(model, facing(model, root.Position))
	end
	dialogueEvent:FireClient(player, "open", npc.id, segments, model)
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
		if session.done[arg] or not session.actions[arg] then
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

-- A looped animation for an NPC, not playing yet.
local function loadLoop(model: Model, id: string, priority: Enum.AnimationPriority): AnimationTrack?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or id == "" then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		local made = Instance.new("Animator")
		made.Parent = humanoid
		animator = made
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if not ok then
		return nil
	end
	track.Looped = true
	track.Priority = priority
	return track
end

local function playIdle(model: Model)
	local track = loadLoop(model, Config.NPC_ANIMATIONS.IDLE_ID, Enum.AnimationPriority.Idle)
	if track then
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

-- While someone talks to them they stand calmly and look at whoever it is.
local function calmWhileTalking(model: Model)
	local calm = loadLoop(model, Config.NPC_ANIMATIONS.TALK_ID, Enum.AnimationPriority.Movement)
	if calm == nil then
		return
	end
	model:GetAttributeChangedSignal("Talking"):Connect(function()
		local talking = talkingCount(model) > 0
		if talking and not calm.IsPlaying then
			calm:Play(0.35)
		elseif not talking and calm.IsPlaying then
			calm:Stop(0.5)
		end
	end)
end

local function setup(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local id = model:GetAttribute("NpcId")
	local npc = NpcDefs.get(if typeof(id) == "string" then id else model.Name)
	if npc == nil then
		if id ~= nil then
			warn(`[NPC] {model:GetFullName()} has no valid NpcId attribute`)
		end
		playIdle(model)
		return
	end
	models[npc.id] = model
	homes[model] = model:GetPivot()
	model:SetAttribute("Talking", 0)
	local folder = model.Parent
	if folder then
		folder:SetAttribute(`At_{npc.id}`, model:GetPivot().Position)
	end
	addPrompt(model, npc)
	-- Everyone idles, the Smith too: the generated NPC models rest in a
	-- T-pose, so without it his arms would stick out. His work loop
	-- (Client/Controllers/NpcAnimController) swings the arm on top.
	playIdle(model)
	calmWhileTalking(model)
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
	-- A character switch (/char) mid-talk ends the talk too, without the new
	-- character having met anyone.
	PlayerDataService.activeCharacterChanged:connect(function(player)
		local session = sessions[player]
		if session then
			session.meeting = false
		end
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
