--!strict
-- BossController: shows a boss fight on this client. It finds the boss model
-- (tagged "Boss"), poses it, plays the effects the server announces
-- (BossEvent, see Shared/Combat/Castellan) and puts its health at the top of
-- the screen. What lasts (the ward, the burning floor, whether the fight is
-- on, his opening) is read from the model's attributes, so joining halfway
-- works too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CastellanFx = require(script.Parent.Parent.Combat.CastellanFx)
local CastellanIntro = require(script.Parent.Parent.Combat.CastellanIntro)
local CastellanPoses = require(script.Parent.Parent.Combat.CastellanPoses)
local CastellanRise = require(script.Parent.Parent.Combat.CastellanRise)
local Fx = require(script.Parent.Parent.Combat.Fx)
local Performer = require(script.Parent.Parent.Combat.Performer)
local BossBar = require(script.Parent.Parent.UI.BossBar)

type Boss = {
	model: Model,
	show: CastellanFx.Show,
	performer: Performer.Performer,
	pace: number, -- of the attack he's in
	poses: number, -- how many the server has named so far
	scene: CastellanIntro.Scene?, -- his opening, while it plays
	connections: { RBXScriptConnection },
}

local NAMES = Castellan.ATTRIBUTES
local BLOCKED_COLOR = Color3.fromRGB(170, 235, 220)
local BLOCKED_EVERY = 0.4 -- seconds between "IMMUNE" texts

-- You can't stand inside him: closer to his middle than this (studs, across
-- the ground) and you're eased out, unless he's in the air over you.
local BODY_RADIUS = 3.4
local EASE_OUT_SPEED = 26 -- studs a second
local OVERHEAD = 9 -- his middle this far above yours

local FLINCH_EVERY = 0.12 -- seconds
local SEES = 140 -- studs
local COMING_ROUND = 0.85 -- seconds before a stun ends that he shakes it off

local BossController = {}

local bosses: { [Model]: Boss } = {}
local bar: BossBar.BossBar
local lastBlocked = 0

-- A server time as this client's os.clock.
local function toClock(serverTime: number): number
	return os.clock() + (serverTime - Workspace:GetServerTimeNow())
end

-- The face of whoever's nearest him: who he looks at.
local function nearestFace(model: Model): Vector3?
	local root = model.PrimaryPart
	if root == nil then
		return nil
	end
	local nearest: Vector3? = nil
	local closest = SEES
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local head = if character then character:FindFirstChild("Head") else nil
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if head and head:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local distance = (head.Position - root.Position).Magnitude
			if distance < closest then
				nearest, closest = head.Position, distance
			end
		end
	end
	return nearest
end

local function centerOf(model: Model): Vector3
	local center = model:GetAttribute(NAMES.CENTER)
	return if typeof(center) == "Vector3" then center else Vector3.zero
end

local function endScene(boss: Boss)
	local scene = boss.scene
	if scene then
		boss.scene = nil
		scene.stop()
	end
end

-- How he waits for someone: under the floor until his opening, then on his
-- knees.
local function rest(boss: Boss)
	local motion = if boss.model:GetAttribute(NAMES.RISEN) == true
		then CastellanPoses.MOTIONS.Dormant
		else CastellanRise.BURIED
	boss.performer.play(motion, os.clock(), 1)
end

local function forget(model: Model)
	local boss = bosses[model]
	if boss == nil then
		return
	end
	bosses[model] = nil
	endScene(boss)
	for _, connection in boss.connections do
		connection:Disconnect()
	end
	boss.show.destroy()
	boss.performer.destroy()
	bar.hide()
end

local function follow(model: Model)
	if bosses[model] then
		return
	end
	local humanoid = model:WaitForChild("Humanoid", 10)
	if humanoid == nil or not humanoid:IsA("Humanoid") or not model:IsDescendantOf(Workspace) then
		return
	end
	local boss: Boss = {
		model = model,
		show = CastellanFx.new(model),
		performer = Performer.attach(model, CastellanPoses.SPEC),
		pace = 1,
		poses = 0,
		scene = nil,
		connections = {},
	}
	bosses[model] = boss
	boss.performer.watch(function()
		return if model:GetAttribute(NAMES.FIGHTING) == true then nearestFace(model) else nil
	end)

	local lastHealth = humanoid.Health
	local lastFlinch = 0
	local function updateHealth(instant: boolean?)
		bar.set(humanoid.Health, humanoid.MaxHealth, instant)
		-- A blow rocks him, a big one more.
		local lost = lastHealth - humanoid.Health
		lastHealth = humanoid.Health
		local now = os.clock()
		if instant or lost <= 0 or now - lastFlinch < FLINCH_EVERY then
			return
		end
		local from = nearestFace(model)
		if from then
			lastFlinch = now
			local share = lost / math.max(humanoid.MaxHealth, 1)
			boss.performer.flinch(from, math.clamp(0.25 + share * 14, 0.25, 0.9))
		end
	end
	local function fighting()
		if model:GetAttribute(NAMES.FIGHTING) == true then
			bar.show(humanoid.DisplayName, { Castellan.WARD_AT, Castellan.FIRE_AT })
			updateHealth(true)
		else
			bar.hide()
		end
	end
	local function ward()
		local up = model:GetAttribute(NAMES.WARDED) == true
		boss.show.ward(up)
		bar.setNote(if up then "BREAK THE ANCHORS" else nil)
	end
	local function fire()
		local since = model:GetAttribute(NAMES.FIRE)
		boss.show.fire(if typeof(since) == "number" then since else nil, centerOf(model))
	end
	local function opening()
		endScene(boss)
		local from = model:GetAttribute(NAMES.OPENING)
		if
			typeof(from) ~= "number"
			or Workspace:GetServerTimeNow() > from + Castellan.OPENING.LENGTH - 0.2
		then
			return
		end
		boss.performer.play(CastellanRise.MOTION, toClock(from), 1)
		boss.scene = CastellanIntro.play(model, boss.show, centerOf(model), from, function()
			Remotes.get("BossRequest"):FireServer("Skip")
		end)
	end
	boss.connections = {
		humanoid:GetPropertyChangedSignal("Health"):Connect(function()
			updateHealth()
		end),
		humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			updateHealth()
		end),
		model:GetAttributeChangedSignal(NAMES.FIGHTING):Connect(fighting),
		model:GetAttributeChangedSignal(NAMES.WARDED):Connect(ward),
		model:GetAttributeChangedSignal(NAMES.FIRE):Connect(fire),
		model:GetAttributeChangedSignal(NAMES.OPENING):Connect(opening),
		model:GetAttributeChangedSignal(NAMES.RISEN):Connect(function()
			if model:GetAttribute(NAMES.RISEN) ~= true and boss.scene == nil then
				rest(boss) -- starting over from his opening
			end
		end),
	}
	if model:GetAttribute(NAMES.FIGHTING) == true then
		fighting()
	else
		rest(boss)
		opening()
	end
	if model:GetAttribute(NAMES.WARDED) == true then
		ward()
	end
	if model:GetAttribute(NAMES.FIRE) ~= nil then
		fire()
	end
