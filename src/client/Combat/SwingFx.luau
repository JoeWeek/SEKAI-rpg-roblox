--!strict
-- SwingFx: the sword swings' effects. Each swing has a look (WarriorKit's
-- `swingLook`):
--
-- "Arc" (Slash, Backslash), copied from the clip Joseph sent (Dec 18):
--   * A thick red ribbon trails the point of the blade. It's flat in the
--     plane of the swing, square at the blade and thinning to nothing at
--     its tail.
--   * On the hit, a huge, perfectly circular crescent of wind sweeps round
--     the arc of the swing. It's bright and thick where the blade is and
--     thins round the circle behind it. It turns on a little, grows a
--     little, then breaks up into thin wisps and fades (about 0.4 s).
--   The wind lies in the plane the blade swept through just before the hit
--   (worked out from where the point of the blade went), centred on the
--   chest, so a flat slash gets a flat ring and a diagonal one a tilted
--   ring. MAX_TILT can keep it closer to flat.
--
-- "Thrust" (the third swing, a stab; Joseph, Dec 18):
--   * The same red ribbon, but dead straight along the way you face: it
--     follows how far forward the point gets, not the path it takes.
--   * On the hit, a big, high-impact spike of wind shoots out ahead of the
--     point, with long streaks of wind trailing back along it, three quick
--     rings bursting round it, and a tunnel of spinning wind rings, haze and
--     speed lines from Joseph's VFX packs flying out along it.
--
-- Runs on every client for every character (it watches for the swing
-- animations, like SlamFx), so everyone sees everyone's swings. The wind
-- appears on the animation's hit event. Nothing here affects gameplay.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local AnimationWatch = require(script.Parent.AnimationWatch)
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local VfxPack = require(script.Parent.VfxPack)

type Move = WarriorKit.Move

local SwingFx = {}

-- Look ------------------------------------------------------------------------

-- The red ribbon off the point of the blade.
local TRAIL_NAME = "SwingTipTrail"
local TRAIL_COLOR = Color3.fromRGB(214, 92, 96)
local TRAIL_WIDTH = 0.65 -- studs, measured down the blade from its point
local TRAIL_LIFETIME = 0.24 -- seconds a bit of ribbon lasts
-- Width along the ribbon, newest (at the blade) first: thins to a point.
local TRAIL_WIDTH_SCALE =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.12) })
local TRAIL_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.05),
	NumberSequenceKeypoint.new(0.7, 0.15),
	NumberSequenceKeypoint.new(1, 0.55),
})

-- How long the wind waits after the hit on a round swing (lets the blade
-- carry on a little, so the plane is surer).
local ARC_RING_DELAY = 0.03
-- The wind lies in the swing's plane. A plane tipped further than this
-- from flat (degrees) is tipped back to it: 90 follows every swing, 0
-- always lies flat like in the clip.
local MAX_TILT = 90
-- Characters farther than this from the camera skip the wind (studs).
local DRAW_DISTANCE = 250

-- Seconds past the move's listed hit time to wait for an animation hit
-- event that hasn't come, before showing the wind anyway.
local HIT_GRACE = 0.1

