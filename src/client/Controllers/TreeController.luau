--!strict
-- TreeController: how choppable trees look as they grow (every oak, and the
-- fruit trees, which an axe can also bring down).
--
-- The server (GatheringService) gives every tree node a "Stage" attribute:
--   Mature   the real tree, standing (the only stage an axe works on)
--   Stump    just felled: the real tree is hidden here and a stump drawn
--   Sapling  a little copy of the tree comes up where the stump was
--   Young    the copy grows to about half size
-- and back to Mature, when the copy grows to full size and the real tree
-- takes its place again. Each change grows smoothly. The hidden real tree
-- stops colliding here, but the tree stays solid at every stage: the stump
-- collides, and a sapling or young tree gets an invisible post sized like
-- the real tree's "Collider" (the cylinder in every trunk, see
-- tools/GatherSetup) shrunk with the copy, never smaller than a sapling
-- you could step over.
--
--   TreeController.fell(model, who)  the felling swing: a copy of the tree
--                                    topples away from whoever felled it;
--                                    returns when it lands and points
--                                    along its fallen trunk (where the
--                                    logs are pulled up from)
--   TreeController.shake(model)      a hit: the crown shudders
--
-- Display only; the server decides everything.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WindController = require(script.Parent.WindController)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local TAG = "GatherNode"
local MATURE = "Mature"
local COLLIDER = "Collider"
-- The growing tree's post is at least this wide and tall (studs), so a
-- sapling can't be stepped or jumped over.
local MIN_SOLID_WIDTH = 0.8
local MIN_SOLID_HEIGHT = 7.5
local SAPLING_HEIGHT = 4.5 -- studs
local YOUNG_SCALE = 0.45
local GROW_TIME = 2.2
local FALL_TIME = 1.7
local FALL_ANGLE = math.rad(84)
local FADE_DELAY = 0.6
local FADE_TIME = 1.2

local BARK = Color3.fromRGB(78, 61, 46)
local CUT = Color3.fromRGB(186, 152, 106)
local RING = Color3.fromRGB(150, 114, 78)
local LEAF_BITS = Color3.fromRGB(86, 104, 60)

type Tree = {
	model: Model,
	foot: Vector3, -- ground point under the trunk
	height: number, -- full-grown height
	trunkWidth: number,
	colliderHeight: number, -- the full-grown tree's Collider
	fruit: string?, -- fruit trees: the fruit parts' name (left off copies)
	stage: string,
	scale: number, -- the stand-in's current size (1 = full grown)
	standIn: Model?,
	solid: Part?, -- the growing copy's post
	stump: Model?,
	token: number,
	saved: { [BasePart]: { collide: boolean, query: boolean } },
	connection: RBXScriptConnection?,
}

local TreeController = {}

local trees: { [Model]: Tree } = {}
local fxFolder: Folder? = nil
local random = Random.new()

local function getFolder(): Folder
	local current = fxFolder
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "TreeFx"
	made.Parent = Workspace
	fxFolder = made
	return made
end

local function kindOf(model: Model): Config.GatherNodeType?
	local typeName = model:GetAttribute("NodeType")
	return if typeof(typeName) == "string" then Config.GATHERING.NODES[typeName] else nil
end

local function isTree(model: Model): boolean
	local kind = kindOf(model)
	return kind ~= nil and (kind.stages ~= nil or kind.chop ~= nil)
end

-- A plain copy of the tree's parts: no tags (so the wind leaves it alone),
-- no prompts, nothing that collides (the Collider is left out: see
-- setSolid), no fruit (it went to whoever felled it). Pivot at the foot.
local function copyOf(tree: Tree): Model
	local copy = Instance.new("Model")
	copy.Name = "TreeCopy"
	for _, d in tree.model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= COLLIDER and d.Name ~= tree.fruit then
			local part = d:Clone()
			for _, child in part:GetChildren() do
				if not child:IsA("SurfaceAppearance") and not child:IsA("SpecialMesh") then
					child:Destroy()
				end
			end
			for _, tag in part:GetTags() do
				part:RemoveTag(tag)
			end
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.LocalTransparencyModifier = 0
			part.Parent = copy
		end
	end
	copy.WorldPivot = CFrame.new(tree.foot)
	return copy
end

