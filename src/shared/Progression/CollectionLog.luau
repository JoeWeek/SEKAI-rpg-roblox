--!strict
-- The collection log: every item worth collecting in the first region, in
-- pages (Profile -> Collections). An item is logged the first time a
-- character has it. From character level 5 (Config.UNLOCK_LEVELS) each new
-- one pays the LogEntry activity by rarity, and a full page pays LogPage;
-- what was found before then is paid when the log opens
-- (Server DiscoveryService).
--
-- Only list what players can really get, or a page can never be finished.

export type Page = {
	id: string,
	name: string,
	level: number, -- what its XP grows with
	items: { string }, -- item ids
}

local PAGES: { Page } = {
	{
		id = "Quarry",
		name = "Mine and Furnace",
		level = 2,
		items = { "Coal", "CopperOre", "IronOre", "CopperBar", "IronBar" },
	},
	{
		id = "Fields",
		name = "Farm and Orchard",
		level = 2,
		items = { "Corn", "Apple", "Wheat" },
	},
	{
		id = "Woods",
		name = "The Woods",
		level = 2,
		items = { "Logs", "Berries", "Blackberries", "Elderberries", "WildPlum" },
	},
	{
		id = "Lake",
		name = "The Lake",
		level = 3,
		items = { "Perch", "BrookTrout", "SilverPike", "MossbackCarp", "GhostfinEel" },
	},
	{
		id = "FirstBuild",
		name = "The First Warrior Build",
		level = 3,
		items = {
			"CopperSword",
			"LeatherCap",
			"LeatherTunic",
			"LeatherLeggings",
			"LeatherBoots",
		},
	},
	{
		id = "Forge",
		name = "The Forge",
		level = 3,
		items = {
			"CopperPickaxe",
			"CopperAxe",
			"CopperSickle",
			"CopperRing",
			"WoodenBuckler",
			"SteelLongsword",
			"IronHelm",
		},
	},
	{
		id = "Castle",
		name = "The Castle",
		level = 8,
		items = {
			"Ectoplasm",
			"Leather",
			"ShackleLink",
			"ShacklebreakerRing",
			"ChainmailHauberk",
			"KiteShield",
			"GoldTrimSword",
		},
	},
	{
		id = "GhostTrinkets",
		name = "Haunted Trinkets",
		level = 8,
		items = {
			"RestlessBand",
			"MournersRing",
			"WispRing",
			"WardensLocket",
			"HollowEye",
			"DriftersCharm",
		},
	},
}

local pageOf: { [string]: Page } = {}
local total = 0
for _, page in PAGES do
	for _, id in page.items do
		pageOf[id] = page
		total += 1
	end
	table.freeze(page.items)
	table.freeze(page)
end
table.freeze(PAGES)

local CollectionLog = {
	PAGES = PAGES,
	TOTAL = total,
}

-- The page `itemId` is on, or nil if it isn't in the log.
function CollectionLog.pageOf(itemId: string): Page?
	return pageOf[itemId]
end

-- How many of a page's items are in `found`.
function CollectionLog.count(page: Page, found: { [string]: boolean }): number
	local count = 0
	for _, id in page.items do
		if found[id] then
			count += 1
		end
	end
	return count
end

return CollectionLog
