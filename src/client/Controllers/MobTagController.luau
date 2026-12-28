--!strict
-- MobTagController: draws each mob's name and health bar above it, in the
-- HUD's style, in place of Roblox's own (which don't match the HUD, and are
-- hidden with Roblox's health bar). Display only: health comes from the
-- mob's Humanoid.
--
-- It follows everything tagged "Mob" except those whose Humanoid already
-- hides its name: the boss has his own bar at the top of the screen.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)

type Look = {
	width: number, -- pixels
	bar: number, -- the bar's thickness
	text: number,
	font: Font,
	range: number, -- studs from the camera
}

type Tag = {
	gui: BillboardGui,
	connections: { RBXScriptConnection },
}

local TAG = "Mob"
local GAP = 0.7 -- studs between the mob's top and its bar
local NAME_HEIGHT = 20
local FADE = TweenInfo.new(0.35)

local MOB: Look = {
	width = 92,
	bar = 9,
	text = 15,
	font = Theme.FONT_BOLD,
	range = 60,
}
local ELITE: Look = {
	width = 150,
	bar = 12,
	text = 18,
	font = Theme.FONT_TITLE,
	range = 90,
}

local MobTagController = {}

local tags: { [Model]: Tag } = {}

-- How far the mob's top is above its root.
local function topOf(model: Model, root: BasePart): number
	local hitbox = model:FindFirstChild("Hitbox")
	if hitbox and hitbox:IsA("BasePart") then
		return hitbox.Position.Y + hitbox.Size.Y / 2 - root.Position.Y
	end
	local frame, size = model:GetBoundingBox()
	return frame.Position.Y + size.Y / 2 - root.Position.Y
end

local function forget(model: Model)
	local tag = tags[model]
	if tag == nil then
		return
	end
	tags[model] = nil
	for _, connection in tag.connections do
		connection:Disconnect()
	end
	tag.gui:Destroy()
end

local function follow(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if
		tags[model]
		or humanoid == nil
		or root == nil
		or humanoid.Health <= 0
		or humanoid.DisplayDistanceType == Enum.HumanoidDisplayDistanceType.None
		or not model:IsDescendantOf(Workspace)
	then
		return
	end
	-- Hide Roblox's own (on this client only).
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	local look = if model:GetAttribute("MobCategory") == "EliteMob" then ELITE else MOB
	local gui = Widgets.make("BillboardGui", {
		Name = "MobTag",
		Adornee = root,
		Size = UDim2.fromOffset(math.max(look.width, 160), NAME_HEIGHT + look.bar + 4),
		StudsOffsetWorldSpace = Vector3.new(0, topOf(model, root) + GAP, 0),
		SizeOffset = Vector2.new(0, 0.5), -- grows upwards from there
		MaxDistance = look.range,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	})
	local group = Widgets.make("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = gui,
	})
	local name = Widgets.label(group, humanoid.DisplayName, look.text, Theme.TITLE, look.font)
	name.Size = UDim2.new(1, 0, 0, NAME_HEIGHT)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextStrokeTransparency = 0.35
	local holder = Widgets.make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, NAME_HEIGHT + 2),
		Size = UDim2.fromOffset(look.width, look.bar),
		BackgroundTransparency = 1,
		Parent = group,
	})
	local gauge = Widgets.gauge(holder, "Health", Theme.HEALTH, look.bar, { trail = true })

	local function show(instant: boolean?)
		gauge.set(humanoid.Health / math.max(1, humanoid.MaxHealth), nil, instant)
	end
	show(true)

	local tag: Tag = { gui = gui, connections = {} }
	tags[model] = tag
	table.insert(
		tag.connections,
		humanoid.HealthChanged:Connect(function(health)
			show()
			if health <= 0 then
				TweenService:Create(group, FADE, { GroupTransparency = 1 }):Play()
			end
		end)
	)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- A ghost that's still forming gets its name once it's there.
	local spawnedAt = model:GetAttribute(Ghosts.SPAWNED_AT)
	local wait = 0
	if typeof(spawnedAt) == "number" and model:GetAttribute("MobCategory") ~= nil then
		wait = spawnedAt + Ghosts.FORM_TIME - Workspace:GetServerTimeNow()
	end
	task.delay(math.clamp(wait, 0, Ghosts.FORM_TIME), function()
		if tags[model] == tag and humanoid.Health > 0 then
			gui.Enabled = true
			TweenService:Create(group, FADE, { GroupTransparency = 0 }):Play()
		end
	end)
end

function MobTagController.start()
	local function add(instance: Instance)
		if instance:IsA("Model") then
			follow(instance)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		if instance:IsA("Model") then
			forget(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end
end

return MobTagController
