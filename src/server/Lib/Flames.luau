--!strict
-- Flames: puts the game's fire (assets/Effects/Fire, the low-poly flame) on a
-- part. The look is all in that model; this only places, sizes and lights it.
--
--   Flames.light(coals, 1)                     an ordinary warm fire
--   Flames.light(coals, 3, { lit = false })    one that isn't burning yet;
--                                              fire.set(true) lights it

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Options = {
	lit: boolean?, -- default true
	brightness: number?, -- its light (default 0.45)
	range: number?, -- default 46
	smoke: boolean?, -- default false
}

export type Fire = {
	part: BasePart,
	set: (lit: boolean) -> (),
}

-- The model at its own size is made for a campfire, a bit wider than the
-- coals these rooms ask for at scale 1.
local MODEL_SCALE = 0.85
local SMOKE = "rbxassetid://8073306083" -- 8x8, from Joseph's VFX packs
-- Paler than the model's own light: strong orange blows the ghosts out.
local LIGHT = Color3.fromRGB(255, 194, 148)

local Flames = {}

local function template(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local effects = assets and assets:FindFirstChild("Effects")
	local model = effects and effects:FindFirstChild("Fire")
	return if model and model:IsA("Model") then model else nil
end

local function sequence(...: { number }): NumberSequence
	local points = {}
	for _, point in { ... } do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(points)
end

-- Only the light, in case the model isn't in this place.
local function bare(): (Model, BasePart, PointLight)
	warn("[Flames] ReplicatedStorage.Assets.Effects.Fire is missing, so this fire is only a light")
	local model = Instance.new("Model")
	model.Name = "Fire"
	local foot = Instance.new("Part")
	foot.Name = "Foot"
	foot.Anchored = true
	foot.CanCollide = false
	foot.CanQuery = false
	foot.CanTouch = false
	foot.CastShadow = false
	foot.Transparency = 1
	foot.Size = Vector3.one
	foot.Parent = model
	local light = Instance.new("PointLight")
	light.Parent = foot
	return model, foot, light
end

local function copy(): (Model, BasePart, PointLight)
	local source = template()
	if source then
		local model = source:Clone()
		local foot = model:FindFirstChild("Foot")
		local light = model:FindFirstChildWhichIsA("PointLight", true)
		if foot and foot:IsA("BasePart") and light then
			return model, foot, light
		end
		model:Destroy()
	end
	return bare()
end

local function smoke(parent: BasePart, scale: number)
	local new = Instance.new("ParticleEmitter")
	new.Name = "Smoke"
	new.Texture = SMOKE
	new.EmissionDirection = Enum.NormalId.Top
	new.Shape = Enum.ParticleEmitterShape.Box
	new.Rotation = NumberRange.new(-360, 360)
	new.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	new.Color = ColorSequence.new(Color3.fromRGB(50, 50, 50))
	new.LightInfluence = 1
	new.LightEmission = 0
	new.Size = sequence({ 0, 0 }, { 1, 5 * scale, 1.2 * scale })
	new.Transparency = sequence({ 0, 1 }, { 0.5, 0.8 }, { 1, 1 })
	new.Lifetime = NumberRange.new(4, 7)
	new.Rate = 2
	new.Speed = NumberRange.new(1.5, 1.5)
	new.Acceleration = Vector3.new(0, 2.5, 0)
	new.RotSpeed = NumberRange.new(-15, 15)
	new.Parent = parent
end

function Flames.light(coals: BasePart, scale: number, options: Options?): Fire
	local wants: Options = options or {}
	local model, foot, light = copy()
	model.PrimaryPart = foot
	model:ScaleTo(scale * MODEL_SCALE)
	model:PivotTo(CFrame.new(coals.CFrame.Position + Vector3.new(0, 0.1 * scale, 0)))
	if wants.smoke then
		smoke(foot, scale)
	end

	light.Color = LIGHT
	light.Brightness = wants.brightness or 0.45
	light.Range = wants.range or 46

	local emitters: { ParticleEmitter } = {}
	for _, each in model:GetDescendants() do
		if each:IsA("ParticleEmitter") then
			table.insert(emitters, each)
		end
	end

	local function set(lit: boolean)
		for _, each in emitters do
			each.Enabled = lit
		end
		light.Enabled = lit
		coals.Color = if lit then Color3.fromRGB(196, 78, 24) else Color3.fromRGB(40, 36, 34)
		coals.Material = if lit then Enum.Material.Neon else Enum.Material.Slate
	end
	set(wants.lit ~= false)
	model.Parent = coals.Parent

	local fire: Fire = { part = foot, set = set }
	return fire
end

return table.freeze(Flames)
