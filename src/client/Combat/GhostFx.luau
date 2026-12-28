--!strict
-- What the castle ghosts look and sound like, on this client: they form out
-- of a swirl of mist, their swings leave cold fire in the air, and when
-- they're beaten they come apart from the tail up while their soul gets
-- away. Nothing here decides a hit: the server does, at the same moments.
--
-- Built from Joseph's VFX packs (VfxPack), the sword's wind crescents
-- (SwingFx) and the Ground Slam's dust (SlamFx), in the ghosts' own teal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local GhostPoses = require(script.Parent.GhostPoses)
local SlamFx = require(script.Parent.SlamFx)
local SwingFx = require(script.Parent.SwingFx)
local Telegraph = require(script.Parent.Telegraph)
local VfxPack = require(script.Parent.VfxPack)

export type Show = {
	appear: (spawnedAt: number) -> (), -- server time
	strike: (at: Vector3, facing: Vector3, startedAt: number) -> (),
	noticed: () -> (), -- it saw someone
	hurt: () -> (),
	died: () -> (),
	destroy: () -> (),
}

type Look = {
	height: number, -- studs, ground to the top of its head
	scale: number, -- effect size, next to the plain ghost's
	rootHeight: number, -- its middle above the ground
	light: string, -- the part whose light flares: the lantern's flame, the soul core
	-- How much of the model's own light to keep. Up close, the ghost's washes
	-- out its pale body in the castle's bloom.
	glow: number,
}

local player = Players.LocalPlayer
local random = Random.new()
local TAU = math.pi * 2
local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)

-- The soul light in them, the cold fire they fight with, and their mist.
local SOUL = Color3.fromRGB(120, 232, 200)
local FIRE_CORE = Color3.fromRGB(24, 176, 150)
local FIRE_TIP = Color3.fromRGB(96, 245, 214)
local MIST = Color3.fromRGB(160, 224, 210)
local DUST = Color3.fromRGB(150, 148, 142)

local LOOKS: { [string]: Look } = {
	Ghost = { height = 5.6, scale = 1, rootHeight = 4.1, light = "Flame", glow = 0.4 },
	EliteGhost = { height = 8.6, scale = 1.55, rootHeight = 6.2, light = "SoulCore", glow = 0.8 },
}

-- Further from the camera than this it only appears and goes, with no show.
local SHOW_RANGE = 150
-- Share of its height over which the edge of a forming body fades in.
local SOFT_EDGE = 0.22
local HURT_EVERY = 0.12
local SHAKE_RANGE = 30

-- Running effects ------------------------------------------------------------------

type Running = {
	owner: Model,
	update: (now: number) -> boolean, -- false once it's over
	stop: (() -> ())?, -- tidies up, whether it finished or was cut short
}

local running: { Running } = {}

local function run(owner: Model, update: (now: number) -> boolean, stop: (() -> ())?)
	table.insert(running, { owner = owner, update = update, stop = stop })
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

RunService.PreRender:Connect(function()
	if #running == 0 then
		return
	end
	local now = serverNow()
	for index = #running, 1, -1 do
		local entry = running[index]
		if entry and not entry.update(now) then
			table.remove(running, index)
			if entry.stop then
				entry.stop()
			end
		end
	end
end)

-- Small helpers --------------------------------------------------------------------

local function seq(points: { { number } }): NumberSequence
	local keypoints: { NumberSequenceKeypoint } = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

local function isNear(at: Vector3): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - at).Magnitude < SHOW_RANGE
end

local function shakeFrom(at: Vector3, strength: number)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local distance = (root.Position - at).Magnitude
		if distance < SHAKE_RANGE then
			Fx.shake(strength * (1 - 0.7 * distance / SHAKE_RANGE))
		end
	end
end

-- An invisible part to hang particles on, gone after `life` seconds.
local function holder(size: Vector3, cframe: CFrame, life: number): Part
	local part = Instance.new("Part")
	part.Name = "GhostFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = Fx.folder()
	task.delay(life, function()
		part:Destroy()
	end)
	return part
end

-- A glowing emitter that waits for :Emit() (or Enabled).
local function emitter(parent: Instance, texture: string, color: ColorSequence): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Texture = texture
	made.Color = color
	made.LightEmission = 0.8
	made.LightInfluence = 0
	made.Enabled = false
	if parent:IsA("BasePart") then
		made.Shape = Enum.ParticleEmitterShape.Box
		made.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	end
	made.EmissionDirection = Enum.NormalId.Top
	made.Parent = parent
	return made
