--!strict
-- FishingController: casting, the bobber and line, and the catch minigame.
--
-- With a rod in hand, the attack button comes here (GatherController hands
-- it over):
--   * hold it to wind up (a power bar fills over your head), let go to
--     cast toward where the camera looks. Further with a longer wind-up.
--   * the bobber floats until a fish bites: it dips, splashes and a "!"
--     pops over your head. Click within a second to hook it. Clicking
--     before that reels the line in empty.
--   * the catch minigame: hold the button to lift the green bar, let go
--     and it sinks. Keep the fish in it until the meter beside it is full.
--     The fight runs on Shared/Fishing/Minigame in fixed ticks, and every
--     press is sent to the server, which replays it to decide the catch.
--
-- Everyone sees every bobber, line, bite and catch (FishingEvent). The
-- server decides everything (FishingService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Minigame = require(ReplicatedStorage.Shared.Fishing.Minigame)
local combatFolder = script.Parent.Parent:WaitForChild("Combat")
combatFolder:WaitForChild("MoveAnimator")
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Device", "Theme", "Widgets", "HudEvents" } do
	uiFolder:WaitForChild(name)
end
script.Parent:WaitForChild("GatherController")
local GatherController = require(script.Parent.GatherController)
local EffectLevel = require(script.Parent.Parent.Combat.EffectLevel)
local MoveAnimator = require(script.Parent.Parent.Combat.MoveAnimator)
local Device = require(script.Parent.Parent.UI.Device)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local make = Widgets.make

type Phase = "idle" | "charging" | "casting" | "waiting" | "bite" | "reeling" | "landing"

type Line = {
	who: Player,
	bobber: Model,
	float: BasePart,
	anchor: Attachment, -- on the bobber
	beam: Beam,
	splash: ParticleEmitter,
	ripple: ParticleEmitter,
	surface: Vector3,
	state: "flying" | "floating" | "bite" | "fighting",
	changedAt: number,
	tipFallback: Attachment?,
}

local FLY_TIME = 0.55
local METER_HEIGHT = if Device.PHONE then 240 else 320
local METER_WIDTH = 56
local DROPLET = "rbxassetid://100381433996833"
local RIPPLE = "rbxassetid://107144135250194"

local player = Players.LocalPlayer

local FishingController = {}

local requestRemote: RemoteEvent
local phase: Phase = "idle"
local phaseAt = 0
local lines: { [Player]: Line } = {}
-- The reel whirring while each player fights a fish.
local reels: { [Player]: Sfx.Loop } = {}
local fx: Folder

-- Wind-up bar over your head.
local powerGui: BillboardGui
local powerFill: Frame

-- The minigame.
local gameGui: ScreenGui
local meter: {
	panel: Frame,
	column: Frame,
	bar: Frame,
	fish: Frame,
	progressFill: Frame,
	hint: TextLabel,
	scale: UIScale,
}
local fight: Minigame.State? = nil
local holding = false
local lastHolding = false
local toggles: { number } = {}
local tickAccumulator = 0

local function setPhase(new: Phase)
	phase = new
	phaseAt = os.clock()
	powerGui.Enabled = new == "charging"
end

local function aliveRoot(): (Model?, BasePart?)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if
		character == nil
		or humanoid == nil
		or humanoid.Health <= 0
		or root == nil
		or not root:IsA("BasePart")
	then
		return nil, nil
	end
	return character, root
end

local function holdingRod(): boolean
	local id = player:GetAttribute("HeldItem")
	local def = if typeof(id) == "string" then ItemDefs.get(id) else nil
	return def ~= nil and def.tool == "Rod"
end

local function toast(text: string)
	HudEvents.toast:fire(text)
end

-- Bobbers and lines ---------------------------------------------------------------

-- Where the line leaves the rod: the rod model's RodTip attachment, else the
-- right hand.
local function rodTip(who: Player, line: Line?): Attachment?
	local character = who.Character
	if character == nil then
		return nil
	end
	local held = character:FindFirstChild("HeldTool")
	local tip = if held then held:FindFirstChild("RodTip", true) else nil
	if tip and tip:IsA("Attachment") then
		return tip
	end
	if line and line.tipFallback and line.tipFallback.Parent then
		return line.tipFallback
	end
	local hand = character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		local attachment = Instance.new("Attachment")
		attachment.Name = "FishingLineFallback"
		attachment.Position = Vector3.new(0, -0.6, -2)
		attachment.Parent = hand
		if line then
			line.tipFallback = attachment
		end
		return attachment
	end
	return nil
end

local function buildBobber(): (Model, BasePart, Attachment, ParticleEmitter, ParticleEmitter)
	local model = Instance.new("Model")
	model.Name = "Bobber"
	local function piece(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		offset: CFrame,
		color: Color3
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.CFrame = offset
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = model
		return p
	end
	local float = piece(
		"Float",
		Enum.PartType.Ball,
		Vector3.one * 0.42,
		CFrame.new(),
		Color3.fromRGB(176, 52, 46)
	)
	piece(
		"Band",
		Enum.PartType.Cylinder,
		Vector3.new(0.08, 0.44, 0.44),
		CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(226, 220, 206)
	)
	piece(
		"Stem",
		Enum.PartType.Cylinder,
		Vector3.new(0.3, 0.07, 0.07),
		CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(226, 220, 206)
	)
	model.PrimaryPart = float
	local anchor = Instance.new("Attachment")
	anchor.Name = "LineEnd"
	anchor.Position = Vector3.new(0, 0.42, 0)
	anchor.Axis = Vector3.new(0, 1, 0)
	anchor.SecondaryAxis = Vector3.new(1, 0, 0)
	anchor.Parent = float
	local splash = make("ParticleEmitter", {
		Name = "Splash",
		Enabled = false,
		Texture = DROPLET,
		Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -28, 0),
		Size = NumberSequence.new(0.22, 0.05),
		Transparency = NumberSequence.new(0.1, 1),
		Color = ColorSequence.new(Color3.fromRGB(214, 232, 238)),
		EmissionDirection = Enum.NormalId.Top,
		Parent = float,
	})
	local ripple = make("ParticleEmitter", {
		Name = "Ripple",
		Enabled = false,
		Texture = RIPPLE,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Lifetime = NumberRange.new(0.9, 1.3),
		Speed = NumberRange.new(0.001),
		EmissionDirection = Enum.NormalId.Top,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 2.4),
		}),
		Transparency = NumberSequence.new(0.3, 1),
		Color = ColorSequence.new(Color3.fromRGB(200, 222, 228)),
		Parent = float,
	})
	return model, float, anchor, splash, ripple
