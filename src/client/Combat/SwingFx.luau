--!strict
-- SwingFx: the sword swings' effects, copied from the clip Joseph sent
-- (Dec 18) as closely as we can:
--   * A thick red ribbon trails the point of the blade. It's flat in the
--     plane of the swing, square at the blade and thinning to nothing at
--     its tail.
--   * On the hit, a huge, perfectly circular crescent of wind sweeps round
--     the arc of the swing. It's bright and thick where the blade is and
--     thins round the circle behind it. It turns on a little, grows a
--     little, then breaks up into thin wisps and fades (about 0.4 s).
--
-- The wind lies in the plane the blade swept through just before the hit
-- (worked out from where the point of the blade went), centred on the
-- chest, so a flat slash gets a flat ring and a diagonal one a tilted ring.
-- MAX_TILT can keep it closer to flat.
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
local Fx = require(script.Parent.Fx)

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

-- The wind circle.
local RING_RADIUS = 7 -- studs, to the middle of the bright band
local RING_SPAN = 345 -- degrees of the circle the crescent covers
local RING_LIFE = 0.4 -- seconds from appearing to gone
local RING_DELAY = 0.03 -- seconds after the hit it appears (lets the blade carry on a little, so the plane is surer)
local RING_APPEAR = 0.06 -- seconds to fade in
local RING_HOLD = 0.17 -- seconds before it starts breaking up
local RING_START_SCALE = 0.9 -- it opens out from this size...
local RING_OPEN_TIME = 0.09 -- ...to full size in this long...
local RING_END_GROW = 0.12 -- ...then keeps growing by this much (12%) as it fades
local RING_TURN = 50 -- degrees it turns on, the way the swing went
local RING_THIN = 0.6 -- how much thinner the bright bands get as they fade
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

-- The crescent is several bands round the same circle, each from the tail
-- (u = 0, behind the blade) to the head (u = 1, where the blade was), with
-- its width (studs) and transparency at points along it.
type Points = { { number } }
type Band = {
	offset: number, -- studs out from RING_RADIUS (negative = inside)
	span: number, -- share of RING_SPAN it covers
	lead: number, -- degrees its head sits ahead (+) or behind (-)
	color: Color3,
	emission: number, -- LightEmission: 1 adds light (glows)
	width: Points,
	transparency: Points,
	fade: number, -- higher fades sooner as it breaks up
	thins: boolean, -- gets thinner as it breaks up
	zOffset: number,
}