end

-- What the server says ------------------------------------------------------------

local function onBossEvent(kind: string, model: Model?, ...: any)
	local boss = if model then bosses[model] else nil
	if boss == nil then
		return -- too far away to have streamed in
	end
	local show, performer = boss.show, boss.performer
	local a, b, c = ...
	if kind == "Pose" then
		local motion = CastellanPoses.MOTIONS[a]
		if Castellan.animationOf(a) then
			performer.release() -- the server plays the real one
		elseif motion then
			performer.play(motion, toClock(b), c)
		end
		boss.pace = c
		boss.poses += 1
		if a == "Roar" then
			show.roar(b)
			endScene(boss)
			boss.scene = CastellanIntro.short(boss.model, centerOf(boss.model), b)
		end
	elseif kind == "Warn" then
		show.warn(a)
	elseif kind == "Hook" then
		show.hook(a, boss.pace)
	elseif kind == "Hooked" then
		show.hooked(a, b)
		performer.play(CastellanPoses.MOTIONS.Yank, os.clock(), 1)
	elseif kind == "Stuck" then
		show.stuck(a, b)
	elseif kind == "Freed" then
		show.freed(a)
	elseif kind == "Whirl" then
		show.whirl(a)
	elseif kind == "Knocked" then
		show.knocked(a, b)
	elseif kind == "Stunned" then
		show.stunned(a)
		local stun = boss.poses
		task.delay(a - Workspace:GetServerTimeNow() - COMING_ROUND, function()
			if bosses[boss.model] == boss and boss.poses == stun then
				performer.play(CastellanPoses.MOTIONS.Recover, os.clock(), 1)
			end
		end)
	elseif kind == "AnchorBroke" then
		show.anchorBroke(a)
	elseif kind == "Blocked" then
		local now = os.clock()
		if now - lastBlocked >= BLOCKED_EVERY then
			lastBlocked = now
			Fx.floatText(boss.model, "IMMUNE", BLOCKED_COLOR, false)
		end
	elseif kind == "Skips" then
		if boss.scene then
			boss.scene.votes(a, b)
		end
	elseif kind == "Clear" then
		show.clear()
		endScene(boss)
		rest(boss)
	elseif kind == "Died" then
		endScene(boss)
		show.died()
		performer.play(CastellanPoses.MOTIONS.Death, os.clock(), 1)
	end
end

-- Keeps your character out of his body, so he never fills the camera.
local function easeOut(dt: number)
	if next(bosses) == nil then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	for model in bosses do
		local body = model.PrimaryPart
		if body == nil or model:GetAttribute(NAMES.FIGHTING) ~= true then
			continue
		end
		local offset = root.Position - body.Position
		local across = Castellan.flat(offset)
		if across.Magnitude >= BODY_RADIUS or -offset.Y > OVERHEAD then
			continue
		end
		local away = if across.Magnitude > 0.05
			then across.Unit
			else Castellan.flat(body.CFrame.LookVector).Unit
		root.CFrame += away * math.min(BODY_RADIUS - across.Magnitude, EASE_OUT_SPEED * dt)
	end
end

function BossController.start()
	assert(Players.LocalPlayer, "client only")
	RunService.PreSimulation:Connect(easeOut)
	bar = BossBar.new()
	Remotes.get("BossEvent").OnClientEvent:Connect(onBossEvent)

	local function add(instance: Instance)
		if instance:IsA("Model") then
			task.spawn(follow, instance)
		end
	end
	CollectionService:GetInstanceAddedSignal(Castellan.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(Castellan.TAG):Connect(function(instance)
		if instance:IsA("Model") then
			forget(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(Castellan.TAG) do
		add(instance)
	end
end

return BossController
