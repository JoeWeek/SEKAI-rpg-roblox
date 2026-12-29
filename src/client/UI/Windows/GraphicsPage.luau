--!strict
-- The Menu's Graphics page: three presets, what they set one by one, and
-- the picture itself (brightness, field of view, screen shake, FPS).
-- UI/Settings holds the choices; GraphicsController puts them on screen.

local PlayerSettings = require(game:GetService("ReplicatedStorage").Shared.PlayerSettings)
local Settings = require(script.Parent.Parent.Settings)
local Widgets = require(script.Parent.Parent.Widgets)
local SettingRows = require(script.Parent.SettingRows)

local LEVELS = { "Low", "Medium", "High" }

local GraphicsPage = {}

function GraphicsPage.build(page: GuiObject)
	Widgets.titleRule(page, "Quality", 1)
	-- Nothing is marked when the rows below don't match a preset.
	local mark = SettingRows.choices(page, 2, "Preset", LEVELS, function(id)
		Settings.usePreset(id :: PlayerSettings.Level)
	end)
	mark(Settings.preset())
	Settings.changed:connect(function()
		mark(Settings.preset())
	end)
	SettingRows.choice(page, 3, "Shadows", "shadows", { "Off", "Sun", "All" })
	SettingRows.choice(page, 4, "Effects", "effects", LEVELS)
	SettingRows.choice(page, 5, "Distant details", "details", LEVELS)
	SettingRows.toggle(page, 6, "Glow and sun rays", "glow")
	SettingRows.toggle(page, 7, "Moving leaves", "leaves")

	Widgets.titleRule(page, "Picture", 8)
	SettingRows.slider(page, 9, "Brightness", "brightness", function(value)
		return `{math.round(value * 200)}%`
	end)
	SettingRows.slider(page, 10, "Field of view", "fieldOfView", function()
		return `{math.round(Settings.fieldOfView())}°`
	end)
	SettingRows.slider(page, 11, "Screen shake", "cameraShake")
	SettingRows.toggle(page, 12, "Show FPS", "showFps")
end

return GraphicsPage
