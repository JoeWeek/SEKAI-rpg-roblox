--!strict
-- Makes mobs from the models kept in the place, ServerStorage > Mobs (they
-- come from the ModelBank place: jointed with Motor6Ds, details welded on).
-- Rojo doesn't manage that folder.
--
-- On top of the model, each mob gets
--   Hitbox    an invisible box round its body. Sword hits look for this,
--             not for the couple of hundred parts of the model.
--   Collider  (mobs that walk) an invisible ball round its middle, which
--             walls stop. Nothing else on it is solid.

local ServerStorage = game:GetService("ServerStorage")

local MobTypes = require(script.Parent.MobTypes)

local FOLDER = "Mobs"

local MobModels = {}

local function addBox(model: Model, root: BasePart, name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = root.CFrame
	part.Transparency = 1
	part.CastShadow = false
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = model
	return part
end

local STATES_OFF: { Enum.HumanoidStateType } = {
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.Jumping,
}

-- The mob standing on `groundCFrame`, or nil if the place has no model for it.
function MobModels.build(
	def: MobTypes.MobType,
	groundCFrame: CFrame,
	displayName: string,
	maxHealth: number
): Model?
	local folder = ServerStorage:FindFirstChild(FOLDER)
	local template = if folder and def.template then folder:FindFirstChild(def.template) else nil
	if template == nil or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		warn(`[MobModels] {def.template} needs a Humanoid and a HumanoidRootPart`)
		model:Destroy()
		return nil
	end
	model.Name = displayName
	model.PrimaryPart = root
	-- Reaches a player's client all at once, joints and all.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Stand it up on the ground: how high the root rides is how far the
	-- model reaches below it.
	local box, size = model:GetBoundingBox()
	local rootHeight = root.Position.Y - (box.Position.Y - size.Y / 2) + (def.hover or 0)
	model:PivotTo(
		groundCFrame * CFrame.new(0, rootHeight, 0) * root.CFrame:ToObjectSpace(model:GetPivot())
	)

	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part == root and def.walk == nil
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = part ~= root
		end
	end
	local hitbox = addBox(model, root, "Hitbox", def.body or size)
	hitbox.CanCollide = def.walk == nil
	if def.body == nil then
		-- Centred on the model rather than on its root.
		local weld = hitbox:FindFirstChildOfClass("Weld") :: Weld
		weld.C0 = root.CFrame:ToObjectSpace(
			CFrame.new((groundCFrame * CFrame.new(0, size.Y / 2, 0)).Position)
				* root.CFrame.Rotation
		)
		hitbox.CFrame = root.CFrame * weld.C0
	end

	humanoid.DisplayName = displayName
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.NameDisplayDistance = 80
	humanoid.HealthDisplayDistance = 80
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false

	if def.walk then
		local girth = (def.body or size).X
		local collider = addBox(model, root, "Collider", Vector3.one * girth)
		collider.Shape = Enum.PartType.Ball
		collider.CanCollide = true
		collider.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0)
		-- Heavy enough that players running into it don't shove it about.
		root.CustomPhysicalProperties = PhysicalProperties.new(20, 0, 0)
		-- (An R15 Humanoid holds its root HipHeight off the ground, whatever
		-- the body looks like. That's the hovering.)
		humanoid.RigType = Enum.HumanoidRigType.R15
		humanoid.AutomaticScalingEnabled = false
		humanoid.HipHeight = rootHeight - root.Size.Y / 2
		humanoid.AutoRotate = true
		for _, state in STATES_OFF do
			humanoid:SetStateEnabled(state, false)
		end
	else
		-- Doesn't move: no need to work out what its legs are doing.
		humanoid.EvaluateStateMachine = false
	end
	return model
end

return MobModels
