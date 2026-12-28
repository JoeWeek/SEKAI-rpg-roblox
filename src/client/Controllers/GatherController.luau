--!strict
-- GatherController: swinging a held tool, and how gathering nodes look.
--
--   * Left click (or the Attack button) while a tool is in your hand
--     (Player attribute "HeldItem") swings it instead of the sword
--     (CombatController passes the button here, see press). Hold it to
--     keep swinging. The swing aims at the nearest node in front of
--     you within reach and tells the server (GatherSwing), which decides
--     (and sends a Notice when the tool is wrong or too weak). Trees can
--     be aimed at while they grow back, so the server can say why they
--     can't be chopped. Fruit trees take a sickle (or a hand) for their
--     fruit and an axe to chop them down.
--     The pickaxe, axe and sickle play Joseph's animations
--     (Config.GATHERING.SWING_ANIMATIONS) and land on their "hit" marker;
--     a dodge or putting the tool away mid-swing stops it (cancelSwing).
--   * Hits: the node wobbles and chips fly off. Breaks: the node vanishes and
--     what it gave flies to the player who broke it, "+2 Copper Ore" pops up
--     over them. Everyone on the server sees it all.
--   * A node's Depleted attribute (set by the server) hides its resource
--     parts here (the whole rock for `vanish` nodes, the ore rocks); when it
--     turns false they grow back in. Crops with `youngAt` show a young,
--     unripe plant while their "Young" attribute is set (its template is
--     ReplicatedStorage.PlaceAssets.Crops.<NodeType>Young), and the ripe
--     plant grows back up out of it.
--   * Breaks pull what they gave into the player (the telekinesis pull).
--     A felled tree's logs rise off its trunk once it has hit the ground.
--   * Trees (node types with growth stages) are drawn by TreeController:
--     a hit makes the tree shudder, the felling swing topples it.
--   * Hand-picked forage (tool "Hand") isn't aimed at; the server gives it
--     a Pick prompt.
--
-- Display and input only. The server (GatheringService) checks every swing.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local combatFolder = script.Parent.Parent:WaitForChild("Combat")
combatFolder:WaitForChild("MoveAnimator")
script.Parent.Parent:WaitForChild("Movement"):WaitForChild("MoveSpeed")
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Theme", "HudEvents" } do
	uiFolder:WaitForChild(name)
end
local MoveAnimator = require(script.Parent.Parent.Combat.MoveAnimator)
local MoveSpeed = require(script.Parent.Parent.Movement.MoveSpeed)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Theme = require(script.Parent.Parent.UI.Theme)
local TreeController = require(script.Parent.TreeController)
local WindController = require(script.Parent.WindController)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

type NodeType = Config.GatherNodeType

type Node = {
	model: Model,
	kind: NodeType,
	typeName: string,
	home: CFrame, -- the model's pivot, to put it back after a wobble
	parts: { BasePart }, -- what vanishes and grows back
	sizes: { [BasePart]: Vector3 },
	homes: { [BasePart]: CFrame },
	base: Vector3?, -- crops and vanishing rocks: the ground point they grow up from
	chipColor: Color3, -- what flies off a hit
	-- Crops with `youngAt`: the ripe plant's size and facing (the young one
	-- is sized and turned from them), and the young plant while it shows.
	ripeSize: Vector3?,
	ripeYaw: number,
	young: Model?,
	boxPart: BasePart?, -- the part that counts for reach (a tree's Collider)
	-- The reach box, measured once (nodes don't move; a wobble puts them
	-- back), and the radius of a ball around it for a quick distance check.
	boxCFrame: CFrame,
	boxSize: Vector3,
	radius: number,
	growToken: number,
	remeasure: boolean, -- a measure is queued (parts streamed in)
	connections: { RBXScriptConnection },
}

local TAG = "GatherNode"
-- In front of you: the node's direction is within this many degrees of
-- where your character faces.
local AIM_ANGLE = 75
local FLY_TIME = 0.7
local MAX_FLYING = 4 -- item models flying per break
local CHIP_COUNT = 5
local HAND = "Hand"
local WOOD_CHIP = Color3.fromRGB(168, 128, 84)

local player = Players.LocalPlayer
local random = Random.new()

local GatherController = {}

