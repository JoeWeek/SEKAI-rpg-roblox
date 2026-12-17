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
-- below. Too weak a tool, the wrong tool or a tree still growing back: the
-- swing tells you why it didn't work (a Notice).
--
-- Fruit trees are picked (sickle or hand) but can also be chopped down
-- with a strong enough axe (their `chop` in Config): the felling swing gives
-- logs plus the fruit still on the tree, and the tree grows back in stages
-- like an oak, its fruit with it.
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
--   Young     crops with `youngAt`: true once the cut plant shows young
--             again (still growing, not harvestable yet)
--
-- Forage with tool "Hand" (blackberries, elderberries, wild plums) isn't
-- swung at: it gets a "Pick" prompt on the interact key instead.
--
-- GatherEvent (server -> all clients):
--   ("swing", player)                       someone swung a tool
--   ("hit", node, player, chopping)          a node took a hit (chopping: an
--                                           axe on a fruit tree)
--   ("break", node, player, itemId, amount, felled)  a node broke; items fly
--                                           to player (felled: a tree came down)
--   ("collect", node, player, itemId, amount)  more items fly to player

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AnimSequences = require(script.Parent.Parent.Lib.AnimSequences)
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
-- Seconds between a felled fruit tree standing again and its fruit showing
-- (Client TreeController takes about this long to grow it back in).
local FRUIT_BACK_DELAY = 2.6

type NodeType = Config.GatherNodeType
type ChopSpec = Config.ChopSpec

type NodeState = {
	model: Model,
	kind: NodeType,
	hitsLeft: number,
	lastHitAt: number,
	depleted: boolean,
	-- Fruit trees: chopped down and growing back (`depleted` alone means
	-- picked bare), and the axe's progress.
	felled: boolean,
	chopHitsLeft: number,
	chopLastHitAt: number,
	token: number,
	boxCFrame: CFrame,
	boxSize: Vector3,
	-- `vanish` nodes: what each part collided with while standing.
	collide: { [BasePart]: boolean }?,
}

local GatheringService = {}

local nodes: { [Model]: NodeState } = {}
local lastSwing: { [Player]: number } = {}
-- Seconds one swing of each animated tool takes (its animation's length,
-- read at startup); other tools swing every SWING_COOLDOWN.
local swingLengths: { [string]: number } = {}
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

-- `vanish` nodes (coal rocks): the whole rock goes when it breaks, so it
-- stops being in the way, and comes back solid when it grows back.
local function setSolid(state: NodeState, solid: boolean)
	local collide = state.collide
	if collide == nil then
		return
	end
	for part, was in collide do
		part.CanCollide = solid and was
	end
end

local function regrow(state: NodeState, token: number)
	if state.token ~= token or nodes[state.model] ~= state then
		return
	end
	state.depleted = false
	state.hitsLeft = state.kind.hits
	setSolid(state, true)
	if state.kind.youngAt then
		state.model:SetAttribute("Young", nil)
	end
	local wasFelled = state.felled
	if state.kind.stages or wasFelled then
		state.model:SetAttribute("Stage", MATURE)
	end
	state.felled = false
	if state.kind.chop then
		state.chopHitsLeft = state.kind.chop.hits
	end
	if not wasFelled then
		state.model:SetAttribute("Depleted", false)
		return
	end
	-- A felled fruit tree: its fruit shows again once the tree has finished
	-- growing back in on screen (unless someone picked it meanwhile).
	task.delay(FRUIT_BACK_DELAY, function()
		if state.token == token and not state.depleted and nodes[state.model] == state then
			state.model:SetAttribute("Depleted", false)
		end
	end)
end