end

-- Flat swirls of wind that climb and widen: a ghost's worth of whirlwind.
local function swirls(parent: Instance, scale: number, speed: NumberRange): { ParticleEmitter }
	local made: { ParticleEmitter } = {}
	for _, texture in VfxPack.WIND_RINGS do
		local ring = emitter(parent, texture, ColorSequence.new(SOUL, MIST))
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.Rotation = NumberRange.new(-360, 360)
		ring.RotSpeed = NumberRange.new(240, 360)
		ring.SpreadAngle = Vector2.new(6, 6)
		ring.Speed = speed
		ring.Lifetime = NumberRange.new(0.55, 0.85)
		ring.Size = seq({
			{ 0, 4.6 * scale, 0.5 },
			{ 0.55, 3.4 * scale, 0.4 },
			{ 1, 2.2 * scale, 0.3 },
		})
		ring.Transparency = seq({ { 0, 1 }, { 0.2, 0.3 }, { 0.7, 0.45 }, { 1, 1 } })
		table.insert(made, ring)
	end
	return made
end

local function haze(parent: Instance, scale: number): ParticleEmitter
	local mist = emitter(parent, VfxPack.WIND_HAZE, ColorSequence.new(MIST))
	mist.LightEmission = 0.35
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-70, 70)
	mist.SpreadAngle = Vector2.new(180, 180)
	mist.Speed = NumberRange.new(1, 5)
	mist.Drag = 2
	mist.Lifetime = NumberRange.new(0.7, 1.2)
	mist.Size = seq({ { 0, 1.6 * scale, 0.4 }, { 1, 5.4 * scale, 1 } })
	mist.Transparency = seq({ { 0, 1 }, { 0.2, 0.55 }, { 1, 1 } })
	return mist
end

local function motes(parent: Instance, scale: number): ParticleEmitter
	local made = emitter(parent, VfxPack.GLOW, ColorSequence.new(WHITE, SOUL))
	made.LightEmission = 1
	made.Brightness = 2
	made.Size = seq({ { 0, 0.36 * scale, 0.1 }, { 1, 0 } })
	made.Lifetime = NumberRange.new(0.6, 1.3)
	made.Speed = NumberRange.new(2, 7)
	made.SpreadAngle = Vector2.new(40, 40)
	made.Drag = 1.5
	made.Acceleration = UP * 5
	return made
end

-- Tongues of cold fire, a 4x4 flipbook.
local function flames(parent: Instance, size: number): ParticleEmitter
	local made = emitter(parent, VfxPack.FLAME, ColorSequence.new(FIRE_TIP, FIRE_CORE))
	made.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	made.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	made.LightEmission = 0.8
	made.Brightness = 1.3
	made.Size = seq({ { 0, size, size * 0.3 }, { 1, size * 0.25 } })
	made.Transparency = seq({ { 0, 1 }, { 0.25, 0.3 }, { 1, 1 } })
	made.Lifetime = NumberRange.new(0.35, 0.65)
	made.Speed = NumberRange.new(2, 6)
	made.SpreadAngle = Vector2.new(12, 12)
	made.Acceleration = UP * 8
	made.Rotation = NumberRange.new(-20, 20)
	return made
end

local function glow(parent: Instance, size: number, life: number): ParticleEmitter
	local made = emitter(parent, VfxPack.GLOW, ColorSequence.new(SOUL))
	made.LightEmission = 1
	made.Brightness = 1.4
	made.Speed = NumberRange.new(0)
	made.Lifetime = NumberRange.new(life)
	made.Size = seq({ { 0, size * 0.3 }, { 0.25, size }, { 1, size * 0.5 } })
	made.Transparency = seq({ { 0, 0.5 }, { 0.25, 0.25 }, { 1, 1 } })
	return made
end