local nodes: { [Model]: Node } = {}
local swingRemote: RemoteEvent
local holding = false -- left click held with a tool out
local nextSwingAt = 0
-- The swing animations, loaded on the character they were loaded for.
local swingAnimations: { [string]: Animation } = {}
local swingTracks: { [string]: AnimationTrack } = {}
local swingTracksFor: Model? = nil
local swingWatch: { RBXScriptConnection } = {} -- the swing's hit marker
local swingToken = 0 -- bumped by every swing, landing and cancel
local swingPlays = 0 -- bumped by every swing and cancel
-- Nodes this client just hit itself: skip the server's echo of the wobble.
local predicted: { [Model]: number } = {}
local fxFolder: Folder? = nil

local function getFxFolder(): Folder
	local current = fxFolder
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "GatherFx"
	made.Parent = Workspace
	fxFolder = made
	return made
end

-- The tool kind ("Pickaxe", "Sickle"...) `who` holds, if any.
local function toolOf(who: Player): string?
	local id = who:GetAttribute("HeldItem")
	if typeof(id) ~= "string" then
		return nil
	end
	local def = ItemDefs.get(id)
	return if def then def.tool else nil
end

-- The tier of the tool in hand (0 if none).
local function heldTier(): number
	local id = player:GetAttribute("HeldItem")
	local def = if typeof(id) == "string" then ItemDefs.get(id) else nil
	return if def then def.tier else 0
end

local function heldTool(): string?
	return toolOf(player)
end

local function aliveRoot(): (Model?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	return character, root
end

-- Node visuals -----------------------------------------------------------------

-- The parts that vanish when it breaks: every part for `vanish` nodes.
local function resourceParts(model: Model, kind: NodeType): { BasePart }
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (kind.vanish or kind.parts == nil or d.Name == kind.parts) then
			table.insert(list, d)
		end
	end
	return list
end

-- What flies off a hit: the colour of the resource itself (the coal, not
-- the rock it sits in).
local function resourceColor(model: Model, kind: NodeType): Color3
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (kind.parts == nil or d.Name == kind.parts) then
			return d.Color
		end
	end
	return Theme.SILVER
end

-- Young crops --------------------------------------------------------------------

local YOUNG_GROW_TIME = 1.4
local cropsFolder: Instance? = nil
local youngFolder: Folder? = nil

local function getYoungFolder(): Folder
	local current = youngFolder
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "YoungCrops"
	made.Parent = Workspace
	youngFolder = made
	return made
end

-- The young plant's template for a node type (PlaceAssets.Crops.<type>Young).
-- Its WidthShare/HeightShare attributes size it against the ripe plant.
local function youngTemplate(typeName: string): Model?
	if cropsFolder == nil then
		local assets = ReplicatedStorage:FindFirstChild("PlaceAssets")
		cropsFolder = if assets then assets:FindFirstChild("Crops") else nil
	end
	local folder = cropsFolder
	local found = if folder then folder:FindFirstChild(`{typeName}Young`) else nil
	return if found and found:IsA("Model") then found else nil
end

-- The young plant's height as a share of the ripe one (the ripe plant grows
-- back from there).
local function youngShare(node: Node): number
	local template = youngTemplate(node.typeName)
	local share = if template then template:GetAttribute("HeightShare") else nil
	return if typeof(share) == "number" then share else 0.55
end

local function removeYoung(node: Node)
	local young = node.young
	if young then
		node.young = nil
		young:Destroy()
	end
end

-- A young plant where the ripe one was cut: the template stretched to the
-- ripe plant's footprint and a share of its height, facing the way the
-- ripe one did (either way round: corn pairs stand along their row), and
-- grown up out of the soil.
local function showYoung(node: Node)
	local template = youngTemplate(node.typeName)
	local base = node.base
	local ripe = node.ripeSize
	if template == nil or base == nil or ripe == nil or node.young then
		return
	end
	local young = template:Clone()
	young.Name = "Young"
	local cframe, size = young:GetBoundingBox()
	local width = young:GetAttribute("WidthShare")
	local height = young:GetAttribute("HeightShare")
	local w = if typeof(width) == "number" then width else 0.85
	local h = if typeof(height) == "number" then height else 0.55
	local stretch = Vector3.new(ripe.X * w / size.X, ripe.Y * h / size.Y, ripe.Z * w / size.Z)
	local bottom = cframe * CFrame.new(0, -size.Y / 2, 0)
	local spin = CFrame.Angles(
		0,
		node.ripeYaw + random:NextInteger(0, 1) * math.pi + random:NextNumber(-0.2, 0.2),
		0
	)
	local placed: { [BasePart]: { size: Vector3, offset: CFrame } } = {}
	for _, d in young:GetDescendants() do
		if d:IsA("BasePart") then
			-- Stretch in the template's own axes, then stand it on the base.
			local offset = bottom:ToObjectSpace(d.CFrame)
			local scaled = CFrame.new(offset.Position * stretch) * offset.Rotation
			local localSize = d.CFrame.Rotation:Inverse() * (bottom.Rotation * stretch)
			local partSize = d.Size
				* Vector3.new(math.abs(localSize.X), math.abs(localSize.Y), math.abs(localSize.Z))
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			placed[d] = { size = partSize, offset = scaled }
		end
	end
	young.Parent = getYoungFolder()
	node.young = young
	local root = CFrame.new(base) * spin
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.clamp((os.clock() - started) / YOUNG_GROW_TIME, 0, 1)
		if node.young ~= young or young.Parent == nil then
			if connection then
				connection:Disconnect()
			end
			return
		end
		local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local scale = 0.2 + 0.8 * eased
		for part, spot in placed do
			part.Size = spot.size * scale
			part.CFrame = root * CFrame.new(spot.offset.Position * scale) * spot.offset.Rotation
			part.LocalTransparencyModifier = 1 - math.min(1, alpha * 3)
		end
		if alpha >= 1 and connection then
			connection:Disconnect()
		end
	end)
