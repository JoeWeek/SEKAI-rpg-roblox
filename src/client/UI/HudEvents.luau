--!strict
-- UI events and state that gameplay code and the HUD share, so combat and
-- movement don't need to know how the HUD is built (and the other way
-- round).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)

local HudEvents = {
	-- (vital) Something was refused for lack of "Stamina" or "Mana": the
	-- HUD flashes that bar.
	notEnough = Signal.new() :: Signal.Signal<string>,

	-- (slot) A hotbar key (1-9, 0 = slot 10) or slot was pressed. Slot 1 is
	-- always the primary weapon: combat draws or sheathes it.
	hotbarUsed = Signal.new() :: Signal.Signal<number>,

	-- The window open right now ("Inventory", "Profile", "Menu"), or nil.
	-- While one is open, clicks don't swing the sword and the HUD hides.
	openWindow = nil :: string?,
	-- (window or nil) Fires when a window opens or the last one closes.
	windowChanged = Signal.new() :: Signal.Signal<string?>,
}

return HudEvents
