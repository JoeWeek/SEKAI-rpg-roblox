--!strict
-- The models of the boss fight: the Castellan (his looks are in Body), the
-- ward's shackle anchors, and the shades that guard them when the place has
-- no Ghost model.

local Body = require(script.Parent.Body)

local Rig = {}

-- The root rides this far above the floor (he floats).
Rig.ROOT_HEIGHT = Body.ROOT_HEIGHT

-- The Elite Ghost's colours (ModelBank).
local IRON_DARK = Color3.fromRGB(64, 60, 58)
local IRON = Color3.fromRGB(100, 96, 92)
local RUST = Color3.fromRGB(124, 76, 50)
local SPECTRAL = Color3.fromRGB(160, 224, 210)
local GLOW = Color3.fromRGB(120, 232, 200)
-- What that glow throws on things near it: pale, or his dark armour turns
-- green.
local GLOW_LIGHT = Color3.fromRGB(222, 240, 234)
local STONE = Color3.fromRGB(92, 94, 100)

type Look = {
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
}

local function look(color: Color3, material: Enum.Material?, transparency: number?): Look
	return { color = color, material = material, transparency = transparency }
end

local PLATE_DARK = look(IRON_DARK)
local PLATE = look(IRON)
local RUSTED = look(RUST)
local GHOST = look(SPECTRAL, nil, 0.24)
local GHOST_THIN = look(SPECTRAL, nil, 0.45)
local LIGHT = look(GLOW, Enum.Material.Neon, 0.05)

local function newPart(name: string, size: Vector3, style: Look): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = style.color
	part.Material = style.material or Enum.Material.SmoothPlastic
	part.Transparency = style.transparency or 0
	part.Shape = style.shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	-- He floats and you can dodge through him: nothing on him is solid.
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	return part
end

local function addHumanoid(model: Model, displayName: string, maxHealth: number): Humanoid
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
	-- It only holds health: no walking, no falling over.
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = model
	return humanoid
end

-- The Castellan ------------------------------------------------------------------

function Rig.castellan(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model = Body.build(groundCFrame, displayName)
	local humanoid = addHumanoid(model, displayName, maxHealth)
	-- His health is the bar at the top of the screen.
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	return model
end

-- The ward -----------------------------------------------------------------------

-- A small still model: parts on an anchored, invisible root.
local function still(
	groundCFrame: CFrame,
	displayName: string,
	maxHealth: number,
	hitboxSize: Vector3
): (Model, (name: string, size: Vector3, cframe: CFrame, style: Look) -> Part)
	local model = Instance.new("Model")
	model.Name = displayName
	local root = newPart("HumanoidRootPart", hitboxSize, PLATE)
	root.Transparency = 1
	root.CFrame = groundCFrame * CFrame.new(0, hitboxSize.Y / 2, 0)
	root.Anchored = true
	root.Parent = model
	addHumanoid(model, displayName, maxHealth)
	model.PrimaryPart = root
	return model,
		function(name: string, size: Vector3, cframe: CFrame, style: Look): Part
			local part = newPart(name, size, style)
			part.CFrame = groundCFrame * cframe
			part.Anchored = true
			part.Parent = model
			return part
		end
end

-- A shackle anchor: an iron ring on a stone block, a soul light held in it.
function Rig.anchor(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model, add = still(groundCFrame, displayName, maxHealth, Vector3.new(4, 6, 4))
	local stone = look(STONE, Enum.Material.Slate)
	add("Base", Vector3.new(4.4, 1.2, 4.4), CFrame.new(0, 0.6, 0), stone)
	add("Step", Vector3.new(3.2, 0.8, 3.2), CFrame.new(0, 1.6, 0), stone)
	for _, side in { -1, 1 } do
		add("Post", Vector3.new(0.5, 3.6, 0.7), CFrame.new(side * 1.3, 3.8, 0), PLATE_DARK)
		add("PostCap", Vector3.new(0.7, 0.4, 0.9), CFrame.new(side * 1.3, 5.7, 0), RUSTED)
	end
	add("Bar", Vector3.new(3.1, 0.4, 0.6), CFrame.new(0, 5.3, 0), PLATE_DARK)
	local light = add(
		"Head",
		Vector3.new(1.3, 1.3, 1.3),
		CFrame.new(0, 3.7, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
		LIGHT
	)
	local glow = Instance.new("PointLight")
	glow.Color = GLOW_LIGHT
	glow.Brightness = 0.5
	glow.Range = 10
	glow.Parent = light
	return model
end

-- A hooded shade standing guard. Stands in for the Ghost until that mob
-- type exists.
function Rig.shade(groundCFrame: CFrame, displayName: string, maxHealth: number): Model
	local model, add = still(groundCFrame, displayName, maxHealth, Vector3.new(3, 6, 2.4))
	add("Skirt", Vector3.new(2.2, 1.6, 1.6), CFrame.new(0, 1.6, 0), GHOST_THIN)
	add("Body", Vector3.new(1.8, 2.2, 1.3), CFrame.new(0, 3.3, 0), GHOST)
	add("Hood", Vector3.new(1.5, 1.5, 1.5), CFrame.new(0, 5, 0.05), look(IRON_DARK))
	add("Head", Vector3.new(1, 1, 0.9), CFrame.new(0, 4.9, -0.35), look(Color3.fromRGB(20, 22, 26)))
	for _, side in { -1, 1 } do
		add("Eye", Vector3.new(0.22, 0.16, 0.1), CFrame.new(side * 0.24, 5, -0.82), LIGHT)
		add(
			"Arm",
			Vector3.new(0.6, 0.6, 1.7),
			CFrame.new(side * 1.05, 3.8, -0.7) * CFrame.Angles(math.rad(-12), 0, 0),
			GHOST
		)
	end
	return model
end

return Rig