-- Where the plane is read from: the point of the blade over the last
-- PLANE_WINDOW seconds, turning round the chest (PIVOT_HEIGHT studs above
-- the HumanoidRootPart).
local PLANE_WINDOW = 0.12
local PIVOT_HEIGHT = 1
-- Below this much sweep (twice the area, in square studs; a 25 degree arc
-- at arm's length) the blade barely moved, so the wind lies flat instead.
local MIN_SWEEP = 0.15

-- A ring of wind is several bands round the same circle, each from the
-- tail (u = 0, behind the blade) to the head (u = 1, where the blade was),
-- with its width (studs) and transparency at points along it.
type Points = { { number } }
type Band = {
	offset: number, -- studs out from the ring's radius (negative = inside)
	span: number, -- share of the ring's span it covers
	lead: number, -- degrees its head sits ahead (+) or behind (-)
	color: Color3,
	emission: number, -- LightEmission: 1 adds light (glows)
	width: Points,
	transparency: Points,
	fade: number, -- higher fades sooner as it breaks up
	thins: boolean, -- gets thinner as it breaks up
	zOffset: number,
}

-- The round swings' crescent.
local ARC_BANDS: { Band } = {
	-- Soft grey haze on the inside.
	{
		offset = -1.25,
		span = 0.8,
		lead = -10,
		color = Color3.fromRGB(150, 150, 148),
		emission = 0,
		width = { { 0, 0 }, { 0.5, 0.8 }, { 0.85, 2.2 }, { 0.97, 1.4 }, { 1, 0.3 } },
		transparency = { { 0, 1 }, { 0.5, 0.88 }, { 0.85, 0.74 }, { 1, 0.9 } },
		fade = 1,
		thins = false,
		zOffset = 0,
	},
	-- The body of the band.
	{
		offset = -0.5,
		span = 0.92,
		lead = -4,
		color = Color3.fromRGB(210, 210, 206),
		emission = 0.4,
		width = { { 0, 0.02 }, { 0.45, 0.4 }, { 0.8, 1.6 }, { 0.95, 1.2 }, { 1, 0.2 } },
		transparency = { { 0, 1 }, { 0.45, 0.82 }, { 0.82, 0.45 }, { 0.95, 0.5 }, { 1, 0.85 } },
		fade = 1.3,
		thins = true,
		zOffset = 0.01,
	},
	-- The bright core.
	{
		offset = 0,
		span = 1,
		lead = 0,
		color = Color3.fromRGB(250, 250, 247),
		emission = 0.8,
		width = {
			{ 0, 0.03 },
			{ 0.4, 0.2 },
			{ 0.62, 0.55 },
			{ 0.8, 1 },
			{ 0.9, 1.05 },
			{ 0.97, 0.55 },
			{ 1, 0.08 },
		},
		transparency = {
			{ 0, 1 },
			{ 0.3, 0.72 },
			{ 0.6, 0.32 },
			{ 0.8, 0.04 },
			{ 0.93, 0 },
			{ 1, 0.55 },
		},
		fade = 1.6,
		thins = true,
		zOffset = 0.02,
	},
	-- A thin bright rim on the outside edge.
	{
		offset = 0.5,
		span = 0.6,
		lead = -6,
		color = Color3.new(1, 1, 1),
		emission = 1,
		width = { { 0, 0.02 }, { 0.7, 0.12 }, { 1, 0.05 } },
		transparency = { { 0, 1 }, { 0.6, 0.4 }, { 0.9, 0.15 }, { 1, 0.6 } },
		fade = 1.2,
		thins = false,
		zOffset = 0.03,
	},
	-- Wisps: thin streaks that last longest, so the wind breaks up into them.
	{
		offset = 0.3,
		span = 0.98,
		lead = -14,
		color = Color3.fromRGB(235, 235, 232),
		emission = 0.6,
		width = { { 0, 0.03 }, { 1, 0.12 } },
		transparency = { { 0, 1 }, { 0.55, 0.55 }, { 1, 0.3 } },
		fade = 0.8,
		thins = false,
		zOffset = 0.03,
	},
	{
		offset = -0.95,
		span = 0.8,
		lead = -26,
		color = Color3.fromRGB(225, 225, 222),
		emission = 0.6,
		width = { { 0, 0.03 }, { 1, 0.14 } },
		transparency = { { 0, 1 }, { 0.55, 0.6 }, { 1, 0.35 } },
		fade = 0.8,
		thins = false,
		zOffset = 0.03,
	},
	{
		offset = -1.6,
		span = 0.6,
		lead = -42,
		color = Color3.fromRGB(215, 215, 212),
		emission = 0.6,
		width = { { 0, 0.03 }, { 1, 0.12 } },
		transparency = { { 0, 1 }, { 0.55, 0.65 }, { 1, 0.45 } },
		fade = 0.8,
		thins = false,
		zOffset = 0.03,
	},
}

-- How a ring of wind moves: it fades in over `appear` while opening out
-- from `startScale` to full size by `openTime`, keeps growing by `endGrow`
-- (0.12 = 12%), turns `turn` degrees the way the swing went, and from
-- `hold` until `life` breaks up (bands that thin lose `thin` of their width).
type RingStyle = {
	radius: number, -- studs, to the middle of the main band
	span: number, -- degrees of the circle it covers
	life: number,
	appear: number,
	hold: number,
	startScale: number,
	openTime: number,
	endGrow: number,
	turn: number,
	thin: number,
	bands: { Band },
	-- The bands lie flat in the swing's plane instead of turning to face the
	-- camera. For big sweeps over the floor: wide bands that turn look
	-- folded where their beams meet.
	flat: boolean?,
}

-- The round swings' huge circle.
local ARC_RING: RingStyle = {
	radius = 7,
	span = 345,
	life = 0.4,
	appear = 0.06,
	hold = 0.17,
	startScale = 0.9,
	openTime = 0.09,
	endGrow = 0.12,
	turn = 50,
	thin = 0.6,
	bands = ARC_BANDS,
}

-- The thrust's bursts round the spike: a whole circle that snaps open.
local BOOM_BANDS: { Band } = {
	{
		offset = -0.4,
		span = 1,
		lead = 0,
		color = Color3.fromRGB(170, 170, 166),
		emission = 0,
		width = { { 0, 0.9 }, { 0.5, 1.3 }, { 1, 0.9 } },
		transparency = { { 0, 0.78 }, { 0.5, 0.66 }, { 1, 0.78 } },
		fade = 1,
		thins = true,
		zOffset = 0,
	},
	{
		offset = 0,
		span = 1,
		lead = 0,
		color = Color3.fromRGB(250, 250, 247),
		emission = 0.8,
		width = { { 0, 0.24 }, { 0.3, 0.42 }, { 0.65, 0.3 }, { 1, 0.24 } },
		transparency = { { 0, 0.3 }, { 0.3, 0.05 }, { 0.65, 0.25 }, { 1, 0.3 } },
		fade = 1.4,
		thins = true,
		zOffset = 0.02,
	},
}
local BOOM_RING: RingStyle = {
	radius = 2,
	span = 360,
	life = 0.3,
	appear = 0.03,
	hold = 0.07,
	startScale = 0.4,
	openTime = 0.1,
	endGrow = 0.9,
	turn = 120,
	thin = 0.7,
	bands = BOOM_BANDS,
}

-- The thrust ----------------------------------------------------------------

-- The red ribbon: TRAIL_COLOR, TRAIL_WIDTH at the blade thinning to this
-- at its tail, each bit of it lasting TRAIL_LIFETIME.
local THRUST_TAIL_WIDTH = 0.08
local THRUST_HEAD_TRANSPARENCY = 0.05
local THRUST_TAIL_TRANSPARENCY = 0.55
-- Before the hit, the point pulling back this far (studs) starts the
-- ribbon over (the wind-up); after it, the ribbon stops growing.
local THRUST_PULLBACK = 0.3

-- The spike of wind ahead of the point: it shoots out to SPIKE_LENGTH in
-- SPIKE_SHOOT seconds, reaches SPIKE_STRETCH times that as it fades from
-- SPIKE_HOLD to SPIKE_LIFE, and thins as it goes.
local SPIKE_LENGTH = 12
local SPIKE_SHOOT = 0.05
local SPIKE_HOLD = 0.1
local SPIKE_LIFE = 0.36
local SPIKE_STRETCH = 1.2
-- Layers of the spike, widest first: width at its base (it comes to a
-- point), transparency at the base and the point, colour and glow.
type SpikeLayer = {
	width: number,
	base: number,
	point: number,
	color: Color3,
	emission: number,
	length: number, -- share of SPIKE_LENGTH
}
local SPIKE_LAYERS: { SpikeLayer } = {
	{
		width = 6,
		base = 0.88,
		point = 0.96,
		color = Color3.fromRGB(150, 150, 146),
		emission = 0,
		length = 0.7,
	},
	{
		width = 4,
		base = 0.72,
		point = 0.9,
		color = Color3.fromRGB(180, 180, 176),
		emission = 0.2,
		length = 0.85,
	},
	{
		width = 2.3,
		base = 0.3,
		point = 0.6,
		color = Color3.fromRGB(220, 220, 215),
		emission = 0.4,
		length = 0.95,
	},
	{
		width = 1,
		base = 0,
		point = 0.15,
		color = Color3.fromRGB(255, 255, 252),
		emission = 0.9,
		length = 1,
	},
}
-- Streaks of wind trailing back along the spike: this many, from
-- STREAK_REACH studs round its line, each STREAK_LENGTH long, starting up
-- to STREAK_AHEAD studs past the point. They rush forward STREAK_TRAVEL
-- studs as they fade over STREAK_LIFE.
local STREAK_COUNT = 16
local STREAK_REACH = NumberRange.new(0.5, 3)
local STREAK_LENGTH = NumberRange.new(6, 14)
local STREAK_AHEAD = NumberRange.new(1.5, 9)
local STREAK_WIDTH = NumberRange.new(0.1, 0.32)
local STREAK_TRAVEL = 4
local STREAK_LIFE = NumberRange.new(0.22, 0.36)
local STREAK_DELAY = 0.06 -- the latest a streak starts
local STREAK_COLOR = Color3.fromRGB(238, 238, 234)
-- Bursts round the spike: studs ahead of the point, and when (seconds).
local BOOMS = { { at = 0.6, delay = 0 }, { at = 4, delay = 0.03 }, { at = 8, delay = 0.06 } }

-- Particles from Joseph's VFX packs (VfxPack) give the thrust its body: a
-- tunnel of spinning wind rings flying out along the spike, a haze round
-- it, and speed lines.
type Burst = {
	texture: string,
	count: number,
	orientation: Enum.ParticleOrientation,
	speed: NumberRange,
	spread: number, -- degrees off the line
	size: Points, -- over its life: { time, size, envelope? }
	transparency: Points,
	squash: Points?,
	lifetime: NumberRange,
	rotSpeed: NumberRange,
	drag: number,
	color: Color3,
	emission: number,
}
local BURSTS: { Burst } = {
	-- Wind rings lying across the spike, flying out along it and opening up.
	{
		texture = VfxPack.WIND_RINGS[1],
		count = 4,
		orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		speed = NumberRange.new(14, 46),
		spread = 3,
		size = { { 0, 1.6 }, { 0.3, 4.2, 0.6 }, { 1, 7, 1 } },
		transparency = { { 0, 1 }, { 0.1, 0.15 }, { 0.6, 0.45 }, { 1, 1 } },
		lifetime = NumberRange.new(0.3, 0.5),
		rotSpeed = NumberRange.new(320, 520),
		drag = 4,
		color = Color3.fromRGB(205, 205, 200),
		emission = 0.5,
	},
	{
		texture = VfxPack.WIND_RINGS[2],
		count = 4,
		orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		speed = NumberRange.new(10, 40),
		spread = 3,
		size = { { 0, 1.2 }, { 0.3, 3.6, 0.6 }, { 1, 6.2, 1 } },
		transparency = { { 0, 1 }, { 0.1, 0.2 }, { 0.6, 0.5 }, { 1, 1 } },
		lifetime = NumberRange.new(0.3, 0.5),
		rotSpeed = NumberRange.new(-520, -320),
		drag = 4,
		color = Color3.fromRGB(205, 205, 200),
		emission = 0.5,
	},
	{
		texture = VfxPack.WIND_RINGS[3],
		count = 3,
		orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		speed = NumberRange.new(20, 50),
		spread = 3,
		size = { { 0, 2 }, { 0.3, 5, 0.6 }, { 1, 8, 1 } },
		transparency = { { 0, 1 }, { 0.1, 0.25 }, { 0.6, 0.55 }, { 1, 1 } },
		lifetime = NumberRange.new(0.3, 0.45),
		rotSpeed = NumberRange.new(320, 520),
		drag = 4,
		color = Color3.fromRGB(205, 205, 200),
		emission = 0.5,
	},
	-- A soft haze along the spike, facing the camera, so it has body from
	-- any side.
	{
		texture = VfxPack.WIND_HAZE,
		count = 7,
		orientation = Enum.ParticleOrientation.FacingCamera,
		speed = NumberRange.new(6, 34),
		spread = 8,
		size = { { 0, 3 }, { 1, 9, 1.5 } },
		transparency = { { 0, 1 }, { 0.2, 0.6 }, { 1, 1 } },
		lifetime = NumberRange.new(0.35, 0.55),
		rotSpeed = NumberRange.new(100, 180),
		drag = 5,
		color = Color3.new(1, 1, 1),
		emission = 0.3,
	},
	-- Speed lines shooting out ahead.
	{
		texture = VfxPack.SPEED_LINE,
		count = 14,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		speed = NumberRange.new(45, 85),
		spread = 10,
		size = { { 0, 1.8, 0.6 }, { 1, 1.8, 0.6 } },
		squash = { { 0, 0.15 }, { 1, 4 } },
		transparency = { { 0, 1 }, { 0.15, 0.3 }, { 0.6, 0.5 }, { 1, 1 } },
		lifetime = NumberRange.new(0.12, 0.24),
		rotSpeed = NumberRange.new(0, 0),
		drag = 2,
		color = Color3.fromRGB(235, 235, 230),
		emission = 0.4,
	},
}
local BURST_LIFE = 0.6 -- the longest a burst particle lasts, plus a margin

-- Each band is drawn as beams of at most this many degrees, which bend
-- into a near-perfect circle.
local MAX_BEAM_DEGREES = 30
-- Transparency samples along each beam.
local BEAM_SAMPLES = 4

-- State -------------------------------------------------------------------------

type Sample = { at: number, tip: Vector3 } -- the point of the blade, in root space

-- The thrust's straight ribbon: how far forward the point has got, over
-- time (the ribbon runs from where it was TRAIL_LIFETIME ago to now).
type Ribbon = {
	holder: Part,
	tail: Attachment,
	head: Attachment,
	beam: Beam,
	forward: Vector3, -- flat, the way the character faces
	front: Vector3, -- where the point was when furthest forward
	reach: { { number } }, -- { time, studs forward }, growing
	growing: boolean, -- false once the thrust has gone as far as it goes
}

type Swing = {
	character: Model,
	track: AnimationTrack,
	move: Move,
	thrust: boolean,
	startedAt: number,
	trail: Trail?,
	tip: Attachment?,
	samples: { Sample },
	ribbon: Ribbon?,
	hitTime: number?, -- when the hit is in the track, if it can be looked up
	hitReached: boolean,
	hitShown: boolean, -- the hit's wind has been shown (or skipped)
	windAt: number?, -- when to show it (clock time)
	events: { RBXScriptConnection },
}

type BandParts = {
	band: Band,
	degrees: number,
	flat: boolean,
	attachments: { Attachment },
	beams: { Beam },
}

type Ring = {
	holder: Part,
	frame: CFrame,
	bornAt: number,
	style: RingStyle,
	bands: { BandParts },
}

local swings: { [Model]: Swing } = {}
-- Effects that outlive their swing, each updated every frame until it
-- says it's done (returns false).
local effects: { (now: number) -> boolean } = {}

-- Helpers -----------------------------------------------------------------------

local function easeOut(x: number): number
	local t = math.clamp(x, 0, 1)
	return 1 - (1 - t) * (1 - t)
end

-- The value of a band's `points` at `u` (straight lines between points).
local function valueAt(points: Points, u: number): number
	local first = points[1]
	if u <= first[1] then
		return first[2]
	end
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		if u <= b[1] then
			local span = b[1] - a[1]
			return if span > 0 then a[2] + (b[2] - a[2]) * (u - a[1]) / span else b[2]
		end
	end
	return points[#points][2]
end

local function findRoot(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- An invisible anchored part to hang an effect's beams on.
local function holderAt(name: string, cframe: CFrame): Part
	local holder = Instance.new("Part")
	holder.Name = name
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = cframe
	return holder
end

local function attachmentOn(holder: Part, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = holder
	return attachment
end

-- A beam that turns to face the camera (seen from any side).
local function beamBetween(a0: Attachment, a1: Attachment, color: Color3, emission: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Segments = 8
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = emission
	beam.LightInfluence = 0
	beam.Transparency = NumberSequence.new(1)
	beam.Parent = a0.Parent
	return beam
end

-- Transparency from `a` at the start of a beam to `b` at its end, with
-- `alpha` (0-1) how visible it is overall.
local function fadeAlong(a: number, b: number, alpha: number): NumberSequence
	local function seen(transparency: number): number
		return 1 - math.clamp((1 - transparency) * alpha, 0, 1)
	end
	return NumberSequence.new(seen(a), seen(b))
end

local function farFromCamera(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude > DRAW_DISTANCE
end

-- The swing moves, by animation asset number.
local function swingMoves(): { [string]: Move }
	local byAsset: { [string]: Move } = {}
	for _, id: WarriorKit.MoveId in WarriorKit.LIGHT_COMBO do
		local move = WarriorKit.MOVES[id]
		local animation = move.animation
		if animation then
			byAsset[AnimationWatch.assetNumber(animation)] = move
		end
	end
	return byAsset
end

-- Blade trail -------------------------------------------------------------------

-- The attachment at the point of the character's blade (Server/Systems/
-- EquipmentService/WeaponRig puts it there).
local function findTip(character: Model): Attachment?
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	local tip = if weapon then weapon:FindFirstChild(Weapons.TRAIL_TIP, true) else nil
	return if tip and tip:IsA("Attachment") then tip else nil
end

-- The red ribbon on the character's blade, made the first time it's needed
-- (on this client only).
local function tipTrail(tip: Attachment): Trail?
	local part = tip.Parent
	if part == nil or not part:IsA("BasePart") then
		return nil
	end
	local existing = part:FindFirstChild(TRAIL_NAME)
	if existing and existing:IsA("Trail") then
		return existing
	end
	-- Down the blade from the point, so the ribbon lies flat in the swing.
	local base = part:FindFirstChild(Weapons.TRAIL_BASE)
	local along = if base and base:IsA("Attachment")
		then tip.Position - base.Position
		else Vector3.yAxis
	local inward = if along.Magnitude > 1e-3 then -along.Unit else -Vector3.yAxis

	local outer = Instance.new("Attachment")
	outer.Name = "SwingTipOuter"
	outer.Position = tip.Position
	outer.Parent = part
	local inner = Instance.new("Attachment")
	inner.Name = "SwingTipInner"
	inner.Position = tip.Position + inward * TRAIL_WIDTH
	inner.Parent = part

	local trail = Instance.new("Trail")
	trail.Name = TRAIL_NAME
	trail.Attachment0 = inner
	trail.Attachment1 = outer
	trail.Color = ColorSequence.new(TRAIL_COLOR)
	trail.Transparency = TRAIL_TRANSPARENCY
	trail.WidthScale = TRAIL_WIDTH_SCALE
	trail.Lifetime = TRAIL_LIFETIME
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.15
	trail.LightInfluence = 0
	trail.Enabled = false
	trail.Parent = part
	return trail
end

-- Wind circle -------------------------------------------------------------------

-- The swing's plane, as a frame in root space: centred on the chest (moved
-- into the plane), Z along the axis the blade turned about (so the swing
-- runs from X towards Y) and X pointing at where the blade is now.
local function swingFrame(samples: { Sample }, now: number): CFrame
	local pivot = Vector3.new(0, PIVOT_HEIGHT, 0)
	local recent: { Vector3 } = {}
	for _, sample in samples do
		if now - sample.at <= PLANE_WINDOW then
			table.insert(recent, sample.tip)
		end
	end
	if #recent == 0 and #samples > 0 then
		table.insert(recent, samples[#samples].tip)
	end

	local sum = Vector3.zero
	for _, point in recent do
		sum += point
	end
	local last = recent[#recent]
	local centroid = if #recent > 0 then sum / #recent else pivot
	-- Twice the area the point swept, closed off by a straight line back
	-- to where it started, as a vector: square to that plane, pointing the
	-- way the right hand's thumb does when its fingers curl the way the
	-- blade went.
	local sweep = Vector3.zero
	for i, point in recent do
		local nextPoint = recent[i % #recent + 1]
		sweep += (point - centroid):Cross(nextPoint - centroid)
	end

	local normal: Vector3
	if sweep.Magnitude >= MIN_SWEEP and #recent >= 3 then
		normal = sweep.Unit
	else
		-- Barely moved: lie flat, turning the way it was going.
		normal = if sweep.Y < 0 then -Vector3.yAxis else Vector3.yAxis
	end

	-- Keep it within MAX_TILT of flat.
	local up = if normal.Y < 0 then -Vector3.yAxis else Vector3.yAxis
	local tilt = math.deg(math.acos(math.clamp(math.abs(normal.Y), 0, 1)))
	if tilt > MAX_TILT then
		local side = normal - up * normal:Dot(up)
		local limit = math.rad(MAX_TILT)
		normal = if side.Magnitude > 1e-4
			then (up * math.cos(limit) + side.Unit * math.sin(limit)).Unit
			else up
	end

	-- The chest, moved into the plane the blade swept through.
	local center = pivot - normal * (pivot - centroid):Dot(normal)

	-- Where the blade is now, in the plane.
	local toward = if last then last - center else -Vector3.zAxis
	toward -= normal * toward:Dot(normal)
	if toward.Magnitude < 1e-3 then
		toward = -normal:Cross(Vector3.zAxis)
		if toward.Magnitude < 1e-3 then
			toward = Vector3.xAxis
		end
	end
	local x = toward.Unit
	return CFrame.fromMatrix(center, x, normal:Cross(x))
end

local function makeRing(frame: CFrame, now: number, style: RingStyle): Ring
	local holder = holderAt("SwingWind", frame)
	local bands: { BandParts } = {}
	for _, band in style.bands do
		local degrees = style.span * band.span
		local count = math.max(1, math.ceil(degrees / MAX_BEAM_DEGREES))
		local attachments: { Attachment } = {}
		for _ = 0, count do
			table.insert(attachments, attachmentOn(holder, Vector3.zero))
		end
		local beams: { Beam } = {}
		for i = 1, count do
			local beam = beamBetween(attachments[i], attachments[i + 1], band.color, band.emission)
			beam.ZOffset = band.zOffset
			beam.FaceCamera = not style.flat
			table.insert(beams, beam)
		end
		table.insert(bands, {
			band = band,
			degrees = degrees,
			flat = style.flat == true,
			attachments = attachments,
			beams = beams,
		})
	end
	holder.Parent = Fx.folder()
	return { holder = holder, frame = frame, bornAt = now, style = style, bands = bands }
end

-- Lays out one band at `radius`, `alpha` (0-1) as visible as it gets and
-- widths times `thin`.
local function drawBand(parts: BandParts, radius: number, alpha: number, thin: number)
	local band = parts.band
	local attachments = parts.attachments
	local count = #parts.beams
	local step = math.rad(parts.degrees / count)
	local head = math.rad(band.lead)
	local tail = head - math.rad(parts.degrees)
	-- A cubic Bezier through each beam's control points (CurveSize along
	-- each end's X) traces a circular arc when they sit this far out.
	local curve = 4 / 3 * math.tan(step / 4) * radius

	for i, attachment in attachments do
		local angle = tail + step * (i - 1)
		local position = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, 0)
		local tangent = Vector3.new(-math.sin(angle), math.cos(angle), 0)
		-- A beam that doesn't face the camera is as wide as its attachments'
		-- Y: across the ring for a flat one.
		local across = if parts.flat
			then Vector3.new(math.cos(angle), math.sin(angle), 0)
			else Vector3.zAxis
		attachment.CFrame = CFrame.fromMatrix(position, tangent, across)
	end
	for i, beam in parts.beams do
		local u0 = (i - 1) / count
		local u1 = i / count
		beam.CurveSize0 = curve
		beam.CurveSize1 = curve
		beam.Width0 = valueAt(band.width, u0) * thin
		beam.Width1 = valueAt(band.width, u1) * thin
		local keypoints: { NumberSequenceKeypoint } = {}
		for k = 0, BEAM_SAMPLES do
			local along = k / BEAM_SAMPLES
			local seen = (1 - valueAt(band.transparency, u0 + (u1 - u0) * along)) * alpha
			table.insert(keypoints, NumberSequenceKeypoint.new(along, 1 - math.clamp(seen, 0, 1)))
		end
		beam.Transparency = NumberSequence.new(keypoints)
	end
end

-- One frame of a ring of wind. Returns false once it's gone.
local function updateRing(ring: Ring, now: number): boolean
	local style = ring.style
	local age = now - ring.bornAt
	if age >= style.life or ring.holder.Parent == nil then
		ring.holder:Destroy()
		return false
	end
	local appear = easeOut(age / style.appear)
	local grow = style.startScale
		+ (1 - style.startScale) * easeOut(age / style.openTime)
		+ style.endGrow
			* math.clamp((age - style.openTime) / (style.life - style.openTime), 0, 1)
	local breakUp = math.clamp((age - style.hold) / (style.life - style.hold), 0, 1)

	ring.holder.CFrame = ring.frame
		* CFrame.Angles(0, 0, math.rad(style.turn) * easeOut(age / style.life))
	for _, parts in ring.bands do
		local band = parts.band
		local alpha = appear * (1 - breakUp) ^ band.fade
		local thin = if band.thins then 1 - style.thin * breakUp else 1
		drawBand(parts, (style.radius + band.offset) * grow, alpha, thin)
	end
	return true
end

local function addRing(frame: CFrame, now: number, style: RingStyle)
	local ring = makeRing(frame, now, style)
	updateRing(ring, now)
	table.insert(effects, function(time: number): boolean
		return updateRing(ring, time)
	end)
end

-- A crescent of wind like the round swings', for other big blades and
-- chains. `frame`: Z along the axis the blade turned about (the swing runs
-- from X towards Y), X pointing at where the blade ended up. `size` scales
-- how thick the wind is. `tint` colours it (grey-white wind if left out).
-- `flat` lays it in the plane it swept, for wide wind over the floor.
function SwingFx.crescent(
	frame: CFrame,
	radius: number,
	span: number, -- degrees
	size: number,
	life: number,
	tint: Color3?,
	flat: boolean?
)
	local bands: { Band } = {}
	for _, band in ARC_BANDS do
		local width: Points = {}
		for _, point in band.width do
			table.insert(width, { point[1], point[2] * size })
		end
		local copy = table.clone(band)
		copy.offset = band.offset * size
		copy.width = width
		if tint then
			-- Full colour in the haze, close to white in the bright core.
			copy.color = tint:Lerp(Color3.new(1, 1, 1), 0.6 * band.emission ^ 2)
			copy.emission = band.emission * 0.75
		end
		table.insert(bands, copy)
	end
	local style = table.clone(ARC_RING)
	style.radius = radius
	style.span = span
	style.life = life
	style.hold = life * 0.4
	style.bands = bands
	style.flat = flat
	addRing(frame, os.clock(), style)
end

-- The round swings' circle of wind, round the arc the blade swept.
local function showArcWind(swing: Swing, now: number)
	local root = findRoot(swing.character)
	if root == nil or #swing.samples == 0 or farFromCamera(root.Position) then
		return
	end
	addRing(root.CFrame * swingFrame(swing.samples, now), now, ARC_RING)
end

-- Thrust ------------------------------------------------------------------------

-- The way the character faces, flat.
local function facing(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else -Vector3.zAxis
end

local function makeRibbon(): Ribbon
	local holder = holderAt("ThrustRibbon", CFrame.identity)
	local tail = attachmentOn(holder, Vector3.zero)
	local head = attachmentOn(holder, Vector3.zero)
	local beam = beamBetween(tail, head, TRAIL_COLOR, 0.15)
	beam.Segments = 4
	beam.Width0 = THRUST_TAIL_WIDTH
	beam.Width1 = TRAIL_WIDTH
	beam.Transparency = NumberSequence.new(THRUST_TAIL_TRANSPARENCY, THRUST_HEAD_TRANSPARENCY)
	beam.Enabled = false
	holder.Parent = Fx.folder()
	return {
		holder = holder,
		tail = tail,
		head = head,
		beam = beam,
		forward = -Vector3.zAxis,
		front = Vector3.zero,
		reach = {},
		growing = true,
	}
end

-- How far forward the point was at `time` (between the samples).
local function reachAt(reach: { { number } }, time: number): number
	local first = reach[1]
	if time <= first[1] then
		return first[2]
	end
	for i = 2, #reach do
		local a, b = reach[i - 1], reach[i]
		if time <= b[1] then
			local span = b[1] - a[1]
			return if span > 0 then a[2] + (b[2] - a[2]) * (time - a[1]) / span else b[2]
		end
	end
	return reach[#reach][2]
end

-- Feeds the ribbon where the point of the blade is now: it only grows as
-- the point gets further forward, in a straight line the way you face.
local function feedRibbon(ribbon: Ribbon, root: BasePart, tip: Vector3, hit: boolean, now: number)
	if not ribbon.growing then
		return
	end
	local forward = facing(root)
	local along = tip:Dot(forward)
	local reach = ribbon.reach
	local furthest = reach[#reach]
	if furthest == nil or along > furthest[2] then
		ribbon.forward = forward
		ribbon.front = tip
		table.insert(reach, { now, along })
	elseif along < furthest[2] - THRUST_PULLBACK then
		if hit then
			-- Coming back after the hit: the thrust is done.
			ribbon.growing = false
		else
			-- Pulling back to wind up: start over from here.
			table.clear(reach)
			ribbon.front = tip
			table.insert(reach, { now, along })
		end
	end
end

-- One frame of the ribbon. Returns false once it has run out.
local function updateRibbon(ribbon: Ribbon, now: number): boolean
	if ribbon.holder.Parent == nil then
		return false
	end
	local reach = ribbon.reach
	local last = reach[#reach]
	if last == nil then
		return ribbon.growing
	end
	local length = last[2] - reachAt(reach, now - TRAIL_LIFETIME)
	if length < 0.05 then
		ribbon.beam.Enabled = false
		-- Run out: done, unless the point may still push further.
		return ribbon.growing
	end
	ribbon.head.WorldPosition = ribbon.front
	ribbon.tail.WorldPosition = ribbon.front - ribbon.forward * length
	ribbon.beam.Enabled = true
	return true
end

local function random(range: NumberRange): number
	return range.Min + math.random() * (range.Max - range.Min)
end

-- { time, value, envelope? } points as a NumberSequence.
local function numbers(points: Points): NumberSequence
	local keypoints: { NumberSequenceKeypoint } = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

-- Lets go one burst of particles from `at` (an attachment whose front,
-- -Z, points along the spike).
local function emitBurst(burst: Burst, at: Attachment)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = burst.texture
	emitter.Orientation = burst.orientation
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Speed = burst.speed
	emitter.SpreadAngle = Vector2.new(burst.spread, burst.spread)
	emitter.Size = numbers(burst.size)
	emitter.Transparency = numbers(burst.transparency)
	local squash = burst.squash
	if squash then
		emitter.Squash = numbers(squash)
	end
	emitter.Lifetime = burst.lifetime
	emitter.Rotation = NumberRange.new(-180, 180)
	emitter.RotSpeed = burst.rotSpeed
	emitter.Drag = burst.drag
	emitter.Color = ColorSequence.new(burst.color)
	emitter.LightEmission = burst.emission
	emitter.LightInfluence = 0
	emitter.LockedToPart = false
	emitter.Enabled = false
	emitter.Parent = at
	emitter:Emit(EffectLevel.count(burst.count))
end

-- The spike of wind shooting out ahead of the point, with streaks of wind
-- trailing back along it and bursts round it.
local function showThrustWind(swing: Swing, now: number)
	local root = findRoot(swing.character)
	local tip = swing.tip
	if root == nil or tip == nil or tip.Parent == nil or farFromCamera(root.Position) then
		return
	end
	local ribbon = swing.ribbon
	local forward = if ribbon then ribbon.forward else facing(root)
	local point = tip.WorldPosition
	-- Its line: from the point, the way you face (Z back along it).
	local frame = CFrame.lookAt(point, point + forward)
	local holder = holderAt("ThrustWind", frame)

	type Layer = { layer: SpikeLayer, point: Attachment, beam: Beam }
	local layers: { Layer } = {}
	local base = attachmentOn(holder, Vector3.zero)
	for _, layer in SPIKE_LAYERS do
		local tipAttachment = attachmentOn(holder, Vector3.zero)
		local beam = beamBetween(base, tipAttachment, layer.color, layer.emission)
		beam.Width1 = 0
		table.insert(layers, { layer = layer, point = tipAttachment, beam = beam })
	end

	type Streak = {
		back: Attachment,
		front: Attachment,
		beam: Beam,
		offset: Vector3, -- round the line
		ahead: number,
		length: number,
		width: number,
		delay: number,
		life: number,
	}
	local streaks: { Streak } = {}
	for _ = 1, STREAK_COUNT do
		local angle = math.random() * math.pi * 2
		local reach = random(STREAK_REACH)
		local back = attachmentOn(holder, Vector3.zero)
		local front = attachmentOn(holder, Vector3.zero)
		local beam = beamBetween(back, front, STREAK_COLOR, 0.6)
		beam.Enabled = false
		beam.Segments = 2
		table.insert(streaks, {
			back = back,
			front = front,
			beam = beam,
			offset = Vector3.new(math.cos(angle) * reach, math.sin(angle) * reach, 0),
			ahead = random(STREAK_AHEAD),
			length = random(STREAK_LENGTH),
			width = random(STREAK_WIDTH),
			delay = math.random() * STREAK_DELAY,
			life = random(STREAK_LIFE),
		})
	end
	holder.Parent = Fx.folder()

	-- The particles: out of the point, along the spike.
	for _, burst in BURSTS do
		emitBurst(burst, base)
	end

	local bornAt = now
	local lasts = math.max(SPIKE_LIFE, STREAK_DELAY + STREAK_LIFE.Max, BURST_LIFE)
	local function update(time: number): boolean
		local age = time - bornAt
		if age >= lasts or holder.Parent == nil then
			holder:Destroy()
			return false
		end
		-- The spike shoots out, then stretches, thins and fades.
		local shoot = easeOut(age / SPIKE_SHOOT)
		local fade = math.clamp((age - SPIKE_HOLD) / (SPIKE_LIFE - SPIKE_HOLD), 0, 1)
		local stretch = 1 + (SPIKE_STRETCH - 1) * easeOut(fade)
		for _, entry in layers do
			local layer = entry.layer
			local length = SPIKE_LENGTH * layer.length * shoot * stretch
			entry.point.Position = Vector3.new(0, 0, -length)
			entry.beam.Width0 = layer.width * (1 - 0.75 * fade)
			entry.beam.Transparency = fadeAlong(layer.base, layer.point, (1 - fade) ^ 1.4)
		end
		-- The streaks rush forward and fade, thinning to nothing at the back.
		for _, streak in streaks do
			local t = (age - streak.delay) / streak.life
			if t <= 0 or t >= 1 then
				streak.beam.Enabled = false
				continue
			end
			local moved = STREAK_TRAVEL * easeOut(t)
			local front = -(streak.ahead + moved)
			streak.front.Position = streak.offset + Vector3.new(0, 0, front)
			streak.back.Position = streak.offset
				+ Vector3.new(0, 0, front + streak.length * (0.6 + 0.4 * t))
			streak.beam.Width0 = 0
			streak.beam.Width1 = streak.width
			local alpha = math.min(1, t * 6) * (1 - t)
			streak.beam.Transparency = fadeAlong(1, 0.2, alpha)
			streak.beam.Enabled = true
		end
		return true
	end
	update(now)
	table.insert(effects, update)

	-- Bursts round the spike, square to it.
	for _, boom in BOOMS do
		task.delay(boom.delay, function()
			local center = point + forward * boom.at
			addRing(CFrame.lookAt(center, center + forward), os.clock(), BOOM_RING)
		end)
	end
end

-- Swings ------------------------------------------------------------------------

local function endSwing(swing: Swing)
	for _, connection in swing.events do
		connection:Disconnect()
	end
	table.clear(swing.events)
	local trail = swing.trail
	if trail then
		trail.Enabled = false
	end
	local ribbon = swing.ribbon
	if ribbon then
		ribbon.growing = false -- it runs out on its own
	end
	if swings[swing.character] == swing then
		swings[swing.character] = nil
	end
end

-- True while the swing itself plays (not once it's over or held on its
-- last pose).
local function swinging(swing: Swing, now: number): boolean
	local track = swing.track
	if not track.IsPlaying or track.Speed <= 0 or swing.character.Parent == nil then
		return false
	end
	local length = if track.Length > 0 then track.Length else swing.move.duration
	return now - swing.startedAt < length + 0.1 and track.TimePosition < length - 1 / 60
end

-- One frame of a swing. Returns false once it's over.
local function updateSwing(swing: Swing, now: number): boolean
	local active = swinging(swing, now)
	local root = findRoot(swing.character)
	local tip = swing.tip
	if active and root and tip and tip.Parent then
		local point = tip.WorldPosition
		table.insert(swing.samples, { at = now, tip = root.CFrame:PointToObjectSpace(point) })
		while #swing.samples > 0 and now - swing.samples[1].at > PLANE_WINDOW * 2 do
			table.remove(swing.samples, 1)
		end
		local ribbon = swing.ribbon
		if ribbon then
			feedRibbon(ribbon, root, point, swing.hitShown, now)
		end
	end

	if not swing.hitShown then
		-- The hit event's signal is the surest; if it's saved as a keyframe
		-- name its time can be read too. Otherwise the move's hit time is the
		-- fallback, a little late in case the event is still coming.
		if swing.hitTime == nil and swing.track.Length > 0 then
			local exact = AnimEvents.timeOnTrack(swing.track, swing.move.hitEvent or "hit")
			swing.hitTime = exact or (swing.move.hitTimes[1] + HIT_GRACE)
		end
		local hitTime = swing.hitTime
		if
			swing.windAt == nil
			and active
			and (swing.hitReached or (hitTime ~= nil and swing.track.TimePosition >= hitTime))
		then
			-- A thrust hits at once; a round swing's wind waits a moment.
			swing.windAt = if swing.thrust then now else now + ARC_RING_DELAY
		end
		local windAt = swing.windAt
		if windAt and now >= windAt then
			swing.hitShown = true
			if swing.thrust then
				showThrustWind(swing, now)
			else
				showArcWind(swing, now)
			end
		end
	end

	-- Stopped (or cut short) before the wind was due: no wind.
	return active
end

local function onPlayed(character: Model, track: AnimationTrack, move: Move)
	-- Swing tracks are reused (MoveTracks), so the same track starting again
	-- is a new swing too.
	local previous = swings[character]
	if previous then
		endSwing(previous)
	end
	local thrust = move.swingLook == "Thrust"
	local tip = findTip(character)
	-- Round swings trail the blade itself; a thrust draws its own straight
	-- ribbon.
	local trail = if tip and not thrust then tipTrail(tip) else nil
	if trail then
		trail.Enabled = true
	end
	local ribbon: Ribbon? = nil
	if thrust and tip then
		local made = makeRibbon()
		ribbon = made
		table.insert(effects, function(now: number): boolean
			local alive = updateRibbon(made, now)
			if not alive then
				made.holder:Destroy()
			end
			return alive
		end)
	end
	local swing: Swing = {
		character = character,
		track = track,
		move = move,
		thrust = thrust,
		startedAt = os.clock(),
		trail = trail,
		tip = tip,
		samples = {},
		ribbon = ribbon,
		hitTime = nil,
		hitReached = false,
		hitShown = false,
		windAt = nil,
		events = {},
	}
	swing.events = AnimEvents.onEvent(track, move.hitEvent or "hit", function()
		swing.hitReached = true
	end)
	swings[character] = swing
end

function SwingFx.start()
	local moves = swingMoves()
	local ids: { string } = {}
	for asset in moves do
		table.insert(ids, asset)
	end
	AnimationWatch.onPlayed(ids, function(character, track)
		local animation = track.Animation
		local move = if animation
			then moves[AnimationWatch.assetNumber(animation.AnimationId)]
			else nil
		if move then
			onPlayed(character, track, move)
		end
	end)
	-- PreRender: the bodies are posed for this frame, so the samples follow
	-- the blade where it's drawn.
	RunService.PreRender:Connect(function()
		local now = os.clock()
		for _, swing in swings do
			if not updateSwing(swing, now) then
				endSwing(swing)
			end
		end
		for index = #effects, 1, -1 do
			if not effects[index](now) then
				table.remove(effects, index)
			end
		end
	end)
end

return SwingFx