-- The stages a felled tree grows back through (an oak's, or a fruit
-- tree's chop).
local function stagesOf(kind: NodeType): { Config.GrowthStage }?
	return kind.stages or (if kind.chop then kind.chop.stages else nil)
end

-- Trees: steps through the growth stages from stage `index`; `skip` seconds
-- of that first stage have already passed (trees that start part-grown).
local function growThrough(state: NodeState, index: number, skip: number?)
	local stages = stagesOf(state.kind)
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
	setSolid(state, false)
	local wait = kind.regrow
	if kind.regrowMax then
		wait = random:NextNumber(kind.regrow, kind.regrowMax)
	end
	local youngAt = kind.youngAt
	if youngAt then
		-- Crops: partway through, the young plant shows where it was cut.
		task.delay(wait * youngAt, function()
			if state.token == token and state.depleted and nodes[state.model] == state then
				state.model:SetAttribute("Young", true)
			end
		end)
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

-- Fruit trees: the axe's felling swing. Gives the logs and the fruit still
-- on the tree, then the tree grows back in stages. False if no logs fit.
local function fell(player: Player, state: NodeState, chop: ChopSpec): boolean
	local kind = state.kind
	local logs = random:NextInteger(chop.amount[1], chop.amount[2])
	logs = math.min(logs, InventoryService.spaceFor(player, chop.item))
	if logs <= 0 or not InventoryService.give(player, chop.item, logs) then
		notice(player, "Your bag is full.")
		return false
	end
	SkillsService.grantXp(player, chop.skill, chop.xp)
	local fruit = 0
	if not state.depleted then
		fruit = random:NextInteger(kind.amount[1], kind.amount[2])
		fruit = math.min(fruit, InventoryService.spaceFor(player, kind.item))
		if fruit > 0 and not InventoryService.give(player, kind.item, fruit) then
			fruit = 0
		end
	end
	state.felled = true
	state.depleted = true
	state.token += 1 -- the fruit's own regrow timer no longer counts
	state.model:SetAttribute("Depleted", true)
	growThrough(state, 1)
	gatherEvent:FireAllClients("break", state.model, player, chop.item, logs, true)
	if fruit > 0 then
		gatherEvent:FireAllClients("collect", state.model, player, kind.item, fruit)
	end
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
	local collide: { [BasePart]: boolean }? = nil
	if kind.vanish then
		local saved = {}
		for _, d in instance:GetDescendants() do
			if d:IsA("BasePart") then
				saved[d] = d.CanCollide
			end
		end
		collide = saved
	end
	local state: NodeState = {
		model = instance,
		kind = kind,
		hitsLeft = kind.hits,
		lastHitAt = 0,
		depleted = false,
		felled = false,
		chopHitsLeft = if kind.chop then kind.chop.hits else 0,
		chopLastHitAt = 0,
		token = 0,
		boxCFrame = boxCFrame,
		boxSize = boxSize,
		collide = collide,
	}
	nodes[instance] = state
	instance:SetAttribute("Depleted", false)
	if kind.youngAt then
		instance:SetAttribute("Young", nil)
	end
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

-- Why a tree growing back can't be chopped yet.
local function growingNote(model: Model): string
	local stage = model:GetAttribute("Stage")
	return if typeof(stage) == "string"
		then GROWING_NOTES[stage] or STILL_GROWING
		else STILL_GROWING
end

-- True (and tells the player) if a tool of `toolTier` is too weak for a
-- resource of `tier`.
local function tooWeak(
	player: Player,
	label: string,
	tool: string,
	tier: number,
	toolTier: number
): boolean
	local reach = Config.GATHERING.TIER_REACH
	if tier <= toolTier + reach then
		return false
	end
	local needed = tier - reach
	local metal = Config.TOOL_TIERS[needed]
	local what = if metal then `{metal:lower()} {tool:lower()}` else `tier {needed} {tool:lower()}`
	notice(player, `{label} needs a {what} or better.`)
	return true
end

-- An axe swing at a fruit tree.
local function chopSwing(
	player: Player,
	state: NodeState,
	chop: ChopSpec,
	toolTier: number,
	now: number
)
	local model = state.model
	if state.felled then
		notice(player, growingNote(model))
		return
	end
	if tooWeak(player, state.kind.label, chop.tool, chop.tier, toolTier) then
		return
	end
	if now - state.chopLastHitAt > Config.GATHERING.HEAL_AFTER then
		state.chopHitsLeft = chop.hits
	end
	state.chopLastHitAt = now
	state.chopHitsLeft -= 1
	if state.chopHitsLeft > 0 then
		gatherEvent:FireAllClients("hit", model, player, true)
		return
	end
	if not fell(player, state, chop) then
		state.chopHitsLeft = 1
		gatherEvent:FireAllClients("hit", model, player, true)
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
	local interval = swingLengths[tool] or Config.GATHERING.SWING_COOLDOWN
	if now - (lastSwing[player] or 0) < interval * 0.8 then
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
	local chop = kind.chop
	if chop and tool == chop.tool then
		chopSwing(player, state, chop, toolTier, now)
		return
	end
	if kind.tool == HAND then
		return
	end
	if state.depleted then
		-- Trees stay in the way while they grow back, so say why (crops and
		-- ore vanish, nothing to swing at).
		if kind.stages or state.felled then
			notice(player, growingNote(target))
		elseif chop then
			notice(player, `Nothing left on this {kind.label:lower()}. It grows back soon.`)
		end
		return
	end
	if tool ~= kind.tool then
		notice(player, `That needs {if kind.tool == "Axe" then "an" else "a"} {kind.tool:lower()}.`)
		return
	end
	if tooWeak(player, kind.label, kind.tool, kind.tier, toolTier) then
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
	for tool, id in Config.GATHERING.SWING_ANIMATIONS do
		task.spawn(function()
			local sequence = AnimSequences.fetch(id)
			if sequence then
				local length = AnimSequences.length(sequence)
				sequence:Destroy()
				if length > 0 then
					swingLengths[tool] = length
				end
			end
		end)
	end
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
