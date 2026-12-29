--!strict
-- What's on the screen during a scene: a black bar above and below, a boss's
-- name filling the middle when he shows himself, and a way to skip it.
--
--   local card = SceneCard.new()
--   card.name("Castellan Morvane", "Keeper of the ruined castle")
--   card.offerSkip(function() ... end)     asked once, however often it's pressed
--   card.votes(1, 3)                       1 of 3 want to skip
--   card.close(0.4)                        slides away and is gone

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Keybinds = require(script.Parent.Keybinds)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

export type SceneCard = {
	name: (name: string, kicker: string, seconds: number) -> (),
	offerSkip: (onSkip: () -> ()) -> (),
	votes: (count: number, needed: number) -> (),
	close: (seconds: number) -> (),
}

local ACTION_SKIP = "SekaiSceneSkip"
local BAR = 0.115 -- of the screen's height, each
local SLIDE = TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local SLAM = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local SceneCard = {}

function SceneCard.new(): SceneCard
	local gui = Widgets.make("ScreenGui", {
		Name = "SceneCard",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local bars: { Frame } = {}
	for _, y in { 0, 1 } do
		local bar = Widgets.make("Frame", {
			Name = if y == 0 then "Top" else "Bottom",
			AnchorPoint = Vector2.new(0, y),
			Position = UDim2.fromScale(0, y),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = Color3.new(),
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Parent = gui,
		})
		TweenService:Create(bar, SLIDE, { Size = UDim2.fromScale(1, BAR) }):Play()
		table.insert(bars, bar)
	end

	local note: TextLabel? = nil
	local closed = false

	local function name(text: string, kicker: string, seconds: number)
		local group = Widgets.make("CanvasGroup", {
			Name = "Name",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.72),
			Size = UDim2.fromOffset(1300, 190),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Parent = gui,
		})
		local fit = Widgets.autoScale(group, 900, 0.4)
		-- (Narrow screens, held upright.)
		local camera = Workspace.CurrentCamera
		if camera then
			fit.Scale = math.min(fit.Scale, camera.ViewportSize.X / 1300)
		end
		local function centred(value: string, size: number, color: Color3, font: Font): TextLabel
			local label = Widgets.label(group, value, size, color, font)
			label.TextXAlignment = Enum.TextXAlignment.Center
			label.Size = UDim2.new(1, 0, 0, size + 8)
			label.TextStrokeColor3 = Color3.fromRGB(4, 22, 18)
			label.TextStrokeTransparency = 0.35
			return label
		end
		local small = centred(kicker:upper(), 20, Theme.GHOSTLY, Theme.FONT_BOLD)
		small.Position = UDim2.fromOffset(0, 18)
		local big = centred(text:upper(), 92, Theme.TITLE, Theme.FONT_TITLE)
		big.Position = UDim2.fromOffset(0, 50)
		-- A line that runs out from the middle under it.
		local line = Widgets.make("Frame", {
			Name = "Line",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 160),
			Size = UDim2.fromOffset(0, 2),
			BackgroundColor3 = Theme.GHOSTLY,
			BorderSizePixel = 0,
			Parent = group,
		})
		Widgets.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = line,
		})
		-- It slams in big and settles, then keeps creeping closer.
		local grow = Widgets.make("UIScale", { Scale = 1.5, Parent = big })
		TweenService:Create(group, TweenInfo.new(0.14), { GroupTransparency = 0 }):Play()
		TweenService:Create(line, TweenInfo.new(0.7, Enum.EasingStyle.Quart), {
			Size = UDim2.fromOffset(900, 2),
		}):Play()
		local slam = TweenService:Create(grow, SLAM, { Scale = 1 })
		slam.Completed:Once(function()
			TweenService
				:Create(grow, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Scale = 1.05 })
				:Play()
		end)
		slam:Play()
		task.delay(seconds - 0.4, function()
			TweenService:Create(group, TweenInfo.new(0.4), { GroupTransparency = 1 }):Play()
			task.wait(0.45)
			group:Destroy()
		end)
	end

	local function offerSkip(onSkip: () -> ())
		local asked = false
		local button: TextButton = Widgets.make("TextButton", {
			Name = "Skip",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -28, 0.5, 0),
			Size = UDim2.fromOffset(0, 40),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Text = "",
			Parent = bars[2],
		})
		Widgets.list(
			button,
			Enum.FillDirection.Horizontal,
			8,
			Enum.HorizontalAlignment.Right,
			Enum.VerticalAlignment.Center
		)
		local cap = Widgets.keycap(button, "")
		cap.LayoutOrder = 1
		Keybinds.label(cap, "Interact")
		local label = Widgets.label(button, "Skip", 18, Theme.MUTED, Theme.FONT_BOLD)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 24)
		label.LayoutOrder = 2
		note = label

		local function ask()
			if asked or closed then
				return
			end
			asked = true
			label.TextColor3 = Theme.TITLE
			cap.Visible = false
			onSkip()
		end
		button.Activated:Connect(ask)
		ContextActionService:BindActionAtPriority(
			ACTION_SKIP,
			function(_, state: Enum.UserInputState)
				if state == Enum.UserInputState.Begin then
					ask()
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 60,
			Enum.KeyCode.ButtonB,
			table.unpack(Keybinds.inputs("Interact"))
		)
	end

	return {
		name = name,
		offerSkip = offerSkip,
		votes = function(count, needed)
			local label = note
			if label and needed > 1 then
				label.Text = `Skip  {count} / {needed}`
			end
		end,
		close = function(seconds)
			if closed then
				return
			end
			closed = true
			ContextActionService:UnbindAction(ACTION_SKIP)
			local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			for _, bar in bars do
				TweenService:Create(bar, info, { Size = UDim2.fromScale(1, 0) }):Play()
			end
			task.delay(seconds + 0.6, function()
				gui:Destroy()
			end)
		end,
	}
end

return SceneCard