end

local function setHidden(node: Node, hidden: boolean)
	for _, part in node.parts do
		part.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

-- Grows the node back in: whole-model nodes (crops) rise from a sprout,
-- resource parts (ore, berries, fruit) swell back from small.
-- Sizes the resource parts to `scale` of their real size. Crops (growsUp)
-- shrink toward the ground under them, so growing back rises out of the
-- soil; everything else shrinks in place.
local function scaleParts(node: Node, scale: number)
	local base = node.base
	for _, part in node.parts do
		local size: Vector3? = node.sizes[part]
		local home: CFrame? = node.homes[part]
		if size == nil or home == nil then
			continue
		end
		part.Size = size * scale
		if base then
			part.CFrame = CFrame.new(base + (home.Position - base) * scale) * home.Rotation
		end
	end
end

-- `from`: the share of its size it starts at (where a young crop was),
-- else it grows from a sprout and fades in.
local function growBack(node: Node, from: number?)
	node.growToken += 1
	local token = node.growToken
	local started = os.clock()
	local duration = 1.2
	local start = from or 0.15
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.clamp((os.clock() - started) / duration, 0, 1)
		if node.growToken ~= token or node.model.Parent == nil then
			if connection then
				connection:Disconnect()
			end
			return
		end
		local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		scaleParts(node, start + (1 - start) * eased)
		for _, part in node.parts do
			part.LocalTransparencyModifier = if from then 0 else 1 - math.min(1, alpha * 3)
		end
		if alpha >= 1 then
			scaleParts(node, 1)
			for _, part in node.parts do
				part.LocalTransparencyModifier = 0
			end
			if connection then
				connection:Disconnect()
			end
		end
	end)
end

-- Crops: the young plant shows while the node is cut and "Young".
local function refreshYoung(node: Node)
	local model = node.model
	if model:GetAttribute("Depleted") == true and model:GetAttribute("Young") == true then
		showYoung(node)
	else
		removeYoung(node)
	end
end

local function refreshDepleted(node: Node, animate: boolean)
	if node.model:GetAttribute("Depleted") == true then
		node.growToken += 1
		scaleParts(node, 1)
		setHidden(node, true)
		refreshYoung(node)
		return
	end
	-- The ripe crop grows up out of the young one.
	local from = if node.young then youngShare(node) else nil
	removeYoung(node)
	if animate then
		growBack(node, from)
	else
		setHidden(node, false)
	end
end

-- Where it grows from, the ripe crop's size and facing, the reach box and
-- the chip colour, from the parts this client has.
local function measure(node: Node)
	local model, kind = node.model, node.kind
	if kind.growsUp or kind.vanish then
		local cframe, size = model:GetBoundingBox()
		node.base = cframe.Position - Vector3.new(0, size.Y / 2, 0)
	end
	-- the ripe crop itself (not the stubble under it), in its own axes
	local ripe = if kind.youngAt then node.parts[1] else nil
	local ripeHome = if ripe then node.homes[ripe] else nil
	if ripe and ripeHome then
		node.ripeSize = node.sizes[ripe]
		local _, yaw = ripeHome:ToEulerAnglesYXZ()
		node.ripeYaw = yaw
	end
	local boxPart = if kind.box then model:FindFirstChild(kind.box, true) else nil
	if boxPart and boxPart:IsA("BasePart") then
		node.boxPart = boxPart
		node.boxCFrame, node.boxSize = boxPart.CFrame, boxPart.Size
	else
		node.boxPart = nil
		node.boxCFrame, node.boxSize = model:GetBoundingBox()
	end
	node.radius = node.boxSize.Magnitude / 2
	node.chipColor = resourceColor(model, kind)
