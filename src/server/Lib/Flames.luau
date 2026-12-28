--!strict
-- Flames: puts a fire on a part, from Joseph's VFX packs (the flame of the
-- summit's fire pillars).
--
--   Flames.light(coals, 1)                     an ordinary warm fire
--   Flames.light(coals, 3, { lit = false })    one that isn't burning yet;
--                                              fire.set(true) lights it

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

local FLAME = "rbxassetid://11534281007" -- a 4x4 flipbook of a flame
local GLOW = "rbxassetid://4509687978"
local SMOKE = "rbxassetid://8073306083" -- 8x8

local ORANGE = Color3.fromRGB(255, 53, 3)
local EMBER = Color3.fromRGB(255, 132, 75)
local LIGHT = Color3.fromRGB(255, 194, 148)

local Flames = {}

local function sequence(...: { number }): NumberSequence
	local points = {}
	for _, point in { ... } do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(points)
end

local function emitter(parent: Instance, name: string, texture: string): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Name = name
	new.Texture = texture
	new.EmissionDirection = Enum.NormalId.Top
	new.Shape = Enum.ParticleEmitterShape.Box
	new.LightInfluence = 0
	new.LightEmission = 1
	new.Rotation = NumberRange.new(-360, 360)
	new.Parent = parent
	return new
end

function Flames.light(coals: BasePart, scale: number, options: Options?): Fire
	local wants: Options = options or {}
	-- A flat box over the coals, so the flames cover the bowl.
	local source = Instance.new("Part")
	source.Name = "Fire"
	source.Anchored = true
	source.CanCollide = false
	source.CanQuery = false
	source.CanTouch = false
	source.CastShadow = false
	source.Transparency = 1
	source.Size = Vector3.new(1.1, 0.2, 1.1) * scale
	source.CFrame = CFrame.new(coals.CFrame.Position + Vector3.new(0, 0.3 * scale, 0))
	source.Parent = coals.Parent

	local flame = emitter(source, "Flame", FLAME)
	flame.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	flame.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	flame.Color = ColorSequence.new(ORANGE)
	flame.Brightness = 2
	flame.Size = sequence({ 0, 2.9 * scale, 0.5 * scale }, { 1, 0 })
	flame.Transparency = sequence({ 0, 1 }, { 0.4, 0.7 }, { 1, 1 })
	flame.Lifetime = NumberRange.new(0.5, 1)
	flame.Rate = 32
	flame.Speed = NumberRange.new(2.8 * scale, 5.6 * scale)
	flame.Acceleration = Vector3.new(0, 5 * scale, 0)
	flame.SpreadAngle = Vector2.new(5, 5)
	flame.RotSpeed = NumberRange.new(-15, 15)

	local glow = emitter(source, "Glow", GLOW)
	glow.Color = ColorSequence.new(EMBER)
	glow.Size = sequence({ 0, 5.4 * scale }, { 1, 1.8 * scale })
	glow.Transparency = sequence({ 0, 1 }, { 0.5, 0.95 }, { 1, 1 })
	glow.Lifetime = NumberRange.new(0.5, 1)
	glow.Rate = 14
	glow.Speed = NumberRange.new(2 * scale, 4 * scale)
	glow.ZOffset = -1

	local specks = emitter(source, "Specks", GLOW)
	specks.Color = ColorSequence.new(EMBER)
	specks.Brightness = 2
	specks.Size = sequence({ 0, 0.16 * scale, 0.03 * scale }, { 1, 0 })
	specks.Transparency = sequence({ 0, 1 }, { 0.25, 0.2 }, { 1, 1 })
	specks.Lifetime = NumberRange.new(0.6, 1.5)
	specks.Rate = 9
	specks.Speed = NumberRange.new(5 * scale, 10 * scale)
	specks.SpreadAngle = Vector2.new(28, 28)
	specks.Acceleration = Vector3.new(0, -3, 0)

	local emitters = { flame, glow, specks }
	if wants.smoke then
		local smoke = emitter(source, "Smoke", SMOKE)
		smoke.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		smoke.Color = ColorSequence.new(Color3.fromRGB(50, 50, 50))
		smoke.LightInfluence = 1
		smoke.LightEmission = 0
		smoke.Size = sequence({ 0, 0 }, { 1, 5 * scale, 1.2 * scale })
		smoke.Transparency = sequence({ 0, 1 }, { 0.5, 0.8 }, { 1, 1 })
		smoke.Lifetime = NumberRange.new(4, 7)
		smoke.Rate = 2
		smoke.Speed = NumberRange.new(1.5, 1.5)
		smoke.Acceleration = Vector3.new(0, 2.5, 0)
		smoke.RotSpeed = NumberRange.new(-15, 15)
		table.insert(emitters, smoke)
	end

	local light = Instance.new("PointLight")
	light.Name = "FireLight"
	light.Color = LIGHT
	light.Brightness = wants.brightness or 0.45
	light.Range = wants.range or 46
	light.Shadows = false
	light.Parent = source

	local function set(lit: boolean)
		for _, each in emitters do
			each.Enabled = lit
		end
		light.Enabled = lit
		coals.Color = if lit then Color3.fromRGB(196, 78, 24) else Color3.fromRGB(40, 36, 34)
		coals.Material = if lit then Enum.Material.Neon else Enum.Material.Slate
	end
	set(wants.lit ~= false)

	local fire: Fire = { part = source, set = set }
	return fire
end

return table.freeze(Flames)
