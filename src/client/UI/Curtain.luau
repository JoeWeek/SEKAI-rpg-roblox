--!strict
-- Curtain: the screen going black for a trip and coming back after it, with
-- the name of where you're going.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

local CLOSE = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local OPEN = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local TITLE = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local Curtain = {}

local gui: ScreenGui? = nil
local black: Frame
local title: TextLabel

local function build(): ScreenGui
	local existing = gui
	if existing then
		return existing
	end
	local screen = Widgets.make("ScreenGui", {
		Name = "Curtain",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 60,
		Enabled = false,
	}) :: ScreenGui
	black = Widgets.make("Frame", {
		Name = "Black",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true, -- nothing under it can be clicked
		Parent = screen,
	})
	title = Widgets.label(black, "", 40, Theme.TITLE, Theme.FONT_TITLE)
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.new(1, 0, 0, 60)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextTransparency = 1
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
	return screen
end

-- Goes black (`instant`: at once), then shows `name` if there is one.
function Curtain.close(name: string?, instant: boolean?)
	build().Enabled = true
	title.Text = name or ""
	if instant then
		black.BackgroundTransparency = 0
		title.TextTransparency = 0
		return
	end
	TweenService:Create(black, CLOSE, { BackgroundTransparency = 0 }):Play()
	task.delay(CLOSE.Time, function()
		TweenService:Create(title, TITLE, { TextTransparency = 0 }):Play()
	end)
end

function Curtain.open()
	local screen = build()
	if not screen.Enabled then
		return
	end
	local fade = TweenService:Create(black, OPEN, { BackgroundTransparency = 1 })
	TweenService:Create(title, OPEN, { TextTransparency = 1 }):Play()
	fade:Play()
	fade.Completed:Once(function(state)
		-- (Cancelled if it's closing again.)
		if state == Enum.PlaybackState.Completed then
			screen.Enabled = false
		end
	end)
end

-- The black screen with `name`, for Roblox to show while a teleport loads.
function Curtain.copy(name: string): ScreenGui
	local copy = build():Clone()
	copy.Enabled = true
	local frame = copy:FindFirstChild("Black") :: Frame
	frame.BackgroundTransparency = 0
	local label = frame:FindFirstChildOfClass("TextLabel") :: TextLabel
	label.Text = name
	label.TextTransparency = 0
	return copy
end

return Curtain
