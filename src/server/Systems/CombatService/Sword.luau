--!strict
-- Builds the Warrior's placeholder sword out of parts and welds it to the
-- character's right hand. Made on the server so every player sees it.
-- The blade carries a Trail (off by default) that clients switch on
-- locally while a swing plays.

local Sword = {}

Sword.NAME = "WarriorSword"

local METAL = Color3.fromRGB(205, 210, 220)
local GOLD = Color3.fromRGB(212, 166, 72)
local GRIP = Color3.fromRGB(70, 45, 30)

local function part(
	model: Model,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = offset
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Parent = model
	return p
end

function Sword.attach(character: Model)
	if character:FindFirstChild(Sword.NAME) then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand == nil or not hand:IsA("BasePart") then
		return
	end

	-- Build the sword around the origin, blade pointing up +Y, then weld.
	local model = Instance.new("Model")
	model.Name = Sword.NAME

	local handle =
		part(model, "Handle", Vector3.new(0.22, 1, 0.22), CFrame.new(), GRIP, Enum.Material.Wood)
	part(
		model,
		"Pommel",
		Vector3.new(0.34, 0.34, 0.34),
		CFrame.new(0, -0.6, 0),
		GOLD,
		Enum.Material.Metal
	).Shape =
		Enum.PartType.Ball
	part(
		model,
		"Guard",
		Vector3.new(1.2, 0.18, 0.32),
		CFrame.new(0, 0.58, 0),
		GOLD,
		Enum.Material.Metal
	)
	local blade = part(
		model,
		"Blade",
		Vector3.new(0.32, 3.5, 0.08),
		CFrame.new(0, 2.42, 0),
		METAL,
		Enum.Material.Metal
	)
	blade.Reflectance = 0.15

	for _, child in model:GetChildren() do
		if child ~= handle and child:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = child
			weld.Parent = child
		end
	end

	local base = Instance.new("Attachment")
	base.Name = "TrailBase"
	base.Position = Vector3.new(0, -1.4, 0)
	base.Parent = blade
	local tip = Instance.new("Attachment")
	tip.Name = "TrailTip"
	tip.Position = Vector3.new(0, 1.75, 0)
	tip.Parent = blade

	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = base
	trail.Attachment1 = tip
	trail.Lifetime = 0.16
	trail.FaceCamera = false
	trail.LightEmission = 0.7
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 200, 255))
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.Enabled = false
	trail.Parent = blade

	-- Grip point on the hand, with the blade tilted 60 degrees forward from
	-- straight down so it doesn't stick into the ground at rest.
	local gripAttachment = hand:FindFirstChild("RightGripAttachment")
	local gripPosition = if gripAttachment and gripAttachment:IsA("Attachment")
		then gripAttachment.Position
		else Vector3.new(0, -hand.Size.Y / 2, 0)

	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = CFrame.new(gripPosition) * CFrame.Angles(math.rad(-120), 0, 0)
	weld.Parent = handle

	model.PrimaryPart = handle
	model.Parent = character
end

return Sword