end

local function removeLine(who: Player)
	local reel = reels[who]
	if reel then
		reels[who] = nil
		reel.stop(0.2)
	end
	local line = lines[who]
	if line == nil then
		return
	end
	lines[who] = nil
	line.beam:Destroy()
	if line.tipFallback then
		line.tipFallback:Destroy()
	end
	-- The bobber zips back toward the rod and vanishes.
	local from = line.bobber:GetPivot().Position
	local tip = rodTip(who, nil)
	local to = if tip then tip.WorldPosition else from
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / 0.25, 0, 1)
		line.bobber:PivotTo(CFrame.new(from:Lerp(to, t)))
		if t >= 1 then
			line.bobber:Destroy()
			if connection then
				connection:Disconnect()
			end
		end
	end)
end

local function addLine(who: Player, surface: Vector3)
	removeLine(who)
	local bobber, float, anchor, splash, ripple = buildBobber()
	local beam = make("Beam", {
		Name = "FishingLine",
		Width0 = 0.035,
		Width1 = 0.035,
		Color = ColorSequence.new(Color3.fromRGB(226, 226, 220)),
		Transparency = NumberSequence.new(0.25),
		LightInfluence = 1,
		Segments = 12,
		FaceCamera = true,
		CurveSize0 = 0,
		CurveSize1 = 2.5,
		Attachment1 = anchor,
		Parent = bobber,
	})
	local line: Line = {
		who = who,
		bobber = bobber,
		float = float,
		anchor = anchor,
		beam = beam,
		splash = splash,
		ripple = ripple,
		surface = surface,
		state = "flying",
		changedAt = os.clock(),
		tipFallback = nil,
	}
	local tip = rodTip(who, line)
	beam.Attachment0 = tip
	bobber:PivotTo(CFrame.new(if tip then tip.WorldPosition else surface))
	bobber.Parent = fx
	lines[who] = line
