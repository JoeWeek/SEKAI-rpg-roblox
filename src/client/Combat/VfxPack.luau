--!strict
-- Textures from Joseph's VFX packs (in the SEKAI place), shared by the
-- combat effects. Joseph's rule (Dec 16): use his packs wherever they fit.

local VfxPack = {}

-- Big/Tornado-01: flat swirls of wind, seen face on (rings round a line
-- when a particle lies across the way it flies).
VfxPack.WIND_RINGS = table.freeze({
	"rbxassetid://16669803246",
	"rbxassetid://16669782675",
	"rbxassetid://16669903446",
})
-- Big/Tornado-01: a soft haze of wind, for body round the rings.
VfxPack.WIND_HAZE = "rbxassetid://16669505937"
-- Anime/Wind-02: a gust rolling out flat.
VfxPack.WIND_GUST = "rbxassetid://12685367098"
-- "vfx pack" Line2: a long thin speed line.
VfxPack.SPEED_LINE = "rbxassetid://9986395843"

-- The flame of the summit's fire pillars: a 4x4 flipbook of a flame, a thin
-- tongue of fire, and a soft round glow. All white, so any colour works.
VfxPack.FLAME = "rbxassetid://11534281007"
VfxPack.FLAME_SPIKE = "rbxassetid://7451697448"
VfxPack.GLOW = "rbxassetid://4509687978"

return table.freeze(VfxPack)
