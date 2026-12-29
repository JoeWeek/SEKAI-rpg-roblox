--!strict
-- The particles his opening is made of: soul flames, embers, haze, glows and
-- streaks of wind, from Joseph's VFX packs. Each function adds one emitter to
-- `parent`, switched off; the scene turns them on and off.

local EffectLevel = require(script.Parent.Parent.EffectLevel)
local VfxPack = require(script.Parent.Parent.VfxPack)

local Emitters = {}

-- The soul light, dark to bright, and the hall's dust.
Emitters.SOUL_DEEP = Color3.fromRGB(20, 190, 150)
Emitters.SOUL = Color3.fromRGB(70, 240, 205)
Emitters.SOUL_PALE = Color3.fromRGB(190, 255, 238)
Emitters.DUST = Color3.fromRGB(150, 148, 142)
Emitters.SOOT = Color3.fromRGB(58, 56, 60)

export type Options = {
	rate: number?, -- a second, on High (0: only bursts)
	size: number?, -- studs
	speed: { number }?, -- studs a second, slowest and fastest
	life: { number }?, -- seconds
	spread: number?, -- degrees
	rise: number?, -- studs a second, a second (down if negative)
	drag: number?,
	see: number?, -- 0 to 1: how solid it gets
	color: Color3?,
	inward: boolean?, -- out of a ball's surface, to its middle
}

function Emitters.numbers(...: { number }): NumberSequence
	local points: { NumberSequenceKeypoint } = {}
	for _, point in { ... } do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(points)
end

