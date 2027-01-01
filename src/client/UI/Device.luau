--!strict
-- Device: what the game is being played on. Phones get their own layout of
-- the HUD and the windows, and whoever plays by touch gets buttons on the
-- screen instead of keys.
--
--   Device.TOUCH      this is a phone or a tablet
--   Device.PHONE      a phone (by Roblox's own rule for its touch controls)
--   Device.byTouch()  played by touch right now: not while a gamepad or a
--                     keyboard is being used with it
--   Device.changed:connect(function() ... end)   fires when that changes
--
-- TOUCH and PHONE are settled when the game starts, because the screens are
-- built once. To see the phone layout in Studio, pick a phone in the device
-- simulator before you press Play.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Signal = require(ReplicatedStorage.Shared.Signal)

local PHONE_SCREEN = 500 -- a phone's shorter side is at most this
-- Seconds to wait for the screen's size at the start. Long, because without it
-- a tablet that's slow to start would count as a phone.
local SCREEN_WAIT = 30

local Device = {}

function Device.byTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- The size of the screen, clear of notches. (It's 1x1 until the first frame.)
function Device.screen(): Vector2
	local camera = Workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.one
end

Device.TOUCH = Device.byTouch()
if Device.TOUCH then
	local started = os.clock()
	while Device.screen().X <= 1 and os.clock() - started < SCREEN_WAIT do
		task.wait()
	end
end
Device.PHONE = Device.TOUCH and math.min(Device.screen().X, Device.screen().Y) <= PHONE_SCREEN

Device.changed = Signal.new() :: Signal.Signal<>
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	Device.changed:fire()
end)

return Device
