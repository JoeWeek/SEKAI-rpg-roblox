--!strict
-- WhirlFx: the Whirlwind's wind (Joseph, Dec 28: "heavy wind"). It all turns
-- the way the character spins, and fills the move's hit radius, so you can
-- see how far it reaches:
--   * rings of wind lying over the ground, out to the edge of the radius,
--     with more climbing out of the middle and opening up as they rise
--   * ribbons standing in a funnel round the character, thin streaks
--     racing round at every height, and speed lines thrown off the blade
--   * with every hit, a flat crescent sweeps round the edge, dust is blown
--     out across the ground, and chips of it are torn up
--   * on the last hit, everything bursts outwards
--
-- Runs on every client for every Whirlwind it sees (CombatController calls
-- it with the pose). Effects are local and clean themselves up; nothing here
-- affects gameplay. Textures from Joseph's VFX packs (VfxPack); the dust,
-- dirt and shockwaves are the Ground Slam's (SlamFx).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local Fx = require(script.Parent.Fx)
local SlamFx = require(script.Parent.SlamFx)
local SwingFx = require(script.Parent.SwingFx)
local VfxPack = require(script.Parent.VfxPack)

type Move = WarriorKit.Move

local player = Players.LocalPlayer
local random = Random.new()

local TAU = math.pi * 2
local UP = Vector3.yAxis

-- Look ------------------------------------------------------------------------

local WIND_COLOR = Color3.fromRGB(205, 209, 206)
local STREAK_COLOR = Color3.fromRGB(238, 240, 236)
local DUST_COLOR = Color3.fromRGB(196, 182, 156)

local DRAW_DISTANCE = 250 -- studs from the camera
local SHAKE_DISTANCE = 45
local FADE = 0.3 -- seconds the wind takes to die down after the last hit

-- The rings over the ground, one for each of VfxPack.WIND_RINGS: how high
-- they lie, how far out they reach (share of the radius), degrees a second.
local FLOOR_RINGS = {
	{ height = 0.5, reach = 1.02, spin = 460 },
	{ height = 1.5, reach = 0.84, spin = 620 },
	{ height = 2.7, reach = 0.64, spin = 800 },
}
local RING_TEXTURE_REACH = 0.85 -- the swirls' edge, as a share of the particle's Size

-- The bands of wind racing round: each lives a moment, then starts again
-- somewhere else.
local STREAKS = 14
local BAND_LIFE = NumberRange.new(0.28, 0.5)
local BAND_REACH = NumberRange.new(0.3, 1) -- share of the radius
local BAND_SPAN = NumberRange.new(80, 160) -- degrees
local BAND_SPEED = NumberRange.new(800, 1350) -- degrees per second
local BAND_WIDTH = NumberRange.new(0.2, 0.6)
local BAND_TOP = 7.5 -- highest, near the middle; lower towards the edge
local BAND_TILT = math.rad(9)
local BAND_BEAMS = 2 -- beams per band; each bends round at most 90 degrees

-- The walls: ribbons standing on edge, stacked into a funnel that opens
-- up as it climbs. They're what you see of the wind from the side.
local WALLS = 28
local WALL_WIDTH = NumberRange.new(0.45, 1.5) -- how tall a ribbon stands
local WALL_TOP = 12
local WALL_REACH = { 0.26, 0.62 } -- share of the radius, on the ground and on top
local WALL_LEAN = 0.45 -- how far they lean out

-- Speed lines thrown off along the way the blade goes, from points going
-- round with it: share of the radius, and height.
local THROWN = { { 0.45, 3.2 }, { 0.7, 2.2 }, { 0.95, 1.4 } }

-- Small helpers -----------------------------------------------------------------

local function pick(range: NumberRange): number
	return random:NextNumber(range.Min, range.Max)
end

local function numbers(points: { { number } }): NumberSequence
	local keypoints: { NumberSequenceKeypoint } = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The ground under the character's feet.
local function feetOf(character: Model, root: BasePart): Vector3
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	return root.Position - UP * (hip + root.Size.Y / 2)
end

-- Out from the middle at `angle`, which grows the way the character spins
-- (to its left: anticlockwise from above).
local function outward(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, -math.sin(angle))
end

