--!strict
-- What the Castellan's attacks look and sound like, on this client. Nothing
-- here decides a hit: the server does, at the same moments.
--
-- Built from the Ground Slam's cracked ground, flying dirt and wind (SlamFx),
-- the sword's wind crescents (SwingFx) and Joseph's VFX packs (VfxPack), at
-- the boss's size. Every landing is timed by the warning's `hits`, which is
-- the attack's animation event.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Sfx = require(script.Parent.Parent.Audio.Sfx)
local CastellanPoses = require(script.Parent.CastellanPoses)
local ChainDrawer = require(script.Parent.ChainDrawer)
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local Shove = require(script.Parent.Shove)
local SlamFx = require(script.Parent.SlamFx)
local SwingFx = require(script.Parent.SwingFx)
local Telegraph = require(script.Parent.Telegraph)
local VfxPack = require(script.Parent.VfxPack)

type Warning = Castellan.Warning

export type Show = {
	warn: (warning: Warning) -> (),
	hook: (throw: Castellan.HookThrow, speed: number) -> (), -- his attack's pace
	hooked: (player: Player, distance: number) -> (),
	stuck: (pillar: Vector3, untilTime: number) -> (),
	freed: (pillar: Vector3) -> (),
	whirl: (spin: Castellan.WhirlSpin) -> (),
	knocked: (player: Player, from: Vector3) -> (),
	roar: (startedAt: number) -> (),
	stunned: (untilTime: number) -> (),
	anchorBroke: (at: Vector3) -> (),
	ward: (up: boolean) -> (),
	fire: (since: number?, center: Vector3) -> (),
	died: () -> (),
	clear: () -> (), -- drops whatever is going on
	destroy: () -> (),
}

local player = Players.LocalPlayer
local random = Random.new()
local TAU = math.pi * 2
local UP = Vector3.yAxis

-- The soul light in his armour, and the fire he calls up.
local SOUL = Color3.fromRGB(120, 232, 200)
local FIRE_CORE = Color3.fromRGB(20, 190, 150)
local FIRE_TIP = Color3.fromRGB(70, 240, 205)
local DUST = Color3.fromRGB(150, 148, 142)
local RING_COLOR = Color3.fromRGB(255, 86, 58)
local STAGGER_COLOR = Color3.fromRGB(255, 190, 90)

-- The slam's sound starts this early so its hit lands on the event (SlamFx).
local IMPACT_SOUND_LEAD = 0.34

-- Broken ground at his size (the Ground Slam's, with bigger slabs).
local SLAM_BREAK: SlamFx.BreakSpec = {
	radius = Castellan.SLAM.RADIUS - 0.5,
	count = 46,
	smallest = Vector3.new(1.6, 0.8, 1.3),
	largest = Vector3.new(5.2, 1.9, 4.2),
	tilt = NumberRange.new(8, 44),
	spread = 0.16,
	rubble = 24,
	rubbleSize = NumberRange.new(0.5, 1.4),
}
local LEAP_BREAK: SlamFx.BreakSpec = {
	radius = 5,
	count = 14,
	smallest = Vector3.new(0.9, 0.5, 0.8),
	largest = Vector3.new(2.4, 0.9, 1.9),
	tilt = NumberRange.new(8, 30),
	spread = 0.06,
	rubble = 8,
	rubbleSize = NumberRange.new(0.3, 0.7),
}

-- The whirl's rings of wind, one for each of VfxPack.WIND_RINGS: how high
-- they lie, their size as a share of the chain's reach, and degrees a second.
local FLOOR_WIND = {
	{ height = 1.2, size = 1.16, spin = 420 },
	{ height = 2, size = 0.98, spin = 520 },
	{ height = 2.8, size = 0.8, spin = 640 },
}

-- Small helpers -----------------------------------------------------------------

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function easeOut(alpha: number): number
	local rest = 1 - math.clamp(alpha, 0, 1)
	return 1 - rest * rest
end

-- Shakes the camera, less the further you are (none past `reach`).
local function shakeFrom(at: Vector3, strength: number, reach: number)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local distance = (root.Position - at).Magnitude
		if distance < reach then
			Fx.shake(strength * (1 - 0.6 * distance / reach))
		end
	end
end

local function ghostPart(size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	return part
end

local function scaled(sequence: NumberSequence, factor: number): NumberSequence
	local points: { NumberSequenceKeypoint } = {}
	for _, point in sequence.Keypoints do
		table.insert(
			points,
			NumberSequenceKeypoint.new(point.Time, point.Value * factor, point.Envelope * factor)
		)
	end
	return NumberSequence.new(points)
end

-- The slam's wind, `factor` times the size.
local function bigWind(factor: number): SlamFx.Wind
	local wind = SlamFx.makeWind()
	for _, emitter in wind.holder:GetDescendants() do
		if emitter:IsA("ParticleEmitter") then
			emitter.Size = scaled(emitter.Size, factor)
			emitter.Speed = NumberRange.new(emitter.Speed.Min * factor, emitter.Speed.Max * factor)
		end
	end
	wind.streakBox.Size *= factor
	return wind
end

-- A flat crescent of wind over the floor. It ends at `toward` and was
-- sweeping to his left (or right).
local function sweepWind(
	at: Vector3,
	toward: Vector3,
	leftwards: boolean,
	radius: number,
	span: number,
	size: number,
	life: number
)
	local axis = if leftwards then UP else -UP
	SwingFx.crescent(
		CFrame.fromMatrix(at, toward, axis:Cross(toward), axis),
		radius,
		span,
		size,
		life,
		nil,
		true
	)
end

-- Rings of wind lying over the floor and turning, `reach` studs across to
-- each side (Joseph's Tornado-01 swirls). Switch the emitters off and
-- destroy it a second later.
local function floorWind(
	at: Vector3,
	reach: number,
	leftwards: boolean
): (Part, { ParticleEmitter })
	local holder = ghostPart(Vector3.one * 0.2, CFrame.new(at))
	local emitters: { ParticleEmitter } = {}
	for index, texture in VfxPack.WIND_RINGS do
		local spot = Instance.new("Attachment")
		spot.Position = UP * FLOOR_WIND[index].height
		spot.Parent = holder
		local size = reach * FLOOR_WIND[index].size
		local spin = FLOOR_WIND[index].spin
		local ring = Instance.new("ParticleEmitter")
		ring.Texture = texture
		ring.Color = ColorSequence.new(Color3.fromRGB(205, 212, 208))
		ring.LightEmission = 0.3
		ring.LightInfluence = 0.3
		-- Flat: they lie across the way they (barely) fly, which is up.
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.EmissionDirection = Enum.NormalId.Top
		ring.SpreadAngle = Vector2.zero
		ring.Speed = NumberRange.new(0.05)
		ring.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.85),
			NumberSequenceKeypoint.new(0.3, size),
			NumberSequenceKeypoint.new(1, size * 1.06),
		})
		ring.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.35),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		})
		ring.Rotation = NumberRange.new(0, 360)
		-- (Positive turns anticlockwise seen from above, checked in Studio.)
		ring.RotSpeed = if leftwards
			then NumberRange.new(spin * 0.85, spin)
			else NumberRange.new(-spin, -spin * 0.85)
		ring.Lifetime = NumberRange.new(0.6, 0.75)
		ring.Rate = 4
		ring.Parent = spot
		table.insert(emitters, ring)
	end
	holder.Parent = Fx.folder()
	return holder, emitters
