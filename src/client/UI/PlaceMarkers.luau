--!strict
-- PlaceMarkers: small coins that float over the places you've unlocked
-- (Shared/World/PlaceMarks), so you can find your way back to them. The name
-- and how far it is show when it's close by or when you look at it.
--
-- They shrink and fade with distance, and go away once you're there, while a
-- window is open, and with "Show place markers" off (Menu, Settings). Where
-- two would overlap, only the nearer one shows; the quest marker
-- (UI/Waypoint), the quest list (UI/QuestTracker) and the big news
-- (UI/Banner) come before all of them. Behind your own name only the coin
-- shows, without its words.
--
--   PlaceMarkers.start()

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local PlaceMarks = require(ReplicatedStorage.Shared.World.PlaceMarks)
local Banner = require(script.Parent.Banner)
local Device = require(script.Parent.Device)
local Discoveries = require(script.Parent.Discoveries)
local HudEvents = require(script.Parent.HudEvents)
local QuestTracker = require(script.Parent.QuestTracker)
local Settings = require(script.Parent.Settings)
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local Widgets = require(script.Parent.Widgets)

local COIN = 38 -- pixels across, close by
local ICON = 0.78 -- of the coin
local NAME_WIDTH = 150 -- pixels
-- Full size and strength up to the first distance, least from the second.
local SHRINK_FROM, SHRINK_TO = 120, 700
local LEAST_SIZE, LEAST_ALPHA = 0.74, 0.75
local NAMED_WITHIN = 200 -- studs: the name always shows
local LOOKED_AT = 110 -- pixels from the middle of the screen: so it does here
local ARRIVE = 12 -- studs over which one fades as you walk up to it
local FADE_SPEED = 7 -- per second
-- Kept clear, half of each in pixels: the quest marker, your own name
-- (LevelTagController), which is this far over you, and UI/Banner's text.
local QUEST_BOX = Vector2.new(26, 28)
local NAME_BOX = Vector2.new(38, 24)
local NAME_UP = Vector3.new(0, 4.2, 0)
local BANNER_BOX = Vector2.new(260, 64)

type Box = { x0: number, y0: number, x1: number, y1: number, coinsToo: boolean }
type Marker = {
	mark: PlaceMarks.Mark,
	frame: Frame,
	size: UIScale,
	setCoin: (alpha: number) -> (),
	setName: (alpha: number) -> (),
	distance: TextLabel,
	unlocked: boolean,
	alpha: number, -- what's drawn now
	nameAlpha: number,
	flat: number, -- studs away, without height
}

local player = Players.LocalPlayer

local PlaceMarkers = {}

local markers: { Marker } = {}
local boxes: { Box } = {} -- what's taken on the screen this frame

