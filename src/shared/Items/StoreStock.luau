--!strict
-- StoreStock: every price at the General Store.
--
--   SELLS  what the storekeeper sells, in the order his window lists it
--   BUYS   what he pays for one of each raw material (anything gathered,
--          caught or dropped, and the bars smelted from it)
--
-- He never sells anything he also buys, so nothing can be bought and sold
-- back for a profit. Tools, weapons and armour are made at the Smith
-- (Config.FORGING) and dropped in dungeons, never sold here.
--
-- The server (StoreService) charges and pays these; the window only shows
-- them.

local StoreStock = {}

export type Offer = { item: string, price: number }

local SELLS: { Offer } = {
	{ item = "BakedBread", price = 12 },
	{ item = "HealthPotion", price = 40 },
	{ item = "ElderberryTea", price = 15 },
	{ item = "ManaDraught", price = 40 },
}

local BUYS: { [string]: number } = {
	-- Farming (a player cuts about 80 stalks a minute, so crops stay low)
	Corn = 1,
	Wheat = 2,
	Apple = 4,
	-- Foraging
	Berries = 4,
	Blackberries = 5,
	WildPlum = 7,
	Elderberries = 10,
	Logs = 8,
	-- Mining. A bar pays a little more than what went into it.
	Coal = 8,
	CopperOre = 12,
	IronOre = 18,
	CopperBar = 40,
	IronBar = 58,
	-- Fishing
	Perch = 20,
	BrookTrout = 35,
	SilverPike = 60,
	MossbackCarp = 110,
	GhostfinEel = 300,
	-- Combat
	Ectoplasm = 30,
	Leather = 15,
	ShackleLink = 100,
}

local priceOf: { [string]: number } = {}
for _, offer in SELLS do
	assert(BUYS[offer.item] == nil, `StoreStock: {offer.item} is both bought and sold`)
	priceOf[offer.item] = offer.price
	table.freeze(offer)
end
table.freeze(SELLS)
table.freeze(BUYS)

StoreStock.SELLS = SELLS
StoreStock.BUYS = BUYS
StoreStock.MAX_BUY = 99 -- most of one item to buy in one go
StoreStock.REACH = 18 -- studs from the storekeeper you can trade from

-- What one costs here (nil if he doesn't sell it).
function StoreStock.costOf(itemId: string): number?
	return priceOf[itemId]
end

-- What he pays for one (nil if he doesn't want it).
function StoreStock.payFor(itemId: string): number?
	return BUYS[itemId]
end

return table.freeze(StoreStock)
