--!strict
-- NoticeController: short messages from the server (the Notice remote),
-- such as "Your bag is full." or "Iron Rock needs Mining level 5.", shown
-- in a small framed plate near the top of the screen for a few seconds.
-- The same message again just restarts its timer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Theme", "Widgets" } do
	uiFolder:WaitForChild(name)
end
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)

local SHOW_TIME = 3
local player = Players.LocalPlayer

local NoticeController = {}

function NoticeController.start()
	local gui = Widgets.make("ScreenGui", {
		Name = "SekaiNotices",
		ResetOnSpawn = false,
		DisplayOrder = 12,
	})
	-- Scaled with the HUD (the plate inside pops on its own scale).
	local holder = Widgets.make("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(holder, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local plate = Widgets.make("CanvasGroup", {
		Name = "Notice",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = Theme.PANEL_TRANSPARENCY,
		GroupTransparency = 1,
		Visible = false,
		Parent = holder,
	})
	Widgets.gradient(plate, Theme.PANEL_TOP, Theme.PANEL_BOTTOM)
	Widgets.corner(plate, Theme.RADIUS)
	Widgets.stroke(plate, Theme.SILVER, 1, 0.55)
	Widgets.padding(plate, 22, 0)
	local text = Widgets.label(plate, "", 15, Theme.TITLE, Theme.FONT_TITLE)
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromScale(0, 1)
	gui.Parent = player:WaitForChild("PlayerGui")

	local token = 0
	Remotes.get("Notice").OnClientEvent:Connect(function(message: unknown)
		if typeof(message) ~= "string" then
			return
		end
		token += 1
		local mine = token
		text.Text = message
		plate.Visible = true
		TweenService:Create(plate, Theme.FAST, { GroupTransparency = 0 }):Play()
		Widgets.pop(plate)
		task.delay(SHOW_TIME, function()
			if token ~= mine then
				return
			end
			local fade = TweenService:Create(plate, Theme.SMOOTH, { GroupTransparency = 1 })
			fade.Completed:Connect(function()
				if token == mine then
					plate.Visible = false
				end
			end)
			fade:Play()
		end)
	end)
end

return NoticeController
