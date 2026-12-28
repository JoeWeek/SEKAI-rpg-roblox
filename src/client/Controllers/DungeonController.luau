--!strict
-- DungeonController: what moves and sounds in the castle dungeon, on this
-- client: the swinging blades, the gates going up, being knocked by a blade,
-- falling into the chasm, the great fire catching, and the night outside the
-- windows. The server decides all of it (DungeonService); the blades and
-- gates follow the server's clock with the numbers in Shared/Dungeon/Keep,
-- so everyone sees them in the same place.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Ambience")
local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ambience = require(script.Parent.Parent.Audio.Ambience)
local Fx = require(script.Parent.Parent.Combat.Fx)
local Shove = require(script.Parent.Parent.Combat.Shove)
local SlamFx = require(script.Parent.Parent.Combat.SlamFx)
local VfxPack = require(script.Parent.Parent.Combat.VfxPack)
local MoodController = require(script.Parent:WaitForChild("MoodController"))

local MOOD = "Dungeon"
local NIGHT = 0 -- the clock in there
local HEAR = 95 -- studs from the camera that a blade's whoosh carries
local DUST = Color3.fromRGB(116, 110, 112)
local FALL_FADE = 0.7 -- seconds

local player = Players.LocalPlayer

-- A model whose parts this client moves. Kept once seen, because a model that
-- streams out and back in is the same one.
type Moving = {
	model: Model,
	home: CFrame, -- its pivot as the server built it
	parts: { BasePart },
	offsets: { CFrame }, -- of each part from `home`
}

type Blade = {
	moving: Moving,
	period: number,
	offset: number,
	side: number, -- of the middle it was on last frame
}

type Gate = {
	moving: Moving,
	lift: number,
	steps: number, -- how many clanks have sounded
	settled: boolean,
}

local DungeonController = {}

local seen: { [Model]: Moving } = setmetatable({}, { __mode = "k" }) :: any
local blades: { [Model]: Blade } = {}
local gates: { [Model]: Gate } = {}

local function movingOf(model: Model): Moving
	local known = seen[model]
	if known then
		return known
	end
	local home = model:GetPivot()
	local new: Moving = { model = model, home = home, parts = {}, offsets = {} }
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(new.parts, part)
			table.insert(new.offsets, home:ToObjectSpace(part.CFrame))
		end
	end
	seen[model] = new
	return new
end