local BANDS: { Band } = {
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

-- Each band is drawn as beams of at most this many degrees, which bend
-- into a near-perfect circle.
local MAX_BEAM_DEGREES = 30
-- Transparency samples along each beam.
local BEAM_SAMPLES = 4

-- State -------------------------------------------------------------------------

type Sample = { at: number, tip: Vector3 } -- the point of the blade, in root space

type Swing = {
	character: Model,
	track: AnimationTrack,
	move: Move,
	startedAt: number,
	trail: Trail?,
	tip: Attachment?,
	samples: { Sample },
	hitTime: number?, -- when the hit is in the track, if it can be looked up
	hitReached: boolean,
	ringAt: number?, -- when to show the wind (clock time)
	ringDone: boolean,
	events: { RBXScriptConnection },
}

type BandParts = {
	band: Band,
	degrees: number,
	attachments: { Attachment },
	beams: { Beam },
}

type Ring = {
	holder: Part,
	frame: CFrame,
	bornAt: number,
	bands: { BandParts },
}

local swings: { [Model]: Swing } = {}
local rings: { Ring } = {}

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

local function makeRing(frame: CFrame, now: number): Ring
	local holder = Instance.new("Part")
	holder.Name = "SwingWind"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = frame

	local bands: { BandParts } = {}
	for _, band in BANDS do
		local degrees = RING_SPAN * band.span
		local count = math.max(1, math.ceil(degrees / MAX_BEAM_DEGREES))
		local attachments: { Attachment } = {}
		for _ = 0, count do
			local attachment = Instance.new("Attachment")
			attachment.Parent = holder
			table.insert(attachments, attachment)
		end
		local beams: { Beam } = {}
		for i = 1, count do
			local beam = Instance.new("Beam")
			beam.Attachment0 = attachments[i]
			beam.Attachment1 = attachments[i + 1]
			beam.FaceCamera = true
			beam.Segments = 8
			beam.Color = ColorSequence.new(band.color)
			beam.LightEmission = band.emission
			beam.LightInfluence = 0
			beam.ZOffset = band.zOffset
			beam.Transparency = NumberSequence.new(1)
			beam.Parent = holder
			table.insert(beams, beam)
		end
		table.insert(
			bands,
			{ band = band, degrees = degrees, attachments = attachments, beams = beams }
		)
	end

	holder.Parent = Fx.folder()
	return { holder = holder, frame = frame, bornAt = now, bands = bands }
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
		attachment.CFrame = CFrame.fromMatrix(position, tangent, Vector3.zAxis)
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

-- One frame of a wind circle. Returns false once it's gone.
local function updateRing(ring: Ring, now: number): boolean
	local age = now - ring.bornAt
	if age >= RING_LIFE or ring.holder.Parent == nil then
		ring.holder:Destroy()
		return false
	end
	local appear = easeOut(age / RING_APPEAR)
	local grow = RING_START_SCALE
		+ (1 - RING_START_SCALE) * easeOut(age / RING_OPEN_TIME)
		+ RING_END_GROW
			* math.clamp((age - RING_OPEN_TIME) / (RING_LIFE - RING_OPEN_TIME), 0, 1)
	local breakUp = math.clamp((age - RING_HOLD) / (RING_LIFE - RING_HOLD), 0, 1)

	ring.holder.CFrame = ring.frame
		* CFrame.Angles(0, 0, math.rad(RING_TURN) * easeOut(age / RING_LIFE))
	for _, parts in ring.bands do
		local band = parts.band
		local alpha = appear * (1 - breakUp) ^ band.fade
		local thin = if band.thins then 1 - RING_THIN * breakUp else 1
		drawBand(parts, (RING_RADIUS + band.offset) * grow, alpha, thin)
	end
	return true
end

local function showRing(swing: Swing, now: number)
	local root = findRoot(swing.character)
	local camera = Workspace.CurrentCamera
	if root == nil or #swing.samples == 0 then
		return
	end
	if camera and (camera.CFrame.Position - root.Position).Magnitude > DRAW_DISTANCE then
		return
	end
	local ring = makeRing(root.CFrame * swingFrame(swing.samples, now), now)
	updateRing(ring, now)
	table.insert(rings, ring)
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
		table.insert(
			swing.samples,
			{ at = now, tip = root.CFrame:PointToObjectSpace(tip.WorldPosition) }
		)
		while #swing.samples > 0 and now - swing.samples[1].at > PLANE_WINDOW * 2 do
			table.remove(swing.samples, 1)
		end
	end

	if not swing.ringDone then
		-- The hit event's signal is the surest; if it's saved as a keyframe
		-- name its time can be read too. Otherwise the move's hit time is the
		-- fallback, a little late in case the event is still coming.
		if swing.hitTime == nil and swing.track.Length > 0 then
			local exact = AnimEvents.timeOnTrack(swing.track, swing.move.hitEvent or "hit")
			swing.hitTime = exact or (swing.move.hitTimes[1] + HIT_GRACE)
		end
		local hitTime = swing.hitTime
		if
			swing.ringAt == nil
			and active
			and (swing.hitReached or (hitTime ~= nil and swing.track.TimePosition >= hitTime))
		then
			swing.ringAt = now + RING_DELAY
		end
		local ringAt = swing.ringAt
		if ringAt and now >= ringAt then
			swing.ringDone = true
			showRing(swing, now)
		end
	end

	if not active then
		local trail = swing.trail
		if trail then
			trail.Enabled = false
		end
		-- Stopped (or cut short) before the wind was due: no wind.
		return false
	end
	return true
end

local function onPlayed(character: Model, track: AnimationTrack, move: Move)
	-- Swing tracks are reused (MoveTracks), so the same track starting again
	-- is a new swing too.
	local previous = swings[character]
	if previous then
		endSwing(previous)
	end
	local tip = findTip(character)
	local trail = if tip then tipTrail(tip) else nil
	if trail then
		trail.Enabled = true
	end
	local swing: Swing = {
		character = character,
		track = track,
		move = move,
		startedAt = os.clock(),
		trail = trail,
		tip = tip,
		samples = {},
		hitTime = nil,
		hitReached = false,
		ringAt = nil,
		ringDone = false,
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
		for index = #rings, 1, -1 do
			if not updateRing(rings[index], now) then
				table.remove(rings, index)
			end
		end
	end)
end

return SwingFx