end

local function setLineState(who: Player, state: "floating" | "bite" | "fighting")
	local line = lines[who]
	if line == nil then
		return
	end
	line.state = state
	line.changedAt = os.clock()
	if state == "bite" then
		Sfx.playAt("FishBite", line.surface)
		line.splash:Emit(EffectLevel.count(14))
		line.ripple:Emit(2)
	elseif state == "fighting" then
		line.splash:Emit(EffectLevel.count(10))
		Sfx.playAt("FishBite", line.surface, { volume = 0.8, pitch = 0.9 })
		local character = who.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and reels[who] == nil then
			reels[who] = Sfx.loop("ReelLoop", root)
		end
	elseif state == "floating" then
		line.splash:Emit(EffectLevel.count(8))
		Sfx.playAt("BobberLand", line.surface)
		line.ripple:Emit(1)
	end
end

-- Moves every bobber: flying out, bobbing, dipping on a bite, thrashing
-- while a fish fights.
local function updateLines()
	local now = os.clock()
	for who, line in lines do
		if line.bobber.Parent == nil then
			lines[who] = nil
			continue
		end
		local tip = rodTip(who, line)
		if tip and line.beam.Attachment0 ~= tip then
			line.beam.Attachment0 = tip
		end
		local t = now - line.changedAt
		local position: Vector3
		if line.state == "flying" then
			local alpha = math.clamp(t / FLY_TIME, 0, 1)
			local from = if tip then tip.WorldPosition else line.surface
			local flat = from:Lerp(line.surface, alpha)
			local height = math.sin(alpha * math.pi) * (4 + (line.surface - from).Magnitude * 0.15)
			position = flat + Vector3.new(0, height, 0)
			if alpha >= 1 then
				setLineState(who, "floating")
			end
		elseif line.state == "bite" then
			local dip = if t < 0.25
				then -0.45 * math.sin(t / 0.25 * math.pi / 2)
				else -0.45 + math.sin(t * 25) * 0.1
			position = line.surface + Vector3.new(0, dip, 0)
		elseif line.state == "fighting" then
			position = line.surface
				+ Vector3.new(
					math.noise(now * 3, 1) * 1.2,
					-0.2 + math.sin(now * 18) * 0.12,
					math.noise(now * 3, 7) * 1.2
				)
			if math.floor(now * 3) ~= math.floor((now - 1 / 60) * 3) then
				line.splash:Emit(3)
			end
		else
			position = line.surface + Vector3.new(0, math.sin(now * 2.2 + who.UserId) * 0.06, 0)
			if math.floor(now / 2.5) ~= math.floor((now - 1 / 60) / 2.5) then
				line.ripple:Emit(1)
			end
		end
		line.bobber:PivotTo(
			CFrame.new(position)
				* CFrame.Angles(math.sin(now * 1.7) * 0.15, 0, math.cos(now * 1.3) * 0.15)
		)
	end
end

-- The "!" over your head when a fish bites.
local function bitePop()
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if head == nil or not head:IsA("BasePart") then
		return
	end
	local gui = make("BillboardGui", {
		Name = "BiteMark",
		Size = UDim2.fromOffset(60, 60),
		StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = head,
		Parent = head,
	})
	local label = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = "!",
		TextSize = 54,
		FontFace = Theme.FONT_HEAVY,
		TextColor3 = Color3.fromRGB(255, 214, 102),
		TextStrokeTransparency = 0.2,
		Parent = gui,
	})
	local scale = make("UIScale", { Scale = 0.2, Parent = label })
	TweenService:Create(scale, Theme.POP, { Scale = 1 }):Play()
	task.delay(Config.FISHING.HOOK_WINDOW, gui.Destroy, gui)