local function moveTo(moving: Moving, pivot: CFrame)
	local frames = table.create(#moving.parts)
	for index, offset in moving.offsets do
		frames[index] = pivot * offset
	end
	Workspace:BulkMoveTo(moving.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Blades ---------------------------------------------------------------------------

-- A faint streak of wind behind a blade.
local function addTrail(moving: Moving)
	local heart = moving.model:FindFirstChild("Heart")
	if heart == nil or not heart:IsA("BasePart") or heart:FindFirstChildOfClass("Trail") then
		return
	end
	local ends = {}
	for index, y in { 2.5, -6.5 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.new(0, y, 0)
		attachment.Parent = heart
		ends[index] = attachment
	end
	local trail = Instance.new("Trail")
	trail.Attachment0 = ends[1]
	trail.Attachment1 = ends[2]
	trail.Color = ColorSequence.new(Color3.fromRGB(196, 204, 226))
	trail.Transparency = NumberSequence.new(0.8, 1)
	trail.LightInfluence = 0
	trail.Lifetime = 0.22
	trail.MinLength = 0.05
	trail.Parent = heart
end

local function addBlade(model: Model)
	local period = model:GetAttribute(Keep.ATTRIBUTES.PERIOD)
	local offset = model:GetAttribute(Keep.ATTRIBUTES.OFFSET)
	if typeof(period) ~= "number" or typeof(offset) ~= "number" then
		return
	end
	local moving = movingOf(model)
	addTrail(moving)
	blades[model] = { moving = moving, period = period, offset = offset, side = 0 }
end

local function swing(blade: Blade, now: number, ears: Vector3)
	local angle = Keep.bladeAngle(blade.period, blade.offset, now)
	local pivot = blade.moving.home * CFrame.Angles(0, 0, angle)
	moveTo(blade.moving, pivot)
	local side = if angle >= 0 then 1 else -1
	if blade.side ~= 0 and side ~= blade.side then
		local middle = (pivot * CFrame.new(0, -Keep.BLADE.LENGTH, 0)).Position
		if (middle - ears).Magnitude < HEAR then
			Fx.sound("SwingHeavy", middle, 1.1, 0.62)
		end
	end
	blade.side = side
end

-- Gates ----------------------------------------------------------------------------

local CLANKS = 7 -- as many as gateLift has catches

local function addGate(model: Model)
	local lift = model:GetAttribute(Keep.ATTRIBUTES.LIFT)
	if typeof(lift) == "number" then
		gates[model] = { moving = movingOf(model), lift = lift, steps = 0, settled = false }
	end
end

local function raise(gate: Gate, now: number)
	local openedAt = gate.moving.model:GetAttribute(Keep.ATTRIBUTES.OPENED_AT)
	if gate.settled or typeof(openedAt) ~= "number" then
		return
	end
	local home = gate.moving.home
	local since = now - openedAt
	local up = Keep.gateLift(since)
	local jolt = 0
	local numbers = Keep.GATE
	if since < numbers.WAIT then
		-- The chain takes its weight.
		jolt = math.sin(since * 70) * 0.05
	end
	moveTo(gate.moving, home * CFrame.new(jolt, up * gate.lift, 0))

	local over = since > numbers.WAIT + numbers.TIME + 0.4
	local step = math.floor(math.clamp((since - numbers.WAIT) / numbers.TIME, 0, 1) * CLANKS)
	if not over and since >= 0 then
		local floor = home.Position
		if gate.steps == 0 then
			gate.steps = 1
			Fx.sound("GhostChain", floor + Vector3.new(0, 8, 0), 2.4, 0.8)
			Fx.sound("RockBreak", floor, 0.8, 0.55)
			for side = -1, 1 do
				SlamFx.kickDust((home * CFrame.new(side * 5, 0, 1)).Position, DUST, 8)
			end
		elseif step >= gate.steps + 1 then
			gate.steps = step
			if step >= CLANKS then
				Fx.sound("RockBreak", floor + Vector3.new(0, 20, 0), 1, 0.5)
				Fx.shake(0.18)
			elseif step % 2 == 0 then
				Fx.sound("GhostChain", floor + Vector3.new(0, 14, 0), 1.8, 0.86)
			end
		end
	end
	gate.settled = over
end

-- What happens to you --------------------------------------------------------------

local blackout: Frame? = nil

-- Straight to black, then back.
local function fell()
	local black = blackout
	if black == nil then
		local screen = Instance.new("ScreenGui")
		screen.Name = "DungeonFall"
		screen.IgnoreGuiInset = true
		screen.ResetOnSpawn = false
		screen.DisplayOrder = 50
		screen.Parent = player:WaitForChild("PlayerGui")
		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.new()
		frame.BorderSizePixel = 0
		frame.Parent = screen
		blackout = frame
		black = frame
	end
	local frame = black :: Frame
	frame.BackgroundTransparency = 0
	TweenService:Create(
		frame,
		TweenInfo.new(FALL_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.15),
		{ BackgroundTransparency = 1 }
	):Play()

	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		Fx.sound("HitFlesh", root, 1, 0.8)
	end
	Fx.shake(0.5)
end

local function shoved(goal: Vector3, seconds: number)
	Shove.to(goal, seconds)
	Fx.shake(0.6)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		Fx.sound("HitFlesh", root, 1.2, 0.85)
	end
end

local function points(...: { number }): NumberSequence
	local keypoints = {}
	for _, point in { ... } do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

-- The great fire catches: a column of flame, a ring of heat, and a flare of
-- light that settles to the fire's own.
local function fireLit(fire: BasePart?)
	if fire == nil then
		return
	end
	local at = fire.Position
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.new(4, 0.2, 4)
	holder.CFrame = CFrame.new(at)
	holder.Parent = Fx.folder()

	local column = Instance.new("ParticleEmitter")
	column.Texture = VfxPack.FLAME
	column.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	column.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	column.Color = ColorSequence.new(Color3.fromRGB(255, 96, 24))
	column.Brightness = 2.4
	column.LightEmission = 1
	column.LightInfluence = 0
	column.Size = points({ 0, 5 }, { 0.3, 9 }, { 1, 2 })
	column.Transparency = points({ 0, 0.5 }, { 0.5, 0.6 }, { 1, 1 })
	column.Lifetime = NumberRange.new(0.5, 1.1)
	column.Speed = NumberRange.new(10, 34)
	column.Drag = 1.4
	column.SpreadAngle = Vector2.new(9, 9)
	column.Rotation = NumberRange.new(-360, 360)
	column.Enabled = false
	column.Parent = holder

	local embers = Instance.new("ParticleEmitter")
	embers.Texture = VfxPack.GLOW
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 142, 70))
	embers.Brightness = 3
	embers.LightEmission = 1
	embers.LightInfluence = 0
	embers.Size = points({ 0, 0.55 }, { 1, 0 })
	embers.Transparency = points({ 0, 0 }, { 0.7, 0.3 }, { 1, 1 })
	embers.Lifetime = NumberRange.new(1.2, 2.6)
	embers.Speed = NumberRange.new(14, 38)
	embers.Drag = 1.6
	embers.Acceleration = Vector3.new(0, -5, 0)
	embers.SpreadAngle = Vector2.new(70, 70)
	embers.Enabled = false
	embers.Parent = holder

	column:Emit(46)
	embers:Emit(90)
	SlamFx.shockwave(at - Vector3.new(0, 2, 0), Vector3.yAxis, {
		from = 4,
		to = 34,
		width = { 3, 0.4 },
		height = { 1.6, 0.2 },
		seconds = 0.9,
		delay = 0,
		transparency = 0.7,
	})
	Fx.sound("FireIgnite", at, 2.2, 0.62)
	Fx.sound("SpinWhoosh", at, 1, 0.55)
	Fx.shake(0.3)

	local flare = Instance.new("PointLight")
	flare.Color = Color3.fromRGB(255, 176, 120)
	flare.Range = 60
	flare.Brightness = 3
	flare.Shadows = false
	flare.Parent = holder
	TweenService:Create(flare, TweenInfo.new(1.6, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()
	task.delay(3, function()
		holder:Destroy()
	end)
end

-- The night outside ----------------------------------------------------------------

-- The world's sky and time of day, put back on the way out.
local worldSky: Sky? = nil
local worldTime: number? = nil
local nightSky = Instance.new("Sky")
nightSky.Name = "DungeonNight"
nightSky.StarCount = 3000
nightSky.SunAngularSize = 0

local function night(isInside: boolean)
	if isInside then
		if worldTime == nil then
			worldTime = Lighting.ClockTime
		end
		Lighting.ClockTime = NIGHT
		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky and sky ~= nightSky then
			worldSky = sky
			sky.Parent = nil
		end
		nightSky.Parent = Lighting
		SoundService.AmbientReverb = Enum.ReverbType.StoneCorridor
	elseif worldTime then
		Lighting.ClockTime = worldTime
		worldTime = nil
		nightSky.Parent = nil
		if worldSky then
			worldSky.Parent = Lighting
			worldSky = nil
		end
		SoundService.AmbientReverb = Enum.ReverbType.NoReverb
	end
end

-- Start ------------------------------------------------------------------------------

local function track(tag: string, add: (Model) -> (), remove: (Model) -> ())
	local function came(instance: Instance)
		if not instance:IsA("Model") then
			return
		end
		task.defer(function() -- once all of its parts are here
			if instance:IsDescendantOf(Workspace) then
				add(instance)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(came)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		remove(instance :: Model)
	end)
	for _, instance in CollectionService:GetTagged(tag) do
		came(instance)
	end
end

function DungeonController.start()
	track(Keep.TAGS.BLADE, addBlade, function(model)
		blades[model] = nil
	end)
	track(Keep.TAGS.GATE, addGate, function(model)
		gates[model] = nil
	end)

	local handlers: { [string]: (...any) -> () } = {
		Shoved = shoved,
		Fell = fell,
		FireLit = fireLit,
	}
	Remotes.get("DungeonEvent").OnClientEvent:Connect(function(kind: string, ...: any)
		local handler = handlers[kind]
		if handler then
			handler(...)
		end
	end)

	-- (The first call says it's outside, which must leave the world as it is.)
	local wasInside = false
	MoodController.watch(MOOD, function(amount: number)
		if wasInside or amount > 0 then
			Ambience.setCave(amount)
		end
	end, function(isInside: boolean)
		wasInside = wasInside or isInside
		night(isInside)
	end)

	RunService.PreRender:Connect(function()
		if next(blades) == nil and next(gates) == nil then
			return
		end
		local camera = Workspace.CurrentCamera
		local ears = if camera then camera.CFrame.Position else Vector3.zero
		local now = Workspace:GetServerTimeNow()
		for _, blade in blades do
			swing(blade, now, ears)
		end
		for _, gate in gates do
			raise(gate, now)
		end
	end)
end

return DungeonController
