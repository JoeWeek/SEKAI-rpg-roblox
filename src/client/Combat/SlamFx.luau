--!strict
-- SlamFx: the Ground Slam's effects, as Joseph described them:
--   * Takeoff: a little ground breaks under the feet, dust is kicked away
--     and shockwaves spread out.
--   * Wind follows the character up and back down.
--   * Landing: the ground breaks across about the damage radius and cubes
--     of dirt fly out and away from the landing spot.
--   * Circular shockwaves spread from the landing spot.
--   * The wind that followed the character swirls around the landing spot.
--
-- Runs on every client for every character that slams (it watches for the
-- animation), so everyone sees everyone's slam. Effects are local parts
-- that clean themselves up; nothing here affects gameplay. Takeoff and
-- landing follow the animation's "Jump" and "Land" events (fallback times
-- in Shared/Combat/GroundSlam).

local MaterialService = game:GetService("MaterialService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local GroundSlam = require(ReplicatedStorage.Shared.Combat.GroundSlam)
local AnimationWatch = require(script.Parent.AnimationWatch)
local Fx = require(script.Parent.Fx)

local player = Players.LocalPlayer
local random = Random.new()

local TAU = math.pi * 2

-- Look ------------------------------------------------------------------------

-- Pale, slightly cool wind and dusty shockwaves (the game's muted palette).
-- Shockwave bands aren't lit by the sun, so they're kept dim and see-through.
local WIND_COLOR = Color3.fromRGB(214, 222, 230)
local WAVE_COLOR = Color3.fromRGB(196, 186, 164)
local DUST_COLOR = Color3.fromRGB(196, 182, 156)
local DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FALLBACK_DIRT = Color3.fromRGB(108, 90, 70)

-- Terrain materials that MaterialService swaps for a custom variant (the
-- village's stylized cobbles) render nearly black on parts, so broken
-- slabs of them get a top that matches what the terrain looks like.
local TERRAIN_STAND_IN: { [Enum.Material]: { color: Color3, material: Enum.Material } } = {
	[Enum.Material.Cobblestone] = {
		color = Color3.fromRGB(176, 154, 122),
		material = Enum.Material.Sandstone,
	},
}

-- Wind: thin streaks that circle the body while it flies, then swirl
-- around the landing spot.
local WIND_STREAMS = 5
local WIND_RADIUS = 2.3 -- studs from the body
local WIND_WIDTH = 0.2
local WIND_SPIN = math.rad(760) -- per second while following the body
local WIND_LIFETIME = 0.32 -- how long a streak's tail lasts
local WIND_MAX_LENGTH = 16 -- studs, so a fast fall doesn't draw one endless line
local SWIRL_TIME = 1.5 -- seconds the wind swirls after landing
local SWIRL_RADIUS = 11 -- how far out the swirl spreads
local SWIRL_RISE = 4 -- and how high it climbs

-- Landing: rings of broken ground out to about the damage radius.
type BreakRing = {
	radius: number,
	count: number,
	size: Vector3, -- width (along the ring), thickness, depth (outwards)
	tilt: NumberRange, -- degrees, inner edge raised
}
local LANDING_BREAK: { BreakRing } = {
	{ radius = 1.3, count = 5, size = Vector3.new(1.4, 0.8, 1.2), tilt = NumberRange.new(24, 38) },
	{ radius = 3.4, count = 8, size = Vector3.new(2.2, 1.1, 1.9), tilt = NumberRange.new(20, 34) },
	{ radius = 6.8, count = 13, size = Vector3.new(2.8, 1.2, 2.3), tilt = NumberRange.new(14, 28) },
	{
		radius = 10.3,
		count = 17,
		size = Vector3.new(3.1, 1.3, 2.5),
		tilt = NumberRange.new(10, 22),
	},
	{ radius = 13.8, count = 22, size = Vector3.new(3.3, 1.3, 2.5), tilt = NumberRange.new(5, 15) },
}
-- Takeoff: one small ring under the feet.
local TAKEOFF_BREAK: { BreakRing } = {
	{ radius = 1.8, count = 6, size = Vector3.new(1.2, 0.55, 0.9), tilt = NumberRange.new(14, 26) },
}
local BREAK_SPREAD = 0.035 -- seconds between rings: the break runs outwards
local LANDING_HOLD = 2.6 -- seconds the broken ground stays before sinking
local TAKEOFF_HOLD = 1.3

-- Camera shake reaches players this close to a landing.
local SHAKE_DISTANCE = 45

-- Surfaces that break into chunks of themselves; anything else (grass,
-- paths, leaves) has dirt underneath.
local SOLID: { [Enum.Material]: boolean } = {
	[Enum.Material.Rock] = true,
	[Enum.Material.Slate] = true,
	[Enum.Material.Basalt] = true,
	[Enum.Material.Granite] = true,
	[Enum.Material.Limestone] = true,
	[Enum.Material.Sandstone] = true,
	[Enum.Material.Marble] = true,
	[Enum.Material.Concrete] = true,
	[Enum.Material.Cobblestone] = true,
	[Enum.Material.Brick] = true,
	[Enum.Material.Pavement] = true,
	[Enum.Material.Asphalt] = true,
	[Enum.Material.Sand] = true,
	[Enum.Material.Snow] = true,
	[Enum.Material.Mud] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Salt] = true,
	[Enum.Material.WoodPlanks] = true,
	[Enum.Material.Wood] = true,
}

type Look = {
	color: Color3, -- the surface
	material: Enum.Material,
	dirtColor: Color3, -- what's underneath
	dirtMaterial: Enum.Material,
}

type Stream = {
	a0: Attachment,
	a1: Attachment,
	trail: Trail,
	phase: number, -- angle around the body
	height: number, -- up or down from the body's middle
	reach: number, -- share of the radius
}

type Wind = {
	holder: Part,
	streams: { Stream },
	angle: number,
	shown: boolean,
}

type Slam = {
	character: Model,
	track: AnimationTrack,
	-- When the "Jump" and "Land" events fall in the animation (read once it
	-- has loaded), and whether they have been reached.
	takeoffAt: number?,
	impactAt: number?,
	jumpReached: boolean,
	landReached: boolean,
	events: { RBXScriptConnection },
	tookOff: boolean,
	landedAt: number?,
	landing: Vector3?,
	wind: Wind?,
}

local SlamFx = {}

local slams: { Slam } = {}

-- Ground -----------------------------------------------------------------------

-- Rays for finding the ground skip characters, enemies, NPCs and effects.
local function groundParams(): RaycastParams
	local skip: { Instance } = { Fx.folder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(skip, other.Character)
		end
	end
	for _, name in { "Mobs", "NPCs" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(skip, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function groundBelow(
	params: RaycastParams,
	at: Vector3,
	above: number,
	below: number
): RaycastResult?
	return Workspace:Raycast(
		at + Vector3.new(0, above, 0),
		Vector3.new(0, -(above + below), 0),
		params
	)
end

local function terrainColor(material: Enum.Material): Color3?
	local ok, color = pcall(function()
		return Workspace.Terrain:GetMaterialColor(material)
	end)
	return if ok then color else nil
end

-- The colour of plain dirt in this place (its terrain Ground colour, a
-- little lighter so chunks in shadow don't go black).
local function dirtColor(): Color3
	return (terrainColor(Enum.Material.Ground) or FALLBACK_DIRT):Lerp(Color3.new(1, 1, 1), 0.18)
end

-- True when MaterialService swaps the material for a custom variant.
local function overridden(material: Enum.Material): boolean
	local name = MaterialService:GetBaseMaterialOverride(material)
	return name ~= "" and name ~= material.Name
end

local function lookOf(hit: RaycastResult?): Look
	local color, material = FALLBACK_DIRT, Enum.Material.Ground
	if hit then
		local instance = hit.Instance
		if instance:IsA("Terrain") then
			material = hit.Material
			color = terrainColor(material) or FALLBACK_DIRT
			if overridden(material) then
				-- The variant looks far darker on a part than on terrain:
				-- use a stand-in top over plain dirt.
				local standIn = TERRAIN_STAND_IN[material]
				return {
					color = if standIn then standIn.color else color,
					material = if standIn then standIn.material else Enum.Material.Sandstone,
					dirtColor = dirtColor(),
					dirtMaterial = Enum.Material.Ground,
				}
			end
		elseif instance:IsA("BasePart") then
			color, material = instance.Color, instance.Material
		end
	end
	if SOLID[material] then
		return { color = color, material = material, dirtColor = color, dirtMaterial = material }
	end
	return {
		color = color,
		material = material,
		dirtColor = dirtColor(),
		dirtMaterial = Enum.Material.Ground,
	}
end

-- A colour a little lighter or darker, so pieces don't all match.
local function vary(color: Color3, amount: number): Color3
	local shift = random:NextNumber(-amount, amount)
	if shift >= 0 then
		return color:Lerp(Color3.new(1, 1, 1), shift)
	end
	return color:Lerp(Color3.new(), -shift)
end

local function piece(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false -- never in anyone's way
	part.CanQuery = false
	part.CanTouch = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	-- Slabs packed together would shade each other almost black.
	part.CastShadow = false
	return part
end

local function tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local info = TweenInfo.new(
		seconds,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
	local playing = TweenService:Create(instance, info, goal)
	playing:Play()
	return playing
end

-- One slab of broken ground: pops up out of the ground tilted, with its
-- inner edge raised, holds, then sinks back down. It looks like the ground
-- it comes out of (cobbles, grass over dirt, a wooden floor...).
local function slab(
	params: RaycastParams,
	center: Vector3,
	angle: number,
	distance: number,
	size: Vector3,
	tilt: number,
	delay: number,
	hold: number
)
	local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local hit = groundBelow(params, center + direction * distance, 6, 10)
	if hit == nil then
		return
	end
	local look = lookOf(hit)
	local up = if hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis
	local outward = direction - up * direction:Dot(up)
	if outward.Magnitude < 1e-3 then
		return
	end
	outward = outward.Unit
	-- Facing outwards (LookVector), standing on the ground.
	local base = CFrame.fromMatrix(hit.Position, outward:Cross(up), up)
		* CFrame.Angles(0, math.rad(random:NextNumber(-12, 12)), 0)
	local final = base * CFrame.Angles(-math.rad(tilt), 0, 0) * CFrame.new(0, -size.Y * 0.2, 0)
	local hidden = base * CFrame.new(0, -size.Y - 0.6, 0)
	local skin = CFrame.new(0, size.Y / 2 + 0.06, 0) -- the surface layer on top

	local body = piece(size, hidden, vary(look.dirtColor, 0.08), look.dirtMaterial)
	local top = piece(
		Vector3.new(size.X, 0.25, size.Z),
		hidden * skin,
		vary(look.color, 0.06),
		look.material
	)
	local folder = Fx.folder()
	body.Parent = folder
	top.Parent = folder

	task.delay(delay, function()
		local pop = random:NextNumber(0.12, 0.18)
		tween(body, pop, { CFrame = final }, Enum.EasingStyle.Back)
		tween(top, pop, { CFrame = final * skin }, Enum.EasingStyle.Back)
		task.wait(pop + hold + random:NextNumber(0, 0.4))
		local sink = CFrame.new(0, -size.Y - 1, 0)
		tween(
			body,
			0.8,
			{ CFrame = final * sink, Transparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		tween(
			top,
			0.8,
			{ CFrame = final * sink * skin, Transparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.wait(0.85)
		body:Destroy()
		top:Destroy()
	end)
end

-- Rings of slabs around `center`, the inner ring first.
local function breakGround(
	params: RaycastParams,
	center: Vector3,
	rings: { BreakRing },
	hold: number
)
	for index, ring in rings do
		local start = random:NextNumber(0, TAU)
		for i = 1, ring.count do
			local angle = start + (i - 1) / ring.count * TAU + random:NextNumber(-0.12, 0.12)
			local scale = random:NextNumber(0.85, 1.15)
			slab(
				params,
				center,
				angle,
				ring.radius + random:NextNumber(-0.4, 0.4),
				ring.size * Vector3.new(scale, random:NextNumber(0.9, 1.1), scale),
				random:NextNumber(ring.tilt.Min, ring.tilt.Max),
				(index - 1) * BREAK_SPREAD,
				hold
			)
		end
	end
end

-- Loose cubes of dirt thrown up and away from `center`. They bounce off the
-- ground (they're light, so they barely nudge anyone), then shrink away.
local function throwDirt(
	center: Vector3,
	count: number,
	sizes: NumberRange,
	outward: NumberRange,
	upward: NumberRange,
	startRadius: NumberRange,
	life: number
)
	local folder = Fx.folder()
	local dirt = dirtColor()
	for _ = 1, count do
		local angle = random:NextNumber(0, TAU)
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = random:NextNumber(sizes.Min, sizes.Max)
		local cube = Instance.new("Part")
		cube.Size =
			Vector3.new(side, side * random:NextNumber(0.8, 1), side * random:NextNumber(0.85, 1.1))
		cube.CFrame = CFrame.new(
			center
				+ direction * random:NextNumber(startRadius.Min, startRadius.Max)
				+ Vector3.new(0, side * 0.6 + 0.4, 0)
		) * CFrame.Angles(
			random:NextNumber(0, TAU),
			random:NextNumber(0, TAU),
			random:NextNumber(0, TAU)
		)
		cube.Color = vary(dirt, 0.12)
		cube.Material = Enum.Material.Ground
		cube.TopSurface = Enum.SurfaceType.Smooth
		cube.BottomSurface = Enum.SurfaceType.Smooth
		cube.CanQuery = false
		cube.CanTouch = false
		cube.CustomPhysicalProperties = PhysicalProperties.new(0.4, 0.8, 0.15, 1, 1)
		cube.Parent = folder
		cube.AssemblyLinearVelocity = direction * random:NextNumber(outward.Min, outward.Max)
			+ Vector3.new(0, random:NextNumber(upward.Min, upward.Max), 0)
		cube.AssemblyAngularVelocity = Vector3.new(
			random:NextNumber(-14, 14),
			random:NextNumber(-14, 14),
			random:NextNumber(-14, 14)
		)
		task.delay(life + random:NextNumber(0, 0.6), function()
			if cube.Parent then
				cube.Anchored = true
				tween(
					cube,
					0.35,
					{ Size = Vector3.one * 0.05, Transparency = 1 },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
				task.wait(0.4)
				cube:Destroy()
			end
		end)
	end
end

-- A burst of dust kicked out sideways along the ground.
local function kickDust(center: Vector3, color: Color3, count: number)
	local holder = piece(
		Vector3.one * 0.2,
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		color,
		Enum.Material.SmoothPlastic
	)
	holder.Transparency = 1
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = DUST_TEXTURE
	emitter.Color = ColorSequence.new(color)
	emitter.LightInfluence = 1
	emitter.LightEmission = 0
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.15, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.8),
		NumberSequenceKeypoint.new(1, 6),
	})
	emitter.Lifetime = NumberRange.new(0.7, 1.4)
	emitter.Speed = NumberRange.new(18, 34)
	emitter.Drag = 4
	emitter.Acceleration = Vector3.new(0, 2, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.SpreadAngle = Vector2.new(6, 6)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Enabled = false
	emitter.Parent = attachment
	holder.Parent = Fx.folder()
	-- Point the emitter outwards around the circle, a little upwards.
	local bursts = 16
	for i = 1, bursts do
		local angle = (i - 1) / bursts * TAU + random:NextNumber(-0.15, 0.15)
		attachment.CFrame = CFrame.Angles(0, angle, 0) * CFrame.Angles(-math.rad(82), 0, 0)
		emitter:Emit(math.max(1, math.round(count / bursts)))
	end
	task.delay(2, function()
		holder:Destroy()
	end)
end

-- A ring that spreads out along the ground and fades.
type Wave = {
	from: number,
	to: number,
	width: { number }, -- band width at the start and at the end
	height: { number }, -- how tall the band stands at the start and at the end
	seconds: number,
	delay: number,
	transparency: number,
}

-- Upright on the ground at `center` (Y = `up`).
local function onGround(center: Vector3, up: Vector3): CFrame
	return CFrame.fromMatrix(center, up:Cross(Vector3.zAxis).Unit, up)
end

-- A cylinder adornment's axis runs along its Z: stand it up, lifted half
-- its height so it sits on the ground.
local function bandAt(height: number): CFrame
	return CFrame.new(0, height / 2, 0) * CFrame.Angles(math.rad(90), 0, 0)
end

local function shockwave(center: Vector3, up: Vector3, wave: Wave)
	task.delay(wave.delay, function()
		local holder =
			piece(Vector3.one * 0.2, onGround(center, up), WAVE_COLOR, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		local band = Instance.new("CylinderHandleAdornment")
		band.Adornee = holder
		band.Color3 = WAVE_COLOR
		band.Transparency = wave.transparency
		band.Radius = wave.from
		band.InnerRadius = math.max(0, wave.from - wave.width[1])
		band.Height = wave.height[1]
		band.CFrame = bandAt(wave.height[1])
		band.Parent = holder
		holder.Parent = Fx.folder()
		tween(band, wave.seconds, {
			Radius = wave.to,
			InnerRadius = math.max(0, wave.to - wave.width[2]),
			Height = wave.height[2],
			CFrame = bandAt(wave.height[2]),
			Transparency = 1,
		}, Enum.EasingStyle.Quart)
		task.wait(wave.seconds + 0.05)
		holder:Destroy()
	end)
end

-- Wind -------------------------------------------------------------------------

local function makeWind(): Wind
	local holder =
		piece(Vector3.one * 0.2, CFrame.identity, WIND_COLOR, Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local streams: { Stream } = {}
	for i = 1, WIND_STREAMS do
		local a0 = Instance.new("Attachment")
		local a1 = Instance.new("Attachment")
		a0.Parent = holder
		a1.Parent = holder
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.FaceCamera = true
		trail.Lifetime = WIND_LIFETIME
		trail.MinLength = 0.05
		trail.MaxLength = WIND_MAX_LENGTH
		trail.Color = ColorSequence.new(WIND_COLOR)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(0.5, 0.8),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.15),
		})
		trail.LightEmission = 0.1
		trail.LightInfluence = 0.6
		trail.Enabled = false -- until the streaks are in place
		trail.Parent = holder
		table.insert(streams, {
			a0 = a0,
			a1 = a1,
			trail = trail,
			phase = (i - 1) / WIND_STREAMS * TAU,
			height = -2
				+ (i - 1) / math.max(1, WIND_STREAMS - 1) * 4
				+ random:NextNumber(-0.3, 0.3),
			reach = random:NextNumber(0.8, 1.15),
		})
	end
	holder.Parent = Fx.folder()
	return { holder = holder, streams = streams, angle = random:NextNumber(0, TAU), shown = false }
end

-- Puts the streaks around `center`: `radius` out, `lift` studs up, and
-- `squash` of their spread in height.
local function placeWind(wind: Wind, center: Vector3, radius: number, lift: number, squash: number)
	local half = Vector3.new(0, WIND_WIDTH / 2, 0)
	for _, stream in wind.streams do
		local angle = wind.angle + stream.phase
		local reach = radius * stream.reach
		local at = center
			+ Vector3.new(
				math.cos(angle) * reach,
				lift + stream.height * squash,
				math.sin(angle) * reach
			)
		stream.a0.Position = at - half
		stream.a1.Position = at + half
	end
	if not wind.shown then
		-- Placed: switch the trails on from next frame, so no streak is
		-- drawn from where the attachments were made.
		wind.shown = true
		task.defer(function()
			for _, stream in wind.streams do
				stream.trail.Enabled = true
			end
		end)
	end
end

local function fadeWind(wind: Wind)
	for _, stream in wind.streams do
		stream.trail.Enabled = false
	end
	task.delay(WIND_LIFETIME + 0.1, function()
		wind.holder:Destroy()
	end)
end

-- The middle of a character's body (it flips, so not just the root).
local function bodyCenter(character: Model): Vector3?
	local lower = character:FindFirstChild("LowerTorso")
	local upper = character:FindFirstChild("UpperTorso")
	if lower and upper and lower:IsA("BasePart") and upper:IsA("BasePart") then
		return (lower.Position + upper.Position) / 2
	end
	local torso = character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart")
	return if torso and torso:IsA("BasePart") then torso.Position else nil
end

local function closeToMe(position: Vector3): boolean
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - position).Magnitude <= SHAKE_DISTANCE
end

-- The moments -------------------------------------------------------------------

local function takeoff(slam: Slam)
	local root = slam.character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local params = groundParams()
	local hit = groundBelow(params, root.Position, 1, 8)
	local center = if hit then hit.Position else root.Position - Vector3.new(0, 3, 0)
	local up = if hit and hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis

	-- A little ground breaks under the feet...
	breakGround(params, center, TAKEOFF_BREAK, TAKEOFF_HOLD)
	throwDirt(
		center,
		5,
		NumberRange.new(0.25, 0.5),
		NumberRange.new(5, 10),
		NumberRange.new(10, 16),
		NumberRange.new(1.2, 2),
		0.9
	)
	-- ...dust is kicked away...
	kickDust(center, DUST_COLOR, 44)
	-- ...and shockwaves spread out.
	shockwave(center, up, {
		from = 1.5,
		to = 8,
		width = { 1.4, 0.35 },
		height = { 0.5, 0.12 },
		seconds = 0.4,
		delay = 0,
		transparency = 0.55,
	})
	shockwave(center, up, {
		from = 1,
		to = 11,
		width = { 0.9, 0.25 },
		height = { 0.25, 0.1 },
		seconds = 0.5,
		delay = 0.07,
		transparency = 0.65,
	})
	if slam.character == player.Character then
		Fx.shake(0.25)
	end

	slam.wind = makeWind()
end

local function land(slam: Slam, now: number)
	local root = slam.character:FindFirstChild("HumanoidRootPart")
	local body = bodyCenter(slam.character)
	if root == nil or not root:IsA("BasePart") or body == nil then
		return
	end
	local params = groundParams()
	-- Straight under the body (it may be a little ahead of the root).
	local hit = groundBelow(params, Vector3.new(body.X, root.Position.Y, body.Z), 3, 10)
	local center = if hit then hit.Position else Vector3.new(body.X, root.Position.Y - 3, body.Z)
	local up = if hit and hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis
	slam.landing = center
	slam.landedAt = now

	-- The ground breaks across about the damage radius...
	breakGround(params, center, LANDING_BREAK, LANDING_HOLD)
	-- ...cubes of dirt jump out and away...
	throwDirt(
		center,
		26,
		NumberRange.new(0.6, 1.5),
		NumberRange.new(16, 34),
		NumberRange.new(26, 46),
		NumberRange.new(2, 5),
		1.9
	)
	-- ...and circular shockwaves spread from the landing spot.
	shockwave(center, up, {
		from = 2,
		to = 19,
		width = { 2.6, 0.6 },
		height = { 0.35, 0.12 },
		seconds = 0.55,
		delay = 0,
		transparency = 0.5,
	})
	shockwave(center, up, {
		from = 2,
		to = 15,
		width = { 1.4, 0.4 },
		height = { 0.9, 0.2 },
		seconds = 0.5,
		delay = 0.07,
		transparency = 0.6,
	})
	shockwave(center, up, {
		from = 1,
		to = 24,
		width = { 1.2, 0.3 },
		height = { 0.2, 0.1 },
		seconds = 0.75,
		delay = 0.16,
		transparency = 0.65,
	})
	if closeToMe(center) then
		Fx.shake(if slam.character == player.Character then 0.9 else 0.5)
	end
end

-- One frame of one slam. Returns false once it's over.
local function update(slam: Slam, now: number, dt: number): boolean
	local track = slam.track
	local playing = track.IsPlaying and slam.character.Parent ~= nil
	local time = track.TimePosition

	-- Once the animation has loaded, look up where its events are. The
	-- time check below catches them even on a frame where the event signal
	-- was missed; the signal also covers events saved as markers.
	if slam.takeoffAt == nil and track.Length > 0 then
		slam.takeoffAt = AnimEvents.timeOnTrack(track, GroundSlam.JUMP_EVENT)
			or GroundSlam.TAKEOFF_TIME
		slam.impactAt = AnimEvents.timeOnTrack(track, GroundSlam.LAND_EVENT)
			or GroundSlam.IMPACT_TIME
	end
	local takeoffAt = slam.takeoffAt or GroundSlam.TAKEOFF_TIME
	local impactAt = slam.impactAt or GroundSlam.IMPACT_TIME

	if not slam.tookOff and playing and (slam.jumpReached or time >= takeoffAt) then
		slam.tookOff = true
		takeoff(slam)
	end

	local landedAt = slam.landedAt
	if landedAt == nil then
		if playing and (slam.landReached or time >= impactAt) then
			land(slam, now)
		elseif not playing then
			-- Stopped before it landed (died, or left).
			if slam.wind then
				fadeWind(slam.wind)
			end
			return false
		else
			-- In the air: the wind follows the body.
			local wind = slam.wind
			local body = bodyCenter(slam.character)
			if wind and body then
				wind.angle += WIND_SPIN * dt
				placeWind(wind, body, WIND_RADIUS, 0, 1)
			end
			return true
		end
	end

	-- Landed: the same wind swirls around the landing spot, spreading out,
	-- climbing and slowing down, then dies away.
	local wind, landing = slam.wind, slam.landing
	if wind == nil or landing == nil then
		return false
	end
	local elapsed = now - (slam.landedAt or now)
	local progress = math.clamp(elapsed / SWIRL_TIME, 0, 1)
	local eased = 1 - (1 - progress) ^ 2
	wind.angle += math.rad(1100 - 800 * eased) * dt
	placeWind(
		wind,
		landing,
		WIND_RADIUS + (SWIRL_RADIUS - WIND_RADIUS) * eased,
		1 + SWIRL_RISE * eased,
		0.5
	)
	if progress >= 1 then
		fadeWind(wind)
		return false
	end
	return true
end

local function onPlayed(character: Model, track: AnimationTrack)
	for _, slam in slams do
		if slam.track == track then
			return
		end
	end
	local slam: Slam = {
		character = character,
		track = track,
		jumpReached = false,
		landReached = false,
		events = {},
		tookOff = false,
	}
	for _, connection in
		AnimEvents.onEvent(track, GroundSlam.JUMP_EVENT, function()
			slam.jumpReached = true
		end)
	do
		table.insert(slam.events, connection)
	end
	for _, connection in
		AnimEvents.onEvent(track, GroundSlam.LAND_EVENT, function()
			slam.landReached = true
		end)
	do
		table.insert(slam.events, connection)
	end
	table.insert(slams, slam)
end

local function finish(slam: Slam)
	for _, connection in slam.events do
		connection:Disconnect()
	end
	table.clear(slam.events)
end

function SlamFx.start()
	AnimationWatch.onPlayed({ GroundSlam.ANIMATION_ID }, onPlayed)
	-- PreRender: the bodies are posed for this frame, so the wind sits
	-- where the character is drawn.
	RunService.PreRender:Connect(function(dt: number)
		local now = os.clock()
		for index = #slams, 1, -1 do
			local slam = slams[index]
			if not update(slam, now, dt) then
				finish(slam)
				table.remove(slams, index)
			end
		end
	end)
end

return SlamFx
