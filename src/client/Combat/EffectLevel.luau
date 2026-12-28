--!strict
-- EffectLevel: how many particles to draw, from the "Effects" choice in
-- Menu -> Graphics. Bursts go through it: emitter:Emit(EffectLevel.count(60)).
-- (Emitters that run on their own are thinned out by GraphicsController.)

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Settings")
local Settings = require(script.Parent.Parent.UI.Settings)

local SHARE: { [string]: number } = { Low = 0.35, Medium = 0.65, High = 1 }

local EffectLevel = {}

-- The share of the full number of particles, 0..1.
function EffectLevel.share(): number
	return SHARE[Settings.get().effects] or 1
end

-- `full` particles at this level, never less than one: a single particle is
-- often the whole effect (a ring, a flash).
function EffectLevel.count(full: number): number
	return math.max(1, math.round(full * EffectLevel.share()))
end

return EffectLevel
