--!strict
-- BossController: shows a boss fight on this client. It finds the boss model
-- (tagged "Boss"), poses it, plays the effects the server announces
-- (BossEvent, see Shared/Combat/Castellan) and puts its health at the top of
-- the screen. What lasts (the ward, the burning floor, whether the fight is
-- on) is read from the model's attributes, so joining halfway works too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CastellanFx = require(script.Parent.Parent.Combat.CastellanFx)
local CastellanPoses = require(script.Parent.Parent.Combat.CastellanPoses)
local Fx = require(script.Parent.Parent.Combat.Fx)
local RigPoser = require(script.Parent.Parent.Combat.RigPoser)
local BossBar = require(script.Parent.Parent.UI.BossBar)

type Boss = {
	model: Model,
	show: CastellanFx.Show,
	poser: RigPoser.Poser,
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

local BossController = {}

local bosses: { [Model]: Boss } = {}
local bar: BossBar.BossBar
local lastBlocked = 0

-- A server time as this client's os.clock.
local function toClock(serverTime: number): number
	return os.clock() + (serverTime - Workspace:GetServerTimeNow())
end

local function forget(model: Model)
	local boss = bosses[model]
	if boss == nil then
		return
	end
	bosses[model] = nil
	for _, connection in boss.connections do
		connection:Disconnect()
	end
	boss.show.destroy()
	boss.poser.destroy()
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
		poser = RigPoser.attach(model, CastellanPoses.ambient),
		connections = {},
	}
	bosses[model] = boss

	local function updateHealth(instant: boolean?)
		bar.set(humanoid.Health, humanoid.MaxHealth, instant)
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
		local center = model:GetAttribute(NAMES.CENTER)
		boss.show.fire(
			if typeof(since) == "number" then since else nil,
			if typeof(center) == "Vector3" then center else Vector3.zero
		)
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
	}
	if model:GetAttribute(NAMES.FIGHTING) == true then
		fighting()
	else
		-- Kneeling until someone wakes him.
		boss.poser.play(CastellanPoses.MOTIONS.Dormant, os.clock(), 1)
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
	local show, poser = boss.show, boss.poser
	local a, b, c = ...
	if kind == "Pose" then
		local motion = CastellanPoses.MOTIONS[a]
		if Castellan.animationOf(a) then
			poser.release() -- the server plays the real one
		elseif motion then
			poser.play(motion, toClock(b), c)
		end
		if a == "Roar" then
			show.roar(b)
		end
	elseif kind == "Warn" then
		show.warn(a)
	elseif kind == "Hook" then
		show.hook(a)
	elseif kind == "Hooked" then
		show.hooked(a, b)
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
	elseif kind == "AnchorBroke" then
		show.anchorBroke(a)
	elseif kind == "Blocked" then
		local now = os.clock()
		if now - lastBlocked >= BLOCKED_EVERY then
			lastBlocked = now
			Fx.floatText(boss.model, "IMMUNE", BLOCKED_COLOR, false)
		end
	elseif kind == "Clear" then
		show.clear()
		poser.play(CastellanPoses.MOTIONS.Dormant, os.clock(), 1)
	elseif kind == "Died" then
		show.died()
		poser.play(CastellanPoses.MOTIONS.Death, os.clock(), 1)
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