end

-- Minigame ------------------------------------------------------------------------

local function hintText(): string
	local hold = if Device.byTouch() then "Hold Attack" else "Hold"
	return `{hold} to lift the bar. Keep the fish inside it.`
end

local function buildMeter()
	gameGui = make("ScreenGui", {
		Name = "SekaiFishing",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 8,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local box, content = Widgets.panel(gameGui, "Meter", true)
	-- Beside you: on the left on a touch screen, where no buttons are.
	box.AnchorPoint = Vector2.new(if Device.TOUCH then 1 else 0, 0.5)
	box.Position = UDim2.new(0.5, if Device.TOUCH then -130 else 110, 0.5, 0)
	box.Size = UDim2.fromOffset(METER_WIDTH + 64, METER_HEIGHT + 70)
	local scale = Widgets.autoScale(box, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local title = Widgets.title(content, "Reel", 15)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 10)

	local column = make("Frame", {
		Name = "Water",
		Position = UDim2.fromOffset(16, 46),
		Size = UDim2.fromOffset(METER_WIDTH, METER_HEIGHT),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Parent = content,
	})
	Widgets.gradient(column, Color3.fromHex("#2b5360"), Color3.fromHex("#0d1c22"))
	Widgets.corner(column, 4)
	Widgets.stroke(column, Theme.SILVER, 1, 0.5)

	local bar = make("Frame", {
		Name = "CatchBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 3, 1, 0),
		Size = UDim2.new(1, -6, 0, 60),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.15,
		Parent = column,
	})
	Widgets.gradient(bar, Color3.fromHex("#93d46f"), Color3.fromHex("#3f7f33"))
	Widgets.corner(bar, 4)
	Widgets.stroke(bar, Color3.fromHex("#d9f5c2"), 1, 0.35)

	-- The fish: a body, a tail and an eye.
	local fish = make("Frame", {
		Name = "Fish",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.8),
		Size = UDim2.fromOffset(30, 16),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = column,
	})
	local body = make("Frame", {
		Name = "Body",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(22, 14),
		BackgroundColor3 = Color3.fromHex("#d8d2c4"),
		ZIndex = 3,
		Parent = fish,
	})
	Widgets.corner(body, 7)
	Widgets.stroke(body, Color3.fromHex("#22313a"), 1.5, 0)
	local tail = make("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 24, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
		Rotation = 45,
		BackgroundColor3 = Color3.fromHex("#bdb5a4"),
		ZIndex = 2,
		Parent = fish,
	})
	Widgets.stroke(tail, Color3.fromHex("#22313a"), 1.5, 0)
	make("Frame", {
		Name = "Eye",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Color3.fromHex("#111111"),
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = body,
	})

	local track = make("Frame", {
		Name = "CatchMeter",
		Position = UDim2.fromOffset(METER_WIDTH + 28, 46),
		Size = UDim2.fromOffset(14, METER_HEIGHT),
		BackgroundColor3 = Theme.TRACK,
		Parent = content,
	})
	Widgets.corner(track, 4)
	Widgets.stroke(track, Theme.SILVER, 1, 0.55)
	local progressFill = make("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.3),
		BackgroundColor3 = Theme.GOOD,
		BorderSizePixel = 0,
		Parent = track,
	})
	Widgets.corner(progressFill, 4)

	local hint = Widgets.label(gameGui, hintText(), 14, Theme.TEXT, Theme.FONT_BOLD)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 1, 8)
	-- (Two lines on a phone, between the thumbstick and the hotbar.)
	hint.Size = if Device.PHONE then UDim2.fromOffset(190, 34) else UDim2.fromOffset(320, 18)
	hint.TextWrapped = true
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextStrokeTransparency = 0.4
	hint.Parent = box

	meter = {
		panel = box,
		column = column,
		bar = bar,
		fish = fish,
		progressFill = progressFill,
		hint = hint,
		scale = scale,
	}
