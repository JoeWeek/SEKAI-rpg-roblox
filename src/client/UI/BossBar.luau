--!strict
-- The boss's name and health at the top of the screen, in the HUD's style:
-- a wide rounded bar with a silver mark where each new phase starts.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Device = require(script.Parent.Device)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

export type BossBar = {
	-- Slides in for a new boss. `marks`: health shares where phases start.
	show: (name: string, marks: { number }) -> (),
	hide: () -> (),
	set: (health: number, maxHealth: number, instant: boolean?) -> (),
	-- A word on the bar: "CAN'T BE HURT" while he's warded. Nil clears it.
	setNote: (note: string?) -> (),
}

local WIDTH = if Device.PHONE then 440 else 620
local HEIGHT = 20
local TOP = 62 -- below the top bar's buttons
local SLIDE = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
-- The fill while he can't be hurt.
local WARDED = ColorSequence.new(Color3.fromHex("#6fb9a8"), Color3.fromHex("#2a5c52"))

local BossBar = {}

function BossBar.new(): BossBar
	local gui = Widgets.make("ScreenGui", {
		Name = "BossBar",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local box = Widgets.make("CanvasGroup", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP),
		Size = UDim2.fromOffset(WIDTH + 12, 64),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(box, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)

	local title = Widgets.label(box, "", 24, Theme.TITLE, Theme.FONT_TITLE)
	title.Size = UDim2.new(1, 0, 0, 30)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextStrokeTransparency = 0.5

	local holder = Widgets.make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Parent = box,
	})
	local gauge = Widgets.gauge(holder, "Health", Theme.HEALTH, HEIGHT, {
		text = true,
		trail = true,
	})
	local gradient = gauge.fill:FindFirstChildWhichIsA("UIGradient", true)
	local healthColor = if gradient then gradient.Color else ColorSequence.new(Color3.new(1, 1, 1))
	local marks: { Frame } = {}
	local note: string? = nil
	local shown = false

	local function text(health: number, maxHealth: number): string
		return note or `{math.ceil(health)} / {math.ceil(maxHealth)}`
	end

	local lastHealth, lastMax = 1, 1
	local bar = {}

	function bar.show(name: string, at: { number })
		title.Text = name
		for _, mark in marks do
			mark:Destroy()
		end
		table.clear(marks)
		for _, share in at do
			table.insert(
				marks,
				Widgets.make("Frame", {
					Name = "PhaseMark",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(share, 0.5),
					Size = UDim2.new(0, 3, 1, 4),
					BackgroundColor3 = Theme.SILVER,
					BorderSizePixel = 0,
					ZIndex = 7,
					Parent = holder,
				})
			)
		end
		shown = true
		gui.Enabled = true
		box.Position = UDim2.new(0.5, 0, 0, TOP - 26)
		TweenService:Create(box, SLIDE, {
			Position = UDim2.new(0.5, 0, 0, TOP),
			GroupTransparency = 0,
		}):Play()
	end

	function bar.hide()
		if not shown then
			return
		end
		shown = false
		local fade = TweenService:Create(box, SLIDE, { GroupTransparency = 1 })
		fade:Play()
		fade.Completed:Once(function()
			if not shown then
				gui.Enabled = false
			end
		end)
	end

	function bar.set(health: number, maxHealth: number, instant: boolean?)
		lastHealth, lastMax = health, math.max(maxHealth, 1)
		gauge.set(health / lastMax, text(health, lastMax), instant)
	end

	function bar.setNote(new: string?)
		note = new
		if gradient then
			gradient.Color = if new then WARDED else healthColor
		end
		gauge.set(lastHealth / lastMax, text(lastHealth, lastMax))
	end

	return bar
end

return BossBar