local function buildStump(tree: Tree): Model
	local stump = Instance.new("Model")
	stump.Name = "Stump"
	local width = tree.trunkWidth
	local height = math.clamp(width * 0.3, 0.8, 1.6)
	local function part(
		name: string,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material
	)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material
		p.Anchored = true
		-- the stump is solid (its thin cut rings don't need to be)
		p.CanCollide = name == "Bark" or name == "Flare"
		p.CanQuery = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = stump
		return p
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local base = CFrame.new(tree.foot)
	part(
		"Bark",
		Vector3.new(height + 0.6, width, width),
		base * CFrame.new(0, height / 2 - 0.3, 0) * upright,
		BARK,
		Enum.Material.Wood
	)
	part(
		"Flare",
		Vector3.new(0.5, width * 1.25, width * 1.25),
		base * CFrame.new(0, 0, 0) * upright,
		BARK,
		Enum.Material.Wood
	)
	part(
		"Cut",
		Vector3.new(0.06, width * 0.9, width * 0.9),
		base * CFrame.new(0, height, 0) * upright,
		CUT,
		Enum.Material.Wood
	)
	part(
		"Ring",
		Vector3.new(0.07, width * 0.55, width * 0.55),
		base * CFrame.new(0, height, 0) * upright,
		RING,
		Enum.Material.Wood
	)
	part(
		"Heart",
		Vector3.new(0.08, width * 0.22, width * 0.22),
		base * CFrame.new(0, height, 0) * upright,
		CUT,
		Enum.Material.Wood
	)
	stump.WorldPivot = base
	return stump
end

-- Shows or hides the real tree. A fruit tree's fruit is left hidden when the
-- tree comes back: GatherController grows it in when the server says so.
local function setRealShown(tree: Tree, shown: boolean)
	for _, d in tree.model:GetDescendants() do
		if d:IsA("BasePart") then
			if shown then
				local saved = tree.saved[d]
				if saved then
					d.CanCollide = saved.collide
					d.CanQuery = saved.query
				end
				if d.Name ~= tree.fruit then
					d.LocalTransparencyModifier = 0
				end
			else
				if tree.saved[d] == nil then
					tree.saved[d] = { collide = d.CanCollide, query = d.CanQuery }
				end
				d.CanCollide = false
				d.CanQuery = false
				d.LocalTransparencyModifier = 1
			end
		end
	end
end

local function targetScale(tree: Tree, stage: string): number
	if stage == "Sapling" then
		return math.clamp(SAPLING_HEIGHT / tree.height, 0.05, 0.4)
	elseif stage == "Young" then
		return YOUNG_SCALE
	elseif stage == MATURE then
		return 1
	end
	return 0
end

-- The invisible post that keeps a growing tree solid, sized for `scale`.
local function setSolid(tree: Tree, scale: number)
	local solid = tree.solid
	if solid == nil then
		local made = Instance.new("Part")
		made.Name = "GrowingCollider"
		made.Shape = Enum.PartType.Cylinder
		made.Transparency = 1
		made.Anchored = true
		made.CanCollide = true
		made.CanQuery = false
		made.CanTouch = false
		made.CastShadow = false
		made.Parent = getFolder()
		tree.solid = made
		solid = made
	end
	local part = solid :: Part
	local height = math.max(MIN_SOLID_HEIGHT, tree.colliderHeight * scale)
	local width = math.max(MIN_SOLID_WIDTH, tree.trunkWidth * scale)
	part.Size = Vector3.new(height, width, width)
	part.CFrame = CFrame.new(tree.foot + Vector3.new(0, height / 2, 0))
		* CFrame.Angles(0, 0, math.rad(90))
end

local function setStandInScale(tree: Tree, scale: number)
	local standIn = tree.standIn
	if standIn then
		standIn:ScaleTo(math.max(scale, 0.01))
		setSolid(tree, scale)
	end
	tree.scale = scale
end

local function clearStandIn(tree: Tree)
	if tree.standIn then
		tree.standIn:Destroy()
		tree.standIn = nil
	end
	if tree.solid then
		tree.solid:Destroy()
		tree.solid = nil
	end
end

local function clearStump(tree: Tree, animate: boolean)
	local stump = tree.stump
	if stump == nil then
		return
	end
	tree.stump = nil
	if not animate then
		stump:Destroy()
		return
	end
	-- sinks into the ground as the sapling comes up
	for _, d in stump:GetDescendants() do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(1.2), {
				CFrame = d.CFrame - Vector3.new(0, 1.8, 0),
				Transparency = 1,
			}):Play()
		end
	end
	task.delay(1.3, stump.Destroy, stump)