end

local function drawFight(state: Minigame.State)
	meter.bar.Size = UDim2.new(1, -6, state.barSize, 0)
	meter.bar.Position = UDim2.new(0, 3, 1 - state.barY, 0)
	local wiggle = math.sin(os.clock() * 20) * 2
	meter.fish.Position = UDim2.new(0.5, wiggle, 1 - state.fishY, 0)
	local inside = state.fishY >= state.barY and state.fishY <= state.barY + state.barSize
	meter.bar.BackgroundTransparency = if inside then 0.05 else 0.35
	meter.progressFill.Size = UDim2.fromScale(1, state.progress)
	meter.progressFill.BackgroundColor3 =
		Theme.BAD:Lerp(Theme.GOOD, math.clamp((state.progress - 0.15) / 0.6, 0, 1))
end

local function startFight(seed: number, fish: Minigame.Fish, barSize: number)
	fight = Minigame.new(seed, fish, barSize)
	toggles = {}
	lastHolding = false
	tickAccumulator = 0
	gameGui.Enabled = true
	drawFight(fight :: Minigame.State)
	Widgets.pop(meter.panel)
	setPhase("reeling")
end

local function stopFight()
	fight = nil
	holding = false
	gameGui.Enabled = false
end

local function stepFight(dt: number)
	local state = fight
	if state == nil or phase ~= "reeling" then
		return
	end
	tickAccumulator = math.min(tickAccumulator + dt, 0.25)
	while tickAccumulator >= Minigame.TICK and not state.finished do
		tickAccumulator -= Minigame.TICK
		if holding ~= lastHolding then
			lastHolding = holding
			if #toggles < Minigame.MAX_TOGGLES then
				table.insert(toggles, state.tick)
			end
		end
		Minigame.step(state, lastHolding)
	end
	drawFight(state)
	if state.finished then
		requestRemote:FireServer("reel", toggles)
		setPhase("landing")
		meter.hint.Text = if state.won then "Landing it..." else "It's slipping away..."
		task.delay(0.6, function()
			if phase ~= "reeling" then
				stopFight()
				meter.hint.Text = hintText()
			end
		end)
	end
end

-- Input ---------------------------------------------------------------------------

local function cast()
	local character, root = aliveRoot()
	local camera = Workspace.CurrentCamera
	if character == nil or root == nil or camera == nil then
		setPhase("idle")
		return
	end
	local power = math.clamp((os.clock() - phaseAt) / Config.FISHING.CAST_WINDUP, 0, 1)
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = root.CFrame.LookVector
	end
	flat = Vector3.new(flat.X, 0, flat.Z).Unit
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	local distance = Config.FISHING.CAST_MIN
		+ (Config.FISHING.CAST_MAX - Config.FISHING.CAST_MIN) * power
	local target = root.Position + flat * distance
	MoveAnimator.play(character, "ToolSwing")
	Sfx.playAt("RodCast", root)
	Sfx.playAt("ReelOut", root, { delay = 0.12 })
	requestRemote:FireServer("cast", target)
	setPhase("casting")
end

local function onRodPress(down: boolean)
	if phase == "reeling" then
		holding = down
		return
	end
	if not down then
		if phase == "charging" then
			cast()
		end
		return
	end
	if HudEvents.openWindow ~= nil then
		return
	end
	if phase == "idle" then
		if aliveRoot() ~= nil then
			setPhase("charging")
		end
	elseif phase == "waiting" then
		requestRemote:FireServer("cancel")
	elseif phase == "bite" then
		requestRemote:FireServer("hook")
		setPhase("landing") -- until the server answers
	end
end

-- Server events -------------------------------------------------------------------

