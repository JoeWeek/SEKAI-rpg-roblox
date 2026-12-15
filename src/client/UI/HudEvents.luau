--!strict
-- UI events that gameplay code fires and the HUD listens to, so combat and
-- movement don't need to know how the HUD is built.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)

local HudEvents = {
	-- (vital) Something was refused for lack of "Stamina" or "Mana": the
	-- HUD flashes that bar.
	notEnough = Signal.new() :: Signal.Signal<string>,
}

return HudEvents
