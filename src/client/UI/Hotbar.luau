--!strict
-- The item hotbar's bindings, shared by the HUD (which shows only the
-- filled slots) and the Inventory (which shows all ten, so you can bind
-- items to keys).
--
-- Slot 1 is always the primary weapon. Slots 2-10 (keys 2-9 and 0) hold
-- consumables you drag onto them in the Inventory.
--
-- There's no item system yet. Your bag holds test consumables from the
-- Studio chat command /items <count>, and bindings live on this client
-- only, so they reset when you rejoin. Once items are real, the server
-- will own the bag and save the bindings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)

export type Item = {
	id: string,
	name: string,
	rarity: string,
	kind: string,
	count: number?,
	note: string,
}

local player = Players.LocalPlayer

local Hotbar = {}

Hotbar.SLOTS = 10
Hotbar.KEY_LABELS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
Hotbar.KEY_CODES = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
	Enum.KeyCode.Zero,
}

-- Fires when a binding changes. (The bag changes with the DevItems
-- attribute; watch that too.)
Hotbar.changed = Signal.new() :: Signal.Signal<()>

-- What /items <count> puts in your bag (Studio testing only).
local TEST_ITEMS: { Item } = {
	{
		id = "HealthPotion",
		name = "Health Potion",
		rarity = "Common",
		kind = "Consumable",
		count = 12,
		note = "Restores a little health.",
	},
	{
		id = "BakedBread",
		name = "Baked Bread",
		rarity = "Common",
		kind = "Consumable",
		count = 5,
		note = "Fresh from the village oven.",
	},
	{
		id = "SpeedTonic",
		name = "Speed Tonic",
		rarity = "Uncommon",
		kind = "Consumable",
		count = 4,
		note = "Run faster for a short while.",
	},
	{
		id = "ManaDraught",
		name = "Mana Draught",
		rarity = "Uncommon",
		kind = "Consumable",
		count = 3,
		note = "Restores some mana.",
	},
	{
		id = "Moonleaf",
		name = "Moonleaf",
		rarity = "Rare",
		kind = "Consumable",
		count = 9,
		note = "A silver herb that soothes wounds.",
	},
	{
		id = "EmberBomb",
		name = "Ember Bomb",
		rarity = "Epic",
		kind = "Consumable",
		count = 2,
		note = "Bursts into flame where it lands.",
	},
	{
		id = "Torch",
		name = "Torch",
		rarity = "Common",
		kind = "Consumable",
		note = "Lights the way in dark places.",
	},
	{
		id = "Antidote",
		name = "Antidote",
		rarity = "Common",
		kind = "Consumable",
		count = 6,
		note = "Cures poison.",
	},
	{
		id = "DragonScale",
		name = "Dragon Scale",
		rarity = "Legendary",
		kind = "Consumable",
		count = 1,
		note = "Hardens your skin against fire.",
	},
}
Hotbar.MAX_TEST_ITEMS = #TEST_ITEMS

local bindings: { [number]: string } = {}

-- The items in your bag.
function Hotbar.bag(): { Item }
	local value = player:GetAttribute("DevItems")
	local count = if typeof(value) == "number"
		then math.clamp(math.floor(value), 0, #TEST_ITEMS)
		else 0
	local list = {}
	for index = 1, count do
		table.insert(list, TEST_ITEMS[index])
	end
	return list
end

local function inBag(id: string): Item?
	for _, item in Hotbar.bag() do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- The item bound to `slot` (2-10), if it's still in your bag.
function Hotbar.get(slot: number): Item?
	local id = bindings[slot]
	return if id then inBag(id) else nil
end

-- The slot an item is bound to.
function Hotbar.slotOf(id: string): number?
	for slot, bound in bindings do
		if bound == id then
			return slot
		end
	end
	return nil
end

-- Binds an item to `slot` (2-10), or clears the slot when `id` is nil.
-- An item sits in one slot at most, so binding it moves it.
function Hotbar.bind(slot: number, id: string?)
	if slot < 2 or slot > Hotbar.SLOTS then
		return
	end
	if id then
		local old = Hotbar.slotOf(id)
		if old then
			bindings[old] = nil
		end
	end
	if id then
		bindings[slot] = id
	else
		bindings[slot] = nil
	end
	Hotbar.changed:fire()
end

-- Swaps two slots (2-10).
function Hotbar.swap(a: number, b: number)
	if a < 2 or b < 2 or a > Hotbar.SLOTS or b > Hotbar.SLOTS or a == b then
		return
	end
	bindings[a], bindings[b] = bindings[b], bindings[a]
	Hotbar.changed:fire()
end

return Hotbar
