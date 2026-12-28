--!strict
-- A party about to go into the dungeon, at the top of the screen while the
-- party window is closed: who's coming (faces in four slots), the dungeon's
-- name and level, and a line that runs out until you all go in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

export type GatherPanel = {
	-- `goAt`: server time when they go in.
	show: (userIds: { number }, goAt: number) -> (),
	hide: () -> (),
}

local WIDTH = 304
local HEIGHT = 128
local TOP = 62 -- below the top bar's buttons, as the boss bar
local SEAT = 52
local SLIDE = TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local make = Widgets.make

type Seat = { face: ImageLabel, edge: UIStroke, userId: number? }

local GatherPanel = {}

function GatherPanel.new(level: () -> number): GatherPanel
	local gui = make("ScreenGui", {
		Name = "GatherPanel",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local holder = make("CanvasGroup", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP),
		Size = UDim2.fromOffset(WIDTH + 8, HEIGHT + 8), -- room for the box's edge
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(holder, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local box, content = Widgets.panel(holder, "Box", false, false)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromOffset(WIDTH, HEIGHT)

	local title = Widgets.label(content, Keep.NAME, 20, Theme.TITLE, Theme.FONT_TITLE)
	title.Position = UDim2.fromOffset(16, 10)
	title.Size = UDim2.new(1, -90, 0, 24)
	local levelLabel = Widgets.label(content, `Lv {Keep.LEVEL}`, 16, Theme.MUTED, Theme.FONT_HEAVY)
	levelLabel.AnchorPoint = Vector2.new(1, 0)
	levelLabel.Position = UDim2.new(1, -16, 0, 12)
	levelLabel.Size = UDim2.fromOffset(60, 22)
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right

	local seats: { Seat } = {}
	local gap = (WIDTH - 32 - SEAT * Keep.SEATS) / (Keep.SEATS - 1)
	for index = 1, Keep.SEATS do
		local slot = make("Frame", {
			Name = `Seat{index}`,
			Position = UDim2.fromOffset(16 + (index - 1) * (SEAT + gap), 44),
			Size = UDim2.fromOffset(SEAT, SEAT),
			BackgroundColor3 = Theme.SLOT,
			Parent = content,
		})
		Widgets.corner(slot, Theme.SLOT_RADIUS)
		local edge = Widgets.stroke(slot, Theme.SILVER, 1, 0.7)
		local face = make("ImageLabel", {
			Name = "Face",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = slot,
		})
		Widgets.corner(face, Theme.SLOT_RADIUS)
		seats[index] = { face = face, edge = edge, userId = nil }
	end

	local track = make("Frame", {
		Name = "Time",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -32, 0, 6),
		BackgroundColor3 = Theme.TRACK,
		Parent = content,
	})
	Widgets.corner(track, 3)
	local fill = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.ACCENT,
		Parent = track,
	})
	Widgets.corner(fill, 3)

	local shown = false
	local goesAt, whole = 0, 1
	local running: RBXScriptConnection? = nil

	local function run()
		local left = goesAt - Workspace:GetServerTimeNow()
		fill.Size = UDim2.fromScale(math.clamp(left / whole, 0, 1), 1)
	end

	local panel = {}

	function panel.show(userIds: { number }, goAt: number)
		for index, seat in seats do
			local userId = userIds[index]
			if seat.userId ~= userId then
				seat.userId = userId
				seat.face.Visible = userId ~= nil
				seat.edge.Transparency = if userId then 0.1 else 0.7
				if userId then
					seat.face.Image = `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
					seat.face.Size = UDim2.fromScale(0.6, 0.6)
					TweenService:Create(seat.face, Theme.POP, { Size = UDim2.fromScale(1, 1) })
						:Play()
				end
			end
		end
		local left = goAt - Workspace:GetServerTimeNow()
		if not shown or goAt > goesAt + 0.05 then
			whole = math.max(left, 0.1)
		end
		goesAt = goAt
		levelLabel.TextColor3 = if level() < Keep.LEVEL then Theme.BAD else Theme.MUTED
		if shown then
			return
		end
		shown = true
		gui.Enabled = true
		holder.Position = UDim2.new(0.5, 0, 0, TOP - 22)
		TweenService:Create(holder, SLIDE, {
			Position = UDim2.new(0.5, 0, 0, TOP),
			GroupTransparency = 0,
		}):Play()
		running = RunService.PreRender:Connect(run)
	end

	function panel.hide()
		if not shown then
			return
		end
		shown = false
		if running then
			running:Disconnect()
			running = nil
		end
		local fade = TweenService:Create(holder, SLIDE, { GroupTransparency = 1 })
		fade:Play()
		fade.Completed:Once(function()
			if not shown then
				gui.Enabled = false
				for _, seat in seats do
					seat.userId = nil
				end
			end
		end)
	end

	return panel
end

return GatherPanel
