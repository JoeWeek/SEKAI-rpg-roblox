--!strict
-- ChestFx: the reward chest on this client. It comes up through the floor,
-- and when you open yours the lid is thrown back, gold light pours out, the
-- coins burst over the floor, and each item rises out with its name before
-- it all flies to you. Only draws: the server has already put everything
-- in your bag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)
local EffectLevel = require(script.Parent.EffectLevel)
local Fx = require(script.Parent.Fx)
local Moving = require(script.Parent.Moving)
local SlamFx = require(script.Parent.SlamFx)
local VfxPack = require(script.Parent.VfxPack)

-- Look -----------------------------------------------------------------------------
local GOLD = Color3.fromRGB(255, 196, 92)
local PALE_GOLD = Color3.fromRGB(255, 226, 170)
local DUST = Color3.fromRGB(116, 110, 112)
local COIN = Color3.fromRGB(226, 172, 70)
local RAY = "rbxasset://textures/particles/smoke_main.dds"

local LATCH_TIME = 0.42 -- it rattles before it gives
local LID_TIME = 0.6
local LID_OPEN = math.rad(108)
local FIRST_ITEM = 0.8 -- seconds after you open it
local NEXT_ITEM = 0.32
local RISE_TIME = 0.75 -- of an item, from the chest to where it hangs
local HANG_TIME = 2.3
local FLY_TIME = 0.5
local ITEM_SIZE = 3 -- studs, the longest side of an item that hangs there
local ITEM_HEIGHT = 6.2 -- over the floor
local ITEM_GAP = 4.6
local COINS_HEIGHT = 10.4
local COINS_MOST = 24
local COIN_WORTH = 400 -- coins each one stands for
local GRAVITY = -70

export type Loot = { coins: number, items: { { id: string, n: number } } }

-- One thing being animated. Returns false once it's done.
type Act = (now: number, dt: number) -> boolean

type Chest = {
	all: Moving.Moving,
	lid: Moving.Moving,
	glow: Attachment?,
}

local ChestFx = {}

local player = Players.LocalPlayer
local random = Random.new()
local acts: { Act } = {}
local running: RBXScriptConnection? = nil
local chests: { [Model]: Chest } = {}

local function play(act: Act)
	table.insert(acts, act)
	if running then
		return
	end
	running = RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for index = #acts, 1, -1 do
			if not acts[index](now, dt) then
				table.remove(acts, index)
			end
		end
		if #acts == 0 and running then
			running:Disconnect()
			running = nil
		end
	end)
end

-- Helpers ----------------------------------------------------------------------------

local function points(...: { number }): NumberSequence
	local keypoints = {}
	for _, point in { ... } do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Out quickly, a little past the end, and back.
local function backOut(t: number, more: number): number
	local x = math.clamp(t, 0, 1) - 1
	return 1 + x * x * ((more + 1) * x + more)
end