local function onEvent(kind: string, ...: any)
	if kind == "hooked" then
		local seed, fish, barSize = ...
		if typeof(seed) ~= "number" or typeof(fish) ~= "table" or typeof(barSize) ~= "number" then
			return
		end
		local data = fish :: { [string]: any }
		startFight(seed, {
			speed = tonumber(data.speed) or 0.5,
			dart = tonumber(data.dart) or 0.5,
			pull = tonumber(data.pull) or 1,
		}, barSize)
		return
	end
	local who = ...
	if typeof(who) ~= "Instance" or not who:IsA("Player") then
		return
	end
	local mine = who == player
	if kind == "cast" then
		local _, surface = ...
		if typeof(surface) ~= "Vector3" then
			return
		end
		addLine(who, surface)
		if mine then
			setPhase("waiting")
		else
			local character = who.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root then
				Sfx.playAt("RodCast", root)
				Sfx.playAt("ReelOut", root, { delay = 0.12 })
			end
		end
	elseif kind == "bite" then
		setLineState(who, "bite")
		if mine then
			setPhase("bite")
			bitePop()
		end
	elseif kind == "tug" then
		setLineState(who, "fighting")
	elseif kind == "caught" then
		local _, fishId, from = ...
		if typeof(fishId) == "string" and typeof(from) == "Vector3" then
			GatherController.collect(from, who, fishId, 1)
			Sfx.playAt("FishCatch", from)
			local character = who.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root then
				Sfx.playAt("FishFlop", root, { delay = 0.55 })
			end
			if mine then
				local def = ItemDefs.get(fishId)
				if def then
					toast(`You caught a {def.name}!`)
				end
			end
		end
	elseif kind == "ended" then
		local _, reason = ...
		local line = lines[who]
		if line and (reason == "missed" or reason == "escaped") then
			Sfx.playAt("FishEscape", line.surface)
		end
		removeLine(who)
		if mine then
			if phase == "reeling" or phase == "landing" then
				stopFight()
			end
			setPhase("idle")
			if reason == "missed" then
				toast("Too slow. It got away.")
			elseif reason == "escaped" then
				toast("The fish got away.")
			end
		end
	end
end

function FishingController.start()
	requestRemote = Remotes.get("FishingRequest")
	Remotes.get("FishingEvent").OnClientEvent:Connect(onEvent)

	fx = Instance.new("Folder")
	fx.Name = "FishingFx"
	fx.Parent = Workspace

	powerGui = make("BillboardGui", {
		Name = "CastPower",
		Size = UDim2.fromOffset(110, 14),
		StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local track = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.TRACK,
		Parent = powerGui,
	})
	Widgets.corner(track, 4)
	Widgets.stroke(track, Theme.SILVER, 1, 0.3)
	powerFill = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = track,
	})
	Widgets.corner(powerFill, 4)
	Widgets.gradient(powerFill, Color3.fromHex("#e7c56a"), Color3.fromHex("#a8742c"))

	buildMeter()
	GatherController.onRodPress = onRodPress

	player:GetAttributeChangedSignal("HeldItem"):Connect(function()
		if not holdingRod() and phase ~= "idle" then
			if phase == "charging" or phase == "casting" then
				setPhase("idle")
			end
		end
	end)
	player.CharacterAdded:Connect(function(character)
		powerGui.Adornee = character:WaitForChild("Head", 10)
		stopFight()
		setPhase("idle")
	end)
	if player.Character then
		powerGui.Adornee = player.Character:FindFirstChild("Head")
	end
	Players.PlayerRemoving:Connect(removeLine)

	RunService.RenderStepped:Connect(function(dt)
		updateLines()
		if phase == "charging" then
			local power = math.clamp((os.clock() - phaseAt) / Config.FISHING.CAST_WINDUP, 0, 1)
			powerFill.Size = UDim2.fromScale(power, 1)
		elseif
			(phase == "casting" and os.clock() - phaseAt > 2.5)
			or (phase == "landing" and fight == nil and os.clock() - phaseAt > 3)
		then
			-- The cast was refused (not water), or the answer never came.
			setPhase("idle")
		end
		stepFight(dt)
	end)
end

return FishingController