end

-- With streaming on, a node's parts can reach this client after the node
-- does (and leave and come back as new parts): keep its lists in step, so a
-- mined-out rock still hides.
local function partAdded(node: Node, d: Instance)
	if not d:IsA("BasePart") then
		return
	end
	local kind = node.kind
	if
		not kind.stages
		and not node.sizes[d]
		and (kind.vanish or kind.parts == nil or d.Name == kind.parts)
	then
		table.insert(node.parts, d)
		node.sizes[d] = d.Size
		node.homes[d] = d.CFrame
		if node.model:GetAttribute("Depleted") == true then
			d.LocalTransparencyModifier = 1
		end
	end
	if not node.remeasure then
		node.remeasure = true
		task.defer(function()
			node.remeasure = false
			if nodes[node.model] == node then
				measure(node)
			end
		end)
	end
end

local function partRemoved(node: Node, d: Instance)
	if not d:IsA("BasePart") or not node.sizes[d] then
		return
	end
	node.sizes[d] = nil
	node.homes[d] = nil
	local index = table.find(node.parts, d)
	if index then
		table.remove(node.parts, index)
	end
end

local function register(instance: Instance)
	if not instance:IsA("Model") or nodes[instance] then
		return
	end
	local typeName = instance:GetAttribute("NodeType")
	local kind = if typeof(typeName) == "string" then Config.GATHERING.NODES[typeName] else nil
	if kind == nil then
		return
	end
	-- Trees: TreeController draws the stages, nothing to hide here.
	local parts: { BasePart } = if kind.stages then {} else resourceParts(instance, kind)
	local sizes = {}
	local homes = {}
	for _, part in parts do
		sizes[part] = part.Size
		homes[part] = part.CFrame
	end
	local node: Node = {
		model = instance,
		kind = kind,
		typeName = typeName :: string,
		home = instance:GetPivot(),
		parts = parts,
		sizes = sizes,
		homes = homes,
		base = nil,
		chipColor = Theme.SILVER,
		ripeSize = nil,
		ripeYaw = 0,
		young = nil,
		boxPart = nil,
		boxCFrame = CFrame.identity,
		boxSize = Vector3.zero,
		radius = 0,
		growToken = 0,
		remeasure = false,
		connections = {},
	}
	measure(node)
	nodes[instance] = node
	table.insert(
		node.connections,
		instance.DescendantAdded:Connect(function(d)
			partAdded(node, d)
		end)
	)
	table.insert(
		node.connections,
		instance.DescendantRemoving:Connect(function(d)
			partRemoved(node, d)
		end)
	)
	table.insert(
		node.connections,
		instance:GetAttributeChangedSignal("Depleted"):Connect(function()
			refreshDepleted(node, true)
		end)
	)
	if kind.youngAt then
		table.insert(
			node.connections,
			instance:GetAttributeChangedSignal("Young"):Connect(function()
				refreshYoung(node)
			end)
		)
	end
	refreshDepleted(node, false)
end

local function unregister(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local node = nodes[instance]
	if node then
		node.growToken += 1
		removeYoung(node)
		for _, connection in node.connections do
			connection:Disconnect()
		end
		nodes[instance] = nil
	end
end

-- Effects ----------------------------------------------------------------------

-- `chopping`: an axe on a fruit tree (wood chips, not fruit).
local function chipColor(node: Node, chopping: boolean?): Color3
	if node.kind.stages or chopping then
		return WOOD_CHIP
	end
	return node.chipColor
end

-- The box that counts for reach and aim: a tree's Collider, else the whole
-- model (measured when it registered).
local function nodeBox(node: Node): (CFrame, Vector3)
	return node.boxCFrame, node.boxSize
end

-- A quick wobble: the whole node shakes and settles back. Trees shudder
-- instead (TreeController).
local function wobble(node: Node)
	if node.kind.stages or node.kind.chop then
		TreeController.shake(node.model)
		return
	end
	local model = node.model
	local home = node.home
	local started = os.clock()
	-- the wind keeps its hands off the leaves meanwhile
	WindController.pause(model, 0.35)
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t >= 0.25 or model.Parent == nil then
			model:PivotTo(home)
			if connection then
				connection:Disconnect()
			end
			return
		end
		local strength = (1 - t / 0.25) * 0.12
		local angle = math.sin(t * 60) * strength
		if node.kind.parts == nil then
			-- crops sway from their base
			model:PivotTo(home * CFrame.Angles(angle, 0, angle * 0.6))
		else
			model:PivotTo(
				home * CFrame.new(math.sin(t * 70) * strength, 0, math.cos(t * 55) * strength)
			)
		end
	end)
