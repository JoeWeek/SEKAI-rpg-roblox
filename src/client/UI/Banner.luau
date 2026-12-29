--!strict
-- Banner: the big news in the middle of the screen, one at a time: a quest
-- taken or finished, a place found, a full page of the collection log.
--
--   Banner.show({ kicker = "Quest complete", title = "Copper and Coal",
--       detail = "+1,000 XP  ·  50 coins", color = Theme.ACCENT, sound = "Reward" })
--
-- It waits while a window is open or you're talking to someone, so nothing
-- is missed. Level-up banners (HudController) have their own place above.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Device = require(script.Parent.Device)
local HudEvents = require(script.Parent.HudEvents)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

export type News = {
	kicker: string, -- the small line on top
	title: string,
	detail: string?, -- what it paid
	color: Color3?, -- the studs beside the kicker
	sound: UiSounds.SoundName?,
}

local SHOW_TIME = 2.6
local FADE_IN = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_OUT = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local GAP = 0.15 -- between two banners
local MAX_WAITING = 6

local Banner = {}

-- How far down the screen it is. (Lower on a phone, clear of the toasts.)
Banner.HEIGHT = if Device.PHONE then 0.44 else 0.36

local gui: ScreenGui? = nil
local waiting: { News } = {}
local running = false

local function screen(): ScreenGui
	local existing = gui
	if existing then
		return existing
	end
	local made: ScreenGui = Widgets.make("ScreenGui", {
		Name = "SekaiBanner",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = made
	return made
end

local function centred(parent: Instance, text: string, size: number, color: Color3, font: Font)
	local label = Widgets.label(parent, text, size, color, font)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.6
	return label
end

local function present(news: News)
	local group = Widgets.make("CanvasGroup", {
		Name = "News",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, Banner.HEIGHT + 0.012),
		Size = UDim2.fromOffset(760, 124),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = screen(),
	})
	Widgets.autoScale(group, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)

	-- A soft dark band, so it reads over bright ground.
	local band = Widgets.make("Frame", {
		Name = "Band",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Parent = group,
	})
	Widgets.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.5),
			NumberSequenceKeypoint.new(0.7, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = band,
	})
	for _, y in { 0, 1 } do
		local line = Widgets.make("Frame", {
			Name = "Line",
			AnchorPoint = Vector2.new(0.5, y),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(0.8, 0, 0, 1),
			BackgroundColor3 = Theme.SILVER,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = group,
		})
		Widgets.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.25),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = line,
		})
	end

	local top = Widgets.make("Frame", {
		Name = "Kicker",
		Position = UDim2.fromOffset(0, if news.detail then 14 else 26),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = group,
	})
	Widgets.list(
		top,
		Enum.FillDirection.Horizontal,
		12,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	local color = news.color or Theme.ACCENT
	Widgets.diamond(top, 6, color).LayoutOrder = 1
	local kicker = centred(top, news.kicker:upper(), 14, Theme.MUTED, Theme.FONT_BOLD)
	kicker.AutomaticSize = Enum.AutomaticSize.X
	kicker.Size = UDim2.fromOffset(0, 18)
	kicker.LayoutOrder = 2
	Widgets.diamond(top, 6, color).LayoutOrder = 3

	local title = centred(group, news.title, 34, Theme.TITLE, Theme.FONT_TITLE)
	title.Position = UDim2.fromOffset(0, if news.detail then 36 else 48)
	title.Size = UDim2.new(1, 0, 0, 44)
	title.ZIndex = 2
	if news.detail then
		local detail = centred(group, news.detail, 17, Theme.TEXT, Theme.FONT_BOLD)
		detail.Position = UDim2.fromOffset(0, 86)
		detail.Size = UDim2.new(1, 0, 0, 22)
		detail.ZIndex = 2
	end

	if news.sound then
		UiSounds.play(news.sound)
	end
	TweenService:Create(group, FADE_IN, {
		GroupTransparency = 0,
		Position = UDim2.fromScale(0.5, Banner.HEIGHT),
	}):Play()
	task.wait(FADE_IN.Time + SHOW_TIME)
	TweenService:Create(group, FADE_OUT, { GroupTransparency = 1 }):Play()
	task.wait(FADE_OUT.Time)
	group:Destroy()
end

local function setShowing(showing: boolean)
	if HudEvents.showingBanner ~= showing then
		HudEvents.showingBanner = showing
		HudEvents.bannerChanged:fire()
	end
end

function Banner.show(news: News)
	if #waiting >= MAX_WAITING then
		table.remove(waiting, 1)
	end
	table.insert(waiting, news)
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #waiting > 0 do
			if HudEvents.openWindow ~= nil then
				setShowing(false)
				task.wait(0.3)
				continue
			end
			local nextUp = table.remove(waiting, 1)
			if nextUp then
				setShowing(true)
				present(nextUp)
				task.wait(GAP)
			end
		end
		setShowing(false)
		running = false
	end)
end

return Banner