local function along(angle: number): Vector3
	return Vector3.new(-math.sin(angle), 0, -math.cos(angle))
end

-- Which way the blade points: out to the character's right (WhirlPose).
local function bladeAngle(root: BasePart): number
	local right = root.CFrame.RightVector
	return math.atan2(-right.Z, right.X)
end

local function shakeMe(at: Vector3, mine: boolean, strength: number)
	local character = player.Character
	local root = if character then rootOf(character) else nil
	if mine then
		Fx.shake(strength)
	elseif root and (root.Position - at).Magnitude < SHAKE_DISTANCE then
		Fx.shake(strength * 0.5)
	end
end

-- Parts of it ---------------------------------------------------------------------

local function emitter(parent: Attachment, texture: string): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Texture = texture
	made.Color = ColorSequence.new(WIND_COLOR)
	made.LightEmission = 0.35
	made.LightInfluence = 0.3
	made.EmissionDirection = Enum.NormalId.Top
	made.SpreadAngle = Vector2.zero
	made.Enabled = false
	made.Parent = parent
	return made
end

local function attachmentOn(holder: Part, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = holder
	return attachment
end

-- Flat swirls over the ground, staying with the character.
local function floorRings(holder: Part, radius: number): { ParticleEmitter }
	local made: { ParticleEmitter } = {}
	for index, texture in VfxPack.WIND_RINGS do
		local look = FLOOR_RINGS[index]
		local size = radius * look.reach / RING_TEXTURE_REACH
		local ring = emitter(attachmentOn(holder, UP * look.height), texture)
		-- Flat: they lie across the way they (barely) fly, which is up.
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.Speed = NumberRange.new(0.05)
		ring.Size = numbers({ { 0, size * 0.7 }, { 0.3, size * 0.95 }, { 1, size } })
		ring.Transparency = numbers({ { 0, 1 }, { 0.18, 0.25 }, { 0.6, 0.45 }, { 1, 1 } })
		ring.Rotation = NumberRange.new(0, 360)
		-- Positive turns anticlockwise seen from above.
		ring.RotSpeed = NumberRange.new(look.spin * 0.85, look.spin)
		ring.Lifetime = NumberRange.new(0.45, 0.6)
		ring.Rate = 9
		ring.LockedToPart = true
		table.insert(made, ring)
	end
	return made
end

-- Swirls climbing out of the middle and opening up, with a soft haze.
local function funnel(holder: Part, radius: number): { ParticleEmitter }
	local made: { ParticleEmitter } = {}
	local at = attachmentOn(holder, UP * 0.4)
	for _, texture in VfxPack.WIND_RINGS do
		local ring = emitter(at, texture)
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.SpreadAngle = Vector2.new(5, 5)
		ring.Speed = NumberRange.new(13, 20)
		ring.Size = numbers({
			{ 0, radius * 0.3 },
			{ 0.5, radius * 0.5, 1 },
			{ 1, radius * 0.75, 1.5 },
		})
		ring.Transparency = numbers({ { 0, 1 }, { 0.2, 0.45 }, { 0.7, 0.62 }, { 1, 1 } })
		ring.Rotation = NumberRange.new(0, 360)
		ring.RotSpeed = NumberRange.new(520, 760)
		ring.Lifetime = NumberRange.new(0.45, 0.65)
		ring.Rate = 16
		table.insert(made, ring)
	end
	local haze = emitter(at, VfxPack.WIND_HAZE)
	haze.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	haze.Speed = NumberRange.new(3, 7)
	haze.Size = numbers({ { 0, radius * 0.5 }, { 1, radius * 1.1, 2 } })
	haze.Transparency = numbers({ { 0, 1 }, { 0.25, 0.68 }, { 1, 1 } })
	haze.Rotation = NumberRange.new(0, 360)
	haze.RotSpeed = NumberRange.new(260, 380)
	haze.Lifetime = NumberRange.new(0.5, 0.7)
	haze.Rate = 14
	table.insert(made, haze)
	return made
end

type Thrown = { at: Attachment, lines: ParticleEmitter, reach: number, height: number }

local function thrownLines(holder: Part, radius: number): { Thrown }
	local made: { Thrown } = {}
	for _, spot in THROWN do
		local at = attachmentOn(holder, Vector3.zero)
		local lines = emitter(at, VfxPack.SPEED_LINE)
		lines.Color = ColorSequence.new(STREAK_COLOR)
		lines.LightInfluence = 0
		lines.Orientation = Enum.ParticleOrientation.VelocityParallel
		lines.EmissionDirection = Enum.NormalId.Front
		lines.SpreadAngle = Vector2.new(9, 14)
		lines.Speed = NumberRange.new(45, 80)
		lines.Size = numbers({ { 0, 1.9, 0.7 }, { 1, 1.9, 0.7 } })
		lines.Squash = numbers({ { 0, 0.3 }, { 1, 4 } })
		lines.Transparency = numbers({ { 0, 1 }, { 0.15, 0.25 }, { 0.6, 0.5 }, { 1, 1 } })
		lines.Lifetime = NumberRange.new(0.12, 0.22)
		lines.Rate = 60
		table.insert(made, { at = at, lines = lines, reach = spot[1] * radius, height = spot[2] })
	end
	return made
end

-- The flat blast that rolls out over the ground.
local function gustOn(holder: Part, radius: number): ParticleEmitter
	local gust = emitter(attachmentOn(holder, UP * 0.6), VfxPack.WIND_GUST)
	gust.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	gust.LightEmission = 1
	gust.Brightness = 0.4
	gust.Speed = NumberRange.new(0.5, 1)
	gust.Rotation = NumberRange.new(-180, 180)
	gust.RotSpeed = NumberRange.new(120, 220)
	gust.Size = numbers({ { 0, radius * 0.2 }, { 0.5, radius * 0.95 }, { 1, radius * 1.25 } })
	gust.Transparency = numbers({ { 0, 1 }, { 0.25, 0.2 }, { 1, 1 } })
	gust.Lifetime = NumberRange.new(0.45, 0.55)
	return gust
end

-- One band of wind: beams bent end to end along an arc.
type Band = {
	points: { Attachment },
	beams: { Beam },
	bornAt: number,
	life: number,
	radius: number,
	height: number,
	span: number, -- radians
	from: number, -- where its head started
	speed: number, -- radians per second
	tilt: CFrame,
	wall: boolean,
}

local function newBand(holder: Part, wall: boolean): Band
	local points: { Attachment } = {}
	for _ = 0, BAND_BEAMS do
		table.insert(points, attachmentOn(holder, Vector3.zero))
	end
	local beams: { Beam } = {}
	for index = 1, BAND_BEAMS do
		local beam = Instance.new("Beam")
		beam.Attachment0 = points[index]
		beam.Attachment1 = points[index + 1]
		beam.FaceCamera = not wall
		beam.Segments = 12
		beam.Color = ColorSequence.new(if wall then WIND_COLOR else STREAK_COLOR)
		beam.LightEmission = if wall then 0.25 else 0.6
		beam.LightInfluence = 0
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = holder
		table.insert(beams, beam)
	end
	return {
		points = points,
		beams = beams,
		bornAt = 0,
		life = 0, -- over, so it starts on its first frame
		radius = 1,
		height = 0,
		span = 1,
		from = 0,
		speed = 0,
		tilt = CFrame.identity,
		wall = wall,
	}
end

local function restartBand(band: Band, now: number, radius: number)
	band.bornAt = now
	band.life = pick(BAND_LIFE)
	if band.wall then
		local climb = random:NextNumber()
		band.height = 0.8 + climb * WALL_TOP
		band.radius = radius * (WALL_REACH[1] + (WALL_REACH[2] - WALL_REACH[1]) * climb)
	else
		-- A low, wide skirt of wind that's tallest in the middle.
		local reach = pick(BAND_REACH)
		band.height = 0.4 + random:NextNumber() ^ 1.3 * BAND_TOP * (1.15 - reach * 0.75)
		band.radius = radius * reach
	end
	band.span = math.rad(pick(BAND_SPAN))
	band.from = random:NextNumber(0, TAU)
	band.speed = math.rad(pick(BAND_SPEED))
	band.tilt = CFrame.Angles(
		random:NextNumber(-BAND_TILT, BAND_TILT),
		0,
		random:NextNumber(-BAND_TILT, BAND_TILT)
	)
	-- Pointed at both ends.
	local width = pick(if band.wall then WALL_WIDTH else BAND_WIDTH)
	for index, beam in band.beams do
		beam.Width0 = width * math.sin(math.pi * (index - 1) / BAND_BEAMS)
		beam.Width1 = width * math.sin(math.pi * index / BAND_BEAMS)
	end
end

-- One frame of a band; `strength` (0 to 1) is how hard the wind blows.
local function drawBand(band: Band, now: number, strength: number)
	local age = (now - band.bornAt) / band.life
	local seen = strength * math.min(1, age * 5) * math.min(1, (1 - age) * 2.5)
	seen *= 0.8
	local step = band.span / BAND_BEAMS
	local head = band.from + band.speed * (now - band.bornAt)
	-- Beams bent this far trace a circle.
	local curve = 4 / 3 * math.tan(step / 4) * band.radius
	local middle = band.tilt + UP * band.height
	for index, point in band.points do
		local angle = head - band.span + step * (index - 1)
		local out = outward(angle)
		-- A wall is as wide as its points' Y axis: up, leaning out.
		local up = if band.wall then (UP + out * WALL_LEAN).Unit else UP
		point.CFrame = middle * CFrame.fromMatrix(out * band.radius, along(angle), up)
	end
	for index, beam in band.beams do
		beam.CurveSize0 = curve
		beam.CurveSize1 = curve
		-- Nothing at the tail, brightest just behind the head.
		local tail = seen * (index - 1) / BAND_BEAMS
		local front = seen * index / BAND_BEAMS
		beam.Transparency = NumberSequence.new(1 - tail, 1 - front)
	end
end

-- The moments -------------------------------------------------------------------

-- A crescent of wind sweeping round at `reach` studs, head at `angle`.
local function sweep(feet: Vector3, reach: number, angle: number, size: number, life: number)
	local tilt =
		CFrame.Angles(math.rad(random:NextNumber(-5, 5)), 0, math.rad(random:NextNumber(-5, 5)))
	local toward = outward(angle)
	-- (Z along the axis it turns about, X at the head of the sweep.)
	local frame = tilt * CFrame.fromMatrix(Vector3.zero, toward, UP:Cross(toward), UP)
	SwingFx.crescent(frame + feet + UP * 2.4, reach, 310, size, life, nil, true)
end

local function chips(feet: Vector3, radius: number, count: number, force: number)
	SlamFx.throwDirt(
		feet,
		count,
		NumberRange.new(0.25, 0.7),
		NumberRange.new(10 * force, 24 * force),
		NumberRange.new(14 * force, 28 * force),
		NumberRange.new(3, radius * 0.75),
		0.8,
		true
	)
end

local function blast(feet: Vector3, radius: number)
	SlamFx.kickDust(feet, DUST_COLOR, 64)
	chips(feet, radius, 14, 1.3)
	SlamFx.shockwave(feet, UP, {
		from = 3,
		to = radius + 3,
		width = { 2.4, 0.5 },
		height = { 1.4, 0.2 },
		seconds = 0.5,
		delay = 0,
		transparency = 0.5,
	})
	SlamFx.shockwave(feet, UP, {
		from = 2,
		to = radius + 8,
		width = { 1.2, 0.3 },
		height = { 0.3, 0.1 },
		seconds = 0.65,
		delay = 0.08,
		transparency = 0.6,
	})
end

type Whirl = {
	character: Model,
	root: BasePart,
	mine: boolean,
	holder: Part,
	radius: number,
	hitTimes: { number },
	nextHit: number,
	startedAt: number,
	emitters: { ParticleEmitter },
	thrown: { Thrown },
	gust: ParticleEmitter,
	bands: { Band },
	blowing: boolean,
	spin: number, -- the way the blade points
}

local whirls: { Whirl } = {}

local WhirlFx = {}

local function setBlowing(whirl: Whirl, on: boolean)
	whirl.blowing = on
	for _, made in whirl.emitters do
		made.Enabled = on
	end
end

-- One frame. Returns false once it's over.
local function update(whirl: Whirl, now: number): boolean
	local character, root = whirl.character, whirl.root
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local alive = root.Parent ~= nil and humanoid ~= nil and humanoid.Health > 0
	local elapsed = now - whirl.startedAt
	local last = whirl.hitTimes[#whirl.hitTimes]

	if alive and elapsed < last then
		local feet = feetOf(character, root)
		whirl.holder.CFrame = CFrame.new(feet)
		whirl.spin = bladeAngle(root)
		for index, spot in whirl.thrown do
			local angle = whirl.spin + (index - 1) * TAU / #whirl.thrown
			spot.at.CFrame =
				CFrame.lookAlong(outward(angle) * spot.reach + UP * spot.height, along(angle))
		end
		if not whirl.blowing then
			setBlowing(whirl, true)
		end
	elseif whirl.blowing then
		setBlowing(whirl, false)
	end

	while alive and whirl.nextHit <= #whirl.hitTimes and elapsed >= whirl.hitTimes[whirl.nextHit] do
		local index = whirl.nextHit
		whirl.nextHit += 1
		local feet = feetOf(character, root)
		local final = index == #whirl.hitTimes
		-- Out at the edge and closer in by turns, and all of it at the end.
		if index % 2 == 1 or final then
			sweep(feet, whirl.radius - 2, whirl.spin, 2.6, 0.42)
		end
		if index % 2 == 0 or final then
			sweep(feet, whirl.radius * 0.62, whirl.spin + math.pi, 2, 0.36)
		end
		whirl.gust:Emit(if final then 3 else 1)
		if final then
			blast(feet, whirl.radius)
		else
			SlamFx.kickDust(feet, DUST_COLOR, 32)
			chips(feet, whirl.radius, 5, 1)
		end
		shakeMe(feet, whirl.mine, if final then 0.6 else 0.16)
	end

	-- The bands die down after the last hit (or at once if it's cut short).
	local strength = if not alive then 0 else math.clamp(1 - (elapsed - last) / FADE, 0, 1)
	strength *= math.min(1, elapsed / 0.12)
	for _, band in whirl.bands do
		if now - band.bornAt >= band.life then
			restartBand(band, now, whirl.radius)
		end
		drawBand(band, now, strength)
	end
	return alive and elapsed < last + FADE
end

-- The wind of `move` round `character`, from now until its last hit.
function WhirlFx.play(character: Model, move: Move)
	local root = rootOf(character)
	local camera = Workspace.CurrentCamera
	if root == nil or #move.hitTimes == 0 then
		return
	end
	if camera and (camera.CFrame.Position - root.Position).Magnitude > DRAW_DISTANCE then
		return
	end
	local radius = move.range
	local holder = Instance.new("Part")
	holder.Name = "WhirlWind"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(feetOf(character, root))

	local emitters = floorRings(holder, radius)
	for _, made in funnel(holder, radius) do
		table.insert(emitters, made)
	end
	local thrown = thrownLines(holder, radius)
	for _, spot in thrown do
		table.insert(emitters, spot.lines)
	end
	local bands: { Band } = {}
	for index = 1, STREAKS + WALLS do
		table.insert(bands, newBand(holder, index > STREAKS))
	end
	local gust = gustOn(holder, radius)
	holder.Parent = Fx.folder()

	table.insert(whirls, {
		character = character,
		root = root,
		mine = character == player.Character,
		holder = holder,
		radius = radius,
		hitTimes = move.hitTimes,
		nextHit = 1,
		startedAt = os.clock(),
		emitters = emitters,
		thrown = thrown,
		gust = gust,
		bands = bands,
		blowing = false,
		spin = bladeAngle(root),
	})
	gust:Emit(2)
end

-- PreRender: the bodies are posed for this frame, so the wind sits where the
-- character is drawn.
RunService.PreRender:Connect(function()
	local now = os.clock()
	for index = #whirls, 1, -1 do
		local whirl = whirls[index]
		if not update(whirl, now) then
			table.remove(whirls, index)
			setBlowing(whirl, false)
			for _, band in whirl.bands do
				for _, beam in band.beams do
					beam.Enabled = false
				end
			end
			-- Let the last particles live out their lifetime.
			task.delay(1, function()
				whirl.holder:Destroy()
			end)
		end
	end
end)

return WhirlFx
