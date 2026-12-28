--!strict
-- Theme: the look every SEKAI screen shares (the HUD, the Inventory,
-- Profile and Menu windows). Colours, fonts and animation timings live
-- here so one change restyles everything.
--
-- The style: dark iron-and-leather boxes with a thin silver edge, silver
-- corner brackets, small diamond studs and squarish slots. Neutral colours
-- with one accent (ruby by default; no gold). Matches the mockup page
-- ("SEKAI menu mockup").

local Theme = {}

-- Accent: buttons that are on, the selected slot, the ultimate charge.
-- Swap for VIOLET or SAPPHIRE to try the other options from the mockup.
Theme.RUBY = Color3.fromHex("#b3263a")
Theme.VIOLET = Color3.fromHex("#7c4dcc")
Theme.SAPPHIRE = Color3.fromHex("#2f6fb5")
Theme.ACCENT = Theme.RUBY

Theme.PANEL_TOP = Color3.fromHex("#2a231d") -- boxes fade from this...
Theme.PANEL_BOTTOM = Color3.fromHex("#14110e") -- ...down to this
Theme.PANEL_TRANSPARENCY = 0.05
Theme.SLOT = Color3.fromHex("#221c17")
Theme.SLOT_HOVER = Color3.fromHex("#2e2620")
Theme.ROW = Color3.fromHex("#1d1814") -- list rows and stat tiles
Theme.ROW_EDGE = Color3.fromHex("#3e352d")
Theme.TRACK = Color3.fromHex("#0f0c0a") -- empty part of a bar
Theme.SILVER = Color3.fromHex("#c9bfae") -- edges, brackets, studs
Theme.TEXT = Color3.fromHex("#efe6d6")
Theme.TITLE = Color3.fromHex("#efe3c8")
Theme.MUTED = Color3.fromHex("#b8ad9c")
Theme.DIM = Color3.fromHex("#8f8476")
Theme.GOOD = Color3.fromHex("#4ade80")
Theme.BAD = Color3.fromHex("#f87171")
Theme.GHOSTLY = Color3.fromHex("#8ff0de") -- Ectoplasm's light, when it goes into gear

-- Bars: { top of the fill, bottom of the fill } (left and right on the
-- upright stamina line). Darker since Dec 21 (Joseph's HUD mockup).
Theme.HEALTH = { Color3.fromHex("#b23f4c"), Color3.fromHex("#5a0f1a") }
Theme.MANA = { Color3.fromHex("#3b74c0"), Color3.fromHex("#123267") }
Theme.STAMINA = { Color3.fromHex("#74a24c"), Color3.fromHex("#2d4a1b") }
Theme.XP = { Color3.fromHex("#c6beb0"), Color3.fromHex("#6b645a") }

Theme.SKILL_COLORS = {
	Combat = Color3.fromHex("#d9615a"),
	Farming = Color3.fromHex("#72b35c"),
	Mining = Color3.fromHex("#6aa8e8"),
	Foraging = Color3.fromHex("#c9944a"),
	Artisanry = Color3.fromHex("#a98be8"),
	Fishing = Color3.fromHex("#4fb0a8"),
} :: { [string]: Color3 }

Theme.STAT_COLORS = {
	Damage = Color3.fromHex("#e8a08f"), -- a lighter Combat red
	Strength = Theme.SKILL_COLORS.Combat,
	Health = Theme.SKILL_COLORS.Farming,
	Defense = Theme.SKILL_COLORS.Mining,
	Speed = Theme.SKILL_COLORS.Foraging,
	Mana = Color3.fromHex("#6f8ff0"),
	Intelligence = Theme.SKILL_COLORS.Artisanry,
	CritDamage = Theme.SKILL_COLORS.Fishing,
	CritChance = Color3.fromHex("#8fd4cd"), -- a lighter Fishing teal
} :: { [string]: Color3 }

Theme.RARITY_COLORS = {
	Common = Color3.fromHex("#c4beb5"),
	Uncommon = Color3.fromHex("#4ade80"),
	Rare = Color3.fromHex("#60a5fa"),
	Epic = Color3.fromHex("#c084fc"),
	Legendary = Color3.fromHex("#f59e0b"),
} :: { [string]: Color3 }

-- Fonts. Headings use a serif (the mockup's Cinzel isn't one of Roblox's
-- fonts; if you find it in Studio's font picker, put its family here).
local SERIF = Font.fromEnum(Enum.Font.Merriweather).Family
local SANS = Font.fromEnum(Enum.Font.BuilderSans).Family
Theme.FONT_TITLE = Font.new(SERIF, Enum.FontWeight.Bold)
Theme.FONT_BODY = Font.new(SANS, Enum.FontWeight.Medium)
Theme.FONT_BOLD = Font.new(SANS, Enum.FontWeight.Bold)
Theme.FONT_HEAVY = Font.new(SANS, Enum.FontWeight.ExtraBold)

Theme.RADIUS = 6 -- boxes
Theme.SLOT_RADIUS = 5

Theme.FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
Theme.SMOOTH = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
Theme.POP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

return Theme