local function piece(name: string, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Metal
	part.Color = color
	part.Size = size
	return part
end

local function holderAt(at: CFrame, seconds: number): Part
	local holder = piece("ChestFx", Vector3.new(5, 0.2, 3), GOLD)
	holder.Transparency = 1
	holder.CFrame = at
	holder.Parent = Fx.folder()
	task.delay(seconds, function()
		holder:Destroy()
	end)
	return holder
end

local function motes(parent: Instance): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Texture = VfxPack.GLOW
	new.Color = ColorSequence.new(PALE_GOLD, GOLD)
	new.Brightness = 2
	new.LightEmission = 1
	new.LightInfluence = 0
	new.Size = points({ 0, 0 }, { 0.2, 0.32, 0.12 }, { 1, 0 })
	new.Transparency = points({ 0, 0.2 }, { 0.7, 0.4 }, { 1, 1 })
	new.Lifetime = NumberRange.new(1.2, 2.6)
	new.Speed = NumberRange.new(1, 3)
	new.SpreadAngle = Vector2.new(30, 30)
	new.Acceleration = Vector3.new(0, 0.8, 0)
	new.Parent = parent
	return new
end

local function heart(): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- A word over `at` that comes and goes: `seconds` in all.
local function nameTag(adornee: BasePart, text: string, color: Color3, up: number, seconds: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "LootName"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(260, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextSize = 20
	label.FontFace = Theme.FONT_BOLD
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.new()
	label.TextTransparency = 1
	label.TextStrokeTransparency = 1
	label.Parent = gui
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	local began = os.clock()
	play(function(now)
		local since = now - began
		if since > seconds or adornee.Parent == nil then
			gui:Destroy()
			return false
		end
		local seen = math.min(smooth(since / 0.25), smooth((seconds - since) / 0.25))
		label.TextTransparency = 1 - seen
		label.TextStrokeTransparency = 1 - seen * 0.6
		return true
	end)
end

-- The chest comes up -----------------------------------------------------------------

local function comeUp(chest: Chest, cameAt: number)
	local home = chest.all.home
	local dusted = 0
	local numbers = Keep.CHEST
	local function dust()
		for x = -1, 1, 2 do
			for z = -1, 1, 2 do
				SlamFx.kickDust((home * CFrame.new(x * 3.4, 0, z * 2.4)).Position, DUST, 7)
			end
		end
	end
	Fx.sound("RockBreak", home.Position, 1.2, 0.5)
	Fx.sound("GhostChain", home.Position, 1.2, 0.65)
	play(function(now)
		if chest.all.model.Parent == nil then
			return false
		end
		local since = Workspace:GetServerTimeNow() - cameAt
		local t = math.clamp(since / numbers.RISE, 0, 1)
		local up = 1 - (1 - t) ^ 3
		local shiver = (1 - t) * 0.09
		Moving.to(
			chest.all,
			home
				* CFrame.new(
					math.sin(now * 61) * shiver,
					-numbers.DEPTH * (1 - up),
					math.sin(now * 47) * shiver
				)
		)
		if dusted < 1 or (dusted < 2 and t > 0.35) then
			dusted += 1
			dust()
			Fx.shake(0.12)
		end
		if t < 1 then
			return true
		end
		dust()
		Fx.shake(0.22)
		Fx.sound("LandHeavy", home.Position, 1.4, 0.7)
		SlamFx.shockwave(home.Position, Vector3.yAxis, {
			from = 4,
			to = 17,
			width = { 1.8, 0.2 },
			height = { 0.9, 0.1 },
			seconds = 0.6,
			delay = 0,
			transparency = 0.72,
		})
		return false
	end)
end

-- Something worth walking over to.
local function shimmer(chest: Chest)
	local part = chest.all.model:FindFirstChild("Floor")
	if part == nil or not part:IsA("BasePart") or chest.glow then
		return
	end
	local glow = Instance.new("Attachment")
	glow.Name = "Shimmer"
	glow.Position = Vector3.new(0, 4.6, 0)
	glow.Parent = part
	local gleam = motes(glow)
	gleam.Rate = 7
	gleam.SpreadAngle = Vector2.new(70, 70)
	local light = Instance.new("PointLight")
	light.Color = PALE_GOLD
	light.Brightness = 0.5
	light.Range = 16
	light.Shadows = false
	light.Parent = glow
	chest.glow = glow
end

function ChestFx.add(model: Model)
	local lid = model:FindFirstChild("Lid")
	if lid == nil or not lid:IsA("Model") then
		return
	end
	-- (Both, before anything moves.)
	local chest: Chest = { all = Moving.of(model), lid = Moving.of(lid), glow = nil }
	chests[model] = chest
	shimmer(chest)
	local cameAt = model:GetAttribute(Keep.ATTRIBUTES.CAME_AT)
	if
		typeof(cameAt) == "number"
		and Workspace:GetServerTimeNow() - cameAt < Keep.CHEST.RISE + 1.5
	then
		comeUp(chest, cameAt)
	end
end

function ChestFx.remove(model: Model)
	chests[model] = nil
end

-- Opening it -------------------------------------------------------------------------

local function openLid(chest: Chest, began: number)
	local lid, home = chest.lid, chest.lid.home
	local given = false
	play(function(now)
		if chest.all.model.Parent == nil then
			return false
		end
		local since = now - began
		if since < LATCH_TIME then
			-- Something inside wants out.
			local kick = (since / LATCH_TIME) ^ 2
			Moving.to(
				lid,
				home
					* CFrame.Angles(
						-math.abs(math.sin(since * 38)) * 0.07 * kick,
						0,
						math.sin(since * 53) * 0.012 * kick
					)
			)
			return true
		end
		if not given then
			given = true
			Fx.sound("TreeCrack", home.Position, 0.9, 1.25)
			Fx.sound("SpinWhoosh", home.Position, 0.9, 0.8)
			Fx.shake(0.2)
		end
		local t = (since - LATCH_TIME) / LID_TIME
		Moving.to(lid, home * CFrame.Angles(-LID_OPEN * backOut(t, 1.9), 0, 0))
		return t < 1
	end)
end

-- Gold light out of the open chest: a flare, shafts fanning up, sparks.
local function pourLight(chest: Chest, began: number, seconds: number)
	local at = chest.all.home * CFrame.new(0, 3.5, 0)
	local holder = holderAt(at, seconds + 4)
	local light = Instance.new("PointLight")
	light.Color = PALE_GOLD
	light.Range = 26
	light.Brightness = 0
	light.Shadows = false
	light.Parent = holder

	local flare = Instance.new("ParticleEmitter")
	flare.Texture = VfxPack.GLOW
	flare.Color = ColorSequence.new(GOLD)
	flare.Brightness = 1.6
	flare.LightEmission = 1
	flare.LightInfluence = 0
	flare.Size = points({ 0, 3 }, { 0.25, 11 }, { 1, 13 })
	flare.Transparency = points({ 0, 0.55 }, { 0.3, 0.72 }, { 1, 1 })
	flare.Lifetime = NumberRange.new(0.9, 1.1)
	flare.Speed = NumberRange.new(0.5, 2)
	flare.Rotation = NumberRange.new(-180, 180)
	flare.Enabled = false
	flare.Parent = holder

	local sparks = motes(holder)
	sparks.Speed = NumberRange.new(12, 32)
	sparks.Drag = 2.2
	sparks.SpreadAngle = Vector2.new(38, 38)
	sparks.Acceleration = Vector3.new(0, -9, 0)
	sparks.Size = points({ 0, 0.5, 0.2 }, { 1, 0 })
	sparks.Enabled = false
	local drift = motes(holder)
	drift.Rate = 0
	drift.Speed = NumberRange.new(2, 6)

	local shafts: { Beam } = {}
	for index = -2, 2 do
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Position = Vector3.new(index * 0.8, -0.2, 0)
		to.Position = Vector3.new(index * 3.6, 13 - math.abs(index) * 1.6, index % 2 - 0.5)
		from.Parent = holder
		to.Parent = holder
		local shaft = Instance.new("Beam")
		shaft.Attachment0 = from
		shaft.Attachment1 = to
		shaft.Texture = RAY
		shaft.Color = ColorSequence.new(PALE_GOLD, GOLD)
		shaft.LightEmission = 1
		shaft.LightInfluence = 0
		shaft.FaceCamera = true
		shaft.Segments = 1
		shaft.Width0 = 1.1
		shaft.Width1 = 4.2
		shaft.Transparency = NumberSequence.new(1)
		shaft.Parent = holder
		table.insert(shafts, shaft)
	end

	local burst = false
	play(function(now)
		local since = now - began - LATCH_TIME
		if since < 0 then
			return true
		end
		if not burst then
			burst = true
			flare:Emit(3)
			sparks:Emit(EffectLevel.count(60))
			drift.Rate = 22 * EffectLevel.share()
			SlamFx.shockwave(chest.all.home.Position, Vector3.yAxis, {
				from = 5,
				to = 22,
				width = { 2, 0.3 },
				height = { 1, 0.1 },
				seconds = 0.7,
				delay = 0,
				transparency = 0.75,
			})
		end
		local shine = math.min(smooth(since / 0.3), smooth((seconds - since) / 1.2))
		light.Brightness = shine * (1.3 + 0.12 * math.sin(now * 9))
			+ 0.9 * (1 - smooth(since / 0.5))
		for index, shaft in shafts do
			local wave = 0.82 + 0.08 * math.sin(now * (1.3 + index * 0.23) + index * 2)
			shaft.Transparency = NumberSequence.new(1 - shine * (1 - wave) * 1.5, 1)
		end
		if since > seconds - 1 then
			drift.Rate = 0
		end
		if since < seconds then
			return true
		end
		light.Brightness = 0
		return false
	end)
end

-- Flies `moving` from where it is to you. `done` when it gets there.
local function flyToYou(at: () -> CFrame, set: (CFrame) -> (), done: () -> ())
	local from = at()
	local began = os.clock()
	local last = from.Position
	play(function(now)
		local t = (now - began) / FLY_TIME
		local goal = heart()
		if t >= 1 or goal == nil then
			done()
			return false
		end
		local eased = t * t
		last = from.Position:Lerp(goal, eased) + Vector3.new(0, math.sin(t * math.pi) * 2.2, 0)
		set(CFrame.new(last) * from.Rotation * CFrame.Angles(0, t * 7, 0))
		return true
	end)
end

local function burstCoins(chest: Chest, coins: number, began: number, flyAt: number)
	-- The heap goes with them.
	local heap: { BasePart } = {}
	for _, part in chest.all.parts do
		if part.Name == "Coin" then
			table.insert(heap, part)
		end
	end
	local floor = chest.all.home.Position.Y + 0.14
	local mouth = chest.all.home * CFrame.new(0, 3.6, 0)
	local count = math.clamp(math.floor(coins / COIN_WORTH), 6, COINS_MOST)
	for index = 1, count do
		local wait = LATCH_TIME + 0.12 + index / count * 0.45
		local coin = piece("Coin", Vector3.new(0.17, 1, 1), COIN)
		coin.Shape = Enum.PartType.Cylinder
		coin.Reflectance = 0.12
		coin.Transparency = 1
		coin.Parent = Fx.folder()
		local turn = random:NextNumber(0, math.pi * 2)
		local out = random:NextNumber(5, 13)
		local speed =
			Vector3.new(math.cos(turn) * out, random:NextNumber(20, 32), math.sin(turn) * out)
		local start = mouth.Position
			+ Vector3.new(random:NextNumber(-1.6, 1.6), 0, random:NextNumber(-0.8, 0.8))
		local spin = random:NextNumber(9, 16)
		-- When it comes down again.
		local drop = floor - start.Y
		local lands = (-speed.Y - math.sqrt(speed.Y ^ 2 + 2 * GRAVITY * drop)) / GRAVITY
		local rest = CFrame.new(start + Vector3.new(speed.X, 0, speed.Z) * lands)
			* CFrame.Angles(0, turn, math.rad(90))
		rest = rest - Vector3.new(0, rest.Position.Y - floor, 0)
		local leaves = flyAt + index / count * 0.4
		play(function(now)
			local since = now - began - wait
			if since < 0 then
				return true
			end
			coin.Transparency = 0
			if since < lands then
				coin.CFrame = CFrame.new(
					start + speed * since + Vector3.new(0, GRAVITY / 2 * since * since, 0)
				) * CFrame.Angles(spin * since, turn, spin * since * 0.6)
				return true
			end
			coin.CFrame = rest
			if now - began < leaves then
				return true
			end
			flyToYou(function()
				return coin.CFrame
			end, function(frame)
				coin.CFrame = frame
			end, function()
				coin:Destroy()
				Fx.sound("Coins", nil, 0.5)
			end)
			return false
		end)
	end
	task.delay(LATCH_TIME + 0.4, function()
		for _, part in heap do
			part.Transparency = 1
		end
	end)
	-- How many, over everything else that comes out.
	task.delay(LATCH_TIME + 0.35, function()
		local spot = holderAt(chest.all.home * CFrame.new(0, COINS_HEIGHT, 0), flyAt + 1)
		nameTag(spot, `{Widgets.commas(coins)} coins`, GOLD, 0, flyAt - LATCH_TIME)
	end)
end

local function raiseItem(
	chest: Chest,
	item: { id: string, n: number },
	hang: Vector3,
	began: number,
	leavesAt: number
)
	local def = ItemDefs.get(item.id)
	if def == nil then
		return
	end
	local color = Theme.RARITY_COLORS[def.rarity] or Theme.TEXT
	local model = ItemModels.build(def)
	if model == nil then
		model = Instance.new("Model")
		piece("Gem", Vector3.one * 1.2, color).Parent = model
	end
	local shown = model :: Model
	local _, size = shown:GetBoundingBox()
	shown:ScaleTo(shown:GetScale() * ITEM_SIZE / math.max(size.X, size.Y, size.Z, 0.1))
	for _, part in shown:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	shown.PrimaryPart = nil
	shown.WorldPivot = CFrame.new((shown:GetBoundingBox()).Position)
	shown.Parent = Fx.folder()
	local moving = Moving.of(shown)

	-- What it carries with it: its rarity's glow behind it, and a trail.
	local core = piece("Core", Vector3.one * 0.2, color)
	core.Transparency = 1
	core.Parent = shown
	local halo = Instance.new("ParticleEmitter")
	halo.Texture = VfxPack.GLOW
	halo.Color = ColorSequence.new(color)
	halo.Brightness = 1
	halo.LightEmission = 0.8
	halo.LightInfluence = 0
	halo.LockedToPart = true
	halo.ZOffset = -2
	halo.Size = NumberSequence.new(5.4)
	halo.Transparency = points({ 0, 1 }, { 0.3, 0.72 }, { 0.7, 0.72 }, { 1, 1 })
	halo.Lifetime = NumberRange.new(0.9)
	halo.Rate = 5
	halo.Speed = NumberRange.new(0)
	halo.Parent = core
	local ends = {}
	for index, y in { 0.5, -0.5 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.new(0, y, 0)
		attachment.Parent = core
		ends[index] = attachment
	end
	local trail = Instance.new("Trail")
	trail.Attachment0 = ends[1]
	trail.Attachment1 = ends[2]
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.55, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Lifetime = 0.35
	trail.FaceCamera = true
	trail.Parent = core

	local frame = CFrame.new(chest.all.home * Vector3.new(0, 3, 0))
	local function set(new: CFrame)
		frame = new
		Moving.to(moving, new)
		core.CFrame = CFrame.new(new.Position)
	end
	set(frame)
	local from = frame.Position
	local top = (from + hang) / 2 + Vector3.new(0, 6, 0)
	local named = false
	Fx.sound("ItemPull", from, 1.6, 0.8)
	play(function(now)
		if shown.Parent == nil then
			return false
		end
		local since = now - began
		if since >= leavesAt then
			flyToYou(
				function()
					return frame
				end,
				set,
				function()
					shown:Destroy()
					Fx.sound("ItemCollect", nil, 1)
				end
			)
			return false
		end
		local t = math.clamp(since / RISE_TIME, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		local at = from:Lerp(top, eased):Lerp(top:Lerp(hang, eased), eased)
		local bob = Vector3.new(0, math.sin(now * 2.2 + hang.X) * 0.18 * eased, 0)
		-- A quick twirl that slows to a turn.
		set(CFrame.new(at + bob) * CFrame.Angles(0, since * 1.1 + eased * 9, 0))
		if t > 0.75 and not named then
			named = true
			nameTag(
				core,
				if item.n > 1 then `{def.name} x{item.n}` else def.name,
				color,
				ITEM_SIZE * 0.5 + 0.9,
				leavesAt - since
			)
		end
		return true
	end)
end

-- Opens `model` for this player, with their `loot` coming out of it.
function ChestFx.open(model: Model, loot: Loot)
	local chest = chests[model]
	if chest == nil then
		return
	end
	if chest.glow then
		chest.glow:Destroy()
	end
	local home = chest.all.home
	local began = os.clock()
	local count = #loot.items
	local flyAt = FIRST_ITEM + NEXT_ITEM * math.max(count - 1, 0) + RISE_TIME + HANG_TIME
	Fx.sound("GhostChain", home.Position, 1.6, 1.25)
	openLid(chest, began)
	pourLight(chest, began, flyAt)
	burstCoins(chest, loot.coins, began, flyAt)
	task.delay(FIRST_ITEM - 0.15, Fx.sound, "UiReward", nil, 1.2, 0.9)

	-- They hang between you and the chest, side by side as you see them.
	local you = heart() or (home * Vector3.new(0, 0, 12))
	local towards = (you - home.Position) * Vector3.new(1, 0, 1)
	towards = if towards.Magnitude > 0.5 then towards.Unit else home.ZVector
	local across = Vector3.new(towards.Z, 0, -towards.X)
	for index, item in loot.items do
		task.delay(FIRST_ITEM + (index - 1) * NEXT_ITEM, function()
			local side = (index - (count + 1) / 2) * ITEM_GAP
			raiseItem(
				chest,
				item,
				home.Position + towards * 1.5 + across * side + Vector3.new(0, ITEM_HEIGHT, 0),
				os.clock(),
				flyAt + (index - 1) * 0.12 - (os.clock() - began)
			)
		end)
	end
end

return ChestFx
