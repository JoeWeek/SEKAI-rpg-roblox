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
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local VfxPack = require(script.Parent.VfxPack)

local player = Players.LocalPlayer
local random = Random.new()

local TAU = math.pi * 2

-- Look ------------------------------------------------------------------------

-- Dusty shockwaves and dust (the game's muted palette). Shockwave bands
-- aren't lit by the sun, so they're kept dim and see-through.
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

-- Wind: spinning rings of wind stream off the body while it flies. They
-- hang in the air behind it, so the jump and the dive leave a tunnel of
-- wind, with a soft haze around it. On landing the same wind becomes a
-- whirlwind rising round the landing spot, and a gust rolls out along the
-- ground. Textures from Joseph's VFX packs (Big/Tornado-01, Anime/Wind-02).
local WIND_RING_TEXTURES = VfxPack.WIND_RINGS
local WIND_HAZE_TEXTURE = VfxPack.WIND_HAZE
local WIND_GUST_TEXTURE = VfxPack.WIND_GUST
-- Speed lines rushing past the body (Joseph's "vfx pack" Line2).
local WIND_STREAK_TEXTURE = VfxPack.SPEED_LINE
local WIND_TINT = Color3.fromRGB(120, 120, 118)
-- Rings a second per stud a second of flight, so a slow moment at the top
-- of the jump doesn't pile them up in one spot.
local WIND_RATE_PER_SPEED = 2.2
local WIND_RATE = NumberRange.new(14, 85)
local SWIRL_TIME = 1.4 -- seconds the whirlwind lasts after landing
local SWIRL_RATE = 55 -- rings a second at its start

-- Broken ground: slabs scattered across a rough circle (its edge wobbles in
-- and out), each its own size, turned its own way and kicked up at its own
-- angle, with loose rubble between them. Nothing lines up in rings.
export type BreakSpec = {
	radius: number, -- the rough edge
	count: number, -- slabs to try for (ones that would overlap are dropped)
	smallest: Vector3, -- width, thickness, depth
	largest: Vector3,
	tilt: NumberRange, -- degrees: up to Max near the middle, Min at the edge
	spread: number, -- seconds for the break to run out to the edge
	rubble: number, -- small loose chunks among the slabs
	rubbleSize: NumberRange,
}
-- Landing: out to about the damage radius.
local LANDING_BREAK: BreakSpec = {
	radius = 14.5,
	count = 64,
	smallest = Vector3.new(1.1, 0.6, 0.9),
	largest = Vector3.new(3.9, 1.4, 3.1),
	tilt = NumberRange.new(6, 40),
	spread = 0.18,
	rubble = 28,
	rubbleSize = NumberRange.new(0.35, 0.95),
}
-- Takeoff: a little patch under the feet.
local TAKEOFF_BREAK: BreakSpec = {
	radius = 2.6,
	count = 9,
	smallest = Vector3.new(0.6, 0.4, 0.5),
	largest = Vector3.new(1.5, 0.6, 1.2),
	tilt = NumberRange.new(8, 28),
	spread = 0.05,
	rubble = 6,
	rubbleSize = NumberRange.new(0.2, 0.45),
}
local LANDING_HOLD = 2.6 -- seconds the broken ground stays before sinking
-- The landing sound (SoundList SlamImpact, Joseph's GroundImpact) rushes in
-- before its hit: it starts this many seconds early, so the hit lands on
-- the "Land" event.
local IMPACT_SOUND_LEAD = 0.34
local TAKEOFF_HOLD = 1.3
local EARLY_STOP = 0.15 -- seconds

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

export type Wind = {
	holder: Part,
	-- Follows the body, its Y along the way the body is moving.
	follow: Attachment,
	followRings: { ParticleEmitter },
	followHaze: ParticleEmitter,
	-- A box round the body, also along its way, that streaks rush out of.
	streakBox: Part,
	streaks: ParticleEmitter,
	-- Stands on the landing spot.
	swirl: Attachment,
	swirlEmitters: { ParticleEmitter },
	gust: ParticleEmitter,
	direction: Vector3, -- smoothed direction of travel
	last: Vector3?, -- where the body was last frame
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
	time: number, -- how far the animation had got when it last played
	events: { RBXScriptConnection },
	tookOff: boolean,
	impactSounded: boolean,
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

-- One slab of broken ground at `position`: pops up out of the ground,
-- turned `yaw` from facing `outward` and kicked up `tilt` degrees (the edge
-- nearer the impact raised; negative raises the far edge), holds, then
-- sinks back down. It looks like the ground it comes out of (cobbles, grass
-- over dirt, a wooden floor...).
local function slab(
	params: RaycastParams,
	position: Vector3,
	outward: Vector3,
	size: Vector3,
	yaw: number,
	tilt: number,
	roll: number,
	sink: number, -- share of its thickness left below the ground
	delay: number,
	hold: number
)
	local hit = groundBelow(params, position, 6, 10)
	if hit == nil then
		return
	end
	local look = lookOf(hit)
	local up = if hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis
	local facing = outward - up * outward:Dot(up)
	if facing.Magnitude < 1e-3 then
		return
	end
	facing = facing.Unit
	local base = CFrame.fromMatrix(hit.Position, facing:Cross(up), up) * CFrame.Angles(0, yaw, 0)
	local final = base
		* CFrame.Angles(-math.rad(tilt), 0, math.rad(roll))
		* CFrame.new(0, -size.Y * sink, 0)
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
		local pop = random:NextNumber(0.1, 0.2)
		tween(body, pop, { CFrame = final }, Enum.EasingStyle.Back)
		tween(top, pop, { CFrame = final * skin }, Enum.EasingStyle.Back)
		task.wait(pop + hold + random:NextNumber(0, 0.5))
		local down = CFrame.new(0, -size.Y - 1, 0)
		tween(
			body,
			0.8,
			{ CFrame = final * down, Transparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		tween(
			top,
			0.8,
			{ CFrame = final * down * skin, Transparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.wait(0.85)
		body:Destroy()
		top:Destroy()
	end)
end

-- A small loose chunk lying at an odd angle among the slabs: a bit of the
-- surface or of what's underneath.
local function rubble(
	params: RaycastParams,
	position: Vector3,
	side: number,
	delay: number,
	hold: number
)
	local hit = groundBelow(params, position, 6, 10)
	if hit == nil then
		return
	end
	local look = lookOf(hit)
	local surface = random:NextNumber() < 0.5
	local turn = CFrame.Angles(
		random:NextNumber(0, TAU),
		random:NextNumber(0, TAU),
		random:NextNumber(0, TAU)
	)
	local final = CFrame.new(hit.Position + hit.Normal * side * 0.2) * turn
	local hidden = CFrame.new(hit.Position - hit.Normal * (side + 0.5)) * turn
	local part = piece(
		Vector3.new(side, side * random:NextNumber(0.55, 1), side * random:NextNumber(0.7, 1.25)),
		hidden,
		vary(if surface then look.color else look.dirtColor, 0.1),
		if surface then look.material else look.dirtMaterial
	)
	part.Parent = Fx.folder()
	task.delay(delay, function()
		local pop = random:NextNumber(0.1, 0.18)
		tween(part, pop, { CFrame = final }, Enum.EasingStyle.Back)
		task.wait(pop + hold + random:NextNumber(0, 0.5))
		tween(
			part,
			0.7,
			{ CFrame = final - hit.Normal * (side + 0.6), Transparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.wait(0.75)
		part:Destroy()
	end)
end

-- Breaks the ground around `center` as `spec` says. The break runs outwards
-- from the middle, a little unevenly.
local function breakGround(params: RaycastParams, center: Vector3, spec: BreakSpec, hold: number)
	-- A ragged edge: a few slow wobbles of the reach around the circle.
	local wobbles: { { number } } = {}
	for _, lobes in { 2, 3, 5 } do
		table.insert(wobbles, { lobes, random:NextNumber(0, TAU), random:NextNumber(0.05, 0.13) })
	end
	local function reachAt(angle: number): number
		local scale = 1
		for _, wobble in wobbles do
			scale += math.sin(angle * wobble[1] + wobble[2]) * wobble[3]
		end
		return spec.radius * scale
	end

	-- Where slabs already are (flat centre, rough radius), so they don't
	-- pile into each other.
	local placed: { { at: Vector3, radius: number } } = {}
	local function free(at: Vector3, radius: number): boolean
		for _, other in placed do
			if (other.at - at).Magnitude < (other.radius + radius) * 0.7 then
				return false
			end
		end
		return true
	end

	local smallest, largest = spec.smallest, spec.largest
	for _ = 1, spec.count do
		for _ = 1, 8 do
			local angle = random:NextNumber(0, TAU)
			local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
			-- Spread evenly over the area, not bunched in the middle.
			local share = math.sqrt(random:NextNumber(0.01, 1))
			local at = center + direction * reachAt(angle) * share
			-- The biggest slabs about halfway out; smaller broken bits in
			-- the middle and at the edge.
			local grow = 0.6 + 0.4 * math.sin(share * math.pi)
			local size = Vector3.new(
				random:NextNumber(smallest.X, largest.X) * grow,
				random:NextNumber(smallest.Y, largest.Y),
				random:NextNumber(smallest.Z, largest.Z) * grow
			)
			local radius = math.max(size.X, size.Z) / 2
			if not free(at, radius) then
				continue
			end
			table.insert(placed, { at = at, radius = radius })

			-- Mostly facing away from the impact, but every slab its own way
			-- and some any way at all.
			local yaw = if random:NextNumber() < 0.3
				then random:NextNumber(-math.pi, math.pi)
				else random:NextNumber(-0.7, 0.7)
			local steepness = spec.tilt.Max - (spec.tilt.Max - spec.tilt.Min) * share
			local tilt = steepness * random:NextNumber(0.45, 1.2)
			if random:NextNumber() < 0.12 then
				tilt = -tilt * 0.6 -- tipped the other way
			end
			slab(
				params,
				at,
				direction,
				size,
				yaw,
				tilt,
				random:NextNumber(-14, 14),
				random:NextNumber(0.05, 0.45),
				spec.spread * share + random:NextNumber(0, 0.06),
				hold
			)
			break
		end
	end

	for _ = 1, spec.rubble do
		local angle = random:NextNumber(0, TAU)
		local share = math.sqrt(random:NextNumber(0.02, 0.9))
		rubble(
			params,
			center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reachAt(angle) * share,
			random:NextNumber(spec.rubbleSize.Min, spec.rubbleSize.Max),
			spec.spread * share + random:NextNumber(0, 0.08),
			hold
		)
	end
end

-- Loose cubes of dirt thrown up and away from `center`. They bounce off the
-- ground (they're light, so they barely nudge anyone), then shrink away.
-- `native`: they're all made of what's underfoot (chips off a stone floor)
-- instead of mostly dirt.
local function throwDirt(
	center: Vector3,
	count: number,
	sizes: NumberRange,
	outward: NumberRange,
	upward: NumberRange,
	startRadius: NumberRange,
	life: number,
	native: boolean?
)
	local folder = Fx.folder()
	local look = lookOf(groundBelow(groundParams(), center, 3, 6))
	local dirt = if native then look.dirtColor else dirtColor()
	local dirtMaterial = if native then look.dirtMaterial else Enum.Material.Ground
	for _ = 1, count do
		local angle = random:NextNumber(0, TAU)
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = random:NextNumber(sizes.Min, sizes.Max)
		local cube = Instance.new("Part")
		cube.Size = Vector3.new(
			side * random:NextNumber(0.7, 1.15),
			side * random:NextNumber(0.5, 0.95),
			side * random:NextNumber(0.65, 1.1)
		)
		cube.CFrame = CFrame.new(
			center
				+ direction * random:NextNumber(startRadius.Min, startRadius.Max)
				+ Vector3.new(0, side * 0.6 + 0.4, 0)
		) * CFrame.Angles(
			random:NextNumber(0, TAU),
			random:NextNumber(0, TAU),
			random:NextNumber(0, TAU)
		)
		-- Some are bits of the surface (cobbles, turf...), most are dirt.
		if random:NextNumber() < 0.35 then
			cube.Color = vary(look.color, 0.08)
			cube.Material = look.material
		else
			cube.Color = vary(dirt, 0.12)
			cube.Material = dirtMaterial
		end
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
	-- Emitters pointing outwards all round the circle, a little upwards. One
	-- each: particles leave the way their emitter points at the end of the
	-- frame, so turning a single one between bursts sends them all one way.
	local bursts = 16
	local emitters: { ParticleEmitter } = {}
	for i = 1, bursts do
		local angle = (i - 1) / bursts * TAU + random:NextNumber(-0.15, 0.15)
		local attachment = Instance.new("Attachment")
		attachment.CFrame = CFrame.Angles(0, angle, 0) * CFrame.Angles(-math.rad(82), 0, 0)
		attachment.Parent = holder
		local copy = emitter:Clone()
		copy.Parent = attachment
		table.insert(emitters, copy)
	end
	holder.Parent = Fx.folder()
	for _, one in emitters do
		one:Emit(EffectLevel.count(count / bursts))
	end
	task.delay(2, function()
		holder:Destroy()
	end)
end

-- A ring that spreads out along the ground and fades.
export type Wave = {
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

local function numbers(points: { { number } }): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

-- An emitter of wind rings: flat swirls lying across the way they move
-- (VelocityPerpendicular), spinning fast.
local function windEmitter(texture: string, parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(WIND_TINT)
	emitter.LightEmission = 0.7
	emitter.LightInfluence = 0
	emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	emitter.Rotation = NumberRange.new(-360, 360)
	emitter.LockedToPart = false -- rings stay where they were let go
	emitter.Enabled = false
	emitter.Parent = parent
	return emitter
end

-- A line from `position` along `up`, as a frame whose Y is `up`.
local function frameAlong(position: Vector3, up: Vector3): CFrame
	local side = up:Cross(Vector3.zAxis)
	if side.Magnitude < 0.1 then
		side = up:Cross(Vector3.xAxis)
	end
	return CFrame.fromMatrix(position, side.Unit, up)
end

local function makeWind(): Wind
	local holder = piece(Vector3.one * 0.2, CFrame.identity, WIND_TINT, Enum.Material.SmoothPlastic)
	holder.Transparency = 1

	-- Following the body: rings let go behind it, drifting back along its
	-- path, and a soft haze.
	local follow = Instance.new("Attachment")
	follow.Name = "Follow"
	follow.Parent = holder
	local followRings: { ParticleEmitter } = {}
	for _, texture in WIND_RING_TEXTURES do
		local ring = windEmitter(texture, follow)
		ring.EmissionDirection = Enum.NormalId.Bottom
		ring.Speed = NumberRange.new(2, 5)
		ring.SpreadAngle = Vector2.new(20, 20)
		ring.Size = numbers({ { 0, 1.4 }, { 0.3, 4.4, 0.6 }, { 1, 7.5, 1 } })
		ring.Transparency = numbers({ { 0, 1 }, { 0.12, 0.15 }, { 0.6, 0.4 }, { 1, 1 } })
		ring.Lifetime = NumberRange.new(0.35, 0.55)
		ring.RotSpeed = NumberRange.new(280, 420)
		ring.Drag = 3
		table.insert(followRings, ring)
	end
	-- The haze faces the camera, so the wind has body from any side (rings
	-- seen edge-on are thin lines).
	local followHaze = windEmitter(WIND_HAZE_TEXTURE, follow)
	followHaze.Orientation = Enum.ParticleOrientation.FacingCamera
	followHaze.Color = ColorSequence.new(Color3.new(1, 1, 1))
	followHaze.LightEmission = 0.3
	followHaze.EmissionDirection = Enum.NormalId.Bottom
	followHaze.Speed = NumberRange.new(1, 3)
	followHaze.SpreadAngle = Vector2.new(20, 20)
	followHaze.Size = numbers({ { 0, 3 }, { 1, 10, 1.5 } })
	followHaze.Transparency = numbers({ { 0, 1 }, { 0.2, 0.62 }, { 1, 1 } })
	followHaze.Lifetime = NumberRange.new(0.5, 0.75)
	followHaze.RotSpeed = NumberRange.new(100, 160)

	-- Long thin streaks rushing back along the path, all round the body.
	local streakBox =
		piece(Vector3.new(3.4, 4, 3.4), CFrame.identity, WIND_TINT, Enum.Material.SmoothPlastic)
	streakBox.Transparency = 1
	streakBox.Parent = holder
	local streaks = Instance.new("ParticleEmitter")
	streaks.Texture = WIND_STREAK_TEXTURE
	streaks.Color = ColorSequence.new(Color3.fromRGB(222, 222, 216))
	streaks.LightEmission = 0.3
	streaks.LightInfluence = 0
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Shape = Enum.ParticleEmitterShape.Box
	streaks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	streaks.EmissionDirection = Enum.NormalId.Bottom
	streaks.Speed = NumberRange.new(26, 46)
	streaks.Size = numbers({ { 0, 1.7, 0.6 }, { 1, 1.7, 0.6 } })
	streaks.Squash = numbers({ { 0, 0.15 }, { 1, 4 } })
	streaks.Transparency = numbers({ { 0, 1 }, { 0.15, 0.35 }, { 0.6, 0.5 }, { 1, 1 } })
	streaks.Lifetime = NumberRange.new(0.12, 0.24)
	streaks.LockedToPart = false
	streaks.Enabled = false
	streaks.Parent = streakBox

	-- On the landing spot: a whirlwind of rings rising and widening, its
	-- haze, and a gust rolling out flat along the ground.
	local swirl = Instance.new("Attachment")
	swirl.Name = "Swirl"
	swirl.Parent = holder
	local swirlEmitters: { ParticleEmitter } = {}
	for _, texture in WIND_RING_TEXTURES do
		local ring = windEmitter(texture, swirl)
		ring.EmissionDirection = Enum.NormalId.Top
		ring.Speed = NumberRange.new(10, 16)
		ring.SpreadAngle = Vector2.new(5, 5)
		-- Narrow at the ground, opening out as it climbs.
		ring.Size = numbers({ { 0, 2 }, { 0.5, 6.5, 1 }, { 1, 11, 1.5 } })
		ring.Transparency = numbers({ { 0, 1 }, { 0.15, 0.3 }, { 0.75, 0.5 }, { 1, 1 } })
		ring.Lifetime = NumberRange.new(0.7, 0.95)
		ring.RotSpeed = NumberRange.new(240, 320)
		ring.Drag = 0.6
		table.insert(swirlEmitters, ring)
	end
	local swirlHaze = windEmitter(WIND_HAZE_TEXTURE, swirl)
	swirlHaze.Color = ColorSequence.new(Color3.new(1, 1, 1))
	swirlHaze.LightEmission = 0.3
	swirlHaze.EmissionDirection = Enum.NormalId.Top
	swirlHaze.Speed = NumberRange.new(2, 4)
	swirlHaze.Size = numbers({ { 0, 6 }, { 1, 16, 2 } })
	swirlHaze.Transparency = numbers({ { 0, 1 }, { 0.25, 0.75 }, { 1, 1 } })
	swirlHaze.Lifetime = NumberRange.new(0.8, 1.1)
	swirlHaze.RotSpeed = NumberRange.new(90, 140)
	table.insert(swirlEmitters, swirlHaze)

	local gust = windEmitter(WIND_GUST_TEXTURE, swirl)
	gust.Color = ColorSequence.new(Color3.fromRGB(96, 96, 94))
	gust.LightEmission = 1
	gust.Brightness = 0.35
	gust.EmissionDirection = Enum.NormalId.Top
	gust.Speed = NumberRange.new(0.5, 6)
	gust.SpreadAngle = Vector2.new(2, 2)
	gust.Size = numbers({ { 0, 0 }, { 0.45, 13 }, { 1, 19 } })
	gust.Transparency = numbers({ { 0, 1 }, { 0.3, 0.1 }, { 1, 1 } })
	gust.Lifetime = NumberRange.new(0.8, 1)
	gust.RotSpeed = NumberRange.new(-90, 90)
	gust.Drag = 9

	holder.Parent = Fx.folder()
	return {
		holder = holder,
		follow = follow,
		followRings = followRings,
		followHaze = followHaze,
		streakBox = streakBox,
		streaks = streaks,
		swirl = swirl,
		swirlEmitters = swirlEmitters,
		gust = gust,
		direction = Vector3.yAxis,
		last = nil,
		shown = false,
	}
end

-- In the air: the wind stays with the body, its rings let go across the
-- way the body is moving.
local function followWind(wind: Wind, body: Vector3, dt: number)
	local last = wind.last
	wind.last = body
	local speed = 0
	if last then
		local moved = body - last
		speed = moved.Magnitude / math.max(dt, 1 / 240)
		if moved.Magnitude > 1e-3 then
			local blended = wind.direction:Lerp(moved.Unit, math.min(1, dt * 14))
			if blended.Magnitude > 1e-3 then
				wind.direction = blended.Unit
			end
		end
	end
	local along = frameAlong(body, wind.direction)
	wind.follow.CFrame = along
	wind.streakBox.CFrame = along
	local rate = math.clamp(speed * WIND_RATE_PER_SPEED, WIND_RATE.Min, WIND_RATE.Max)
		* EffectLevel.share()
	for _, ring in wind.followRings do
		ring.Rate = rate
	end
	wind.followHaze.Rate = rate * 0.35
	wind.streaks.Rate = rate * 0.9
	if not wind.shown then
		-- In place: start from next frame, so nothing comes out where the
		-- attachment was made.
		wind.shown = true
		task.defer(function()
			for _, ring in wind.followRings do
				ring.Enabled = true
			end
			wind.followHaze.Enabled = true
			wind.streaks.Enabled = true
		end)
	end
end

-- Landed: the wind leaves the body and whirls up round the landing spot.
local function startSwirl(wind: Wind, landing: Vector3, up: Vector3)
	for _, ring in wind.followRings do
		ring.Enabled = false
	end
	wind.followHaze.Enabled = false
	wind.streaks.Enabled = false
	wind.swirl.CFrame = frameAlong(landing + up * 0.3, up)
	for _, emitter in wind.swirlEmitters do
		emitter.Rate = SWIRL_RATE * EffectLevel.share()
		emitter.Enabled = true
	end
	wind.gust:Emit(4)
end

-- The whirlwind thins out as it ends (`progress` 0 to 1).
local function swirlWind(wind: Wind, progress: number)
	local rate = SWIRL_RATE * EffectLevel.share() * (1 - progress) ^ 1.5
	for _, emitter in wind.swirlEmitters do
		emitter.Rate = rate
	end
end

local function fadeWind(wind: Wind)
	for _, emitter in wind.holder:GetDescendants() do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = false
		end
	end
	-- Let the last rings live out their lifetime.
	task.delay(1.3, function()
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

	Fx.sound("SlamJump", root)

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

	-- The wind that followed the body whirls up round the landing spot...
	if slam.wind then
		startSwirl(slam.wind, center, up)
	end
	-- ...the ground breaks across about the damage radius...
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
	local time = if playing then track.TimePosition else slam.time
	slam.time = time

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

	if
		not slam.impactSounded
		and playing
		and (slam.landReached or time >= impactAt - IMPACT_SOUND_LEAD)
	then
		slam.impactSounded = true
		local root = slam.character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			Fx.sound("SlamImpact", root)
		end
	end

	local landedAt = slam.landedAt
	if landedAt == nil then
		-- A dodge can end the animation from the impact on, so one that stops
		-- right by it has landed (someone else's may stop a touch early here).
		local reached = if playing then time >= impactAt else time >= impactAt - EARLY_STOP
		if slam.landReached or reached then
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
				followWind(wind, body, dt)
			end
			return true
		end
	end

	-- Landed: the whirlwind round the landing spot thins out and dies away.
	local wind = slam.wind
	if wind == nil then
		return false
	end
	local elapsed = now - (slam.landedAt or now)
	local progress = math.clamp(elapsed / SWIRL_TIME, 0, 1)
	swirlWind(wind, progress)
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
		time = 0,
		impactSounded = false,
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

-- The pieces of the slam, for other attacks that shake the ground (the
-- Castellan's Grave Slam uses them at his size).
SlamFx.groundParams = groundParams
SlamFx.breakGround = breakGround
SlamFx.throwDirt = throwDirt
SlamFx.kickDust = kickDust
SlamFx.shockwave = shockwave
SlamFx.makeWind = makeWind
SlamFx.followWind = followWind
SlamFx.startSwirl = startSwirl
SlamFx.swirlWind = swirlWind
SlamFx.fadeWind = fadeWind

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
