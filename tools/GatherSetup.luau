--!strict
-- GatherSetup: turns the place's trees and field crops into gathering
-- nodes (see Config.GATHERING.NODES and Server/Systems/GatheringService).
-- Lives in the place as ServerStorage.ItemKit.GatherSetup; this file is the
-- master copy (not synced by Rojo). Run it from the command bar:
--
--   local S = require(game.ServerStorage.ItemKit.GatherSetup:Clone())
--   S.prepareTrees()    every OakMed / OakSml on the map, wherever it is
--   S.prepareFields()   every plant in Scenery.CropFields.Wheat / Corn
--
-- Both are safe to run again: what's already set up is only refreshed. Run
-- them after anything that adds trees or crops (the village generator's
-- scatterTrees, ItemKit.Fields fillWheat / fillCorn).
--
-- Trees: the trunk mesh is renamed "Trunk" (reach and aim measure it), the
-- model gets its NodeType (OakSml = "Oak", OakMed = "OldOak"), the
-- "GatherNode" tag and Atomic streaming. The trunk mesh stops colliding
-- and an invisible "Collider" cylinder stands in the trunk instead, so the
-- tree is solid without its branches' boxes blocking the way. The client
-- (TreeController) keeps a grown-down copy of the Collider solid while a
-- felled tree grows back, so saplings and young trees are solid too.
--
-- Field crops: each plant ("Body" mesh in a 64-stud chunk) is put in its
-- own Model with NodeType "Wheat" or "Corn" and the tag; the mesh is
-- renamed "Crop", the part the gathering code hides and grows back.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local TAG = "GatherNode"

local S = {}

-- Model name -> node type.
S.TREE_TYPES = {
	OakSml = "Oak",
	OakMed = "OldOak",
}

-- The collider is as thick as the trunk measured SLICE_HEIGHT studs above
-- the mesh's bottom (rays on a grid find it: the trunk mesh's box also
-- holds the branches, and the trunk is rarely in its middle), plus PADDING,
-- and never thinner than MIN_WIDTH.
S.SLICE_HEIGHT = 1.5
S.PADDING = 0.3
S.MIN_WIDTH = 1
S.FALLBACK_SHARE = 0.12 -- of the box's narrow side, if no ray hits
-- Collider height: this share of the trunk box, but at least MIN_HEIGHT
-- (taller than a jump, so nobody stands on top of it).
S.HEIGHT_SHARE = 0.45
S.MIN_HEIGHT = 11

local function trunkOf(model: Model): BasePart?
	local named = model:FindFirstChild("Trunk")
	if named and named:IsA("BasePart") then
		return named
	end
	-- The mill-pack oaks: the trunk mesh is the model's one direct MeshPart
	-- (the leaves are its children).
	for _, child in model:GetChildren() do
		if child:IsA("MeshPart") then
			return child
		end
	end
	return nil
end