local function build(parent: Instance, mark: PlaceMarks.Mark): Marker
	local frame = Widgets.make("Frame", {
		Name = mark.id,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(COIN, COIN),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})
	Widgets.autoScale(frame, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local coin = Widgets.make("Frame", {
		Name = "Coin",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.PANEL_BOTTOM,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Parent = frame,
	})
	Widgets.corner(coin, COIN)
	Widgets.stroke(coin, Theme.SILVER, 1.5, 0.1)
	local size = Widgets.make("UIScale", { Parent = coin })
	local cell = PlaceMarks.ICON_SIZE
	local column = mark.icon % PlaceMarks.ICON_COLUMNS
	local row = mark.icon // PlaceMarks.ICON_COLUMNS
	Widgets.make("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(ICON, ICON),
		BackgroundTransparency = 1,
		Image = PlaceMarks.IMAGE,
		ImageColor3 = Theme.TITLE,
		ImageRectOffset = Vector2.new(column * cell, row * cell),
		ImageRectSize = Vector2.new(cell, cell),
		Parent = coin,
	})

	local words = Widgets.make("Frame", {
		Name = "Words",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 1),
		Size = UDim2.fromOffset(NAME_WIDTH, 34),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local function line(name: string, text: string, points: number, color: Color3, font: Font)
		local label = Widgets.label(words, text, points, color, font)
		label.Name = name
		label.Size = UDim2.new(1, 0, 0, 17)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextStrokeColor3 = Theme.PANEL_BOTTOM
		label.TextStrokeTransparency = 0.35
		return label
	end
	line("Title", mark.name, 14, Theme.TITLE, Theme.FONT_TITLE)
	local distance = line("Distance", "", 13, Theme.MUTED, Theme.FONT_BOLD)
	distance.Position = UDim2.fromOffset(0, 16)

	local setCoin, setName = Widgets.fader(coin), Widgets.fader(words)
	setCoin(0)
	setName(0)
	return {
		mark = mark,
		frame = frame,
		size = size,
		setCoin = setCoin,
		setName = setName,
		distance = distance,
		unlocked = false,
		alpha = 0,
		nameAlpha = 0,
		flat = 0,
	}
end

local function refreshUnlocked()
	local places, met = Discoveries.places(), Discoveries.met()
	local level = player:GetAttribute("CharLevel")
	for _, marker in markers do
		marker.unlocked = PlaceMarks.isUnlocked(
			marker.mark,
			places,
			met,
			if typeof(level) == "number" then level else 0
		)
	end
end

local function keep(x: number, y: number, halfX: number, halfY: number, coinsToo: boolean)
	table.insert(boxes, {
		x0 = x - halfX,
		y0 = y - halfY,
		x1 = x + halfX,
		y1 = y + halfY,
		coinsToo = coinsToo,
	})
end

-- Takes the piece of the screen `half` pixels each way from (x, y), for a
-- coin or its words, if nothing before it has any of that.
local function take(x: number, y: number, halfX: number, halfY: number, coin: boolean): boolean
	for _, box in boxes do
		if
			x - halfX < box.x1
			and x + halfX > box.x0
			and y - halfY < box.y1
			and y + halfY > box.y0
			and (box.coinsToo or not coin)
		then
			return false
		end
	end
	keep(x, y, halfX, halfY, true)
	return true
end

-- How strongly a marker should show at `flat` studs away (0 = not at all).
local function strength(marker: Marker, inVillage: boolean): number
	local mark = marker.mark
	if
		not marker.unlocked
		or marker.flat > mark.far
		or (mark.village == "Inside" and not inVillage)
		or (mark.village == "Outside" and inVillage)
	then
		return 0
	end
	return math.clamp((marker.flat - mark.near) / ARRIVE, 0, 1)
end

local function nearestFirst(a: Marker, b: Marker): boolean
	return a.flat < b.flat
end

local function draw(marker: Marker, alpha: number, nameAlpha: number)
	if marker.alpha ~= alpha then
		marker.alpha = alpha
		marker.setCoin(alpha)
	end
	-- The name never outlives its coin.
	nameAlpha = math.min(nameAlpha, alpha)
	if marker.nameAlpha ~= nameAlpha then
		marker.nameAlpha = nameAlpha
		marker.setName(nameAlpha)
	end
	marker.frame.Visible = alpha > 0
end

-- `now` a step closer to `goal`.
local function ease(now: number, goal: number, step: number): number
	return if goal > now then math.min(goal, now + step) else math.max(goal, now - step)
end

local function onMap(position: Vector3): boolean
	local spot = Landmarks.toMap(position)
	return spot.X >= 0 and spot.X <= 1 and spot.Y >= 0 and spot.Y <= 1
end

local function update(dt: number)
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if
		camera == nil
		or root == nil
		or not root:IsA("BasePart")
		or HudEvents.openWindow ~= nil
		or player:GetAttribute("DataLoaded") ~= true
		or not Settings.get().showPlaceMarkers
		or not onMap(root.Position)
	then
		for _, marker in markers do
			draw(marker, 0, 0)
		end
		return
	end

	local position = root.Position
	local inVillage = PlaceMarks.inVillage(position)
	local screen = camera.ViewportSize
	local hud = math.clamp(screen.Y / Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE, 1)
	local step = dt * FADE_SPEED
	table.clear(boxes)
	local quest = Waypoint.onScreen()
	if quest then
		keep(quest.X, quest.Y + 8 * hud, QUEST_BOX.X * hud, QUEST_BOX.Y * hud, true)
	end
	local corner, listSize = QuestTracker.area()
	if corner then
		local half = listSize / 2
		keep(corner.X + half.X, corner.Y + half.Y, half.X, half.Y, true)
	end
	if Device.PHONE then
		local strip = GuiService:GetGuiInset().Y / 2 -- the bars and the menu buttons
		keep(screen.X / 2, strip, screen.X / 2, strip, true)
	end
	if HudEvents.showingBanner then
		local y = screen.Y * Banner.HEIGHT
		keep(screen.X / 2, y, BANNER_BOX.X * hud, BANNER_BOX.Y * hud, true)
	else
		local name = camera:WorldToViewportPoint(position + NAME_UP)
		if name.Z > 0 then
			keep(name.X, name.Y, NAME_BOX.X * hud, NAME_BOX.Y * hud, false)
		end
	end

	for _, marker in markers do
		local at = marker.mark.at
		marker.flat = Vector2.new(at.X - position.X, at.Z - position.Z).Magnitude
	end
	table.sort(markers, nearestFirst)

	for _, marker in markers do
		local goal = strength(marker, inVillage)
		local seen = camera:WorldToViewportPoint(marker.mark.at)
		if
			seen.Z <= 0 -- behind you
			or math.abs(seen.X - screen.X / 2) > screen.X / 2 + COIN
			or math.abs(seen.Y - screen.Y / 2) > screen.Y / 2 + COIN
		then
			draw(marker, 0, 0)
			continue
		end
		local far = math.clamp((marker.flat - SHRINK_FROM) / (SHRINK_TO - SHRINK_FROM), 0, 1)
		local size = 1 + (LEAST_SIZE - 1) * far
		goal *= 1 + (LEAST_ALPHA - 1) * far
		local nameGoal = 0
		if goal > 0 then
			local half = (COIN / 2 * size + 3) * hud
			if take(seen.X, seen.Y, half, half, true) then
				local aside = Vector2.new(seen.X - screen.X / 2, seen.Y - screen.Y / 2).Magnitude
				if
					(marker.flat < NAMED_WITHIN or aside < LOOKED_AT * hud)
					and take(seen.X, seen.Y + (COIN / 2 + 19) * hud, 50 * hud, 15 * hud, false)
				then
					nameGoal = 1
				end
			else
				goal = 0
			end
		end
		draw(marker, ease(marker.alpha, goal, step), ease(marker.nameAlpha, nameGoal, step))
		if marker.alpha > 0 then
			marker.size.Scale = size
			marker.frame.Position = UDim2.fromOffset(seen.X, seen.Y)
			local studs = (marker.mark.at - position).Magnitude
			marker.distance.Text = `{math.floor(studs + 0.5)} m`
		end
	end
end

function PlaceMarkers.start()
	if Places.isDungeon() then
		return
	end
	local gui = Widgets.make("ScreenGui", {
		Name = "SekaiPlaceMarkers",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = -1, -- under the HUD
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	for _, mark in PlaceMarks.LIST do
		table.insert(markers, build(gui, mark))
	end
	gui.Parent = player:WaitForChild("PlayerGui")

	Discoveries.changed:connect(refreshUnlocked)
	player:GetAttributeChangedSignal("CharLevel"):Connect(refreshUnlocked)
	refreshUnlocked()
	RunService.RenderStepped:Connect(update)
end

return PlaceMarkers