end

local function chips(position: Vector3, color: Color3, count: number)
	local folder = getFxFolder()
	for _ = 1, count do
		local chip = Instance.new("Part")
		chip.Size = Vector3.one * random:NextNumber(0.2, 0.4)
		chip.Color = color
		chip.Material = Enum.Material.SmoothPlastic
		chip.CanCollide = false
		chip.CanQuery = false
		chip.CanTouch = false
		chip.CastShadow = false
		chip.CFrame = CFrame.new(position)
			* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), 0)
		chip.AssemblyLinearVelocity = Vector3.new(
			random:NextNumber(-10, 10),
			random:NextNumber(10, 20),
			random:NextNumber(-10, 10)
		)
		chip.Parent = folder
		TweenService:Create(chip, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		task.delay(0.6, chip.Destroy, chip)
	end
end

local function nodeCentre(node: Node): Vector3
	if node.boxPart then
		-- a trunk: chest height off its foot (the Collider is a cylinder on
		-- its side, turned upright, so measure its height in the world)
		local cframe, size = nodeBox(node)
		local halfHeight = (
			math.abs(cframe.RightVector.Y) * size.X
			+ math.abs(cframe.UpVector.Y) * size.Y
			+ math.abs(cframe.LookVector.Y) * size.Z
		) / 2
		return cframe.Position + Vector3.new(0, -halfHeight + 3.5, 0)
	end
	local cframe, size = node.model:GetBoundingBox()
	return cframe.Position + Vector3.new(0, -size.Y * 0.15, 0)
end

-- Sounds -----------------------------------------------------------------------

-- What a tool makes hitting a node, by the tool it takes.
local HIT_SOUNDS: { [string]: string } = {
	Pickaxe = "PickHit",
	Axe = "Chop",
	Sickle = "CropCut",
	Hand = "Forage",
}

local function hitSound(node: Node)
	local name = HIT_SOUNDS[node.kind.tool]
	if name then
		Sfx.playAt(name, nodeCentre(node))
	end
end

-- The last hit: rock splits, the last stalks come away. (A felled tree's
-- crack and crash are TreeController's.)
local function breakSound(node: Node)
	local tool = node.kind.tool
	if tool == "Pickaxe" then
		Sfx.playAt("RockBreak", nodeCentre(node))
	elseif tool == "Sickle" then
		Sfx.playAt("CropCut", nodeCentre(node), { volume = 1.2, pitch = 0.92 })
	elseif tool == "Hand" then
		Sfx.playAt("Forage", nodeCentre(node), { volume = 1.2 })
	end
end

-- "+2 Copper Ore" rising over a character.
local function floatText(character: Model, text: string, color: Color3)
	local head = character:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "GatherText"
	gui.Size = UDim2.fromOffset(240, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextColor3 = color
	label.TextSize = 20
	label.FontFace = Theme.FONT_HEAVY
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
	gui.Adornee = head
	gui.Parent = head
	TweenService:Create(gui, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0),
	}):Play()
	TweenService:Create(
		label,
		TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
	task.delay(1.4, gui.Destroy, gui)
end

-- A small copy of the item that hops up from `from` and flies into the
-- character, as if pulled there.
local function flyItem(itemId: string, from: Vector3, character: Model, delay: number)
	local def = ItemDefs.get(itemId)
	local model = if def then ItemModels.build(def) else nil
	if model == nil then
		local block = Instance.new("Part")
		block.Size = Vector3.one * 0.5
		block.Color = Theme.SILVER
		local holder = Instance.new("Model")
		block.Parent = holder
		holder.PrimaryPart = block
		model = holder
	end
	local flying = model :: Model
	for _, d in flying:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	local _, size = flying:GetBoundingBox()
	local biggest = math.max(size.X, size.Y, size.Z)
	if biggest > 0 then
		flying:ScaleTo(flying:GetScale() * math.min(1, 1.2 / biggest))
	end
	local spin = random:NextNumber(4, 7)
	local side = Vector3.new(random:NextNumber(-1.5, 1.5), 0, random:NextNumber(-1.5, 1.5))
	flying:PivotTo(CFrame.new(from))

	task.delay(delay, function()
		flying.Parent = getFxFolder()
		Sfx.playAt("ItemPull", from)
		local started = os.clock()
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - started) / FLY_TIME, 0, 1)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root == nil or not root:IsA("BasePart") or flying.Parent == nil then
				flying:Destroy()
				if connection then
					connection:Disconnect()
				end
				return
			end
			-- Up and out first, then pulled in, faster and faster.
			local target = root.Position + Vector3.new(0, 0.5, 0)
			local peak = from + side + Vector3.new(0, 3.5, 0)
			local pull = t * t
			local a = from:Lerp(peak, math.min(1, t * 2.2))
			local position = a:Lerp(target, pull)
			local shrink = if t > 0.75 then 1 - (t - 0.75) / 0.25 else 1
			flying:PivotTo(CFrame.new(position) * CFrame.Angles(0, t * spin * 3, t * spin))
			for _, d in flying:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1 - shrink
				end
			end
			if t >= 1 then
				flying:Destroy()
				if connection then
					connection:Disconnect()
				end
			end
		end)
	end)
