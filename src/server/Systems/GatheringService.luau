--!strict
-- GatheringService: ore rocks, crops, berry bushes and apple trees that the
-- whole server shares.
--
-- Hold a tool from your hotbar (InventoryService) and left-click: the
-- client sends GatherSwing with the node it aimed at, and the server checks
-- everything (the tool you really hold, the reach, the skill level, the
-- swing rate). Each node takes Config.GATHERING.NODES[type].hits swings.
-- The swing that breaks it puts the items straight into that player's bag
-- (they fly to you on screen), pays skill XP, and the node vanishes for
-- everyone until it grows back `regrow` seconds later.
--
-- Nodes are Models tagged "GatherNode" with a NodeType attribute. The
-- server publishes each node's state as attributes, and every client draws
-- it (Client/Controllers/GatherController):
--   Depleted  true while it's broken and growing back
--
-- GatherEvent (server -> all clients):
--   ("swing", player)                       someone swung a tool
--   ("hit", node, player)                    a node took a hit
--   ("break", node, player, itemId, amount)  a node broke; items fly to player

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local SkillsService = require(script.Parent.SkillsService)

local TAG = "GatherNode"
-- Extra studs the server allows past REACH (lag, and the client measuring
-- from a slightly different spot).
local REACH_SLACK = 4

type NodeType = Config.GatherNodeType

type NodeState = {
	model: Model,
	kind: NodeType,
	hitsLeft: number,
	lastHitAt: number,
	depleted: boolean,
	token: number,
	boxCFrame: CFrame,
	boxSize: Vector3,
}

local GatheringService = {}

local nodes: { [Model]: NodeState } = {}
local lastSwing: { [Player]: number } = {}
local random = Random.new()

local gatherEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function notice(player: Player, text: string)
	noticeRemote:FireClient(player, text)
end

local function register(instance: Instance)
	if not instance:IsA("Model") or nodes[instance] then
		return
	end
	local typeName = instance:GetAttribute("NodeType")
	local kind = if typeof(typeName) == "string" then Config.GATHERING.NODES[typeName] else nil
	if kind == nil then
		warn(`[Gathering] {instance:GetFullName()} has no valid NodeType attribute`)
		return
	end
	local boxCFrame, boxSize = instance:GetBoundingBox()
	nodes[instance] = {
		model = instance,
		kind = kind,
		hitsLeft = kind.hits,
		lastHitAt = 0,
		depleted = false,
		token = 0,
		boxCFrame = boxCFrame,
		boxSize = boxSize,
	}
	instance:SetAttribute("Depleted", false)
end

local function unregister(instance: Instance)
	if instance:IsA("Model") then
		nodes[instance] = nil
	end
end

-- Studs from `position` to the nearest point of the node's bounding box.
local function distanceTo(state: NodeState, position: Vector3): number
	local localPoint = state.boxCFrame:PointToObjectSpace(position)
	local half = state.boxSize / 2
	local nearest = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - nearest).Magnitude
end

local function regrow(state: NodeState, token: number)
	if state.token ~= token or nodes[state.model] ~= state then
		return
	end
	state.depleted = false
	state.hitsLeft = state.kind.hits
	state.model:SetAttribute("Depleted", false)
end

local function deplete(state: NodeState)
	state.depleted = true
	state.token += 1
	local token = state.token
	state.model:SetAttribute("Depleted", true)
	task.delay(state.kind.regrow, regrow, state, token)
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root
end

local function onSwing(player: Player, target: unknown)
	if not RateLimiter.allow(player, "GatherSwing", 4, 4) then
		return
	end
	local root = aliveRoot(player)
	if root == nil then
		return
	end
	local held = InventoryService.getHeld(player)
	local tool = if held then held.tool else nil
	if tool == nil then
		return
	end
	local now = os.clock()
	if now - (lastSwing[player] or 0) < Config.GATHERING.SWING_COOLDOWN * 0.8 then
		return
	end
	lastSwing[player] = now

	-- Everyone else sees the swing (the swinger already animated it).
	gatherEvent:FireAllClients("swing", player)

	if typeof(target) ~= "Instance" or not target:IsA("Model") then
		return
	end
	local state = nodes[target]
	if state == nil or state.depleted then
		return
	end
	if distanceTo(state, root.Position) > Config.GATHERING.REACH + REACH_SLACK then
		return
	end
	local kind = state.kind
	if tool ~= kind.tool then
		notice(player, `That needs a {kind.tool:lower()}.`)
		return
	end
	if SkillsService.getLevel(player, kind.skill) < kind.level then
		notice(player, `{kind.label} needs {kind.skill} level {kind.level}.`)
		return
	end

	if now - state.lastHitAt > Config.GATHERING.HEAL_AFTER then
		state.hitsLeft = kind.hits
	end
	state.lastHitAt = now
	state.hitsLeft -= 1
	if state.hitsLeft > 0 then
		gatherEvent:FireAllClients("hit", target, player)
		return
	end

	-- Broken: as much as fits goes into the bag.
	local amount = random:NextInteger(kind.amount[1], kind.amount[2])
	amount = math.min(amount, InventoryService.spaceFor(player, kind.item))
	if amount <= 0 or not InventoryService.give(player, kind.item, amount) then
		state.hitsLeft = 1
		notice(player, "Your bag is full.")
		gatherEvent:FireAllClients("hit", target, player)
		return
	end
	SkillsService.grantXp(player, kind.skill, kind.xp)
	deplete(state)
	gatherEvent:FireAllClients("break", target, player, kind.item, amount)
end

-- Every node's current state, for testing tools.
function GatheringService.count(): (number, number)
	local total, depleted = 0, 0
	for _, state in nodes do
		total += 1
		if state.depleted then
			depleted += 1
		end
	end
	return total, depleted
end

-- Grows every node back right away (testing).
function GatheringService.regrowAll()
	for _, state in nodes do
		if state.depleted then
			regrow(state, state.token)
		end
	end
end

function GatheringService.init()
	gatherEvent = Remotes.get("GatherEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("GatherSwing").OnServerEvent:Connect(onSwing)
end

function GatheringService.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	for _, instance in CollectionService:GetTagged(TAG) do
		register(instance)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
	end)
end

return GatheringService