end

-- Grows the stand-in from its current size to `to`, then runs `done`.
local function growTo(tree: Tree, to: number, done: (() -> ())?)
	tree.token += 1
	local token = tree.token
	local from = tree.scale
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		if tree.token ~= token or tree.standIn == nil then
			if connection then
				connection:Disconnect()
			end
			return
		end
		local alpha = math.clamp((os.clock() - started) / GROW_TIME, 0, 1)
		local eased =
			TweenService:GetValue(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		setStandInScale(tree, from + (to - from) * eased)
		if alpha >= 1 then
			if connection then
				connection:Disconnect()
			end
			if done then
				done()
			end
		end
	end)
end

local function applyStage(tree: Tree, animate: boolean)
	local raw = tree.model:GetAttribute("Stage")
	local stage = if typeof(raw) == "string" then raw else MATURE
	local previous = tree.stage
	tree.stage = stage
	if stage == MATURE then
		if animate and tree.standIn and previous ~= MATURE then
			-- grow the copy to full size, then swap the real tree back in
			growTo(tree, 1, function()
				clearStandIn(tree)
				setRealShown(tree, true)
			end)
		else
			tree.token += 1
			clearStandIn(tree)
			clearStump(tree, false)
			setRealShown(tree, true)
		end
		return
	end

	setRealShown(tree, false)
	if stage == "Stump" then
		tree.token += 1
		clearStandIn(tree)
		if tree.stump == nil then
			local stump = buildStump(tree)
			stump.Parent = getFolder()
			tree.stump = stump
		end
		return
	end

	-- Sapling or Young: a copy of the tree, small.
	clearStump(tree, animate)
	local target = targetScale(tree, stage)
	if tree.standIn == nil then
		local copy = copyOf(tree)
		copy.Parent = getFolder()
		tree.standIn = copy
		setStandInScale(tree, if animate then 0.02 else target)
	end
	if animate then
		growTo(tree, target)
	else
		tree.token += 1
		setStandInScale(tree, target)
	end
end

-- The ground under the trunk, the tree's height, how thick the trunk is and
-- how tall its Collider is.
local function measure(model: Model): (Vector3, number, number, number)
	local cframe, size = model:GetBoundingBox()
	local trunk = model:FindFirstChild("Trunk", true)
	local collider = model:FindFirstChild(COLLIDER)
	local centre = cframe.Position
	local bottom = cframe.Position.Y - size.Y / 2
	local width = math.min(size.X, size.Z) * 0.12
	local colliderHeight = MIN_SOLID_HEIGHT
	if collider and collider:IsA("BasePart") then
		-- measured from the real trunk (an upright cylinder: length along X)
		centre = collider.Position
		width = collider.Size.Y
		colliderHeight = collider.Size.X
	elseif trunk and trunk:IsA("BasePart") then
		local tcf, tsize = trunk.CFrame, trunk.Size
		centre = tcf.Position
		width = math.min(tsize.X, tsize.Z) * 0.3
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local hit = Workspace:Raycast(
		Vector3.new(centre.X, bottom + 8, centre.Z),
		Vector3.new(0, -30, 0),
		params
	)
	local footY = if hit then hit.Position.Y else bottom
	local height = cframe.Position.Y + size.Y / 2 - footY
	return Vector3.new(centre.X, footY, centre.Z),
		math.max(height, 1),
		math.clamp(width, 0.9, 5),
		colliderHeight
end

local function register(instance: Instance)
	if not instance:IsA("Model") or trees[instance] or not isTree(instance) then
		return
	end
	local foot, height, width, colliderHeight = measure(instance)
	local kind = kindOf(instance)
	local tree: Tree = {
		model = instance,
		foot = foot,
		height = height,
		trunkWidth = width,
		colliderHeight = colliderHeight,
		fruit = if kind and kind.chop then kind.parts else nil,
		stage = MATURE,
		scale = 1,
		standIn = nil,
		solid = nil,
		stump = nil,
		token = 0,
		saved = {},
		connection = nil,
	}
	trees[instance] = tree
	tree.connection = instance:GetAttributeChangedSignal("Stage"):Connect(function()
		applyStage(tree, true)
	end)
	applyStage(tree, false)
end

