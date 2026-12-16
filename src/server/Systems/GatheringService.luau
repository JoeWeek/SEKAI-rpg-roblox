--!strict
-- GatheringService: ore rocks, crops (the patches and every plant in the
-- farm's fields), berry bushes, apple trees, every oak on the map and
-- hand-picked forage, shared by the whole server.
--
-- Hold a tool from your hotbar (InventoryService) and left-click: the
-- client sends GatherSwing with the node it aimed at, and the server checks
-- everything (the tool you really hold and its tier, the reach, the swing
-- rate). Each node takes Config.GATHERING.NODES[type].hits swings.
--
-- Tool tiers instead of level locks: a tool of tier N (its `tier` in the
-- item catalog) breaks nodes of tier N + Config.GATHERING.TIER_REACH and
-- below. Too weak a tool, the wrong tool, a tree still growing back, or an
-- axe on a fruit tree: the swing tells you why it didn't work (a Notice).
-- The swing that breaks it puts the items straight into that player's bag
-- (they fly to you on screen), pays skill XP, and the node vanishes for
-- everyone until it grows back `regrow` seconds later.
--
-- Nodes are Models tagged "GatherNode" with a NodeType attribute. The
-- server publishes each node's state as attributes, and every client draws
-- it (Client/Controllers/GatherController, TreeController):
--   Depleted  true while it's broken and growing back
--   Stage     trees only: "Mature" (can be chopped), or the growth stage
--             it's in (Stump, Sapling, Young; see Config TREE_STAGES)
--
-- Forage with tool "Hand" (blackberries, elderberries, wild plums) isn't
-- swung at: it gets a "Pick" prompt on the interact key instead.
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
-- The `tool` of nodes picked by hand with the interact key.
local HAND = "Hand"
local PICK_HOLD = 0.4
-- Trees: the Stage of a full-grown tree, and the share of trees that start
-- the server somewhere in their growth (so the forest looks lived in).
local MATURE = "Mature"
-- Why a felled tree can't be chopped yet, by its growth stage.
local GROWING_NOTES: { [string]: string } = {
	Stump = "That tree was just cut down. A sapling will sprout from the stump soon.",
	Sapling = "That sapling is too young to chop. Let it grow into a full tree.",
	Young = "That young tree is still growing. It can be chopped once it's full grown.",
}
local STILL_GROWING = "That tree is still growing back."
local STAGE_START_SHARE = 0.25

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

-- The box that counts for reach: the `box` part (a tree's trunk) if the
-- node type names one, else the whole model.
local function reachBox(model: Model, kind: NodeType): (CFrame, Vector3)
	local boxPart = if kind.box then model:FindFirstChild(kind.box, true) else nil
	if boxPart and boxPart:IsA("BasePart") then
		return boxPart.CFrame, boxPart.Size
	end
	return model:GetBoundingBox()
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
	if state.kind.stages then
		state.model:SetAttribute("Stage", MATURE)
	end
	state.model:SetAttribute("Depleted", false)
end

-- Trees: steps through the growth stages from stage `index`; `skip` seconds
-- of that first stage have already passed (trees that start part-grown).
local function growThrough(state: NodeState, index: number, skip: number?)
	local stages = state.kind.stages
	if stages == nil then
		return
	end
	local token = state.token
	local stage = stages[index]
	if stage == nil then
		regrow(state, token)
		return
	end
	state.model:SetAttribute("Stage", stage.name)
	task.delay(math.max(0.1, stage.seconds - (skip or 0)), function()
		if state.token == token and nodes[state.model] == state then
			growThrough(state, index + 1)
		end
	end)
end

local function deplete(state: NodeState)
	state.depleted = true
	state.token += 1
	local token = state.token
	state.model:SetAttribute("Depleted", true)
	local kind = state.kind
	if kind.stages then
		growThrough(state, 1)
		return
	end
	local wait = kind.regrow
	if kind.regrowMax then
		wait = random:NextNumber(kind.regrow, kind.regrowMax)
	end
	task.delay(wait, regrow, state, token)
end

-- Gives the node's items to `player` and breaks it. False if they didn't fit.
local function harvest(player: Player, state: NodeState): boolean
	local kind = state.kind
	local amount = random:NextInteger(kind.amount[1], kind.amount[2])
	amount = math.min(amount, InventoryService.spaceFor(player, kind.item))
	if amount <= 0 or not InventoryService.give(player, kind.item, amount) then
		notice(player, "Your bag is full.")
		return false
	end
	SkillsService.grantXp(player, kind.skill, kind.xp)
	deplete(state)
	gatherEvent:FireAllClients("break", state.model, player, kind.item, amount)
	return true
end

-- Hand-picked nodes: the interact prompt.
local function pick(player: Player, state: NodeState)
	if state.depleted or nodes[state.model] ~= state then
		return
	end
	if not RateLimiter.allow(player, "GatherPick", 2, 2) then
		return
	end
	local root = aliveRoot(player)
	if root == nil or distanceTo(state, root.Position) > Config.INTERACT.DISTANCE + REACH_SLACK then
		return
	end
	harvest(player, state)
end

local function addPickPrompt(state: NodeState)
	local model = state.model
	local anchor = model.PrimaryPart
	if anchor == nil then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				anchor = d
				break
			end
		end
	end
	if anchor == nil then
		return
	end
	local old = anchor:FindFirstChild("PickPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickPrompt"
	prompt.ActionText = "Pick"
	prompt.ObjectText = state.kind.label
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = PICK_HOLD
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player)
		pick(player, state)
	end)
	-- Nothing to pick while it grows back.
	local function refresh()
		prompt.Enabled = model:GetAttribute("Depleted") ~= true
	end
	model:GetAttributeChangedSignal("Depleted"):Connect(refresh)
	refresh()
end

local function register(instance: Instance)
	-- Copies kept in ServerStorage (backups) aren't nodes.
	if not instance:IsA("Model") or nodes[instance] or not instance:IsDescendantOf(workspace) then
		return
	end
	local typeName = instance:GetAttribute("NodeType")
	local kind = if typeof(typeName) == "string" then Config.GATHERING.NODES[typeName] else nil
	if kind == nil then
		warn(`[Gathering] {instance:GetFullName()} has no valid NodeType attribute`)
		return
	end
	local boxCFrame, boxSize = reachBox(instance, kind)
	local state: NodeState = {
		model = instance,
		kind = kind,
		hitsLeft = kind.hits,
		lastHitAt = 0,
		depleted = false,
		token = 0,
		boxCFrame = boxCFrame,
		boxSize = boxSize,
	}
	nodes[instance] = state
	instance:SetAttribute("Depleted", false)
	local stages = kind.stages
	if stages then
		instance:SetAttribute("Stage", MATURE)
		-- Some of the forest starts the server still growing.
		if random:NextNumber() < STAGE_START_SHARE then
			local index = random:NextInteger(2, #stages)
			state.depleted = true
			state.token += 1
			instance:SetAttribute("Depleted", true)
			growThrough(state, index, random:NextNumber(0, stages[index].seconds))
		end
	end
	if kind.tool == HAND then
		addPickPrompt(state)
	end
end

local function unregister(instance: Instance)
	if instance:IsA("Model") then
		nodes[instance] = nil
	end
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
	local toolTier = if held then held.tier else 0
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
	if state == nil then
		return
	end
	if distanceTo(state, root.Position) > Config.GATHERING.REACH + REACH_SLACK then
		return
	end
	local kind = state.kind
	-- Fruit trees: an axe gets told why they can't be chopped down.
	if kind.chopNote and tool == "Axe" then
		notice(player, kind.chopNote)
		return
	end
	if kind.tool == HAND then
		return
	end
	if state.depleted then
		-- Trees stay in the way while they grow back, so say why (crops and
		-- ore vanish, nothing to swing at).
		if kind.stages then
			local stage = target:GetAttribute("Stage")
			notice(
				player,
				if typeof(stage) == "string"
					then GROWING_NOTES[stage] or STILL_GROWING
					else STILL_GROWING
			)
		elseif kind.chopNote then
			notice(player, `Nothing left on this {kind.label:lower()}. It grows back soon.`)
		end
		return
	end
	if tool ~= kind.tool then
		notice(player, `That needs {if kind.tool == "Axe" then "an" else "a"} {kind.tool:lower()}.`)
		return
	end
	local reach = Config.GATHERING.TIER_REACH
	if kind.tier > toolTier + reach then
		local needed = kind.tier - reach
		local metal = Config.TOOL_TIERS[needed]
		local what = if metal
			then `{metal:lower()} {kind.tool:lower()}`
			else `tier {needed} {kind.tool:lower()}`
		notice(player, `{kind.label} needs a {what} or better.`)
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
	if not harvest(player, state) then
		state.hitsLeft = 1
		gatherEvent:FireAllClients("hit", target, player)
	end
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
			state.token += 1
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
