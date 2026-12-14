--!strict
-- The level tag that floats above every player's name. Below level 50 it's
-- plain white; from 50 the color changes every 10 levels, and the style
-- gets flashier as players climb:
--
--   50-100   Solid      one color
--   110-140  Gradient   two colors, still
--   150-180  Animated   two colors sliding across the text
--   190      Rainbow    every color sliding across
--   200      Celestial  gold and pastel sliding, with a star
--
-- The client draws the tags (see Client/Controllers/LevelTagController).

export type TagStyle = "Solid" | "Gradient" | "Animated" | "Rainbow" | "Celestial"

export type Tier = {
	from: number, -- first level with this tag
	name: string,
	style: TagStyle,
	colors: { Color3 }, -- one for Solid; two or more otherwise
}

local hex = Color3.fromHex

local RAINBOW = {
	hex("#ff5d5d"),
	hex("#ffb13d"),
	hex("#f5f05a"),
	hex("#5ee08a"),
	hex("#4cb8ff"),
	hex("#b06bff"),
	hex("#ff5d5d"),
}

-- Sorted by `from`.
local TIERS: { Tier } = {
	{ from = 1, name = "Plain", style = "Solid", colors = { hex("#f2f6f5") } },
	{ from = 50, name = "Moss", style = "Solid", colors = { hex("#5ee08a") } },
	{ from = 60, name = "Lagoon", style = "Solid", colors = { hex("#2fd4c4") } },
	{ from = 70, name = "Sky", style = "Solid", colors = { hex("#4cb8ff") } },
	{ from = 80, name = "Cobalt", style = "Solid", colors = { hex("#7d86ff") } },
	{ from = 90, name = "Amethyst", style = "Solid", colors = { hex("#b06bff") } },
	{ from = 100, name = "Gold", style = "Solid", colors = { hex("#ffcc33") } },
	{
		from = 110,
		name = "Sunset",
		style = "Gradient",
		colors = { hex("#ffa63d"), hex("#ff4f8b") },
	},
	{ from = 120, name = "Tide", style = "Gradient", colors = { hex("#3de0ff"), hex("#5a6bff") } },
	{
		from = 130,
		name = "Verdant",
		style = "Gradient",
		colors = { hex("#d4f53a"), hex("#1fbf75") },
	},
	{
		from = 140,
		name = "Rose quartz",
		style = "Gradient",
		colors = { hex("#ffb3d9"), hex("#b46bff") },
	},
	{
		from = 150,
		name = "Platinum",
		style = "Animated",
		colors = { hex("#ffffff"), hex("#8fa3b8") },
	},
	{ from = 160, name = "Ember", style = "Animated", colors = { hex("#ffd23d"), hex("#ff3b2f") } },
	{ from = 170, name = "Frost", style = "Animated", colors = { hex("#ffffff"), hex("#5fc8ff") } },
	{ from = 180, name = "Void", style = "Animated", colors = { hex("#d6a8ff"), hex("#6a2cff") } },
	{ from = 190, name = "Prism", style = "Rainbow", colors = RAINBOW },
	{
		from = 200,
		name = "Celestial",
		style = "Celestial",
		colors = { hex("#fff3b0"), hex("#ffcc33"), hex("#ff8fd8"), hex("#8fd8ff"), hex("#fff3b0") },
	},
}
for _, tier in TIERS do
	table.freeze(tier.colors)
	table.freeze(tier)
end
table.freeze(TIERS)

local LevelTags = {
	TIERS = TIERS,
}

-- The tag tier for `level`.
function LevelTags.forLevel(level: number): Tier
	local found = TIERS[1]
	for _, tier in TIERS do
		if level >= tier.from then
			found = tier
		end
	end
	return found
end

-- True if `level` is the first level of a new tag (50, 60, ..., 200).
function LevelTags.isNewTier(level: number): boolean
	return level > 1 and LevelTags.forLevel(level).from == level
end

return LevelTags
