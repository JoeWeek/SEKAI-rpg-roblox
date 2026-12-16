--!strict
-- Fish from the lake (FishingService). Which one bites, and how hard it
-- fights, is in Config.FISHING.

local IconShapes = require(script.Parent.Parent.IconShapes)
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local rows: { ItemTypes.ItemRow } = {
	{
		id = "Perch",
		name = "Perch",
		kind = "Material",
		rarity = "Common",
		note = "A striped lake fish. Easy to hook, easy to land.",
		icon = IconShapes.fish(Color3.fromRGB(128, 134, 82), Color3.fromRGB(196, 112, 62)),
	},
	{
		id = "BrookTrout",
		name = "Brook Trout",
		kind = "Material",
		rarity = "Common",
		note = "Speckled and quick, it swims up from the mill stream.",
		icon = IconShapes.fish(Color3.fromRGB(104, 116, 98), Color3.fromRGB(186, 92, 78)),
	},
	{
		id = "SilverPike",
		name = "Silver Pike",
		kind = "Material",
		rarity = "Uncommon",
		note = "A long, toothy hunter that darts away when hooked.",
		icon = IconShapes.fish(Color3.fromRGB(164, 172, 170), Color3.fromRGB(112, 122, 92)),
	},
	{
		id = "MossbackCarp",
		name = "Mossback Carp",
		kind = "Material",
		rarity = "Rare",
		note = "Old, heavy and stubborn. Moss grows on its back.",
		icon = IconShapes.fish(Color3.fromRGB(104, 106, 58), Color3.fromRGB(146, 118, 62)),
	},
	{
		id = "GhostfinEel",
		name = "Ghostfin Eel",
		kind = "Material",
		rarity = "Epic",
		note = "A pale eel that only rises from the deep water now and then.",
		icon = IconShapes.fish(Color3.fromRGB(196, 204, 214), Color3.fromRGB(150, 182, 222)),
	},
}

return rows
