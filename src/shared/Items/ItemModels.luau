--!strict
-- Builds the 3D model of an item, for its Inventory icon, for a dropped
-- item lying on the ground, and for a tool held in the hand.
--
--   ItemModels.weapon(weapon)  a weapon's model (its Assets model, or parts)
--   ItemModels.build(def)      any item's model, or nil if it has no look
--   ItemModels.part(spec)      one part of a part-built look
--
-- Where a look comes from, first match wins:
--   1. weapons: <assets> > Weapons > <weapon asset>, else the weapon's
--      parts (see Weapons)
--   2. <assets> > Items > <item id> (a Model you make, e.g. in the
--      ModelBank place)
--   3. the item's part-built `icon` (see IconShapes)
--
-- <assets> is ReplicatedStorage > Assets (the repo's assets/ folder, synced
-- by Rojo), then ReplicatedStorage > PlaceAssets, a folder kept in the place
-- itself. Models made of MeshParts go in PlaceAssets, because Rojo can't
-- sync a MeshPart's mesh.
--
-- Every model comes back unanchored with nothing welded; the caller
-- anchors or welds it. Its first part (a weapon's or tool's grip) is named
-- "Handle" and is the PrimaryPart.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IconShapes = require(script.Parent.IconShapes)
local ItemTypes = require(script.Parent.ItemTypes)
local Weapons = require(script.Parent.Weapons)

type ItemDef = ItemTypes.ItemDef

local ItemModels = {}

ItemModels.ROOT_PART = "Handle"

local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

-- Where item and weapon models are kept, in the order they're searched:
-- the repo's assets (Rojo), then the place's own (MeshPart models).
local ASSET_ROOTS = { "Assets", "PlaceAssets" }

-- <root> > `folderName` > `name` from the first root that has it.
local function findAsset(folderName: string, name: string): Instance?
	for _, rootName in ASSET_ROOTS do
		local root = ReplicatedStorage:FindFirstChild(rootName)
		local folder = if root then root:FindFirstChild(folderName) else nil
		local found = if folder then folder:FindFirstChild(name) else nil
		if found then
			return found
		end
	end
	return nil
end

local function makePart(shape: string?): BasePart
	if shape == "Wedge" then
		return Instance.new("WedgePart")
	end
	local part = Instance.new("Part")
	part.Shape = SHAPES[shape or "Block"] or Enum.PartType.Block
	return part
end

-- A weapon built from its `parts` list (offsets from the Handle).
local function weaponFromParts(weapon: Weapons.Weapon): Model
	local model = Instance.new("Model")
	for _, spec in weapon.parts do
		local part = makePart(spec.shape)
		part.Name = spec.name
		part.Size = spec.size
		part.CFrame = spec.offset
		part.Color = spec.color
		part.Material = spec.material
		part.Reflectance = spec.reflectance or 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
	end
	return model
end

-- The weapon's model from Assets > Weapons, if it has one there with a
-- Handle.
local function weaponAsset(weapon: Weapons.Weapon): Model?
	if weapon.asset == nil then
		return nil
	end
	local source = findAsset("Weapons", weapon.asset)
	if source == nil or not source:IsA("Model") then
		warn(`[Weapons] asset "{weapon.asset}" for {weapon.id} not found, using parts`)
		return nil
	end
	local handle = source:FindFirstChild(Weapons.ROOT_PART, true)
	if handle == nil or not handle:IsA("BasePart") then
		warn(`[Weapons] asset "{weapon.asset}" has no part named Handle, using parts`)
		return nil
	end
	return source:Clone()
end

-- A weapon's model, blade up +Y from its Handle.
function ItemModels.weapon(weapon: Weapons.Weapon): Model
	local model = weaponAsset(weapon) or weaponFromParts(weapon)
	model.PrimaryPart = model:FindFirstChild(Weapons.ROOT_PART, true) :: BasePart?
	return model
end

function ItemModels.part(spec: IconShapes.IconPart): BasePart
	local part = makePart(spec.shape)
	part.Size = spec.size
	part.CFrame = spec.offset
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.Transparency = spec.transparency or 0
	part.Reflectance = spec.reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if spec.shape == "Ellipsoid" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	return part
end

local function fromLook(def: ItemDef): Model?
	local look = def.icon
	if look == nil or #look == 0 then
		return nil
	end
	local model = Instance.new("Model")
	for index, spec in look do
		local part = ItemModels.part(spec)
		part.Name = if index == 1 then ItemModels.ROOT_PART else `Part{index}`
		part.Parent = model
		if index == 1 then
			model.PrimaryPart = part
		end
	end
	return model
end

local function fromAsset(def: ItemDef): Model?
	local source = findAsset("Items", def.id)
	if source == nil or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	local handle = model:FindFirstChild(ItemModels.ROOT_PART, true)
	if handle and handle:IsA("BasePart") then
		model.PrimaryPart = handle
	elseif model.PrimaryPart == nil then
		model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true)
	end
	return model
end

-- The item's model, or nil if it has no look (the Inventory then shows a
-- gem in its rarity colour).
function ItemModels.build(def: ItemDef): Model?
	local model: Model? = nil
	if def.weapon then
		local weapon = Weapons.get(def.weapon)
		model = if weapon then ItemModels.weapon(weapon) else nil
	else
		model = fromAsset(def) or fromLook(def)
	end
	if model then
		model.Name = def.id
		model:SetAttribute("ItemId", def.id)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.Massless = true
				d.CastShadow = false
			elseif d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
	end
	return model
end

-- Welds every part of `model` to its PrimaryPart, so moving that moves
-- the whole model.
function ItemModels.weldTogether(model: Model)
	local root = model.PrimaryPart
	if root == nil then
		return
	end
	-- Plain Welds with the offset written in, not WeldConstraints: a
	-- WeldConstraint takes its offset from wherever the parts are when it
	-- switches on, and a Motor6D can move the root before that happens
	-- (the parts then stay stuck apart).
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = d
			weld.C0 = root.CFrame:ToObjectSpace(d.CFrame)
			weld.Parent = d
		end
	end
end

return ItemModels
