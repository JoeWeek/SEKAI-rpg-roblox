--!strict
-- The rules for moving items around a character's inventory: bag slots,
-- equipment slots and hotbar bindings (see Types.InventoryData).
--
-- Pure functions on the data, shared so the server (which has the final
-- say) and your own client (which shows a move straight away, before the
-- server answers) apply exactly the same rules. Every function changes the
-- data in place and returns whether anything changed. None of them check
-- things outside the data (skill requirements, class); InventoryService
-- does that before equipping.
--
-- Bag slots are numbered 1..Bag.SLOTS but saved under string keys ("1"),
-- because DataStores can't hold tables with gaps.
--
-- The bag is always packed: items sit in slots 1..n with no gaps, in
-- order (left to right, top to bottom on screen). Every change packs it
-- again (Bag.pack), so taking an item out closes the gap behind it.
--
-- Gear carries its enhancement level (`plus`, see Enhance). Moving a stack
-- keeps it; Bag.add only makes new things, at +0.

local Config = require(script.Parent.Parent.Config)
local Types = require(script.Parent.Parent.Types)
local Enhance = require(script.Parent.Enhance)
local ItemDefs = require(script.Parent.ItemDefs)

type Data = Types.InventoryData
type Stack = Types.ItemStack

local Bag = {}

Bag.SLOTS = Config.ITEMS.BAG_SLOTS
Bag.HOTBAR_SLOTS = Config.ITEMS.HOTBAR_SLOTS

function Bag.key(slot: number): string
	return tostring(slot)
end

function Bag.empty(): Data
	return { bag = {}, equipped = {}, hotbar = {} }
end

-- Most of `id` one bag slot holds (unknown items: 1).
function Bag.stackLimit(id: string): number
	local def = ItemDefs.get(id)
	return if def then def.stack else 1
end

function Bag.isBagSlot(value: unknown): boolean
	return typeof(value) == "number"
		and value == math.floor(value)
		and value >= 1
		and value <= Bag.SLOTS
end

function Bag.isEquipSlot(value: unknown): boolean
	return typeof(value) == "string" and table.find(ItemDefs.EQUIP_SLOTS, value :: any) ~= nil
end

-- Hotbar slots items can be bound to (slot 1 is always the weapon).
function Bag.isHotbarSlot(value: unknown): boolean
	return typeof(value) == "number"
		and value == math.floor(value)
		and value >= 2
		and value <= Bag.HOTBAR_SLOTS
end

function Bag.get(data: Data, slot: number): Stack?
	return data.bag[Bag.key(slot)]
end

local function copyStack(stack: Stack): Stack
	return { id = stack.id, n = stack.n, plus = stack.plus }
end

local function set(data: Data, slot: number, stack: Stack?)
	if stack then
		data.bag[Bag.key(slot)] = stack
	else
		data.bag[Bag.key(slot)] = nil
	end
end

function Bag.firstEmpty(data: Data): number?
	for slot = 1, Bag.SLOTS do
		if data.bag[Bag.key(slot)] == nil then
			return slot
		end
	end
	return nil
end

-- Closes the gaps: moves every item up to the first free slot before it,
-- keeping their order.
function Bag.pack(data: Data)
	local into = 1
	for slot = 1, Bag.SLOTS do
		local stack = data.bag[Bag.key(slot)]
		if stack then
			if slot ~= into then
				data.bag[Bag.key(into)] = stack
				data.bag[Bag.key(slot)] = nil
			end
			into += 1
		end
	end
end

-- How many bag slots hold something.
function Bag.used(data: Data): number
	local used = 0
	for slot = 1, Bag.SLOTS do
		if data.bag[Bag.key(slot)] then
			used += 1
		end
	end
	return used
end

-- How many of `id` the character has, in the bag and worn.
function Bag.count(data: Data, id: string): number
	local total = 0
	for _, stack in data.bag do
		if stack.id == id then
			total += stack.n
		end
	end
	for _, stack in data.equipped do
		if stack.id == id then
			total += stack.n
		end
	end
	return total
