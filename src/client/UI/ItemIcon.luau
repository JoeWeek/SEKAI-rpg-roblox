--!strict
-- ItemIcon: 3D pictures in the UI, drawn with ViewportFrames.
--
--   ItemIcon.weapon(viewport, weaponModel)   a sword tilted like an RPG icon
--   ItemIcon.item(viewport, def)             any item (see Shared/Items/ItemModels)
--   ItemIcon.avatar(viewport, character)     your character, standing
--
-- Each draws a copy of the real model, so whatever the player holds or
-- wears is what shows. None updates by itself: call again when the model
-- changes.
--
-- The viewport's camera ends up with its Focus on the item's middle, so a
-- window can turn it round the item.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)

local ItemIcon = {}

local ICON_FOV = 30
local AVATAR_FOV = 30
local AVATAR_TURN = math.rad(160) -- three-quarter view

-- Things a picture doesn't need (and scripts it must not run).
local function strip(model: Instance, keepJoints: boolean)
	for _, d in model:GetDescendants() do
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("Sound")
			or d:IsA("ParticleEmitter")
			or d:IsA("Trail")
			or d:IsA("Beam")
			or d:IsA("Constraint")
			or (not keepJoints and (d:IsA("JointInstance") or d:IsA("WeldConstraint")))
		then
			d:Destroy()
		end
	end
end

local function freshCamera(viewport: ViewportFrame, fov: number): Camera
	for _, child in viewport:GetChildren() do
		if child:IsA("Model") or child:IsA("WorldModel") or child:IsA("Camera") then
			child:Destroy()
		end
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = fov
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return camera
end

-- How wide `part` reaches along axis `axis` of `space`.
local function extentAlong(space: CFrame, part: BasePart, axis: Vector3): number
	local rel = space:ToObjectSpace(part.CFrame)
	return math.abs(rel.RightVector:Dot(axis)) * part.Size.X
		+ math.abs(rel.UpVector:Dot(axis)) * part.Size.Y
		+ math.abs(rel.LookVector:Dot(axis)) * part.Size.Z
end

-- Draws a weapon model (one with a "Handle" part, blade up +Y) tilted 45
-- degrees with its flat side to the camera. Returns false if it can't.
function ItemIcon.weapon(viewport: ViewportFrame, source: Model): boolean
	local camera = freshCamera(viewport, ICON_FOV)
	local clone = source:Clone()
	strip(clone, false)
	local handle = clone:FindFirstChild("Handle", true)
	if handle == nil or not handle:IsA("BasePart") then
		clone:Destroy()
		return false
	end
	local space = handle.CFrame

	-- Turn the blade's wide side towards the camera (which looks along Z).
	local turn = CFrame.identity
	local blade = clone:FindFirstChild("Blade", true)
	if blade and blade:IsA("BasePart") then
		local wideX = extentAlong(space, blade, Vector3.xAxis)
		local wideZ = extentAlong(space, blade, Vector3.zAxis)
		if wideZ > wideX then
			turn = CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	local place = CFrame.Angles(0, 0, math.rad(-45)) * turn * space:Inverse()

	local parts: { BasePart } = {}
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	local center = Vector3.zero
	for _, part in parts do
		part.Anchored = true
		part.CFrame = place * part.CFrame
		center += part.Position
	end
	if #parts == 0 then
		clone:Destroy()
		return false
	end
	center /= #parts
	local radius = 0.5
	for _, part in parts do
		if part.Transparency < 1 then
			radius = math.max(radius, (part.Position - center).Magnitude + part.Size.Magnitude / 2)
		end
	end
	local distance = radius / math.sin(math.rad(ICON_FOV / 2)) * 0.8
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0, distance), center)
	camera.Focus = CFrame.new(center)
	clone.Parent = viewport
	return true
end

-- How non-weapon items are turned: a little from above and to the side.
local ITEM_TURN = CFrame.Angles(math.rad(18), math.rad(-28), 0)

-- Draws any item: weapons like ItemIcon.weapon, everything else turned
-- three-quarters and fitted to the frame. Returns false if the item has no
-- look (show something else instead).
function ItemIcon.item(viewport: ViewportFrame, def: ItemDefs.ItemDef): boolean
	if def.weapon then
		local weapon = Weapons.get(def.weapon)
		if weapon == nil then
			freshCamera(viewport, ICON_FOV)
			return false
		end
		local model = ItemModels.weapon(weapon)
		local ok = ItemIcon.weapon(viewport, model)
		model:Destroy()
		return ok
	end
	local camera = freshCamera(viewport, ICON_FOV)
	local model = ItemModels.build(def)
	if model == nil then
		return false
	end
	strip(model, false)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	model:PivotTo(ITEM_TURN * model:GetPivot())
	local box, size = model:GetBoundingBox()
	local radius = math.max(size.Magnitude / 2, 0.3)
	local distance = radius / math.sin(math.rad(ICON_FOV / 2)) * 0.9
	camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(0, 0, distance), box.Position)
	camera.Focus = CFrame.new(box.Position)
	model.Parent = viewport
	return true
end

-- Draws the player's character standing (no animation pose), turned a
-- little to the side.
function ItemIcon.avatar(viewport: ViewportFrame, character: Model): boolean
	local camera = freshCamera(viewport, AVATAR_FOV)
	local wasArchivable = character.Archivable
	character.Archivable = true
	local clone = character:Clone() :: Model?
	character.Archivable = wasArchivable
	if clone == nil then
		return false
	end
	strip(clone, true)
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local root = clone:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end

	local world = Instance.new("WorldModel")
	world.Parent = viewport
	clone.Parent = world
	clone:PivotTo(CFrame.Angles(0, AVATAR_TURN, 0))

	local box, size = clone:GetBoundingBox()
	local center = box.Position
	local distance = (size.Y / 2) / math.tan(math.rad(AVATAR_FOV / 2)) * 1.12
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, size.Y * 0.04, distance), center)
	return true
end

return ItemIcon
