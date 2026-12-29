--!strict
-- The Castellan's opening. The hall's fires go out and come back green, a
-- crack runs across the floor, the floor falls into a ravine, and he climbs
-- out of it: hook over the edge, cleaver for a second hold, a slip, and up.
-- He gets to his feet in the middle of the hall as the ravine closes behind
-- him, and roars.
--
--   CastellanRise   when everything happens (CUES) and how he moves
--   Ravine          the floor
--   Shots           the cameras
--   HallFires       the hall's fires
--   Emitters        the particles
--   Viewer          this player while they watch
--   UI/SceneCard    the black bars, his name, the skip button
--
-- It all follows the server's clock (attribute "OpeningFrom" on his model), so
-- everyone sees the same moment, and someone who comes in halfway sees the
-- rest. Only for show: he can't be hurt meanwhile, and the server starts the
-- fight when it's over.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Sfx = require(script.Parent.Parent.Audio.Sfx)
local SceneCard = require(script.Parent.Parent.UI.SceneCard)
local CastellanFx = require(script.Parent.CastellanFx)
local CastellanRise = require(script.Parent.CastellanRise)
local ChainDrawer = require(script.Parent.ChainDrawer)
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local Ravine = require(script.Parent.Ravine)
local SlamFx = require(script.Parent.SlamFx)
local Emitters = require(script.Emitters)
local HallFires = require(script.HallFires)
local Shots = require(script.Shots)
local Viewer = require(script.Viewer)

export type Scene = {
	votes: (count: number, needed: number) -> (),
	-- Ends it where it is (voted off, or the fight is gone).
	stop: () -> (),
}

local CUES = CastellanRise.CUES
local UP = Vector3.yAxis
local v = Vector3.new
local KICKER = "Keeper of the ruined castle"
local STEP = "SekaiCastellanScene"

local GLIDE_IN = 0.9 -- seconds the camera takes to leave the player's own
local GLIDE_OUT = 0.7 -- and to come back
local LATE = 0.3 -- a moment that's further gone than this isn't played
local SLAM_LEAD = 0.34 -- SlamImpact's hit is this far into its clip
local WATCH_REACH = Castellan.ARENA.RADIUS + 8

-- Broken ground where the cleaver and his fist come down.
local HOLD_BREAK: SlamFx.BreakSpec = {
	radius = 3.4,
	count = 12,
	smallest = v(0.7, 0.4, 0.6),
	largest = v(1.9, 0.8, 1.5),
	tilt = NumberRange.new(8, 34),
	spread = 0.05,
	rubble = 10,
	rubbleSize = NumberRange.new(0.2, 0.6),
}

local random = Random.new()

local CastellanIntro = {}

local function smooth(from: number, to: number, value: number): number
	local share = math.clamp((value - from) / (to - from), 0, 1)
	return share * share * (3 - 2 * share)
end

-- Up at `from`, down again at `to`, each over `ramp` seconds.
local function during(from: number, to: number, ramp: number, time: number): number
	return smooth(from, from + ramp, time) * (1 - smooth(to - ramp, to, time))
end

local function hallAt(center: Vector3): Instance?
	for _, hall in CollectionService:GetTagged(Castellan.OPENING.HALL_TAG) do
		local floor = hall:FindFirstChild("Floor")
		if
			floor
			and floor:IsA("BasePart")
			and Castellan.flat(floor.CFrame.Position - center).Magnitude < 5
			and math.abs(floor.CFrame.Position.Y - center.Y) < 10
		then
			return hall
		end
	end
	return nil
end