end

-- How many more of `id` fit in the bag.
function Bag.spaceFor(data: Data, id: string): number
	local limit = Bag.stackLimit(id)
	local space = 0
	for slot = 1, Bag.SLOTS do
		local stack = data.bag[Bag.key(slot)]
		if stack == nil then
			space += limit
		elseif stack.id == id then
			space += math.max(0, limit - stack.n)
		end
	end
	return space
end

-- Adds as many of `count` as fit, topping up stacks of the same item
-- first, then filling empty slots from the top. Returns how many it added.
function Bag.addPartial(data: Data, id: string, count: number): number
	local limit = Bag.stackLimit(id)
	local left = math.max(0, math.floor(count))
	if limit > 1 then
		for slot = 1, Bag.SLOTS do
			if left <= 0 then
				break
			end
			local stack = data.bag[Bag.key(slot)]
			if stack and stack.id == id and stack.n < limit then
				local moved = math.min(left, limit - stack.n)
				stack.n += moved
				left -= moved
			end
		end
	end
	for slot = 1, Bag.SLOTS do
		if left <= 0 then
			break
		end
		if data.bag[Bag.key(slot)] == nil then
			local moved = math.min(left, limit)
			set(data, slot, { id = id, n = moved })
			left -= moved
		end
	end
	Bag.pack(data)
	return math.max(0, math.floor(count)) - left
end

-- Adds all `count` of `id`, or nothing if they don't all fit.
function Bag.add(data: Data, id: string, count: number): boolean
	if count < 1 or Bag.spaceFor(data, id) < count then
		return false
	end
	Bag.addPartial(data, id, count)
	return true
end

-- Adds as much of `stack` as fits, keeping its enhancement level. Returns
-- how many it added.
function Bag.addStack(data: Data, stack: Stack): number
	if stack.plus == nil then
		return Bag.addPartial(data, stack.id, stack.n)
	end
	-- Enhanced gear never stacks: it needs a slot to itself.
	local free = Bag.firstEmpty(data)
	if free == nil then
		return 0
	end
	set(data, free, copyStack(stack))
	return stack.n
end

-- Takes `count` of `id`, or nothing if there aren't that many. Takes from
-- the bag first (from the last slot up, so the first stacks stay put),
-- then from what's worn. Enhanced gear goes last.
function Bag.remove(data: Data, id: string, count: number): boolean
	if count < 1 or Bag.count(data, id) < count then
		return false
	end
	local left = count
	for _, enhanced in { false, true } do
		for slot = Bag.SLOTS, 1, -1 do
			if left <= 0 then
				break
			end
			local stack = data.bag[Bag.key(slot)]
			if stack and stack.id == id and (stack.plus ~= nil) == enhanced then
				local taken = math.min(left, stack.n)
				stack.n -= taken
				left -= taken
				if stack.n <= 0 then
					set(data, slot, nil)
				end
			end
		end
	end
	if left > 0 then
		for slotName, stack in data.equipped do
			if left > 0 and stack.id == id then
				left -= stack.n
				data.equipped[slotName] = nil
			end
		end
	end
	Bag.pack(data)
	return true
end

-- Takes up to `count` (default all) from one bag slot and returns what it
-- took.
function Bag.takeFrom(data: Data, slot: number, count: number?): Stack?
	local stack = Bag.get(data, slot)
	if stack == nil then
		return nil
	end
	local taken = math.clamp(math.floor(count or stack.n), 1, stack.n)
	stack.n -= taken
	if stack.n <= 0 then
		set(data, slot, nil)
		Bag.pack(data)
	end
	return { id = stack.id, n = taken, plus = stack.plus }
end

