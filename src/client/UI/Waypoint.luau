--!strict
-- Waypoint: the marker that leads to the quest you're following. A ruby
-- diamond over the place with how far it is; when it's off the screen it
-- waits at the edge with an arrow. Gone once you're there, while a window is
-- open, and inside the dungeon.
--
--   Waypoint.start()
--   Waypoint.onScreen()   where on the screen it is, or nil while it's hidden
--                         or waiting at the edge

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local HudEvents = require(script.Parent.HudEvents)
local QuestState = require(script.Parent.QuestState)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

local ABOVE = Vector3.new(0, 7, 0) -- studs over the spot
local FLAT = Vector3.new(1, 0, 1)
-- How far from the screen's edges it stops: clear of the HUD.
local EDGE = { left = 90, right = 90, top = 110, bottom = 200 }
local ARROW_OUT = 24 -- pixels from the diamond to its arrow

local player = Players.LocalPlayer

local Waypoint = {}

local gui: ScreenGui
local marker: Frame
local distance: TextLabel
local arrow: Frame
local pointArrow: (number) -> ()
local target: Vector3? = nil
local arrived = 0
local shownAt: Vector2? = nil

local function refreshTarget()
	local quests = QuestState.data()
	local quest = QuestLogic.tracked(quests)
	if quest then
		target, arrived = QuestState.targetOf(QuestLogic.where(quests, quest))
	else
		target = nil
	end
end

local function onMap(position: Vector3): boolean
	local spot = Landmarks.toMap(position)
	return spot.X >= 0 and spot.X <= 1 and spot.Y >= 0 and spot.Y <= 1
end

local function update()
	shownAt = nil
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local at = target
	if
		at == nil
		or camera == nil
		or root == nil
		or not root:IsA("BasePart")
		or HudEvents.openWindow ~= nil
		or player:GetAttribute("DataLoaded") ~= true
		or not onMap(root.Position)
	then
		marker.Visible = false
		return
	end
	local offset = at - root.Position
	local flat = Vector2.new(offset.X, offset.Z).Magnitude
	if flat <= arrived and math.abs(offset.Y) < 40 then
		marker.Visible = false
		return
	end

	local size = camera.ViewportSize
	local scale = math.clamp(size.Y / Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE, 1)
	local low = Vector2.new(EDGE.left, EDGE.top) * scale
	local high = size - Vector2.new(EDGE.right, EDGE.bottom) * scale
	local middle = (low + high) / 2
	local seen = camera:WorldToViewportPoint(at + ABOVE)
	local spot = Vector2.new(seen.X, seen.Y)
	local inside = seen.Z > 0
		and spot.X >= low.X
		and spot.X <= high.X
		and spot.Y >= low.Y
		and spot.Y <= high.Y
	if not inside then
		-- Along the line from the middle to it, stopped at the edge. Behind
		-- the camera there's no such line: there it's which way to turn, with
		-- straight behind you at the bottom.
		local away = spot - middle
		if seen.Z <= 0 then
			local view = camera.CFrame
			local ahead = view.LookVector * FLAT
			away = Vector2.new(offset:Dot(view.RightVector), -offset:Dot(ahead.Unit))
		end
		if away.Magnitude < 1 then
			away = Vector2.new(0, 1)
		end
		local half = (high - low) / 2
		local reach = math.min(
			half.X / math.max(math.abs(away.X), 1e-3),
			half.Y / math.max(math.abs(away.Y), 1e-3)
		)
		spot = middle + away * reach
		local direction = away.Unit
		arrow.Position = UDim2.new(0.5, direction.X * ARROW_OUT, 0.5, direction.Y * ARROW_OUT)
		pointArrow(math.deg(math.atan2(direction.X, -direction.Y)))
	end
	shownAt = if inside then spot else nil
	arrow.Visible = not inside
	distance.Visible = inside
	distance.Text = `{math.floor(offset.Magnitude + 0.5)} m`
	marker.Position = UDim2.fromOffset(spot.X, spot.Y)
	marker.Visible = true
end

function Waypoint.onScreen(): Vector2?
	return shownAt
end

function Waypoint.start()
	if Places.isDungeon() then
		return
	end
	gui = Widgets.make("ScreenGui", {
		Name = "SekaiWaypoint",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 1,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	marker = Widgets.make("Frame", {
		Name = "Marker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(40, 40),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Widgets.autoScale(marker, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local gem = Widgets.diamond(marker, 17, Theme.ACCENT, Theme.TITLE)
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.fromScale(0.5, 0.5)
	distance = Widgets.label(marker, "", 14, Theme.TITLE, Theme.FONT_BOLD)
	distance.AnchorPoint = Vector2.new(0.5, 0)
	distance.Position = UDim2.new(0.5, 0, 1, -4)
	distance.Size = UDim2.fromOffset(90, 18)
	distance.TextXAlignment = Enum.TextXAlignment.Center
	distance.TextStrokeTransparency = 0.4
	arrow, pointArrow = Widgets.arrow(marker, 11, Theme.TITLE)
	gui.Parent = player:WaitForChild("PlayerGui")

	QuestState.changed:connect(refreshTarget)
	refreshTarget()
	RunService.RenderStepped:Connect(update)
end

return Waypoint
