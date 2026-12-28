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

	-- (text) A short note to show at the top of the screen ("Your bag is
	-- full."). MenuController shows it.
	toast = Signal.new() :: Signal.Signal<string>,

	-- "Main menu" was pressed in the Menu window: MainMenuController leaves
	-- the world.
	toMainMenu = Signal.new() :: Signal.Signal<>,

	-- The window open right now ("Inventory", "Profile", "Menu"), or nil.
	-- While one is open, clicks don't swing the sword and the HUD hides.
	openWindow = nil :: string?,
	-- (window or nil) Fires when a window opens or the last one closes.
	windowChanged = Signal.new() :: Signal.Signal<string?>,

	-- Whether big news (UI/Banner) is on the screen right now. Your own name
	-- hides behind it, since they're in the same place.
	showingBanner = false,
	bannerChanged = Signal.new() :: Signal.Signal<>,
}

return HudEvents