-- A gust rolling out flat over the ground.
local function gust(parent: Instance, size: number): ParticleEmitter
	local made = emitter(parent, VfxPack.WIND_GUST, ColorSequence.new(SOUL))
	made.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	made.LightEmission = 1
	made.Brightness = 0.7
	made.Rotation = NumberRange.new(-180, 180)
	made.RotSpeed = NumberRange.new(-90, 90)
	made.Speed = NumberRange.new(0.5, 1)
	made.Lifetime = NumberRange.new(0.7, 0.9)
	made.Size = seq({ { 0, 0 }, { 0.45, size * 0.75 }, { 1, size } })
	made.Transparency = seq({ { 0, 1 }, { 0.3, 0.15 }, { 1, 1 } })
	return made
end

local function pointsAlong(facing: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0) * facing
end

-- One ghost --------------------------------------------------------------------------

local GhostFx = {}

type Piece = { part: BasePart, height: number }

-- Each light's brightness in the model, before `glow`.
local fullLights: { [Light]: number } = setmetatable({}, { __mode = "k" }) :: any

function GhostFx.new(model: Model, typeName: string): Show
	local look = LOOKS[typeName] or LOOKS.Ghost
	local scale = look.scale
	local elite = typeName == "EliteGhost"
	local strikeMove = Ghosts.STRIKES[typeName] or Ghosts.STRIKES.Ghost

	local pieces: { Piece } = {}
	local lights: { [Light]: number } = {} -- to its brightness in the model
	local emitters: { [ParticleEmitter]: boolean } = {} -- to whether it's on there
	local lastHurt = 0
	local dead = false
	local trail: Trail? = nil

	local function part(name: string): BasePart?
		local found = model:FindFirstChild(name, true)
		return if found and found:IsA("BasePart") then found else nil
	end
	local function middle(): Vector3
		local root = model.PrimaryPart
		return if root then root.Position else model:GetPivot().Position
	end
	local function floor(): Vector3
		return middle() - UP * look.rootHeight
	end

	local ground = floor().Y
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if descendant.Transparency < 1 then
				table.insert(pieces, {
					part = descendant,
					height = (descendant.Position.Y - ground) / look.height,
				})
			end
		elseif descendant:IsA("Light") then
			-- (A ghost that streams out and back in may be the same one.)
			local full = fullLights[descendant] or descendant.Brightness
			fullLights[descendant] = full
			lights[descendant] = full * look.glow
			descendant.Brightness = full * look.glow
		elseif descendant:IsA("ParticleEmitter") then
			emitters[descendant] = descendant.Enabled
		end
	end

	-- Shows only what's below `edge` (or above it), a share of its height.
	local function showUpTo(edge: number, above: boolean)
		for _, piece in pieces do
			local past = (if above then piece.height - edge else edge - piece.height) / SOFT_EDGE
			piece.part.LocalTransparencyModifier = 1 - math.clamp(past, 0, 1)
		end
	end
	local function setLights(share: number)
		for light, brightness in lights do
			light.Brightness = brightness * share
		end
	end
	local function setEmitters(on: boolean)
		for own, wasOn in emitters do
			own.Enabled = on and wasOn
		end
	end

	-- Does `callback` at a server time (now, if that's just past).
	local function at(time: number, callback: () -> ())
		run(model, function(now)
			if now < time then
				return true
			end
			callback()
			return false
		end)
	end

	-- A light somewhere, flaring and dying down over `life` seconds.
	local function flash(where: Vector3, brightness: number, range: number, life: number)
		local spot = holder(Vector3.one * 0.2, CFrame.new(where), life + 0.1)
		local light = Instance.new("PointLight")
		light.Color = SOUL
		light.Range = range
		light.Shadows = false
		light.Brightness = brightness
		light.Parent = spot
		local startedAt = serverNow()
		run(model, function(now)
			local left = 1 - (now - startedAt) / life
			light.Brightness = brightness * math.max(left, 0) ^ 2
			return left > 0
		end)
	end

	-- Its own light (the lantern, the soul core) flares up and settles.
	local function flare(from: number, peak: number, settled: number, strength: number)
		local source = part(look.light)
		local light = if source then source:FindFirstChildWhichIsA("Light") else nil
		if light == nil then
			return
		end
		local base = lights[light] or light.Brightness
		run(model, function(now)
			local share = if now < peak
				then (now - from) / math.max(peak - from, 0.01)
				else 1 - (now - peak) / (settled - peak)
			light.Brightness = base * (1 + strength * math.clamp(share, 0, 1) ^ 2)
			return now < settled and not dead
		end)
	end

	-- The ribbon behind the lantern or the blade.
	local function showTrail(on: boolean)
		local made = trail
		if made == nil then
			if not on then
				return
			end
			local source = part(if elite then "Blade" else "Lantern")
			if source == nil then
				return
			end
			local tip, base = Instance.new("Attachment"), Instance.new("Attachment")
			-- (The blade's point is down its -Y; the lantern hangs below its top.)
			tip.Position = Vector3.new(0, if elite then -source.Size.Y / 2 - 0.5 else -0.9, 0)
			base.Position = Vector3.new(0, if elite then source.Size.Y * 0.3 else -0.1, 0)
			tip.Name, base.Name = "GhostTrailTip", "GhostTrailBase"
			tip.Parent = source
			base.Parent = source
			local new = Instance.new("Trail")
			new.Name = "GhostTrail"
			new.Attachment0 = base
			new.Attachment1 = tip
			new.Color = ColorSequence.new(Color3.fromRGB(228, 255, 247), FIRE_CORE)
			new.Transparency = seq({ { 0, 0.1 }, { 0.5, 0.5 }, { 1, 1 } })
			new.Lifetime = if elite then 0.3 else 0.22
			new.MinLength = 0.05
			new.LightEmission = 0.9
			new.LightInfluence = 0
			new.Parent = source
			trail = new
			made = new
		end
		(made :: Trail).Enabled = on
	end

	-- Forming ----------------------------------------------------------------------------

	local function appear(spawnedAt: number)
		local length = Ghosts.FORM_TIME
		local endsAt = spawnedAt + length
		if serverNow() >= endsAt then
			return
		end
		showUpTo(-SOFT_EDGE, false)
		setLights(0)
		setEmitters(false)

		if isNear(middle()) then
			local base = floor()
			local low = holder(Vector3.new(1.4, 0.4, 1.4) * scale, CFrame.new(base + UP * 0.4), 3)
			gust(low, 11 * scale):Emit(2)
			local climbing = swirls(low, scale, NumberRange.new(5 * scale, 8 * scale))
			for _, ring in climbing do
				ring.Rate = 9
				ring.Enabled = true
			end
			local body =
				holder(Vector3.new(2, 1, 2) * scale, CFrame.new(base + UP * look.height * 0.2), 3)
			local mist = haze(body, scale)
			mist.Rate = 22
			mist.Enabled = true
			local sparks = motes(body, scale)
			sparks.Rate = 26
			sparks.Enabled = true
			Fx.sound("GhostForm", base + UP * 3, if elite then 1.3 else 1, if elite then 0.8 else 1)

			-- The mist climbs with the edge of the body.
			run(model, function(now)
				local share = math.clamp((now - spawnedAt) / length, 0, 1)
				body.CFrame = CFrame.new(base + UP * look.height * (0.1 + 0.8 * share))
				return now < endsAt - 0.25 and body.Parent ~= nil
			end, function()
				mist.Enabled = false
				sparks.Enabled = false
				for _, ring in climbing do
					ring.Enabled = false
				end
			end)
			at(endsAt - 0.15, function()
				-- Its light catches.
				local heart = holder(Vector3.one * 0.2, CFrame.new(middle() + UP * 0.4), 1.5)
				glow(heart, 6 * scale, 0.45):Emit(1)
				flash(middle(), 0.9, 14 * scale, 0.5)
			end)
		end

		run(model, function(now)
			local share = math.clamp((now - spawnedAt) / length, 0, 1)
			showUpTo(-SOFT_EDGE + (1.15 + 2 * SOFT_EDGE) * share, false)
			setLights(math.clamp(share * 3 - 2, 0, 1))
			return now < endsAt and not dead
		end, function()
			if not dead then
				showUpTo(2, false)
				setLights(1)
				setEmitters(true)
			end
		end)
	end

	-- Swings -----------------------------------------------------------------------------

	-- The crescent of cold wind a swing leaves, right to left.
	local function crescent(
		where: Vector3,
		facing: Vector3,
		half: number,
		radius: number,
		size: number,
		life: number
	)
		local toward = pointsAlong(facing, half)
		SwingFx.crescent(
			CFrame.fromMatrix(where, toward, UP:Cross(toward), UP),
			radius,
			half * 2 + 25,
			size,
			life,
			SOUL
		)
	end

	local function lanternSwipe(from: Vector3, facing: Vector3, startedAt: number)
		local hits = startedAt + strikeMove.windup
		local flame = part("Flame")
		flare(startedAt, hits, hits + 0.4, 1.8)
		if flame then
			-- The flame swells as the arm goes back.
			local swell = glow(flame, 3.2, strikeMove.windup + 0.12)
			swell.LockedToPart = true
			swell.Size = seq({ { 0, 0.4 }, { 0.8, 3.2 }, { 1, 1.4 } })
			swell.Transparency = seq({ { 0, 0.8 }, { 0.8, 0.2 }, { 1, 1 } })
			swell:Emit(1)
			local lick = flames(flame, 1.1)
			lick.Rate = 40
			lick.Enabled = true
			at(hits + 0.14, function()
				lick.Enabled = false
			end)
			task.delay(strikeMove.length + 1, function()
				swell:Destroy()
				lick:Destroy()
			end)
		end
		local cross = GhostPoses.SWEEP.Ghost
		at(hits - cross / 2, function()
			showTrail(true)
			Fx.sound("GhostSwipe", middle())
		end)
		at(hits, function()
			if dead then
				return
			end
			local chest = from + UP * 3
			crescent(chest, facing, strikeMove.halfAngle, 5, 1.3, 0.42)
			-- Cold fire flung off the lantern along the arc.
			for step = -2, 2 do
				local along = pointsAlong(facing, step * strikeMove.halfAngle / 2.6)
				local spot = holder(
					Vector3.new(0.6, 0.6, 0.6),
					CFrame.fromMatrix(chest + along * 4.2, UP:Cross(along).Unit, along),
					1.2
				)
				local fling = flames(spot, 1.7)
				fling.Speed = NumberRange.new(6, 12)
				fling.Drag = 4
				fling:Emit(3)
				motes(spot, 0.9):Emit(3)
			end
			flash(chest + facing * 3.5, 0.6, 12, 0.3)
		end)
		at(hits + cross / 2 + 0.04, function()
			showTrail(false)
		end)
	end

	local function greatsword(from: Vector3, facing: Vector3, startedAt: number)
		local hits = startedAt + strikeMove.windup
		Telegraph.show({
			shape = "Arc",
			at = from,
			facing = facing,
			reach = strikeMove.reach,
			halfAngle = strikeMove.halfAngle,
			from = startedAt,
			hits = hits,
			effect = "Cleave1", -- (only the Castellan's own effects read this)
			speed = 1,
		})
		flare(startedAt, hits, hits + 0.6, 0.8)
		Fx.sound("GhostChain", middle())
		local blade = part("Blade")
		if blade then
			-- Cold fire catches along the blade as it's hauled back.
			local burning = flames(blade, 1.5)
			burning.Rate = 55
			burning.Enabled = true
			local shine = glow(blade, 2.4, 0.3)
			shine.Rate = 24
			shine.Enabled = true
			at(hits + 0.18, function()
				burning.Enabled = false
				shine.Enabled = false
			end)
			task.delay(strikeMove.length + 1, function()
				burning:Destroy()
				shine:Destroy()
			end)
		end
		for own in emitters do
			if own.Name == "RuneSparks" then
				own:Emit(EffectLevel.count(10))
			end
		end

		local cross = GhostPoses.SWEEP.EliteGhost
		at(hits - cross / 2, function()
			showTrail(true)
			Fx.sound("GhostBlade", middle())
			Fx.sound("SwingHeavy", middle(), 1.2, 0.68)
		end)
		at(hits, function()
			if dead then
				return
			end
			local half = strikeMove.halfAngle
			crescent(from + UP * 2.6, facing, half, 8.6, 1.7, 0.5)
			crescent(from + UP * 1.4, facing, half - 8, 10.6, 1.1, 0.6)
			-- A wake of cold fire springs up along the arc.
			for step = -4, 4 do
				local along = pointsAlong(facing, step * (half - 6) / 4)
				local spot = holder(
					Vector3.new(1.6, 0.3, 1.6),
					CFrame.lookAlong(from + along * 8.4 + UP * 0.5, along),
					1.6
				)
				local wake = flames(spot, 3.4)
				wake.Lifetime = NumberRange.new(0.4, 0.8)
				wake.Speed = NumberRange.new(4, 9)
				wake:Emit(3)
				local spikes = emitter(spot, VfxPack.FLAME_SPIKE, ColorSequence.new(FIRE_TIP))
				spikes.LightEmission = 1
				spikes.Orientation = Enum.ParticleOrientation.VelocityParallel
				spikes.Rotation = NumberRange.new(-90)
				spikes.Size = seq({ { 0, 1.4 }, { 0.25, 2.6 }, { 1, 0 } })
				spikes.Transparency = seq({ { 0, 1 }, { 0.2, 0.15 }, { 1, 1 } })
				spikes.Lifetime = NumberRange.new(0.25, 0.45)
				spikes.Speed = NumberRange.new(8, 18)
				spikes.SpreadAngle = Vector2.new(16, 16)
				spikes:Emit(2)
				motes(spot, 1.2):Emit(3)
			end
			local front = from + facing * 7
			SlamFx.kickDust(front, DUST, 20)
			flash(front + UP * 2, 0.7, 20, 0.4)
			shakeFrom(from, 0.4)
		end)
		at(hits + cross / 2 + 0.05, function()
			showTrail(false)
		end)
	end

	-- The rest -----------------------------------------------------------------------------

	local function burst(where: Vector3, mistCount: number, sparkCount: number)
		local spot = holder(Vector3.new(1.4, 2.2, 1.4) * scale, CFrame.new(where), 2)
		local mist = haze(spot, 0.8 * scale)
		mist.Speed = NumberRange.new(4, 9)
		mist.Lifetime = NumberRange.new(0.35, 0.7)
		mist:Emit(EffectLevel.count(mistCount))
		local flecks = motes(spot, scale)
		flecks.SpreadAngle = Vector2.new(180, 180)
		flecks.Speed = NumberRange.new(8, 16)
		flecks.Drag = 4
		flecks.Lifetime = NumberRange.new(0.3, 0.7)
		flecks:Emit(EffectLevel.count(sparkCount))
	end

	local function makeWisp(from: Vector3, life: number): Part
		local soul = holder(Vector3.one * 0.2, CFrame.new(from), life)
		local heart = glow(soul, 1.9 * scale, 0.22)
		heart.Rate = 40
		heart.LockedToPart = true
		heart.Enabled = true
		local shed = motes(soul, scale)
		shed.Rate = 34
		shed.Acceleration = -UP * 3
		shed.Enabled = true
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position = UP * 0.28 * scale
		bottom.Position = -UP * 0.28 * scale
		top.Parent = soul
		bottom.Parent = soul
		local tail = Instance.new("Trail")
		tail.Attachment0 = top
		tail.Attachment1 = bottom
		tail.FaceCamera = true
		tail.Color = ColorSequence.new(Color3.fromRGB(228, 255, 247), FIRE_CORE)
		tail.Transparency = seq({ { 0, 0.15 }, { 1, 1 } })
		tail.WidthScale = seq({ { 0, 1 }, { 1, 0 } })
		tail.Lifetime = 0.55
		tail.LightEmission = 1
		tail.LightInfluence = 0
		tail.Parent = soul
		local light = Instance.new("PointLight")
		light.Color = SOUL
		light.Brightness = 0.7
		light.Range = 11 * scale
		light.Shadows = false
		light.Parent = soul
		return soul
	end

	-- Its soul: a wisp of light that winds up out of the body and is gone.
	local function release()
		local life = 1.3
		local startedAt = serverNow()
		local from = middle() + UP * 0.6 * scale
		local soul = makeWisp(from, life + 1.2)
		local turn = random:NextNumber(0, TAU)
		run(model, function(now)
			local share = (now - startedAt) / life
			local angle = turn + share * TAU * 1.6
			local wide = 1.7 * scale * math.sin(math.min(share * 1.2, 1) * math.pi)
			local height = (3 * share + 10 * share ^ 3) * scale
			soul.CFrame = CFrame.new(
				from + Vector3.new(math.cos(angle) * wide, height, math.sin(angle) * wide)
			)
			return share < 1 and soul.Parent ~= nil
		end, function()
			if soul.Parent == nil then
				return
			end
			for _, child in soul:GetChildren() do
				if child:IsA("ParticleEmitter") or child:IsA("PointLight") then
					(child :: any).Enabled = false
				end
			end
			-- Gone, with a last glint.
			glow(soul, 4.5 * scale, 0.35):Emit(1)
			local glint = motes(soul, scale)
			glint.SpreadAngle = Vector2.new(180, 180)
			glint.Speed = NumberRange.new(5, 11)
			glint:Emit(EffectLevel.count(14))
		end)
	end

	local function died()
		if dead then
			return
		end
		dead = true
		showTrail(false)
		setEmitters(false)
		local startedAt = serverNow()
		local length = Ghosts.FADE_TIME
		local where, base = middle(), floor()
		local near = isNear(where)
		local edgeMist: Part? = nil

		if near then
			burst(where, if elite then 16 else 11, if elite then 46 else 26)
			flash(where, 1, 15 * scale, 0.7)
			local low = holder(Vector3.new(1, 0.4, 1) * scale, CFrame.new(base + UP * 0.4), 2.4)
			gust(low, 13 * scale):Emit(2)
			local tongues = flames(low, 2.6 * scale)
			tongues.Speed = NumberRange.new(5, 11)
			tongues.SpreadAngle = Vector2.new(24, 24)
			tongues:Emit(EffectLevel.count(if elite then 12 else 8))
			-- The whirl lets go: rings opening out as they climb.
			for _, ring in swirls(low, scale, NumberRange.new(7 * scale, 12 * scale)) do
				ring.Size = seq({ { 0, 1.8 * scale }, { 1, 7.5 * scale, 1 } })
				ring:Emit(2)
			end
			if elite then
				SlamFx.shockwave(base, UP, {
					from = 1.5,
					to = 13,
					width = { 2, 0.4 },
					height = { 0.9, 0.15 },
					seconds = 0.6,
					delay = 0,
					transparency = 0.55,
				})
				SlamFx.kickDust(base, DUST, 26)
				shakeFrom(base, 0.5)
			end
			Fx.sound("GhostDeath", where, if elite then 1.5 else 1, if elite then 0.76 else 1)

			local shedding = holder(Vector3.new(2, 0.6, 2) * scale, CFrame.new(base), length + 1.5)
			local mist = haze(shedding, 0.75 * scale)
			mist.Rate = 26
			mist.Acceleration = UP * 6
			mist.Enabled = true
			local flecks = motes(shedding, scale)
			flecks.Rate = if elite then 70 else 45
			flecks.Enabled = true
			edgeMist = shedding
			at(startedAt + length * 0.35, release)
		end

		-- It comes apart from the tail up.
		run(model, function(now)
			local share = math.clamp((now - startedAt) / length, 0, 1)
			local edge = -SOFT_EDGE + (1.35 + 2 * SOFT_EDGE) * share ^ 1.3
			showUpTo(edge, true)
			setLights(1 - share)
			if edgeMist then
				edgeMist.CFrame =
					CFrame.new(base + UP * look.height * math.clamp(edge + SOFT_EDGE / 2, 0, 1.1))
			end
			return share < 1
		end, function()
			showUpTo(4, true)
			setLights(0)
			if edgeMist then
				for _, child in edgeMist:GetChildren() do
					if child:IsA("ParticleEmitter") then
						child.Enabled = false
					end
				end
			end
		end)
	end

	return {
		appear = appear,
		strike = function(from, facing, startedAt)
			if dead or not isNear(from) then
				return
			end
			if elite then
				greatsword(from, facing, startedAt)
			else
				lanternSwipe(from, facing, startedAt)
			end
		end,
		noticed = function()
			if dead or not isNear(middle()) then
				return
			end
			local now = serverNow()
			flare(now, now + 0.15, now + 0.9, 1.5)
			Fx.sound("GhostNotice", middle(), 1, if elite then 0.78 else 1)
		end,
		hurt = function()
			local now = os.clock()
			if dead or now - lastHurt < HURT_EVERY or not isNear(middle()) then
				return
			end
			lastHurt = now
			burst(middle(), 4, 9)
		end,
		died = died,
		destroy = function()
			for index = #running, 1, -1 do
				local entry = running[index]
				if entry.owner == model then
					table.remove(running, index)
					if entry.stop then
						entry.stop()
					end
				end
			end
		end,
	}
end

return GhostFx