-- Moves a bag slot onto another: into an empty slot, onto the same item
-- (stacking as many as fit), or swapping places with something else.
function Bag.move(data: Data, from: number, to: number): boolean
	if from == to then
		return false
	end
	local source = Bag.get(data, from)
	if source == nil then
		return false
	end
	local target = Bag.get(data, to)
	if target == nil then
		-- Onto an empty slot: the bag is packed, so that's the end.
		set(data, to, source)
		set(data, from, nil)
		Bag.pack(data)
		return true
	end
	local limit = Bag.stackLimit(source.id)
	if target.id == source.id and limit > 1 and target.n < limit then
		local moved = math.min(source.n, limit - target.n)
		target.n += moved
		source.n -= moved
		if source.n <= 0 then
			set(data, from, nil)
			Bag.pack(data)
		end
		return true
	end
	set(data, to, source)
	set(data, from, target)
	return true
end

-- The equipment slot an item goes in, or nil if it isn't gear.
function Bag.slotFor(id: string): ItemDefs.EquipSlot?
	local def = ItemDefs.get(id)
	return if def then def.slot else nil
end

-- Puts the item from bag slot `from` on, in its equipment slot. Whatever
-- was worn there goes back into slot `from`.
function Bag.equip(data: Data, from: number): boolean
	local stack = Bag.get(data, from)
	local slotName = if stack then Bag.slotFor(stack.id) else nil
	if stack == nil or slotName == nil or stack.n ~= 1 then
		return false
	end
	local worn = data.equipped[slotName]
	data.equipped[slotName] = stack
	set(data, from, worn)
	Bag.pack(data)
	return true
end

-- Takes off what's worn in `slotName`, into bag slot `to` if it's empty,
-- else the first empty slot. If `to` holds gear for the same slot, the two
-- swap (that item is put on). Fails if the bag is full.
function Bag.unequip(data: Data, slotName: string, to: number?): boolean
	local worn = data.equipped[slotName]
	if worn == nil then
		return false
	end
	if to then
		local there = Bag.get(data, to)
		if there == nil then
			set(data, to, worn)
			data.equipped[slotName] = nil
			Bag.pack(data)
			return true
		end
		if Bag.slotFor(there.id) == slotName then
			return Bag.equip(data, to)
		end
	end
	local free = Bag.firstEmpty(data)
	if free == nil then
		return false
	end
	set(data, free, worn)
	data.equipped[slotName] = nil
	Bag.pack(data)
	return true
end

-- Takes off and returns what's worn in `slotName` (to drop it).
function Bag.takeEquipped(data: Data, slotName: string): Stack?
	local worn = data.equipped[slotName]
	data.equipped[slotName] = nil
	return worn
end

-- The first piece of `id` at +`plus`: the worn one, or one in the bag. Two
-- of the same item at the same level are the same in every way, so it
-- doesn't matter which one it is.
function Bag.findGear(data: Data, id: string, plus: number, worn: boolean): Stack?
	if worn then
		local slotName = Bag.slotFor(id)
		local stack = if slotName then data.equipped[slotName] else nil
		return if stack and stack.id == id and (stack.plus or 0) == plus then stack else nil
	end
	for slot = 1, Bag.SLOTS do
		local stack = data.bag[Bag.key(slot)]
		if stack and stack.id == id and (stack.plus or 0) == plus then
			return stack
		end
	end
	return nil
end

-- The hotbar slot `id` is bound to.
function Bag.hotbarSlotOf(data: Data, id: string): number?
	for slot = 2, Bag.HOTBAR_SLOTS do
		if data.hotbar[Bag.key(slot)] == id then
			return slot
		end
	end
	return nil
end

-- Binds `id` to hotbar slot `slot` (2-10), or clears the slot when `id` is
-- nil. An item sits in one slot at most, so binding it again moves it.
function Bag.bind(data: Data, slot: number, id: string?): boolean
	if not Bag.isHotbarSlot(slot) then
		return false
	end
	local key = Bag.key(slot)
	if id == nil then
		if data.hotbar[key] == nil then
			return false
		end
		data.hotbar[key] = nil
		return true
	end
	if data.hotbar[key] == id then
		return false
	end
	local old = Bag.hotbarSlotOf(data, id)
	if old then
		data.hotbar[Bag.key(old)] = nil
	end
	data.hotbar[key] = id
	return true