local function unregister(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local tree = trees[instance]
	if tree == nil then
		return
	end
	trees[instance] = nil
	tree.token += 1
	if tree.connection then
		tree.connection:Disconnect()
	end
	clearStandIn(tree)
	clearStump(tree, false)
end

local function leafBurst(position: Vector3, count: number)
	local folder = getFolder()
	for _ = 1, count do
		local bit = Instance.new("Part")
		bit.Size = Vector3.new(random:NextNumber(0.3, 0.6), 0.05, random:NextNumber(0.3, 0.6))
		bit.Color = LEAF_BITS:Lerp(Color3.fromRGB(120, 112, 60), random:NextNumber(0, 0.5))
		bit.Material = Enum.Material.SmoothPlastic
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CastShadow = false
		bit.CFrame = CFrame.new(
			position
				+ Vector3.new(
					random:NextNumber(-4, 4),
					random:NextNumber(0, 3),
					random:NextNumber(-4, 4)
				)
		) * CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), 0)
		bit.AssemblyLinearVelocity = Vector3.new(
			random:NextNumber(-8, 8),
			random:NextNumber(6, 14),
			random:NextNumber(-8, 8)
		)
		bit.Parent = folder
		TweenService:Create(bit, TweenInfo.new(1.4), { Transparency = 1 }):Play()
		task.delay(1.4, bit.Destroy, bit)
	end
end

-- The felling swing: a copy of the full tree topples away from `who` and
-- fades into the ground, while the stump stays. Returns the seconds until
-- it hits the ground and points along the trunk as it will lie there, for
-- the logs to rise from; nil if this tree isn't drawn here.
function TreeController.fell(model: Model, who: Player?): (number?, { Vector3 }?)
	local tree = trees[model]
	if tree == nil then
		return nil, nil
	end
	local copy = copyOf(tree)
	local away = Vector3.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1))
	local character = if who then who.Character else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local flat = Vector3.new(tree.foot.X - root.Position.X, 0, tree.foot.Z - root.Position.Z)
		if flat.Magnitude > 0.1 then
			away = flat
		end
	end
	if away.Magnitude < 0.01 then
		away = Vector3.xAxis
	end
	away = away.Unit
	local axis = Vector3.new(0, 1, 0):Cross(away).Unit
	local hinge = CFrame.new(tree.foot)
	copy.Parent = getFolder()
	Sfx.playAt("TreeCrack", tree.foot + Vector3.new(0, 4, 0))
	-- Where the logs lie: the trunk, from just past the stump to under the
	-- crown, a little above the ground.
	local lying = CFrame.fromAxisAngle(axis, FALL_ANGLE)
	local trunk: { Vector3 } = {}
	for _, share in { 0.14, 0.3, 0.22, 0.38 } do
		table.insert(
			trunk,
			tree.foot + lying * Vector3.new(0, tree.height * share, 0) + Vector3.new(0, 0.8, 0)
		)
	end

	local started = os.clock()
	local landed = false
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if copy.Parent == nil then
			if connection then
				connection:Disconnect()
			end
			return
		end
		local fall = math.clamp(t / FALL_TIME, 0, 1)
		-- slow at first, then faster and faster, with a small bounce at the end
		local angle = FALL_ANGLE * fall * fall
		if fall >= 1 then
			local after = t - FALL_TIME
			angle = FALL_ANGLE - math.abs(math.sin(after * 9)) * math.exp(-after * 6) * 0.06
			if not landed then
				landed = true
				local top = hinge
					* CFrame.fromAxisAngle(axis, FALL_ANGLE)
					* Vector3.new(0, tree.height * 0.6, 0)
				leafBurst(top, 14)
				Sfx.playAt("TreeLand", top)
				Sfx.playAt("TreeLeaves", top)
			end
		end
		copy:PivotTo(hinge * CFrame.fromAxisAngle(axis, angle))
		local fadeStart = FALL_TIME + FADE_DELAY
		if t > fadeStart then
			local fade = math.clamp((t - fadeStart) / FADE_TIME, 0, 1)
			for _, d in copy:GetChildren() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = fade
				end
			end
			if fade >= 1 then
				copy:Destroy()
				if connection then
					connection:Disconnect()
				end
			end
		end
	end)
	return FALL_TIME, trunk
end

-- A hit: the crown shudders.
function TreeController.shake(model: Model)
	WindController.shake(model)
end

function TreeController.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	for _, instance in CollectionService:GetTagged(TAG) do
		register(instance)
	end
end

return TreeController
