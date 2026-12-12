--!strict
-- Builds placeholder enemy models out of plain parts (no assets needed).
-- Every model has a Humanoid (for the name + health bar), a "Head" and an
-- invisible HumanoidRootPart. All parts are anchored: mobs don't use physics,
-- so exploiters can't fling them, and the server moves them with PivotTo.
--
-- `groundCFrame` is the point on the ground the mob stands on, facing its
-- look direction. Swap these for real models later; MobService only needs
-- the Humanoid, Head and HumanoidRootPart.

local MobBuilder = {}

local WOOD = Color3.fromRGB(120, 84, 52)
local STRAW = Color3.fromRGB(214, 180, 104)
local STONE = Color3.fromRGB(96, 99, 110)
local STONE_DARK = Color3.fromRGB(70, 72, 82)
local EMBER = Color3.fromRGB(255, 140, 50)

local function part(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function finish(model: Model, root: Part, displayName: string, maxHealth: number)
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayName = displayName
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.NameDisplayDistance = 80
	humanoid.HealthDisplayDistance = 80
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = model
	model.PrimaryPart = root
end

local function makeRoot(model: Model, groundCFrame: CFrame, height: number, size: Vector3): Part
	local root = part(
		model,
		"HumanoidRootPart",
		size,
		groundCFrame * CFrame.new(0, height, 0),
		Color3.new(),
		Enum.Material.SmoothPlastic
	)
	root.Transparency = 1
	root.CanCollide = false
	return root
end

-- A straw dummy on a wooden post.
function MobBuilder.dummy(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model = Instance.new("Model")
	model.Name = displayName

	local root = makeRoot(model, groundCFrame, 3, Vector3.new(2, 2, 1))
	local at = function(x: number, y: number, z: number): CFrame
		return groundCFrame * CFrame.new(x, y, z)
	end

	part(model, "Base", Vector3.new(2.6, 0.4, 2.6), at(0, 0.2, 0), WOOD, Enum.Material.Wood)
	part(
		model,
		"Post",
		Vector3.new(4.4, 0.6, 0.6),
		at(0, 2.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		WOOD,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	part(model, "Torso", Vector3.new(2.2, 2.4, 1.2), at(0, 3.4, 0), STRAW, Enum.Material.Fabric)
	part(model, "Arms", Vector3.new(4.4, 0.45, 0.45), at(0, 4.1, 0), WOOD, Enum.Material.Wood)
	part(
		model,
		"Head",
		Vector3.new(1.5, 1.5, 1.5),
		at(0, 5.35, 0),
		STRAW,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	local target = part(
		model,
		"Target",
		Vector3.new(0.08, 1.1, 1.1),
		at(0, 3.5, -0.62) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(200, 50, 50),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	target.CanCollide = false

	finish(model, root, displayName, maxHealth)
	return model
end

-- A hulking stone golem with glowing eyes.
function MobBuilder.brute(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model = Instance.new("Model")
	model.Name = displayName

	local root = makeRoot(model, groundCFrame, 4.5, Vector3.new(4, 4, 2))
	local at = function(x: number, y: number, z: number): CFrame
		return groundCFrame * CFrame.new(x, y, z)
	end

	part(
		model,
		"LeftLeg",
		Vector3.new(1.4, 2.6, 1.4),
		at(-1, 1.3, 0),
		STONE_DARK,
		Enum.Material.Slate
	)
	part(
		model,
		"RightLeg",
		Vector3.new(1.4, 2.6, 1.4),
		at(1, 1.3, 0),
		STONE_DARK,
		Enum.Material.Slate
	)
	part(model, "Torso", Vector3.new(4.2, 3.6, 2.4), at(0, 4.4, 0), STONE, Enum.Material.Slate)
	part(
		model,
		"LeftArm",
		Vector3.new(1.5, 3.8, 1.5),
		at(-2.9, 4.1, 0),
		STONE_DARK,
		Enum.Material.Slate
	)
	part(
		model,
		"RightArm",
		Vector3.new(1.5, 3.8, 1.5),
		at(2.9, 4.1, 0),
		STONE_DARK,
		Enum.Material.Slate
	)
	part(model, "Head", Vector3.new(2, 1.8, 1.8), at(0, 7.1, 0), STONE, Enum.Material.Slate)
	for _, x in { -0.45, 0.45 } do
		local eye = part(
			model,
			"Eye",
			Vector3.new(0.35, 0.25, 0.1),
			at(x, 7.25, -0.92),
			EMBER,
			Enum.Material.Neon
		)
		eye.CanCollide = false
	end

	finish(model, root, displayName, maxHealth)
	return model
end

return MobBuilder