end

-- Swaps two hotbar slots (2-10).
function Bag.swapHotbar(data: Data, a: number, b: number): boolean
	if a == b or not Bag.isHotbarSlot(a) or not Bag.isHotbarSlot(b) then
		return false
	end
	local keyA, keyB = Bag.key(a), Bag.key(b)
	if data.hotbar[keyA] == nil and data.hotbar[keyB] == nil then
		return false
	end
	data.hotbar[keyA], data.hotbar[keyB] = data.hotbar[keyB], data.hotbar[keyA]
	return true
end

-- The first free hotbar slot (2-10).
function Bag.freeHotbarSlot(data: Data): number?
	for slot = 2, Bag.HOTBAR_SLOTS do
		if data.hotbar[Bag.key(slot)] == nil then
			return slot
		end
	end
	return nil
end

-- What worn gear adds to each stat: flat points and % (added to stat%).
-- The weapon's damage isn't in here; it replaces the class's base Damage
-- (see StatMath).
function Bag.gearTotals(data: Data): ({ [string]: number }, { [string]: number })
	local flat: { [string]: number } = {}
	local percent: { [string]: number } = {}
	for _, stack in data.equipped do
		local def = ItemDefs.get(stack.id)
		if def then
			if def.stats then
				for stat, value in def.stats do
					flat[stat] = (flat[stat] or 0) + value
				end
			end
			if def.bonus then
				for stat, value in def.bonus do
					percent[stat] = (percent[stat] or 0) + value
				end
			end
		end
	end
	return flat, percent
end

-- A deep copy (the client keeps one to show moves before the server
-- answers).
function Bag.copy(data: Data): Data
	local copy = Bag.empty()
	for key, stack in data.bag do
		copy.bag[key] = copyStack(stack)
	end
	for key, stack in data.equipped do
		copy.equipped[key] = copyStack(stack)
	end
	for key, id in data.hotbar do
		copy.hotbar[key] = id
	end
	return copy
end

local function cleanStack(value: unknown): Stack?
	if typeof(value) ~= "table" then
		return nil
	end
	local raw = value :: { [any]: any }
	local id, n = raw.id, raw.n
	if typeof(id) ~= "string" or id == "" or typeof(n) ~= "number" or n ~= n or n == math.huge then
		return nil
	end
	local count = math.floor(n)
	if count < 1 then
		return nil
	end
	local plus = Enhance.clean(raw.plus)
	return { id = id, n = count, plus = if plus > 0 then plus else nil }
end

-- Checks and repairs inventory data from a save or the network: drops
-- anything malformed, keeps slots in range. Items missing from the catalog
-- are kept (an item renamed by mistake shouldn't vanish from saves).
function Bag.clean(value: unknown): Data
	local data = Bag.empty()
	if typeof(value) ~= "table" then
		return data
	end
	local raw = value :: { [any]: any }
	if typeof(raw.bag) == "table" then
		for slot = 1, Bag.SLOTS do
			set(data, slot, cleanStack(raw.bag[Bag.key(slot)]))
		end
		Bag.pack(data)
	end
	if typeof(raw.equipped) == "table" then
		for _, slotName in ItemDefs.EQUIP_SLOTS do
			local stack = cleanStack(raw.equipped[slotName])
			if stack then
				stack.n = 1
				data.equipped[slotName] = stack
			end
		end
	end
	if typeof(raw.hotbar) == "table" then
		for slot = 2, Bag.HOTBAR_SLOTS do
			local id = raw.hotbar[Bag.key(slot)]
			if typeof(id) == "string" and id ~= "" then
				data.hotbar[Bag.key(slot)] = id
			end
		end
	end
	return data
end

return Bag