end

-- A tree just felled here: where its trunk will lie and when it lands.
type Felling = { points: { Vector3 }, landsAt: number }
local fellings: { [Model]: Felling } = {}

-- What a break gave, pulled into `who` from `source` (the telekinesis pull).
-- From a felled tree (`felling`) the items rise off its trunk once it
-- has landed instead.
local function collect(
	source: Vector3,
	who: Player,
	itemId: string,
	amount: number,
	felling: Felling?
)
	local character = who.Character
	if character == nil then
		return
	end
	local start = if felling then math.max(0, felling.landsAt - os.clock()) + 0.15 else 0
	local gap = if felling then 0.14 else 0.08
	for index = 1, math.min(amount, MAX_FLYING) do
		local from = source
		if felling and #felling.points > 0 then
			from = felling.points[(index - 1) % #felling.points + 1]
		end
		flyItem(itemId, from, character, start + (index - 1) * gap)
	end
	if who == player then
		local def = ItemDefs.get(itemId)
		local name = if def then def.name else itemId
		local color = if def then Theme.RARITY_COLORS[def.rarity] or Theme.TEXT else Theme.TEXT
		task.delay(start + FLY_TIME * 0.8, floatText, character, `+{amount} {name}`, color)
		task.delay(start + FLY_TIME * 0.8, Sfx.play, "ItemCollect", nil)
	end
end

-- Swinging ---------------------------------------------------------------------

for tool, id in Config.GATHERING.SWING_ANIMATIONS do
	local animation = Instance.new("Animation")
	animation.Name = `{tool}Swing`
	animation.AnimationId = id
	swingAnimations[tool] = animation
end

-- `tool`'s swing animation on the character, loaded once per character.
-- Nil if the tool has none (it swings with the code-made arm swing).
local function swingTrackFor(character: Model, tool: string): AnimationTrack?
	local animation: Animation? = swingAnimations[tool]
	if animation == nil then
		return nil
	end
	if swingTracksFor ~= character then
		table.clear(swingTracks)
		swingTracksFor = character
	end
	local cached = swingTracks[tool]
	if cached then
		return cached
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if animator == nil then
		return nil
	end
	-- Looped stays as exported (a change made here wouldn't reach other
	-- players); each swing is stopped when its time is up instead.
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	swingTracks[tool] = track
	return track
end

local function clearSwingWatch()
	for _, connection in swingWatch do
		connection:Disconnect()
	end
	table.clear(swingWatch)
end

-- Plays the swing for `tool`. Returns its track if it's Joseph's animation
-- (played on our own character, so Roblox shows it to everyone else too).
local function playSwing(character: Model, tool: string): AnimationTrack?
	local track = swingTrackFor(character, tool)
	if track == nil then
		MoveAnimator.play(character, "ToolSwing")
		return nil
	end
	if track.IsPlaying then
		track:Stop(0)
	end
	track:Play(0.05)
	return track
end

-- Can `node` be swung at now with `tool`? Standing nodes can. Trees growing
-- back, and fruit trees picked bare, can too: the server answers with why
-- nothing happens. An axe always aims at a fruit tree.
local function aimable(model: Model, node: Node, tool: string): boolean
	local kind = node.kind
	local chop = kind.chop
	if chop and tool == chop.tool then
		return true
	end
	if kind.tool == HAND then
		return false
	end
	if model:GetAttribute("Depleted") == true then
		return kind.stages ~= nil or chop ~= nil
	end
	return true
end

-- Will this swing land (so the hit can show before the server answers)?
-- `chopping` is true for an axe on a fruit tree.
local function willHit(node: Node, tool: string): (boolean, boolean)
	local kind = node.kind
	local reach = heldTier() + Config.GATHERING.TIER_REACH
	local chop = kind.chop
	if chop and tool == chop.tool then
		local stage = node.model:GetAttribute("Stage")
		return chop.tier <= reach and (stage == nil or stage == "Mature"), true
	end
	return kind.tool == tool and kind.tier <= reach and node.model:GetAttribute("Depleted") ~= true,
		false
end

-- The nearest node within reach in front of the character that `tool` can
-- be swung at.
local function findTarget(root: BasePart, tool: string): Node?
	local position = root.Position
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z).Unit
	local cosLimit = math.cos(math.rad(AIM_ANGLE))
	local best: Node? = nil
	local bestDistance = math.huge
	local reach = Config.GATHERING.REACH
	for model, node in nodes do
		local cframe, size = nodeBox(node)
		-- Quick check first: there are thousands of crops.
		if (cframe.Position - position).Magnitude - node.radius > reach then
			continue
		end
		if model.Parent == nil or not aimable(model, node, tool) then
			continue
		end
		local localPoint = cframe:PointToObjectSpace(position)
		local half = size / 2
		local nearest = Vector3.new(
			math.clamp(localPoint.X, -half.X, half.X),
			math.clamp(localPoint.Y, -half.Y, half.Y),
			math.clamp(localPoint.Z, -half.Z, half.Z)
		)
		local distance = (localPoint - nearest).Magnitude
		if distance > reach then
			continue
		end
		local toward = cframe.Position - position
		local flat = Vector3.new(toward.X, 0, toward.Z)
		-- Standing inside the node's box counts as facing it.
		if flat.Magnitude > 0.5 and distance > 0.5 and flat.Unit:Dot(flatLook) < cosLimit then
			continue
		end
		if distance < bestDistance then
			bestDistance = distance
			best = node
		end
	end
	return best