-- The whole scene, for everyone near enough to have the hall.
function CastellanIntro.play(
	model: Model,
	show: CastellanFx.Show,
	center: Vector3,
	startedAt: number, -- server time
	onSkip: () -> ()
): Scene
	local folder = Instance.new("Folder")
	folder.Name = "CastellanOpening"
	folder.Parent = Fx.folder()
	-- His own places, as CastellanRise has them: he faces the door.
	local home = CFrame.new(center) * CFrame.Angles(0, math.pi, 0)
	local function sceneTime(): number
		return Workspace:GetServerTimeNow() - startedAt
	end

	local hall = hallAt(center)
	local ravine = if hall
		then Ravine.new(center, hall, folder, {
			crack = CUES.CRACK,
			cracked = CUES.CRACKED,
			tear = CUES.TEAR,
			close = CUES.CLOSE,
			closed = CUES.CLOSED,
		})
		else nil
	local fires = if hall then HallFires.new(hall, center, folder) else nil
	local along = if ravine then ravine.frame else CFrame.new(center) * CFrame.new(0, 0, -13.2)

	local viewer = if sceneTime() < CUES.LENGTH - 2 then Viewer.new(center, WATCH_REACH) else nil
	local card = if viewer then SceneCard.new() else nil
	if card then
		card.offerSkip(onSkip)
	end

	local function part(name: string): BasePart?
		local found = model:FindFirstChild(name, true)
		return if found and found:IsA("BasePart") then found else nil
	end
	-- (The camera shakes only for those watching.)
	local function shake(strength: number)
		if viewer then
			Fx.shake(strength)
		end
	end

	-- The light: the hall sinks into the dark as its fires die.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "CastellanOpening"
	grade.Parent = Lighting
	local flash = 0
	local function gradeAt(time: number)
		local dark = math.max(
			0.85 * during(CUES.OUT, CUES.GREEN + 0.5, 0.9, time),
			0.5 * during(CUES.OUT_LAST, CUES.LENGTH - 0.3, 1.2, time)
		)
		-- Down in the pit there's only black, and his eyes.
		local pit = during(CUES.TEAR + 1.75, CUES.THROW + 0.2, 0.25, time)
		grade.Brightness = -0.09 * dark - 0.04 * pit + 0.1 * flash
		grade.Contrast = 0.16 * dark + 0.34 * pit + 0.1 * flash
		grade.Saturation = -0.2 * dark
		grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 238, 226), dark)
	end

	-- Moments, in order --------------------------------------------------------------

	type Moment = { at: number, run: () -> () }
	local moments: { Moment } = {}
	local function cue(at: number, run: () -> ())
		table.insert(moments, { at = at, run = run })
	end
	-- Joseph's impact sound, so that its hit lands at `at`.
	local function boom(at: number, where: () -> Vector3, volume: number, pitch: number)
		cue(at - SLAM_LEAD / pitch, function()
			Fx.sound("SlamImpact", where(), volume, pitch)
		end)
	end
	local function floorAt(x: number, z: number): Vector3
		return home * v(x, 0, z)
	end

	-- The fires.
	if fires then
		local lit = fires
		for index = 1, lit.count do
			local share = if lit.count > 1 then (index - 1) / (lit.count - 1) else 0
			cue(CUES.OUT + share * (CUES.OUT_LAST - CUES.OUT), function()
				lit.out(index)
			end)
			-- They come back the other way, from the throne.
			cue(CUES.GREEN + 0.09 * (lit.count - index), function()
				lit.ghost(index)
			end)
		end
		cue(CUES.ROAR, lit.flare)
		cue(CUES.LENGTH - 0.6, lit.warm)
	end

	-- Dust shaken from the dome.
	local dome = Emitters.holder(v(70, 1, 56), CFrame.new(center + v(0, 40, -4)), folder)
	local grit = Emitters.embers(dome, {
		rate = 90,
		size = 0.28,
		speed = { 1, 4 },
		life = { 1.5, 1.9 },
		rise = -26,
		spread = 12,
		color = Color3.fromRGB(150, 142, 132),
	})
	grit.EmissionDirection = Enum.NormalId.Bottom
	grit.LightEmission = 0
	grit.LightInfluence = 0.8
	grit.Brightness = 1
	local curtains = Emitters.haze(dome, {
		rate = 9,
		size = 8,
		speed = { 6, 12 },
		life = { 2, 3 },
		rise = -4,
		drag = 0.6,
		see = 0.3,
	})
	curtains.EmissionDirection = Enum.NormalId.Bottom

	-- The crack's head: sparks and stone dust, and its light.
	local head = Emitters.holder(Vector3.one * 0.6, CFrame.new(center), folder)
	local headEmitters = {
		Emitters.sparks(head, {
			rate = 150,
			size = 0.5,
			speed = { 14, 38 },
			life = { 0.25, 0.7 },
			rise = -40,
			spread = 55,
		}),
		Emitters.haze(head, {
			rate = 38,
			size = 3.4,
			speed = { 3, 10 },
			life = { 0.7, 1.5 },
			spread = 70,
			drag = 2,
			see = 0.55,
		}),
		Emitters.glow(
			head,
			{ rate = 22, size = 4, speed = { 0, 1 }, life = { 0.3, 0.5 }, see = 0.22 }
		),
	}
	local headLight = Instance.new("PointLight")
	headLight.Color = Emitters.SOUL
	headLight.Range = 22
	headLight.Brightness = 1.6
	headLight.Shadows = false
	headLight.Enabled = false
	headLight.Parent = head

	-- What comes up out of the ravine.
	local length = Ravine.HALF_LENGTH * 2
	local shaft = Emitters.holder(v(length - 12, 1, 11), along * CFrame.new(0, -14, 0), folder)
	local embers = Emitters.embers(shaft, {
		size = 0.5,
		speed = { 16, 34 },
		life = { 1.2, 2.6 },
		rise = 3,
		drag = 0.35,
		spread = 14,
	})
	local fog = Emitters.glow(shaft, {
		size = 17,
		speed = { 4, 9 },
		life = { 1.4, 2.4 },
		spread = 10,
		see = 0.1,
	})
	local streaks = Emitters.streaks(shaft, {
		size = 4,
		speed = { 55, 95 },
		life = { 0.3, 0.55 },
		spread = 5,
		see = 0.5,
	})
	local rings = Emitters.rings(shaft, {
		size = 13,
		speed = { 14, 20 },
		life = { 1, 1.5 },
		see = 0.3,
	})
	local lip = Emitters.holder(v(length - 6, 0.4, 17), along * CFrame.new(0, -0.6, 0), folder)
	local mist = Emitters.haze(lip, {
		size = 8,
		speed = { 1, 5 },
		life = { 1.4, 2.6 },
		spread = 80,
		drag = 0.8,
		see = 0.2,
		color = Color3.fromRGB(120, 196, 180),
	})
	mist.LightEmission = 0.4
	local depths: { PointLight } = {}
	for _, x in { -13, 0, 13 } do
		local spot = Emitters.holder(Vector3.one, along * CFrame.new(x, -9, 0), folder)
		local light = Instance.new("PointLight")
		light.Color = Emitters.SOUL
		light.Range = 34
		light.Shadows = false
		light.Enabled = false
		light.Parent = spot
		table.insert(depths, light)
	end

	-- His eyes in the dark, and the soul light coming off him.
	local eyes: { ParticleEmitter } = {}
	local wisps: { ParticleEmitter } = {}
	for _, spot in model:GetDescendants() do
		if spot:IsA("Attachment") and spot.Name == "Kindle" then
			local holder = spot.Parent
			if holder and holder.Name == "Eye" then
				local glow = Emitters.glow(spot, {
					rate = 26,
					size = 2,
					speed = { 0, 0 },
					life = { 0.12, 0.2 },
					see = 0.6,
					color = Emitters.SOUL,
				})
				glow.LockedToPart = true
				glow.ZOffset = 1.5
				table.insert(eyes, glow)
			else
				table.insert(
					wisps,
					Emitters.embers(spot, {
						rate = 7,
						size = 0.34,
						speed = { 1, 4 },
						life = { 0.7, 1.5 },
						rise = 6,
						drag = 1,
						spread = 180,
					})
				)
			end
		end
	end
	local torso = part("Torso")
	if torso then
		table.insert(
			wisps,
			Emitters.haze(torso, {
				rate = 14,
				size = 3,
				speed = { 0.5, 2 },
				life = { 0.7, 1.3 },
				rise = 3,
				spread = 180,
				see = 0.16,
				color = Emitters.SOUL,
			})
		)
	end

	-- The camera cuts to the pit: what was in the air over it would fill the
	-- picture, and it has to be black.
	cue(CUES.TEAR + 1.6, function()
		for _, emitter in { fog, streaks, mist, embers } do
			emitter:Clear()
		end
		for _, ring in rings do
			ring:Clear()
		end
	end)

	-- Sound that goes on.
	local rumble: Sfx.Loop? = nil
	local wind: Sfx.Loop? = nil

	-- The crack -------------------------------------------------------------------------

	cue(CUES.OUT, function()
		wind = Sfx.loop("CaveTone", nil, { volume = 0.9, pitch = 0.8 })
	end)
	cue(CUES.GREEN, function()
		rumble = Sfx.loop("EarthRumble", nil, { volume = 0.35 })
		shake(0.25)
	end)
	cue(CUES.CRACK, function()
		local at = if ravine then ravine.head(CUES.CRACK) else center
		Fx.sound("RockBreak", at, 1.6, 0.7)
		Fx.sound("DeathStone", at, 1.4, 0.7)
		SlamFx.throwDirt(
			at,
			12,
			NumberRange.new(0.3, 1),
			NumberRange.new(6, 18),
			NumberRange.new(18, 36),
			NumberRange.new(0, 2),
			1.4,
			true
		)
		shake(0.7)
	end)
	for step = 1, 8 do
		cue(CUES.CRACK + step * 0.17, function()
			if ravine == nil then
				return
			end
			local at = ravine.head(sceneTime())
			Fx.sound("RockBreak", at, 1 + step * 0.05, 0.85 + step * 0.05)
			SlamFx.throwDirt(
				at,
				4,
				NumberRange.new(0.25, 0.8),
				NumberRange.new(4, 14),
				NumberRange.new(14, 30),
				NumberRange.new(0, 1.5),
				1.2,
				true
			)
		end)
	end

	-- The floor gives way ---------------------------------------------------------------

	local middle = (along * CFrame.new(0, 0, 0)).Position
	boom(CUES.TEAR, function()
		return middle
	end, 1.2, 0.72)
	cue(CUES.TEAR, function()
		Fx.sound("MobSlam", middle, 1.4, 0.6)
		Fx.sound("DeathStone", middle, 1.6, 0.6)
		shake(1.1)
		flash = 1
		for index = -2, 2 do
			SlamFx.kickDust((along * CFrame.new(index * 9, 0, 0)).Position, Emitters.DUST, 40)
		end
	end)
	cue(CUES.TEAR + 0.35, function()
		Emitters.burst(embers, 160)
		Emitters.burst(streaks, 40)
		Fx.sound("GhostForm", middle, 2, 0.6)
	end)
	if ravine then
		-- The bigger stones: a puff as each goes, a knock as it comes back.
		local big = table.clone(ravine.stones)
		table.sort(big, function(a, b)
			return a.size > b.size
		end)
		for index = 1, math.min(18, #big) do
			local stone = big[index]
			local where = stone.home.Position
			cue(stone.fallsAt, function()
				SlamFx.kickDust(where, Emitters.DUST, 10)
				if index % 2 == 0 then
					Fx.sound("RockBreak", where, 1.1, 0.6 + 0.3 * random:NextNumber())
				end
				shake(0.25)
			end)
			cue(stone.locksAt, function()
				SlamFx.kickDust(where, Emitters.DUST, 14)
				Fx.sound("MobSlam", where, 0.4, 1.1 + 0.3 * random:NextNumber())
				shake(0.22)
			end)
		end
	end

	-- Something down there ----------------------------------------------------------------

	local function crumbs(at: Vector3, count: number)
		SlamFx.throwDirt(
			at,
			count,
			NumberRange.new(0.25, 0.8),
			NumberRange.new(2, 8),
			NumberRange.new(2, 12),
			NumberRange.new(0, 1.5),
			1.2,
			true
		)
	end
	local function torsoAt(): Vector3
		return if torso then torso.CFrame.Position else center
	end
	cue(CUES.EYES, function()
		Fx.sound("CastellanBreath", torsoAt(), 2.4)
	end)
	for step, at in { CUES.EYES, CUES.EYES + 0.34, CUES.EYES + 0.66 } do
		cue(at, function()
			Fx.sound("HitStone", torsoAt() + UP * 4, 1.5, 0.55 + step * 0.06)
			shake(0.12 + step * 0.06)
		end)
	end

	-- The hook ----------------------------------------------------------------------------

	local hookAt = home * CastellanRise.HOOK_AT
	local lipAt = home * CastellanRise.LIP
	local crest = home * v(-3.2, 27, 5) -- what its flight bends towards
	local chain: ChainDrawer.Chain? = nil
	local thrownFrom = Vector3.zero
	local homeAt = CUES.OVER + 0.42 -- it's back in his hand

	local function hand(): Vector3
		local hook = part("Hook")
		return if hook
			then (hook.CFrame * CFrame.new(0, hook.Size.Y / 2, 0)).Position
			else torsoAt()
	end
	local function holdHook(held: boolean)
		for _, piece in model:GetChildren() do
			if piece:IsA("BasePart") and piece.Name:sub(1, 4) == "Hook" then
				piece.LocalTransparencyModifier = if held then 0 else 1
			end
		end
	end
	local function layChain(time: number)
		if time < CUES.THROW or time >= homeAt then
			local current = chain
			if current then
				chain = nil
				current.destroy()
				holdHook(true)
			end
			return
		end
		local from = hand()
		local current = chain
		if current == nil then
			current = ChainDrawer.new(66)
			chain = current
			thrownFrom = from
			holdHook(false)
		end
		local drawn = current :: ChainDrawer.Chain
		if time < CUES.BITE then
			-- Flying: the chain runs out along the way it went.
			local flown = (time - CUES.THROW) / (CUES.BITE - CUES.THROW)
			local function path(share: number): Vector3
				local left = 1 - share
				return thrownFrom * left * left + crest * 2 * left * share + hookAt * share * share
			end
			local slip = from - thrownFrom
			local reached = 0
			local last = from
			for step = 1, 12 do
				local spot = path(flown * step / 12)
				reached += (spot - last).Magnitude
				last = spot
			end
			drawn.lay(function(share)
				return path(flown * share) + slip * (1 - share)
			end, reached)
			return
		end
		local loose = smooth(homeAt - 0.24, homeAt, time)
		if loose > 0 then
			-- Torn out, and back to his fist.
			local tip = hookAt:Lerp(from, loose) + UP * 2.4 * math.sin(loose * math.pi)
			drawn.lay(function(share)
				return from:Lerp(tip, share)
			end, (tip - from).Magnitude)
			return
		end
		-- From his fist, over the edge, to the hook. It jumps when it takes his
		-- weight, and hangs a little when it doesn't.
		local over = from.Y < lipAt.Y - 0.4
		local first = if over then (lipAt - from).Magnitude else 0
		local second = (hookAt - (if over then lipAt else from)).Magnitude
		local total = first + second
		local slack = 1.6 * (1 - smooth(CUES.BITE, CUES.BITE + 0.14, time))
			+ 0.7 * during(CUES.FACE - 0.1, CUES.SLIP + 0.1, 0.2, time)
			+ 0.8 * smooth(CUES.GRAB - 0.1, CUES.GRAB + 0.1, time)
		local hum = 0
		for _, jerk in { CUES.BITE + 0.14, CUES.BITE + 0.5, CUES.CAUGHT } do
			local since = time - jerk
			if since >= 0 and since < 0.5 then
				hum = 0.32 * math.exp(-since * 9) * math.sin(since * 95)
			end
		end
		drawn.lay(function(share)
			local along = share * total
			local spot = if along < first
				then from:Lerp(lipAt, along / math.max(first, 0.01))
				else (if over then lipAt else from):Lerp(
					hookAt,
					(along - first) / math.max(second, 0.01)
				)
			local bow = math.sin(share * math.pi)
			-- (Slack lies on the floor, it doesn't sink into it.)
			local sag = if spot.Y > center.Y + 0.6 then slack * bow else 0
			-- Near the hook it lifts off the floor, so the barb points down.
			local lift = 0.5 * math.sin(math.clamp((share - 0.72) / 0.28, 0, 1) * math.pi)
			return spot
				+ UP * (lift + hum * bow - math.min(sag, math.max(spot.Y - center.Y - 0.3, 0)))
				+ Vector3.xAxis * hum * bow
		end, total)
	end

	cue(CUES.THROW, function()
		Fx.sound("SwingHeavy", torsoAt(), 1.8, 0.7)
		Fx.sound("ThrowSpin", hand(), 1.6, 0.8)
	end)
	cue(CUES.BITE, function()
		Fx.sparks(hookAt, Color3.fromRGB(255, 214, 160), 34)
		Fx.sound("HitStone", hookAt, 1.7, 0.8)
		Fx.sound("GhostChain", hookAt, 2, 0.95)
		crumbs(hookAt, 9)
		SlamFx.kickDust(hookAt, Emitters.DUST, 18)
		shake(0.4)
	end)
	-- It takes his weight, then hauls him up.
	for index, at in { CUES.BITE + 0.14, CUES.BITE + 0.5 } do
		cue(at, function()
			Fx.sound("GhostChain", hookAt, 2.4, 0.75 - 0.05 * index)
			Fx.sound("HitStone", lipAt, 0.8, 0.6)
			Fx.sparks(lipAt, Color3.fromRGB(255, 214, 160), 14)
			crumbs(lipAt, 6)
			SlamFx.kickDust(lipAt, Emitters.DUST, 12)
			shake(0.35)
		end)
	end

	-- Over the edge -----------------------------------------------------------------------

	local bladeAt = floorAt(3.6, -5)
	boom(CUES.CHOP, function()
		return bladeAt
	end, 0.9, 1.05)
	cue(CUES.CHOP, function()
		SlamFx.breakGround(SlamFx.groundParams(), bladeAt, HOLD_BREAK, 1.6)
		SlamFx.kickDust(bladeAt, Emitters.DUST, 40)
		crumbs(floorAt(3.4, 3), 14)
		SlamFx.shockwave(bladeAt, UP, {
			from = 1.5,
			to = 13,
			width = { 1.6, 0.3 },
			height = { 0.8, 0.1 },
			seconds = 0.45,
			delay = 0,
			transparency = 0.55,
		})
		Fx.sparks(bladeAt + UP * 0.5, Color3.fromRGB(255, 214, 160), 40)
		Fx.sound("Anvil", bladeAt, 1.2, 0.5)
		shake(0.9)
	end)
	cue(CUES.FACE + 0.1, function()
		Fx.sound("CastellanBreath", torsoAt() + UP * 5, 2, 1.1)
	end)
	-- The edge breaks off under him.
	cue(CUES.SLIP, function()
		local edge = floorAt(2.4, 4)
		Fx.sound("RockBreak", edge, 1.8, 0.75)
		SlamFx.throwDirt(
			edge,
			22,
			NumberRange.new(0.5, 1.7),
			NumberRange.new(2, 9),
			NumberRange.new(4, 16),
			NumberRange.new(0, 3),
			1.5,
			true
		)
		SlamFx.kickDust(edge, Emitters.DUST, 34)
		shake(0.6)
	end)
	cue(CUES.CAUGHT, function()
		Fx.sound("GhostChain", hookAt, 2.8, 0.7)
		Fx.sound("Catch", hookAt, 1.6, 0.55)
		Fx.sparks(hookAt, Color3.fromRGB(255, 214, 160), 26)
		Fx.sparks(lipAt, Color3.fromRGB(255, 214, 160), 22)
		crumbs(hookAt, 6)
		shake(0.55)
	end)
	local fistAt = floorAt(-3.4, 0)
	boom(CUES.GRAB, function()
		return fistAt
	end, 1.1, 0.95)
	cue(CUES.GRAB, function()
		SlamFx.breakGround(SlamFx.groundParams(), fistAt, HOLD_BREAK, 1.6)
		SlamFx.kickDust(fistAt, Emitters.DUST, 46)
		crumbs(fistAt, 12)
		SlamFx.shockwave(fistAt, UP, {
			from = 1.5,
			to = 16,
			width = { 2, 0.4 },
			height = { 1, 0.15 },
			seconds = 0.5,
			delay = 0,
			transparency = 0.5,
		})
		Fx.sound("CastellanBreath", torsoAt(), 1.8, 1.25)
		shake(1)
	end)
	cue(CUES.OVER, function()
		local chest = floorAt(0, 0.5)
		SlamFx.kickDust(chest, Emitters.DUST, 40)
		crumbs(floorAt(0, 4), 14)
		Fx.sound("MobSlam", chest, 1, 0.8)
		shake(0.6)
	end)
	cue(homeAt - 0.24, function()
		Fx.sparks(hookAt, Color3.fromRGB(255, 214, 160), 16)
		crumbs(hookAt, 5)
		Fx.sound("GhostChain", hookAt, 1.8, 1.05)
	end)
	cue(homeAt, function()
		Fx.sound("Catch", hand(), 1.3, 0.7)
	end)
	for index, at in { CUES.DRAG1 - 0.16, CUES.DRAG2 - 0.04 } do
		cue(at, function()
			local spot = if index == 1 then floorAt(-3, -4) else floorAt(2.4, -6)
			SlamFx.kickDust(spot, Emitters.DUST, 22)
			crumbs(spot, 5)
			Fx.sound("MobSlam", spot, 0.7, 1.05)
			Fx.sound("Anvil", spot, 0.7, 0.45)
			shake(0.4)
		end)
	end
	cue(CUES.KNEEL, function()
		local spot = floorAt(0.4, -4)
		SlamFx.kickDust(spot, Emitters.DUST, 26)
		Fx.sound("HitStone", spot, 1.4, 0.6)
		Fx.sound("Anvil", spot, 1, 0.55)
		shake(0.45)
	end)

	-- The floor comes back, and he gets up ----------------------------------------------------

	boom(CUES.CLOSED, function()
		return middle
	end, 1.1, 0.8)
	-- Fire along the seam as it shuts.
	local seam: { ParticleEmitter } = {}
	for index = -4, 4 do
		local spot =
			Emitters.holder(v(5.5, 0.3, 4), along * CFrame.new(index * 5.6, 0.2, 0), folder)
		table.insert(
			seam,
			Emitters.flames(spot, {
				size = 6.5 - 0.5 * math.abs(index),
				speed = { 8, 20 },
				life = { 0.5, 1 },
				rise = 12,
				spread = 10,
				see = 0.75,
			})
		)
	end
	cue(CUES.CLOSED, function()
		for _, emitter in seam do
			Emitters.burst(emitter, 11)
		end
		Emitters.burst(embers, 60)
		for index = -1, 1 do
			SlamFx.kickDust((along * CFrame.new(index * 13, 0, 0)).Position, Emitters.DUST, 44)
		end
		for ring = 0, 1 do
			SlamFx.shockwave(middle, UP, {
				from = 6,
				to = 40,
				width = { 4, 0.6 },
				height = { 1.6, 0.2 },
				seconds = 0.9,
				delay = ring * 0.14,
				transparency = 0.5,
			})
		end
		Fx.sound("DeathStone", middle, 1.6, 0.65)
		flash = 0.7
		shake(1)
	end)

	local whirl: SlamFx.Wind? = nil
	local gather = Emitters.holder(Vector3.one * 24, CFrame.new(center + UP * 11), folder)
	local gathered = Emitters.sparks(gather, {
		rate = 190,
		size = 0.45,
		speed = { 26, 34 },
		life = { 0.32, 0.38 },
		spread = 0,
		inward = true,
	})
	local risen = Emitters.holder(v(11, 0.4, 11), CFrame.new(center + UP * 0.3), folder)
	local lifted = Emitters.embers(risen, {
		rate = 60,
		size = 0.4,
		speed = { 5, 14 },
		life = { 0.9, 1.7 },
		rise = 5,
		spread = 10,
	})
	cue(CUES.STAND, function()
		Fx.sound("CastellanBreath", torsoAt(), 1.6, 0.8)
		local made = SlamFx.makeWind()
		whirl = made
		SlamFx.startSwirl(made, center, UP)
	end)
	cue(CUES.STAND + 0.1, function()
		Fx.sound("GhostForm", torsoAt(), 2, 0.7)
	end)
	cue(CUES.TALL, function()
		Fx.sound("SwingHeavy", torsoAt(), 1.3, 0.6)
	end)

	-- The roar -------------------------------------------------------------------------------

	cue(CUES.ROAR - 0.5, function()
		Fx.sound("CastellanBreath", torsoAt() + UP * 5, 2.2, 1.35)
	end)
	-- (The same as when he wakes on a later try: dust, rings and sound.)
	cue(CUES.ROAR - 1.05, function()
		show.roar(startedAt + CUES.ROAR - 1.05)
	end)
	cue(CUES.ROAR, function()
		local skull = part("Head")
		local facing = home.LookVector
		local mouth = (if skull then skull.CFrame.Position else center + UP * 14) + facing * 2
		flash = 1
		Fx.sound("CastellanRoar", mouth)
		for ring = 0, 3 do
			SlamFx.shockwave(mouth + facing * ring, facing, {
				from = 1,
				to = 15 + ring * 2,
				width = { 1.4, 0.3 },
				height = { 0.5, 0.1 },
				seconds = 0.7,
				delay = ring * 0.13,
				transparency = 0.6,
			})
		end
		local breath = Emitters.holder(v(2, 1, 2), CFrame.lookAlong(mouth, facing), folder)
		local gust = Emitters.streaks(breath, {
			size = 5,
			speed = { 60, 110 },
			life = { 0.25, 0.5 },
			spread = 38,
			see = 0.6,
		})
		local spit = Emitters.sparks(breath, {
			size = 0.6,
			speed = { 24, 70 },
			life = { 0.4, 1.1 },
			spread = 42,
			rise = -6,
			drag = 1.4,
		})
		for _, emitter in { gust, spit } do
			emitter.EmissionDirection = Enum.NormalId.Front
		end
		for burst = 0, 5 do
			task.delay(burst * 0.12, function()
				if breath.Parent then
					Emitters.burst(gust, 16)
					Emitters.burst(spit, 24)
				end
			end)
		end
		shake(1.2)
	end)
	cue(CUES.ROAR + 0.14, function()
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if card then
			card.name(if humanoid then humanoid.DisplayName else Castellan.NAME, KICKER, 1.6)
		end
	end)

	table.sort(moments, function(a, b)
		return a.at < b.at
	end)

	-- Every frame -----------------------------------------------------------------------------

	local passed = 0
	local ended = false
	local connection: RBXScriptConnection? = nil

	local function stop()
		if ended then
			return
		end
		ended = true
		if connection then
			connection:Disconnect()
		end
		RunService:UnbindFromRenderStep(STEP)
		if viewer then
			viewer.release()
		end
		if card then
			card.close(0.3)
		end
		if ravine then
			ravine.destroy()
		end
		if fires then
			fires.destroy()
		end
		for _, loop in { rumble, wind } do
			(loop :: Sfx.Loop).stop(0.8)
		end
		if chain then
			chain.destroy()
		end
		holdHook(true)
		if whirl then
			SlamFx.fadeWind(whirl)
		end
		for _, list in { eyes, wisps } do
			for _, emitter in list do
				emitter:Destroy()
			end
		end
		grade:Destroy()
		folder:Destroy()
	end

	local function rate(emitter: ParticleEmitter, full: number, share: number)
		emitter.Rate = full * share * EffectLevel.share()
		emitter.Enabled = share > 0.01
	end

	connection = RunService.PreRender:Connect(function(dt)
		local time = sceneTime()
		if ravine then
			ravine.update(time)
		end
		while passed < #moments and moments[passed + 1].at <= time do
			passed += 1
			local moment = moments[passed]
			if time - moment.at < LATE then
				moment.run()
			end
			if ended then
				return
			end
		end
		if fires then
			fires.update(time)
		end
		flash *= math.exp(-dt * 5)
		gradeAt(time)
		layChain(time)

		-- The ground shaking, and what shakes loose.
		local quake = 0.3 * during(CUES.GREEN, CUES.CRACK, 0.4, time)
			+ 0.75 * during(CUES.CRACK, CUES.CRACKED, 0.25, time)
			+ during(CUES.TEAR, CUES.EYES, 0.5, time)
			+ 0.7 * during(CUES.CLOSE - 0.1, CUES.CLOSED, 0.4, time)
		if viewer then
			Fx.shake(quake * 0.34 * 4 * dt)
		end
		if rumble then
			rumble.setVolume(0.25 + 1.2 * quake)
		end
		rate(grit, 90, math.min(quake * 1.2, 1))
		rate(curtains, 9, math.min(quake, 1))

		local running = time > CUES.CRACK and time < CUES.CRACKED
		if running and ravine then
			head.CFrame = CFrame.new(ravine.head(time) + UP * 0.4)
		end
		for _, emitter in headEmitters do
			emitter.Enabled = running
		end
		headLight.Enabled = running

		-- The ravine breathes out while it's open; as it shuts, the last of it
		-- is squeezed up.
		local open = during(CUES.TEAR + 0.3, CUES.CLOSED - 0.1, 0.6, time)
		-- Everything goes still and black before his eyes open.
		local hush = 1 - 0.93 * during(CUES.TEAR + 1.75, CUES.THROW + 0.25, 0.2, time)
		local fierce = open
			* hush
			* (
				0.45
				+ 0.55 * during(CUES.TEAR, CUES.EYES, 0.4, time)
				+ 0.4 * during(CUES.CLOSE, CUES.CLOSED, 0.3, time)
			)
		rate(embers, 130, fierce)
		rate(fog, 9, if hush < 0.9 then 0 else open)
		rate(streaks, 46, fierce)
		for _, ring in rings do
			rate(ring, 2.4, during(CUES.TEAR + 0.3, CUES.TEAR + 1.4, 0.2, time))
		end
		rate(mist, 34, if hush < 0.9 then 0 else open)
		for index, light in depths do
			light.Enabled = open > 0.02
			light.Brightness = 1.7 * open * hush * (1 + 0.35 * math.noise(time * 5, index * 9))
		end

		-- Him.
		local seen = time > CUES.EYES - 0.12
		local near = smooth(CUES.THROW, CUES.CHOP, time)
		for _, emitter in eyes do
			emitter.Enabled = seen and time < CUES.LENGTH - 0.4
			local size = 1.6
				- 0.8 * near
				+ 1.1 * during(CUES.ROAR - 0.05, CUES.ROAR + 0.9, 0.2, time)
			emitter.Size = Emitters.numbers({ 0, size * 0.8 }, { 1, size })
		end
		for _, emitter in wisps do
			emitter.Enabled = seen and time < CUES.LENGTH - 0.4
		end
		local getting = during(CUES.STAND - 0.2, CUES.ROAR + 0.8, 0.5, time)
		rate(lifted, 60, getting)
		gathered.Enabled = time > CUES.ROAR - 0.62 and time < CUES.ROAR - 0.2
		if whirl then
			-- (A thin one: he has to be seen.)
			SlamFx.swirlWind(whirl, 0.66 + 0.34 * smooth(CUES.STAND, CUES.TALL + 0.3, time))
		end

		if time >= CUES.LENGTH then
			stop()
		end
	end)

	if viewer then
		local seenFrom = sceneTime() -- (someone may come in halfway)
		local watching = viewer
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value, function()
			local time = sceneTime()
			local crack = if ravine then ravine.head(time) - center else nil
			local frame, fov = Shots.full(time, crack)
			local back = CUES.LENGTH - 0.05
			local share = smooth(seenFrom, seenFrom + GLIDE_IN, time)
				* (1 - smooth(back - GLIDE_OUT, back, time))
			watching.look(CFrame.new(center) * frame, fov, share)
		end)
		if card then
			local bars = card
			task.delay(CUES.LENGTH - GLIDE_OUT - seenFrom, function()
				bars.close(0.5)
			end)
		end
	end

	return {
		votes = function(count, needed)
			if card then
				card.votes(count, needed)
			end
		end,
		stop = stop,
	}
end

-- On later tries, or when the opening is voted off: he gets up off his knees
-- and roars, and that's all.
function CastellanIntro.short(model: Model, center: Vector3, startedAt: number): Scene
	local length = Castellan.OPENING.SHORT
	local viewer = Viewer.new(center, WATCH_REACH)
	local card = if viewer then SceneCard.new() else nil
	local ended = false
	local function stop()
		if ended then
			return
		end
		ended = true
		RunService:UnbindFromRenderStep(STEP)
		if viewer then
			viewer.release()
		end
		if card then
			card.close(0.3)
		end
	end
	if viewer and card then
		local watching, bars = viewer, card
		local named = false
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value, function()
			local time = Workspace:GetServerTimeNow() - startedAt
			if time >= length then
				stop()
				return
			end
			local frame, fov = Shots.short(time, length)
			local share = smooth(0, 0.4, time) * (1 - smooth(length - 0.5, length - 0.03, time))
			watching.look(CFrame.new(center) * frame, fov, share)
			if not named and time >= 1.1 then
				named = true
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				bars.name(if humanoid then humanoid.DisplayName else Castellan.NAME, KICKER, 1.3)
			end
		end)
	end
	return {
		votes = function() end,
		stop = stop,
	}
end

return CastellanIntro