local function groundUnder(position: Vector3, from: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local hit =
		Workspace:Raycast(Vector3.new(position.X, from, position.Z), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position.Y else nil
end

-- The trunk's middle and thickness at height `y`: rays across it on a
-- quarter-stud grid, from all four sides.
local function sliceAt(trunk: BasePart, y: number): (Vector3?, number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { trunk }
	local centre = trunk.Position
	local half = math.max(trunk.Size.X, trunk.Size.Z) / 2 + 1
	local low = Vector3.one * math.huge
	local high = -Vector3.one * math.huge
	local hits = 0
	for offset = -half, half, 0.25 do
		for _, sign in { 1, -1 } do
			local alongX = Workspace:Raycast(
				Vector3.new(centre.X - sign * half, y, centre.Z + offset),
				Vector3.new(sign * 2 * half, 0, 0),
				params
			)
			local alongZ = Workspace:Raycast(
				Vector3.new(centre.X + offset, y, centre.Z - sign * half),
				Vector3.new(0, 0, sign * 2 * half),
				params
			)
			for _, hit in { alongX, alongZ } do
				if hit then
					low = low:Min(hit.Position)
					high = high:Max(hit.Position)
					hits += 1
				end
			end
		end
	end
	if hits == 0 then
		return nil, 0
	end
	local span = high - low
	return (low + high) / 2, math.max(span.X, span.Z)
end

-- Adds (or refits) the invisible trunk collider of a tree model.
function S.addCollider(model: Model): BasePart?
	local trunk = trunkOf(model)
	if trunk == nil then
		warn(`[GatherSetup] {model:GetFullName()} has no trunk`)
		return nil
	end
	local size = trunk.Size
	local bottom = trunk.Position.Y - size.Y / 2
	local middle, thickness = sliceAt(trunk, bottom + S.SLICE_HEIGHT)
	local at = middle or trunk.Position
	if middle == nil then
		thickness = math.min(size.X, size.Z) * S.FALLBACK_SHARE
	end
	local width = math.max(S.MIN_WIDTH, thickness + S.PADDING)
	local footY = groundUnder(at, bottom + 8) or bottom
	local height = math.max(S.MIN_HEIGHT, size.Y * S.HEIGHT_SHARE)
	local collider = model:FindFirstChild("Collider")
	if collider == nil or not collider:IsA("Part") then
		local made = Instance.new("Part")
		made.Name = "Collider"
		made.Shape = Enum.PartType.Cylinder
		made.Transparency = 1
		made.Anchored = true
		made.CanCollide = true
		made.CanQuery = false
		made.CanTouch = false
		made.CastShadow = false
		made.Massless = true
		made.Parent = model
		collider = made
	end
	local part = collider :: Part
	part.Size = Vector3.new(height, width, width)
	-- A cylinder's length runs along its X axis: stand it up.
	part.CFrame = CFrame.new(at.X, footY + height / 2, at.Z) * CFrame.Angles(0, 0, math.rad(90))
	trunk.CanCollide = false
	return part
end

-- Makes one tree model a choppable, solid gathering node.
function S.prepareTree(model: Model, nodeType: string)
	local trunk = trunkOf(model)
	if trunk == nil then
		warn(`[GatherSetup] {model:GetFullName()} has no trunk`)
		return
	end
	trunk.Name = "Trunk"
	if model:GetAttribute("NodeType") == nil then
		model:SetAttribute("NodeType", nodeType)
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	if not CollectionService:HasTag(model, TAG) then
		CollectionService:AddTag(model, TAG)
	end
	S.addCollider(model)
end

-- Every oak on the map. Returns how many were set up.
function S.prepareTrees(): number
	local count = 0
	for _, d in Workspace:GetDescendants() do
		if d:IsA("Model") then
			local nodeType = S.TREE_TYPES[d.Name]
			local tagged = d:GetAttribute("NodeType")
			if tagged == "Oak" or tagged == "OldOak" then
				nodeType = tagged :: string
			end
			if nodeType then
				S.prepareTree(d, nodeType)
				count += 1
				if count % 50 == 0 then
					task.wait()
				end
			end
		end
	end
	return count
end

-- Every plant in the decorative crop fields. Returns how many were wrapped.
function S.prepareFields(): number
	local fields = Workspace:FindFirstChild("Scenery")
		and Workspace.Scenery:FindFirstChild("CropFields")
	if fields == nil then
		return 0
	end
	local count = 0
	for _, nodeType in { "Wheat", "Corn" } do
		local folder = fields:FindFirstChild(nodeType)
		if folder == nil then
			continue
		end
		for _, chunk in folder:GetChildren() do
			for _, body in chunk:GetChildren() do
				if body:IsA("BasePart") then
					local plant = Instance.new("Model")
					plant.Name = nodeType .. "Plant"
					plant:SetAttribute("NodeType", nodeType)
					body.Name = "Crop"
					body.Parent = plant
					plant.WorldPivot = body.CFrame
					CollectionService:AddTag(plant, TAG)
					plant.Parent = chunk
					count += 1
				end
			end
			task.wait()
		end
	end
	return count
end

return S