end

local function swing()
	local now = os.clock()
	if now < nextSwingAt or HudEvents.openWindow ~= nil then
		return
	end
	local character, root = aliveRoot()
	local tool = heldTool()
	if character == nil or root == nil or tool == nil then
		return
	end

	local target = findTarget(root, tool)
	if target then
		-- Turn to face what we're swinging at.
		local centre = nodeBox(target).Position
		local flat = Vector3.new(centre.X, root.Position.Y, centre.Z)
		if (flat - root.Position).Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(root.Position, flat)
		end
	end

	swingToken += 1
	local token = swingToken
	clearSwingWatch()
	-- The tool lands: tell the server, and show our own hit straight away
	-- (the server's echo is skipped). Not if the swing was cut short or
	-- the tool put away meanwhile.
	local function land()
		if token ~= swingToken or heldTool() ~= tool then
			return
		end
		swingToken += 1
		clearSwingWatch()
		local model = if target then target.model else nil
		swingRemote:FireServer(model)
		-- Show our own hit straight away; the server's echo is skipped.
		if target and model then
			local lands, chopping = willHit(target, tool)
			if lands then
				predicted[model] = os.clock()
				wobble(target)
				hitSound(target)
				chips(nodeCentre(target), chipColor(target, chopping), CHIP_COUNT)
			end
		end
	end

	local track = playSwing(character, tool)
	local length = Config.GATHERING.SWING_COOLDOWN
	if track and track.Length > 0 then
		-- Joseph's animation: it lands on its hit marker (or, if the marker
		-- is missing, when it ends), and the next swing waits for the end.
		length = track.Length
		swingWatch = AnimEvents.onEvent(track, Config.GATHERING.HIT_EVENT, land)
		table.insert(swingWatch, track.Stopped:Connect(land))
	else
		task.delay(Config.GATHERING.HIT_DELAY, land)
	end
	nextSwingAt = now + length

	-- Slowed while it plays; then it stops (some are exported looped),
	-- unless the next swing has already taken over.
	swingPlays += 1
	local play = swingPlays
	if track then
		MoveSpeed.set("Gather", Config.GATHERING.SWING_SLOW)
	end
	task.delay(length, function()
		if swingPlays ~= play then
			return
		end
		MoveSpeed.set("Gather", nil)
		if track and track.IsPlaying then
			track:Stop(0.15)
		end
	end)
end

-- Stops a tool swing in progress (a dodge): its hit won't land.
function GatherController.cancelSwing()
	swingToken += 1
	swingPlays += 1
	clearSwingWatch()
	MoveSpeed.set("Gather", nil)
	for _, track in swingTracks do
		if track.IsPlaying then
			track:Stop(0.1)
		end
	end
end

-- True while a tool (not the sword) is in the local player's hand.
function GatherController.isHolding(): boolean
	return heldTool() ~= nil
end