end

-- Speed lines rushing along a line (Joseph's "vfx pack" Line2).
local function rushLines(from: Vector3, facing: Vector3, length: number, count: number)
	local middle = from + facing * length / 2
	local holder =
		ghostPart(Vector3.new(4, 3, math.max(length, 1)), CFrame.lookAlong(middle, facing))
	local lines = Instance.new("ParticleEmitter")
	lines.Texture = VfxPack.SPEED_LINE
	lines.Color = ColorSequence.new(Color3.fromRGB(222, 222, 216))
	lines.LightEmission = 0.4
	lines.LightInfluence = 0
	lines.Orientation = Enum.ParticleOrientation.VelocityParallel
	lines.Shape = Enum.ParticleEmitterShape.Box
	lines.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	lines.EmissionDirection = Enum.NormalId.Front
	lines.Speed = NumberRange.new(50, 90)
	lines.Size = NumberSequence.new(3)
	lines.Squash = NumberSequence.new(1, 4)
	lines.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	lines.Lifetime = NumberRange.new(0.14, 0.28)
	lines.Enabled = false
	lines.Parent = holder
	holder.Parent = Fx.folder()
	lines:Emit(EffectLevel.count(count))
	task.delay(0.6, function()
		holder:Destroy()
	end)
end

-- A pillar coming down: drums of it tumble apart, chips and dust fly.
local function topple(at: Vector3)
	local folder = Fx.folder()
	local radius = Castellan.ARENA.PILLAR_RADIUS
	for layer = 0, 9 do
		for _ = 1, 3 do
			local side = random:NextNumber(1.6, 3.2)
			local angle = random:NextNumber(0, TAU)
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local chunk = Instance.new("Part")
			chunk.Size = Vector3.new(
				side,
				side * random:NextNumber(0.6, 1.1),
				side * random:NextNumber(0.7, 1.1)
			)
			chunk.CFrame = CFrame.new(
				at + out * radius * random:NextNumber(0, 0.7) + UP * (layer * 2.9 + 1.5)
			) * CFrame.Angles(random:NextNumber(0, 0.5), angle, random:NextNumber(0, 0.5))
			local shade = random:NextInteger(84, 128)
			chunk.Color = Color3.fromRGB(shade, shade - 4, shade)
			chunk.Material = Enum.Material.Slate
			chunk.CanTouch = false
			chunk.CanQuery = false
			-- Light, and clear of players, so falling stone never traps one.
			chunk.CanCollide = false
			chunk.Parent = folder
			chunk.AssemblyLinearVelocity = out * random:NextNumber(4, 20)
				+ UP * random:NextNumber(-8, 12)
			chunk.AssemblyAngularVelocity = Vector3.new(
				random:NextNumber(-6, 6),
				random:NextNumber(-6, 6),
				random:NextNumber(-6, 6)
			)
			-- It drops through the floor on its own; tidy up once it's under.
			task.delay(2.2, function()
				chunk:Destroy()
			end)
		end
	end
	SlamFx.kickDust(at, DUST, 60)
	SlamFx.throwDirt(
		at,
		16,
		NumberRange.new(0.6, 1.5),
		NumberRange.new(10, 26),
		NumberRange.new(16, 34),
		NumberRange.new(1, 3),
		1.8,
		true
	)
	Fx.sound("RockBreak", at, 1.4, 0.7)
	Fx.sound("DeathStone", at, 1.3, 0.8)
	shakeFrom(at, 0.7, 70)
end

-- One boss --------------------------------------------------------------------------

type Running = {
	update: (now: number, dt: number) -> boolean, -- false once it's over
	stop: (() -> ())?, -- tidies up, whether it finished or was cut short
}

local function show(model: Model): Show
	local running: { Running } = {}
	local wardParts: { Instance } = {}
	local fireParts: { Instance } = {}
	local fireLoops: { Sfx.Loop } = {}

	local function run(update: (now: number, dt: number) -> boolean, stop: (() -> ())?)
		table.insert(running, { update = update, stop = stop })
	end
	-- Does `callback` at a server time (now, if that's just past).
	local function at(time: number, callback: () -> ())
		run(function(now)
			if now < time then
				return true
			end
			callback()
			return false
		end)
	end

	local connection = RunService.PreRender:Connect(function(dt)
		if #running == 0 then
			return
		end
		local now = serverNow()
		for index = #running, 1, -1 do
			local entry = running[index]
			if entry and not entry.update(now, dt) then
				-- (clear() may have emptied the list while it ran.)
				local place = table.find(running, entry)
				if place then
					table.remove(running, place)
					if entry.stop then
						entry.stop()
					end
				end
			end
		end
	end)

	local function part(name: string): BasePart?
		local found = model:FindFirstChild(name, true)
		return if found and found:IsA("BasePart") then found else nil
	end
	local function rootPosition(): Vector3
		local root = model.PrimaryPart
		return if root then root.Position else model:GetPivot().Position
	end
	-- His left hand, where the chain starts.
	local function hand(): Vector3
		local hook = part("Hook")
		return if hook
			then (hook.CFrame * CFrame.new(0, hook.Size.Y / 2, 0)).Position
			else rootPosition()
	end
	-- The hook leaves his hand while the chain is out.
	local function holdHook(held: boolean)
		for _, piece in model:GetChildren() do
			if piece:IsA("BasePart") and piece.Name:sub(1, 4) == "Hook" then
				piece.LocalTransparencyModifier = if held then 0 else 1
			end
		end
	end

	-- Twin Cleave --------------------------------------------------------------------

	local bladeTrail: Trail? = nil
	local function showBladeTrail(on: boolean)
		local trail = bladeTrail
		if trail == nil then
			local blade = part("Blade")
			local tip = if blade then blade:FindFirstChild("TrailTip") else nil
			local base = if blade then blade:FindFirstChild("TrailBase") else nil
			if
				blade == nil
				or tip == nil
				or base == nil
				or not tip:IsA("Attachment")
				or not base:IsA("Attachment")
			then
				return
			end
			local made = Instance.new("Trail")
			made.Name = "BladeTrail"
			made.Attachment0 = base
			made.Attachment1 = tip
			made.Color = ColorSequence.new(Color3.fromRGB(226, 255, 246), SOUL)
			made.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(0.5, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			})
			made.Lifetime = 0.26
			made.MinLength = 0.05
			made.FaceCamera = false
			made.LightEmission = 0.7
			made.LightInfluence = 0
			made.Parent = blade
			bladeTrail = made
			trail = made
		end
		(trail :: Trail).Enabled = on
	end

	local function cleave(warning: Warning, leftwards: boolean)
		at(warning.hits - 0.14, function()
			showBladeTrail(true)
			Fx.sound("SwingHeavy", rootPosition(), 1.4, 0.62)
		end)
		at(warning.hits, function()
			local half = math.rad(Castellan.CLEAVE.HALF_ANGLE)
			local toward = CFrame.Angles(0, if leftwards then half else -half, 0) * warning.facing
			local floor = warning.at
			sweepWind(floor + UP * 3.4, toward, leftwards, 12.5, 190, 3.4, 0.5)
			sweepWind(floor + UP * 1.6, toward, leftwards, 16.5, 165, 2.2, 0.62)
			local front = floor + warning.facing * 11
			SlamFx.kickDust(front, DUST, 26)
			SlamFx.throwDirt(
				front,
				9,
				NumberRange.new(0.35, 0.9),
				NumberRange.new(8, 22),
				NumberRange.new(12, 24),
				NumberRange.new(1, 4),
				1.1,
				true
			)
			Fx.sound("MobSlam", front, 0.45, 1.15)
			shakeFrom(floor, 0.45, 40)
		end)
		at(warning.hits + 0.14, function()
			showBladeTrail(false)
		end)
	end

	-- Grave Slam ---------------------------------------------------------------------

	-- The ring you jump: a low wall of light running out along the floor.
	local function slamRing(center: Vector3, startedAt: number)
		local slam = Castellan.SLAM
		local holder =
			ghostPart(Vector3.one * 0.2, CFrame.new(center) * CFrame.Angles(math.rad(90), 0, 0))
		local function band(height: number, transparency: number): CylinderHandleAdornment
			local adornment = Instance.new("CylinderHandleAdornment")
			adornment.Adornee = holder
			adornment.Color3 = RING_COLOR
			adornment.Height = height
			adornment.Transparency = transparency
			-- Its Z is along the floor's normal: sit it on the floor.
			adornment.CFrame = CFrame.new(0, 0, -height / 2)
			adornment.Parent = holder
			return adornment
		end
		local wall = band(slam.RING_HEIGHT, 0.25)
		local wake = band(0.15, 0.6)
		holder.Parent = Fx.folder()
		run(function(now)
			local radius = slam.RADIUS + (now - startedAt) * slam.RING_SPEED
			if radius >= slam.RING_REACH then
				return false
			end
			wall.Radius, wall.InnerRadius = radius, radius - 0.9
			wake.Radius, wake.InnerRadius = radius - 0.9, math.max(radius - 5, 0)
			local left = (slam.RING_REACH - radius) / (slam.RING_REACH - slam.RADIUS)
			wall.Transparency = 0.2 + 0.5 * (1 - left) ^ 3
			return true
		end, function()
			holder:Destroy()
		end)
	end

	local function slamLanding(warning: Warning)
		local center = warning.at
		local params = SlamFx.groundParams()
		-- The slabs are gone before his next attack marks the floor.
		local hold = if warning.speed > 1 then 0.7 else 1
		SlamFx.breakGround(params, center, SLAM_BREAK, hold)
		SlamFx.throwDirt(
			center,
			24,
			NumberRange.new(0.8, 2.2),
			NumberRange.new(18, 40),
			NumberRange.new(28, 52),
			NumberRange.new(2, 7),
			1.8,
			true
		)
		SlamFx.kickDust(center, DUST, 90)
		SlamFx.shockwave(center, UP, {
			from = 3,
			to = 24,
			width = { 3.6, 0.8 },
			height = { 1.4, 0.2 },
			seconds = 0.6,
			delay = 0,
			transparency = 0.5,
		})
		SlamFx.shockwave(center, UP, {
			from = 2,
			to = 17,
			width = { 2, 0.5 },
			height = { 2.4, 0.3 },
			seconds = 0.5,
			delay = 0.06,
			transparency = 0.6,
		})
		shakeFrom(center, 1.2, 75)
		slamRing(center, warning.hits)
	end

	local function slam(warning: Warning)
		local jumpAt = warning.from
			+ Castellan.attack("GraveSlam").events.Jump / math.max(warning.speed, 0.1)
		local wind: SlamFx.Wind? = nil
		local landed = false
		at(jumpAt, function()
			local feet = Vector3.new(rootPosition().X, warning.at.Y, rootPosition().Z)
			SlamFx.breakGround(SlamFx.groundParams(), feet, LEAP_BREAK, 1)
			SlamFx.kickDust(feet, DUST, 46)
			SlamFx.shockwave(feet, UP, {
				from = 2,
				to = 14,
				width = { 1.8, 0.4 },
				height = { 0.7, 0.15 },
				seconds = 0.45,
				delay = 0,
				transparency = 0.55,
			})
			Fx.sound("SlamJump", feet, 1.3, 0.8)
			shakeFrom(feet, 0.3, 40)
		end)
		at(warning.hits - IMPACT_SOUND_LEAD, function()
			Fx.sound("SlamImpact", warning.at, 1.2, 0.88)
		end)
		-- The wind goes up and down with him, then whirls round where he
		-- landed.
		run(function(now, dt)
			if now < jumpAt then
				return true
			end
			local current = wind
			if current == nil then
				current = bigWind(2.1)
				wind = current
			end
			local blowing = current :: SlamFx.Wind
			if now < warning.hits then
				SlamFx.followWind(blowing, rootPosition(), dt)
				return true
			end
			if not landed then
				landed = true
				SlamFx.startSwirl(blowing, warning.at, UP)
				slamLanding(warning)
			end
			local progress = math.clamp((now - warning.hits) / 1.1, 0, 1)
			SlamFx.swirlWind(blowing, progress)
			return progress < 1
		end, function()
			if wind then
				SlamFx.fadeWind(wind)
			end
		end)
	end

	-- The cleaver's point dragging over the stones as he glides: sparks and grit.
	-- (Everything else here is over in a moment; this goes on as long as he does.)
	local scrape: { spot: Attachment, emitters: { ParticleEmitter } }? = nil
	local scraped: Vector3? = nil
	local function makeScrape()
		local blade = part("Blade")
		local tip = if blade then blade:FindFirstChild("TrailTip") else nil
		if blade == nil or tip == nil or not tip:IsA("Attachment") then
			return
		end
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "ScrapeSparks"
		sparks.Texture = VfxPack.GLOW
		sparks.Color =
			ColorSequence.new(Color3.fromRGB(255, 226, 160), Color3.fromRGB(255, 120, 50))
		sparks.LightEmission = 1
		sparks.LightInfluence = 0
		sparks.Brightness = 3
		sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
		sparks.Size = NumberSequence.new(0.34, 0)
		sparks.Squash = NumberSequence.new(1.6)
		sparks.Lifetime = NumberRange.new(0.2, 0.5)
		sparks.Speed = NumberRange.new(8, 20)
		sparks.SpreadAngle = Vector2.new(70, 70)
		sparks.Acceleration = Vector3.new(0, -50, 0)
		sparks.Rate = 40 * EffectLevel.share()
		sparks.Enabled = false
		sparks.Parent = tip
		local grit = Instance.new("ParticleEmitter")
		grit.Name = "ScrapeDust"
		grit.Texture = VfxPack.WIND_HAZE
		grit.Color = ColorSequence.new(DUST)
		grit.LightInfluence = 1
		grit.Size = NumberSequence.new(1.2, 4)
		grit.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		})
		grit.Lifetime = NumberRange.new(0.5, 0.9)
		grit.Speed = NumberRange.new(1, 3)
		grit.SpreadAngle = Vector2.new(180, 180)
		grit.Rotation = NumberRange.new(0, 360)
		grit.Rate = 14 * EffectLevel.share()
		grit.Enabled = false
		grit.Parent = tip
		scrape = { spot = tip, emitters = { sparks, grit } }
	end
	local scraping = RunService.PreRender:Connect(function(dt)
		if scrape == nil then
			makeScrape()
		end
		local center = model:GetAttribute(Castellan.ATTRIBUTES.CENTER)
		local current = scrape
		if current == nil or typeof(center) ~= "Vector3" then
			return
		end
		local spot = current.spot.WorldPosition
		local last = scraped
		scraped = spot
		local pace = if last then Castellan.flat(spot - last).Magnitude / math.max(dt, 1e-3) else 0
		local on = spot.Y - center.Y < 0.9 and pace > 6 and pace < 120
		for _, emitter in current.emitters do
			emitter.Enabled = on
		end
	end)

	-- Chain Hook ---------------------------------------------------------------------

	local caught: { distance: number, at: number }? = nil
	local freedAt: number? = nil
	local lastThrow: Castellan.HookThrow? = nil

	local function hook(throw: Castellan.HookThrow, speed: number)
		lastThrow = throw
		caught, freedAt = nil, nil
		local numbers = Castellan.HOOK
		local chain: ChainDrawer.Chain? = nil
		local bit = false
		local lands = throw.at + throw.distance / numbers.SPEED

		-- Before he lets go it whirls over his head, wider and wider, then once
		-- round behind him and out (the rounds his hand makes in CastellanPoses).
		local swings = CastellanPoses.LASSO
		local swung = Castellan.attack("ChainHook").events.Throw
		local loose = Vector3.zero -- where the hook is when he lets go, from his hand
		local wind: Part? = nil
		local rings: { ParticleEmitter } = {}
		local rounds = 0
		local function stopWind()
			local left = wind
			wind = nil
			if left then
				for _, ring in rings do
					ring.Enabled = false
				end
				task.delay(0.8, function()
					left:Destroy()
				end)
			end
		end
		local function lasso(now: number): boolean
			-- How far into the attack he is, at its own pace.
			local time = swung - (throw.at - now) * speed
			if time < swings.FROM then
				return true
			end
			local current = chain
			if current == nil then
				current = ChainDrawer.new(numbers.LENGTH + 8)
				chain = current
				holdHook(false)
				wind, rings = floorWind(hand() - UP * 1.6, 5.4, true)
			end
			local share = math.clamp((time - swings.FROM) / (swings.TO - swings.FROM), 0, 1)
			local last = math.clamp((time - swings.TO) / (swung - swings.TO), 0, 1)
			-- (It trails his hand by a quarter turn, and catches up as he throws.)
			local turned = swings.ROUNDS * share + 0.75 * last - 0.2 * (1 - last)
			if turned > rounds then
				rounds += 1
				Fx.sound("Swing", hand(), 1, 0.62 + 0.08 * rounds)
			end
			if last > 0 then
				stopWind()
			end
			local reach = 1.8 + 4.4 * easeOut(share) + 1.4 * math.sin(last * math.pi)
			local side = throw.facing:Cross(UP)
			local angle = turned * TAU
			local out = side * math.cos(angle) + throw.facing * math.sin(angle)
			local from = hand()
			loose = out * reach + UP * (0.7 - 1.6 * math.sin(last * math.pi))
			local behindIt = -side * math.sin(angle) + throw.facing * math.cos(angle);
			(current :: ChainDrawer.Chain).lay(function(along)
				-- The chain bows back from the way it turns.
				local bow = math.sin(along * math.pi)
				return from + loose * along - behindIt * bow * reach * 0.16
			end, loose.Magnitude)
			return true
		end

		local released = false
		run(function(now)
			if now < throw.at then
				return lasso(now)
			end
			local current = chain
			if not released or current == nil then
				released = true
				current = current or ChainDrawer.new(numbers.LENGTH + 8)
				chain = current
				holdHook(false)
				stopWind()
				Fx.sound("ThrowSpin", hand(), 1.3, 0.72)
				Fx.sound("SwingHeavy", hand(), 1, 0.8)
				rushLines(throw.from + UP * 4, throw.facing, throw.distance, 30)
				shakeFrom(throw.from, 0.25, 40)
			end

			-- How far out the hook is, and how slack the chain.
			local out = math.min((now - throw.at) * numbers.SPEED, throw.distance)
			local slack = 1 - out / numbers.LENGTH
			local catch = caught
			local done = false
			if catch then
				-- Dragging someone in, then back to his hand.
				local pulled = easeOut((now - catch.at) / numbers.PULL_TIME)
				out = catch.distance + (numbers.PULL_TO - catch.distance) * pulled
				slack = 0
				local home = (now - catch.at - numbers.PULL_TIME) / 0.2
				if home > 0 then
					out = numbers.PULL_TO * (1 - math.min(home, 1))
					done = home >= 1
				end
			elseif now >= lands then
				slack = 0
				local backFrom = if throw.pillar then freedAt else lands + 0.08
				if throw.pillar and not bit then
					bit = true
					local spot = throw.from + throw.facing * throw.distance + UP * 3.4
					Fx.sparks(spot, Color3.fromRGB(255, 214, 150), 34)
					Fx.sound("HitStone", spot, 1.5, 0.7)
					Fx.sound("RockBreak", spot, 0.9, 1)
					shakeFrom(spot, 0.45, 60)
				end
				if backFrom and now > backFrom then
					local home = (now - backFrom) / 0.35
					out = throw.distance * (1 - easeOut(home))
					done = home >= 1
				end
			end

			local from = hand()
			local tip = throw.from + throw.facing * out + UP * 3.4
			-- It leaves his hand and levels out over the first few studs.
			local letGo = if now < lands and caught == nil then loose else Vector3.zero
			tip = (from + letGo):Lerp(tip, math.clamp(out / 12, 0, 1))
			local length = (tip - from).Magnitude
			local sideways = throw.facing:Cross(UP)
			local trembling = if bit and freedAt == nil then math.sin(now * 55) * 0.12 else 0
			(current :: ChainDrawer.Chain).lay(function(share)
				local wave = math.sin(share * math.pi * 3 - now * 26) * slack * 1.3
				local bow = math.sin(share * math.pi)
				return from:Lerp(tip, share)
					+ sideways * wave * bow
					+ UP * (trembling - 0.5 * slack) * bow
			end, length)
			return not done
		end, function()
			if chain then
				chain.destroy()
			end
			stopWind()
			holdHook(true)
		end)
	end

	-- You've been hooked: hauled to right in front of him.
	local function dragMe(throw: Castellan.HookThrow)
		Shove.to(throw.from + throw.facing * Castellan.HOOK.PULL_TO, Castellan.HOOK.PULL_TIME)
	end

	-- The slam caught you: thrown back out from under him.
	local function knockMe(from: Vector3)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root == nil or not root:IsA("BasePart") then
			return
		end
		local out = Castellan.flat(root.Position - from)
		if out.Magnitude < Castellan.SLAM.KNOCK_TO then
			-- Right under him: back the way you were facing.
			local away = if out.Magnitude > 0.5
				then out.Unit
				else -Castellan.flat(root.CFrame.LookVector).Unit
			Shove.to(from + away * Castellan.SLAM.KNOCK_TO, Castellan.SLAM.KNOCK_TIME)
		end
	end

	-- Chain Whirl --------------------------------------------------------------------

	local function whirl(spin: Castellan.WhirlSpin)
		local turns = spin.turns
		local first, last = turns[1], turns[#turns]
		local reach = Castellan.WHIRL.REACH
		local windup = 0.45
		local chain: ChainDrawer.Chain? = nil
		local wind: Part? = nil
		local rings: { ParticleEmitter } = {}
		for index = 1, #turns - 1 do
			at(turns[index], function()
				SlamFx.kickDust(spin.at, DUST, 40)
				Fx.sound("SwingHeavy", spin.at, 1.3, 0.7)
				shakeFrom(spin.at, 0.3, 40)
			end)
		end
		at(first - 0.1, function()
			Fx.sound("SpinWhoosh", spin.at, 1.2, 0.75)
		end)
		run(function(now)
			if now < first - windup then
				return true
			end
			local current = chain
			if current == nil then
				current = ChainDrawer.new(reach + 6)
				chain = current
				holdHook(false)
			end
			if wind == nil and now >= first - 0.15 then
				wind, rings = floorWind(spin.at, reach, true)
				for _, ring in rings do
					ring:Emit(1)
				end
			end
			-- Turns so far (a little behind the start while it winds up), and
			-- how far out the chain is.
			local turned = 0
			local grown = 1
			if now < first then
				local left = (first - now) / windup
				turned = -0.3 * left * left
				grown = easeOut(1 - left)
			elseif now < last then
				for index = 1, #turns - 1 do
					if now >= turns[index] then
						turned = index
							- 1
							+ math.min((now - turns[index]) / (turns[index + 1] - turns[index]), 1)
					end
				end
			else
				local home = (now - last) / 0.3
				turned = #turns - 1 + home * 0.25
				grown = 1 - math.min(home, 1)
				if home >= 1 then
					return false
				end
			end
			local from = hand()
			local floor = spin.at + UP * 1.3
			(current :: ChainDrawer.Chain).lay(function(share)
				-- The far end trails behind the near one, like a whip.
				local angle = turned * TAU - 0.35 * share * share
				local out = CFrame.Angles(0, angle, 0) * spin.facing
				local low = floor + out * (reach * grown * share)
				return from:Lerp(low, math.clamp(share / 0.4, 0, 1))
			end, reach * grown + 4)
			return true
		end, function()
			if chain then
				chain.destroy()
			end
			-- The last of the wind blows itself out.
			for _, ring in rings do
				ring.Enabled = false
			end
			local left = wind
			if left then
				task.delay(1, function()
					left:Destroy()
				end)
			end
			holdHook(true)
		end)
	end

	-- Shackle Ward --------------------------------------------------------------------

	local function wardUp(on: boolean)
		local wasUp = #wardParts > 0
		for _, instance in wardParts do
			instance:Destroy()
		end
		table.clear(wardParts)
		local center = rootPosition() - UP * 3
		if not on then
			if wasUp then
				-- It shatters.
				Fx.sparks(center, SOUL, 60)
				Fx.shockwave(center - UP * 6, 24, SOUL, 0.5)
				Fx.sound("RockBreak", center, 1.3, 1.2)
				Fx.sound("DeathStone", center, 1.2, 0.9)
				shakeFrom(center, 0.6, 70)
			end
			return
		end

		local bubble = ghostPart(Vector3.one * 17, CFrame.new(center))
		bubble.Name = "WardBubble"
		bubble.Shape = Enum.PartType.Ball
		bubble.Material = Enum.Material.ForceField
		bubble.Color = SOUL
		bubble.Transparency = 0
		bubble.Parent = Fx.folder()
		table.insert(wardParts, bubble)
		local heart = Instance.new("Attachment")
		heart.Parent = bubble
		Fx.sound("FireIgnite", center, 1.5, 0.7)
		Fx.shockwave(center - UP * 6, 26, SOUL, 0.6)

		-- A line of light from each anchor that still stands.
		local lines: { [Instance]: Beam } = {}
		local function link(anchor: Instance)
			local light = anchor:FindFirstChild("Head")
			if light == nil or not light:IsA("BasePart") then
				return
			end
			local start = Instance.new("Attachment")
			start.Parent = light
			local line = Instance.new("Beam")
			line.Attachment0 = start
			line.Attachment1 = heart
			line.FaceCamera = true
			line.Segments = 12
			line.CurveSize0 = 4
			line.CurveSize1 = 4
			line.Width0 = 0.7
			line.Width1 = 0.35
			line.Color = ColorSequence.new(SOUL)
			line.LightEmission = 1
			line.LightInfluence = 0
			line.Transparency = NumberSequence.new(0.2)
			line.Parent = bubble
			lines[anchor] = line
		end
		local mobs = Workspace:FindFirstChild("Mobs")
		local nextLook = 0
		run(function(now)
			if bubble.Parent == nil then
				return false
			end
			local pulse = 0.5 + 0.5 * math.sin(now * 3)
			bubble.Size = Vector3.one * (16.6 + pulse * 0.8)
			for _, line in lines do
				line.Transparency = NumberSequence.new(0.15 + 0.3 * pulse)
			end
			if now >= nextLook and mobs then
				nextLook = now + 0.2
				for _, mob in mobs:GetChildren() do
					if mob:GetAttribute("MobType") ~= Castellan.ANCHOR_TYPE then
						continue
					end
					local humanoid = mob:FindFirstChildOfClass("Humanoid")
					local alive = humanoid ~= nil and humanoid.Health > 0
					local line = lines[mob]
					if alive and not line then
						link(mob)
					elseif line and not alive then
						line:Destroy()
						lines[mob] = nil
					end
				end
			end
			return true
		end)
	end

	-- Gravefire -----------------------------------------------------------------------

	local function putOut()
		for _, instance in fireParts do
			instance:Destroy()
		end
		table.clear(fireParts)
		for _, loop in fireLoops do
			loop.stop(0.6)
		end
		table.clear(fireLoops)
	end

	-- The burning floor: Joseph's flame (the summit's fire pillars), turned
	-- blue-green, in a ring of patches.
	local function burn(center: Vector3)
		local inner, outer = Castellan.ARENA.FIRE_FROM, Castellan.ARENA.RADIUS
		local middle = (inner + outer) / 2
		local patches = 28
		local width = TAU * middle / patches

		local glow = ghostPart(
			Vector3.one * 0.2,
			CFrame.new(center + UP * 0.16) * CFrame.Angles(math.rad(-90), 0, 0)
		)
		glow.Name = "GravefireGlow"
		for _, look in
			{
				{ inner = inner, outer = outer, transparency = 0.78 },
				{ inner = inner, outer = inner + 0.5, transparency = 0.15 },
			}
		do
			local band = Instance.new("CylinderHandleAdornment")
			band.Adornee = glow
			band.InnerRadius = look.inner
			band.Radius = look.outer
			band.Height = 0.08
			band.Color3 = FIRE_CORE
			band.Transparency = 1
			band.Parent = glow
			TweenService:Create(band, TweenInfo.new(0.6), { Transparency = look.transparency })
				:Play()
		end
		glow.Parent = Fx.folder()
		table.insert(fireParts, glow)

		for index = 1, patches do
			local turn = CFrame.new(center) * CFrame.Angles(0, index / patches * TAU, 0)
			local patch = ghostPart(
				Vector3.new(width, 0.4, outer - inner - 1),
				turn * CFrame.new(0, 0.4, -middle)
			)
			patch.Name = "Gravefire"

			local flames = Instance.new("ParticleEmitter")
			flames.Texture = VfxPack.FLAME
			flames.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
			flames.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			flames.Color = ColorSequence.new(FIRE_TIP, FIRE_CORE)
			flames.LightEmission = 1
			flames.LightInfluence = 0
			flames.Brightness = 2
			flames.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 5.5, 1.5),
				NumberSequenceKeypoint.new(1, 1),
			})
			flames.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			})
			flames.Lifetime = NumberRange.new(0.6, 1.05)
			flames.Rate = 14
			flames.Speed = NumberRange.new(5, 11)
			flames.SpreadAngle = Vector2.new(6, 6)
			flames.Acceleration = Vector3.new(0, 10, 0)
			flames.Rotation = NumberRange.new(-20, 20)
			flames.RotSpeed = NumberRange.new(-15, 15)
			flames.Shape = Enum.ParticleEmitterShape.Box
			flames.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			flames.EmissionDirection = Enum.NormalId.Top
			flames.Parent = patch

			local spikes = Instance.new("ParticleEmitter")
			spikes.Texture = VfxPack.FLAME_SPIKE
			spikes.Color = ColorSequence.new(FIRE_TIP)
			spikes.LightEmission = 1
			spikes.LightInfluence = 0
			spikes.Orientation = Enum.ParticleOrientation.VelocityParallel
			spikes.Rotation = NumberRange.new(-90)
			spikes.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 2.2),
				NumberSequenceKeypoint.new(0.25, 3.6),
				NumberSequenceKeypoint.new(1, 0),
			})
			spikes.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.25, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			})
			spikes.Lifetime = NumberRange.new(0.3, 0.55)
			spikes.Rate = 5
			spikes.Speed = NumberRange.new(12, 24)
			spikes.SpreadAngle = Vector2.new(14, 14)
			spikes.Shape = Enum.ParticleEmitterShape.Box
			spikes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			spikes.EmissionDirection = Enum.NormalId.Top
			spikes.Parent = patch

			local embers = Instance.new("ParticleEmitter")
			embers.Texture = VfxPack.GLOW
			embers.Color = ColorSequence.new(FIRE_TIP)
			embers.LightEmission = 1
			embers.LightInfluence = 0
			embers.Brightness = 2
			embers.Size = NumberSequence.new(0.35, 0)
			embers.Lifetime = NumberRange.new(0.9, 1.8)
			embers.Rate = 5
			embers.Speed = NumberRange.new(6, 14)
			embers.SpreadAngle = Vector2.new(25, 25)
			embers.Drag = 1
			embers.Acceleration = Vector3.new(0, 4, 0)
			embers.Shape = Enum.ParticleEmitterShape.Box
			embers.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			embers.EmissionDirection = Enum.NormalId.Top
			embers.Parent = patch

			if index % 4 == 0 then
				local light = Instance.new("PointLight")
				light.Color = FIRE_TIP
				light.Brightness = 1.6
				light.Range = 26
				light.Shadows = false
				light.Parent = patch
			end
			patch.Parent = Fx.folder()
			table.insert(fireParts, patch)
			if index % 7 == 0 then
				table.insert(
					fireLoops,
					Sfx.loop("FurnaceFire", patch, { volume = 1.5, pitch = 0.85 })
				)
			end
		end
	end

	-- He burns with it: cold flames on his horns, eyes, shoulders and cleaver
	-- (the attachments named Kindle on his model), left hanging in the air
	-- behind him as he moves.
	local function kindle()
		for _, spot in model:GetDescendants() do
			if not spot:IsA("Attachment") or spot.Name ~= "Kindle" then
				continue
			end
			-- How big, for the part it's on.
			local size = spot:GetAttribute("Size")
			local scale = if typeof(size) == "number" then size else 1

			local flames = Instance.new("ParticleEmitter")
			flames.Name = "KindleFlames"
			flames.Texture = VfxPack.FLAME
			flames.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
			flames.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			flames.Color = ColorSequence.new(FIRE_TIP, FIRE_CORE)
			flames.LightEmission = 1
			flames.LightInfluence = 0
			flames.Brightness = 2
			flames.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.3 * scale, 0.3 * scale),
				NumberSequenceKeypoint.new(1, 0.2 * scale),
			})
			flames.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.2, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			})
			flames.Lifetime = NumberRange.new(0.35, 0.65)
			flames.Rate = 16
			flames.Speed = NumberRange.new(0.5, 2)
			flames.SpreadAngle = Vector2.new(180, 180)
			flames.Acceleration = Vector3.new(0, 9, 0)
			flames.Rotation = NumberRange.new(-20, 20)
			flames.Parent = spot
			table.insert(fireParts, flames)

			local embers = Instance.new("ParticleEmitter")
			embers.Name = "KindleEmbers"
			embers.Texture = VfxPack.GLOW
			embers.Color = ColorSequence.new(FIRE_TIP)
			embers.LightEmission = 1
			embers.LightInfluence = 0
			embers.Brightness = 2
			embers.Size = NumberSequence.new(0.26 * scale, 0)
			embers.Lifetime = NumberRange.new(0.6, 1.2)
			embers.Rate = 3
			embers.Speed = NumberRange.new(1, 4)
			embers.SpreadAngle = Vector2.new(180, 180)
			embers.Drag = 1
			embers.Acceleration = Vector3.new(0, 6, 0)
			embers.Parent = spot
			table.insert(fireParts, embers)
		end
		local blade = part("Blade")
		if blade then
			local light = Instance.new("PointLight")
			light.Name = "KindleLight"
			light.Color = FIRE_TIP
			light.Brightness = 0.8
			light.Range = 14
			light.Shadows = false
			light.Parent = blade
			table.insert(fireParts, light)
		end
	end

	local function ignite(warning: Warning)
		at(warning.hits, function()
			Fx.shockwave(warning.at, Castellan.ARENA.RADIUS, FIRE_CORE, 0.55)
			SlamFx.kickDust(warning.at, DUST, 60)
			Fx.sound("FireIgnite", warning.at, 2, 0.6)
			Fx.sound("SlamImpact", warning.at, 0.9, 0.8)
			shakeFrom(warning.at, 0.9, 90)
		end)
	end

	-- The rest -------------------------------------------------------------------------

	-- A gold sheen while he's open to more damage.
	local function sheen(untilTime: number)
		local highlight = Instance.new("Highlight")
		highlight.Adornee = model
		highlight.FillColor = STAGGER_COLOR
		highlight.OutlineColor = STAGGER_COLOR
		highlight.OutlineTransparency = 0.35
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = Fx.folder()
		run(function(now)
			highlight.FillTransparency = 0.78 + 0.12 * math.sin(now * 9)
			return now < untilTime and freedAt == nil
		end, function()
			highlight:Destroy()
		end)
	end

	-- Motes of soul light circling his head.
	local function dazed(untilTime: number)
		local motes: { Part } = {}
		for _ = 1, 4 do
			local mote = ghostPart(Vector3.one * 0.7, CFrame.new(rootPosition()))
			mote.Shape = Enum.PartType.Ball
			mote.Material = Enum.Material.Neon
			mote.Color = SOUL
			mote.Transparency = 0.15
			mote.Parent = Fx.folder()
			table.insert(motes, mote)
		end
		run(function(now)
			local head = part("Head")
			local center = (if head then head.Position else rootPosition()) + UP * 3.4
			for index, mote in motes do
				local angle = now * 4 + index / #motes * TAU
				mote.CFrame = CFrame.new(
					center
						+ Vector3.new(
							math.cos(angle) * 2.8,
							math.sin(now * 5 + index) * 0.3,
							math.sin(angle) * 2.8
						)
				)
			end
			return now < untilTime
		end, function()
			for _, mote in motes do
				mote:Destroy()
			end
		end)
	end

	local function clear()
		local stopped = table.clone(running)
		table.clear(running)
		for _, entry in stopped do
			if entry.stop then
				entry.stop()
			end
		end
		Telegraph.clear()
		showBladeTrail(false)
		holdHook(true)
		for _, instance in wardParts do
			instance:Destroy()
		end
		table.clear(wardParts)
		putOut()
	end

	return {
		warn = function(warning)
			Telegraph.show(warning)
			local effect = warning.effect
			if effect == "Cleave1" then
				cleave(warning, true)
			elseif effect == "Cleave2" then
				cleave(warning, false)
			elseif effect == "Slam" then
				slam(warning)
			elseif effect == "Gravefire" then
				ignite(warning)
			end
			-- (The hook and the whirl come with their own message.)
		end,
		hook = hook,
		hooked = function(who, distance)
			caught = { distance = distance, at = serverNow() }
			local character = who.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root and root:IsA("BasePart") then
				Fx.sparks(root.Position, Color3.fromRGB(255, 210, 170), 18)
				Fx.sound("Catch", root, 1.2, 0.7)
			end
			if who == player and lastThrow then
				dragMe(lastThrow)
			end
		end,
		stuck = function(_pillar, untilTime)
			Fx.floatText(model, "STAGGERED", STAGGER_COLOR, true)
			sheen(untilTime)
		end,
		freed = function(pillar)
			freedAt = serverNow()
			topple(pillar)
		end,
		whirl = whirl,
		knocked = function(who, from)
			local character = who.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root and root:IsA("BasePart") then
				SlamFx.kickDust(root.Position - UP * 3, DUST, 12)
			end
			if who == player then
				knockMe(from)
			end
		end,
		roar = function(startedAt)
			at(startedAt + 1.05, function()
				local center = rootPosition()
				local floor = center - UP * 9.5
				Fx.sound("MobWindup", center, 2, 0.55)
				Fx.sound("SlamImpact", center, 0.6, 0.75)
				SlamFx.kickDust(floor, DUST, 80)
				for i = 0, 2 do
					SlamFx.shockwave(floor, UP, {
						from = 3,
						to = 30,
						width = { 2.6, 0.5 },
						height = { 1.2, 0.2 },
						seconds = 0.8,
						delay = i * 0.16,
						transparency = 0.6,
					})
				end
				shakeFrom(center, 1, 90)
			end)
		end,
		stunned = function(untilTime)
			Fx.floatText(model, "STUNNED", SOUL, true)
			dazed(untilTime)
		end,
		anchorBroke = function(where)
			Fx.sparks(where + UP, SOUL, 40)
			Fx.shockwave(where - UP * 2.8, 9, SOUL, 0.4)
			SlamFx.kickDust(where - UP * 2.8, DUST, 24)
			SlamFx.throwDirt(
				where - UP * 2,
				14,
				NumberRange.new(0.5, 1.2),
				NumberRange.new(8, 20),
				NumberRange.new(16, 30),
				NumberRange.new(0.5, 2),
				1.4,
				true
			)
			Fx.sound("RockBreak", where, 1.2, 0.9)
			shakeFrom(where, 0.4, 45)
		end,
		ward = wardUp,
		fire = function(since, center)
			putOut()
			if since then
				burn(center)
				kindle()
			end
		end,
		died = function()
			clear()
			local center = rootPosition()
			local floor = center - UP * 9.5
			local wind = bigWind(1.8)
			SlamFx.startSwirl(wind, floor, UP)
			Fx.sound("DeathStone", center, 1.6, 0.6)
			Fx.sound("MobWindup", center, 1.8, 0.5)
			shakeFrom(center, 0.8, 90)
			local startedAt = serverNow()
			local nextSpark = 0
			local burst = false
			run(function(now)
				local time = now - startedAt
				SlamFx.swirlWind(wind, math.clamp(time / 2.6 - 0.2, 0, 1))
				if now >= nextSpark and time < 2.2 then
					nextSpark = now + 0.12
					Fx.sparks(
						rootPosition()
							+ Vector3.new(
								random:NextNumber(-3, 3),
								random:NextNumber(-6, 5),
								random:NextNumber(-3, 3)
							),
						SOUL,
						10
					)
				end
				if time >= 2.2 and not burst then
					burst = true
					Fx.sparks(rootPosition(), SOUL, 90)
					Fx.shockwave(floor, 34, SOUL, 0.7)
					Fx.sound("SlamImpact", rootPosition(), 0.9, 0.7)
					shakeFrom(floor, 0.8, 90)
				end
				-- He thins out to nothing.
				local gone = math.clamp((time - 1.4) / 1, 0, 1)
				for _, piece in model:GetDescendants() do
					if piece:IsA("BasePart") then
						piece.LocalTransparencyModifier = gone
					elseif piece:IsA("Light") then
						piece.Enabled = gone < 0.5
					end
				end
				return time < 3
			end, function()
				SlamFx.fadeWind(wind)
			end)
		end,
		clear = clear,
		destroy = function()
			clear()
			connection:Disconnect()
			scraping:Disconnect()
		end,
	}
end

return { new = show }