-- A part nobody sees, for emitters to come out of.
function Emitters.holder(size: Vector3, cframe: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Emitter"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function basic(
	parent: Instance,
	name: string,
	texture: string,
	wants: Options
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = texture
	emitter.LightInfluence = 0
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Shape = if wants.inward
		then Enum.ParticleEmitterShape.Sphere
		else Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = if wants.inward
		then Enum.ParticleEmitterShapeStyle.Surface
		else Enum.ParticleEmitterShapeStyle.Volume
	if wants.inward then
		emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	end
	local speed = wants.speed or { 1, 4 }
	emitter.Speed = NumberRange.new(speed[1], speed[2])
	local life = wants.life or { 0.6, 1.2 }
	emitter.Lifetime = NumberRange.new(life[1], life[2])
	local spread = wants.spread or 20
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = Vector3.new(0, wants.rise or 0, 0)
	emitter.Drag = wants.drag or 0
	emitter.Rate = (wants.rate or 0) * EffectLevel.share()
	emitter.Enabled = false
	emitter.Parent = parent
	return emitter
end

-- Licking flames of soul fire.
function Emitters.flames(parent: Instance, wants: Options): ParticleEmitter
	local size = wants.size or 2
	local flames = basic(parent, "SoulFlames", VfxPack.FLAME, wants)
	flames.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	flames.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	flames.Color = ColorSequence.new(wants.color or Emitters.SOUL, Emitters.SOUL_DEEP)
	flames.LightEmission = 1
	flames.Brightness = 2
	flames.Size = Emitters.numbers({ 0, size, size * 0.25 }, { 1, size * 0.2 })
	local see = wants.see or 0.65
	flames.Transparency = Emitters.numbers({ 0, 1 }, { 0.25, 1 - see }, { 1, 1 })
	flames.Rotation = NumberRange.new(-20, 20)
	flames.RotSpeed = NumberRange.new(-15, 15)
	return flames
end

-- Small bright sparks that float or fly.
function Emitters.embers(parent: Instance, wants: Options): ParticleEmitter
	local embers = basic(parent, "Embers", VfxPack.GLOW, wants)
	embers.Color = ColorSequence.new(wants.color or Emitters.SOUL)
	embers.LightEmission = 1
	embers.Brightness = 3
	local size = wants.size or 0.4
	embers.Size = Emitters.numbers(
		{ 0, size, size * 0.4 },
		{ 0.7, size * 0.8, size * 0.3 },
		{ 1, 0 }
	)
	embers.Transparency = Emitters.numbers({ 0, 0 }, { 0.8, 0.1 }, { 1, 1 })
	return embers
end

-- Sparks stretched along the way they fly.
function Emitters.sparks(parent: Instance, wants: Options): ParticleEmitter
	local sparks = Emitters.embers(parent, wants)
	sparks.Name = "Sparks"
	sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
	sparks.Squash = NumberSequence.new(1.8)
	return sparks
end

-- A soft light in the air.
function Emitters.glow(parent: Instance, wants: Options): ParticleEmitter
	local glow = basic(parent, "Glow", VfxPack.GLOW, wants)
	glow.Color = ColorSequence.new(wants.color or Emitters.SOUL_DEEP)
	glow.LightEmission = 1
	local size = wants.size or 8
	glow.Size = Emitters.numbers({ 0, size * 0.7 }, { 1, size * 1.2 })
	local see = wants.see or 0.12
	glow.Transparency = Emitters.numbers({ 0, 1 }, { 0.3, 1 - see }, { 0.7, 1 - see }, { 1, 1 })
	return glow
end

-- Dust, smoke or mist.
function Emitters.haze(parent: Instance, wants: Options): ParticleEmitter
	local haze = basic(parent, "Haze", VfxPack.WIND_HAZE, wants)
	haze.Color = ColorSequence.new(wants.color or Emitters.DUST)
	haze.LightInfluence = 0.8
	local size = wants.size or 4
	haze.Size = Emitters.numbers({ 0, size * 0.45 }, { 1, size * 1.5, size * 0.3 })
	local see = wants.see or 0.45
	haze.Transparency = Emitters.numbers(
		{ 0, 1 },
		{ 0.15, 1 - see },
		{ 0.5, 1 - see * 0.6 },
		{ 1, 1 }
	)
	haze.Rotation = NumberRange.new(0, 360)
	haze.RotSpeed = NumberRange.new(-40, 40)
	return haze
end

-- Thin lines of rushing wind.
function Emitters.streaks(parent: Instance, wants: Options): ParticleEmitter
	local streaks = basic(parent, "Streaks", VfxPack.SPEED_LINE, wants)
	streaks.Color = ColorSequence.new(wants.color or Emitters.SOUL_PALE)
	streaks.LightEmission = 0.6
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Size = NumberSequence.new(wants.size or 3)
	streaks.Squash = NumberSequence.new(1, 4)
	local see = wants.see or 0.6
	streaks.Transparency = Emitters.numbers({ 0, 1 }, { 0.2, 1 - see }, { 1, 1 })
	return streaks
end

-- Flat turning rings of wind, lying across the way they climb.
function Emitters.rings(parent: Instance, wants: Options): { ParticleEmitter }
	local made: { ParticleEmitter } = {}
	for index, texture in VfxPack.WIND_RINGS do
		local rings = basic(parent, "Rings", texture, wants)
		rings.Color = ColorSequence.new(wants.color or Emitters.SOUL_PALE)
		rings.LightEmission = 0.5
		rings.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		rings.SpreadAngle = Vector2.zero
		local size = (wants.size or 10) * (1.2 - 0.2 * index)
		rings.Size = Emitters.numbers({ 0, size * 0.6 }, { 1, size * 1.2 })
		local see = wants.see or 0.4
		rings.Transparency = Emitters.numbers(
			{ 0, 1 },
			{ 0.25, 1 - see },
			{ 0.7, 1 - see * 0.7 },
			{ 1, 1 }
		)
		rings.Rotation = NumberRange.new(0, 360)
		rings.RotSpeed = NumberRange.new(240, 330)
		table.insert(made, rings)
	end
	return made
end

function Emitters.burst(emitter: ParticleEmitter, count: number)
	emitter:Emit(EffectLevel.count(count))
end

return Emitters