-- The attack button (left click, ButtonX, the phone's Attack button):
-- CombatController hands it here while a tool is in hand. `down` is
-- press/release; holding it keeps swinging.
function GatherController.press(down: boolean)
	if heldTool() == "Rod" then
		-- A fishing rod casts and reels instead (FishingController).
		holding = false
		local onRod = GatherController.onRodPress
		if onRod then
			onRod(down)
		end
		return
	end
	holding = down and heldTool() ~= nil
	if holding then
		swing()
	end
end

-- Set by FishingController: gets the attack button while a rod is in hand.
GatherController.onRodPress = nil :: ((down: boolean) -> ())?

-- Items flying from `source` into a player, with "+1 Perch" over them
-- (FishingController uses it for catches).
GatherController.collect = function(source: Vector3, who: Player, itemId: string, amount: number)
	collect(source, who, itemId, amount)
end

-- Server events ----------------------------------------------------------------

local function onGatherEvent(kind: string, ...: any)
	if kind == "swing" then
		-- Someone else swung. Joseph's animations reach us from Roblox on
		-- their own; the code-made swing is played here.
		local who = ...
		if typeof(who) ~= "Instance" or not who:IsA("Player") or who == player then
			return
		end
		local tool = toolOf(who)
		local animated: Animation? = if tool then swingAnimations[tool] else nil
		local character = who.Character
		if character and tool and animated == nil then
			MoveAnimator.play(character, "ToolSwing")
		end
	elseif kind == "hit" or kind == "break" then
		-- hit: (model, who, chopping?); break: (model, who, itemId, amount, felled?)
		local model, who, third, amount, felled = ...
		local itemId = if kind == "break" then third else nil
		local chopping = (kind == "hit" and third == true) or felled == true
		if typeof(model) ~= "Instance" then
			return -- not streamed in here
		end
		local node = nodes[model :: Model]
		if node == nil then
			return
		end
		local mine = who == player
			and predicted[node.model] ~= nil
			and os.clock() - predicted[node.model] < 1
		if not mine then
			wobble(node)
			hitSound(node)
			chips(nodeCentre(node), chipColor(node, chopping), CHIP_COUNT)
		end
		if kind == "break" and typeof(who) == "Instance" and typeof(itemId) == "string" then
			local centre = nodeCentre(node)
			breakSound(node)
			chips(centre, chipColor(node, chopping), CHIP_COUNT + 3)
			local felling: Felling? = nil
			if node.kind.stages or felled == true then
				local landsIn, trunk = TreeController.fell(node.model, who :: Player)
				if landsIn and trunk then
					local made: Felling = { points = trunk, landsAt = os.clock() + landsIn }
					fellings[node.model] = made
					felling = made
					task.delay(landsIn + 3, function()
						if fellings[node.model] == made then
							fellings[node.model] = nil
						end
					end)
				end
			end
			collect(
				centre,
				who :: Player,
				itemId,
				if typeof(amount) == "number" then amount else 1,
				felling
			)
		end
	elseif kind == "collect" then
		local source, who, itemId, amount = ...
		if
			typeof(source) ~= "Instance"
			or typeof(who) ~= "Instance"
			or typeof(itemId) ~= "string"
		then
			return
		end
		local position = if source:IsA("BasePart")
			then source.Position
			elseif source:IsA("Model") then source:GetPivot().Position
			else nil
		if position then
			collect(
				position,
				who :: Player,
				itemId,
				if typeof(amount) == "number" then amount else 1,
				if source:IsA("Model") then fellings[source] else nil
			)
		end
	end
end

function GatherController.start()
	swingRemote = Remotes.get("GatherSwing")
	Remotes.get("GatherEvent").OnClientEvent:Connect(onGatherEvent)

	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	for _, instance in CollectionService:GetTagged(TAG) do
		register(instance)
	end

	-- Taking a tool out loads its swing, so the first click swings at once.
	-- Putting it away stops a swing in progress.
	player:GetAttributeChangedSignal("HeldItem"):Connect(function()
		holding = false
		GatherController.cancelSwing()
		local character = player.Character
		local tool = heldTool()
		if character and tool then
			swingTrackFor(character, tool)
		end
	end)
	task.spawn(function()
		local list = {}
		for _, animation in swingAnimations do
			table.insert(list, animation)
		end
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)

	-- Holding the button keeps swinging.
	RunService.Heartbeat:Connect(function()
		if holding then
			swing()
		end
		local now = os.clock()
		for model, at in predicted do
			if now - at > 2 then
				predicted[model] = nil
			end
		end
	end)
end

return GatherController
