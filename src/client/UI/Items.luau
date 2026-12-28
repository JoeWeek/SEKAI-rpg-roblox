--!strict
-- Items: your own inventory on this client (bag, worn gear, hotbar
-- bindings and the tool in your hand), and the moves you can ask for.
--
-- The server owns the real inventory (InventoryService) and sends the
-- whole of it after every change. Moves show here straight away, using the
-- same rules as the server (Shared/Items/Bag), and the server's copy
-- replaces ours when it arrives, so a move it refuses quietly undoes
-- itself.
--
--   Items.start()            connect to the server (from a controller's start)
--   Items.data()             the current inventory (read only)
--   Items.changed            fires after it changes
--   Items.notice             fires with a line to show ("Your bag is full.")
--   Items.enhanced           fires (id, plus) when gear reaches a new level
--   Items.move/equip/...     ask for a move (see below)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)

type Data = Types.InventoryData

local Items = {}

Items.changed = Signal.new() :: Signal.Signal<()>
Items.notice = Signal.new() :: Signal.Signal<string>
Items.enhanced = Signal.new() :: Signal.Signal<string, number>

local data: Data = Bag.empty()
local heldId: string? = nil
local request: RemoteEvent? = nil
local started = false
local sent = 0 -- requests sent so far (the server echoes the last it handled)

local function send(action: string, ...: any)
	local remote = request
	if remote == nil then
		return
	end
	sent += 1
	remote:FireServer(sent, action, ...)
end

-- Applies a move here first, then asks the server.
local function predict(changed: boolean, action: string, ...: any)
	if changed then
		Items.changed:fire()
	end
	send(action, ...)
end

local function onSync(snapshot: unknown)
	if typeof(snapshot) ~= "table" then
		return
	end
	local raw = snapshot :: { [string]: any }
	if typeof(raw.notice) == "string" then
		Items.notice:fire(raw.notice)
	end
	-- (Still waiting on newer requests: their answer will bring everything.)
	local isCurrent = typeof(raw.ack) ~= "number" or raw.ack >= sent
	if isCurrent then
		data = Bag.clean(raw)
		heldId = if typeof(raw.held) == "string" then raw.held else nil
	end
	local enhanced = raw.enhanced
	if typeof(enhanced) == "table" then
		Items.enhanced:fire(enhanced.id, enhanced.plus)
	end
	if isCurrent then
		Items.changed:fire()
	end
end

function Items.start()
	if started then
		return
	end
	started = true
	Remotes.get("InventorySync").OnClientEvent:Connect(onSync)
	request = Remotes.get("InventoryRequest")
	send("Sync")
end

function Items.data(): Data
	return data
end

-- The tool in your hand, if any.
function Items.held(): string?
	return heldId
end

function Items.count(id: string): number
	return Bag.count(data, id)
end

-- Bag slot to bag slot: move, stack or swap.
function Items.move(from: number, to: number)
	if from ~= to then
		predict(Bag.move(data, from, to), "Move", from, to)
	end
end

-- Puts on the gear in bag slot `from` (whatever was worn goes there).
function Items.equip(from: number)
	predict(Bag.equip(data, from), "Equip", from)
end

-- Takes off what's worn in `slotName`, into bag slot `to` if given.
function Items.unequip(slotName: string, to: number?)
	predict(Bag.unequip(data, slotName, to), "Unequip", slotName, to)
end

-- Drops `count` (default all) from bag slot `from` on the ground.
function Items.dropFromBag(from: number, count: number?)
	predict(Bag.takeFrom(data, from, count) ~= nil, "DropBag", from, count)
end

-- Drops what's worn in `slotName`.
function Items.dropEquipped(slotName: string)
	predict(Bag.takeEquipped(data, slotName) ~= nil, "DropEquipped", slotName)
end

-- Takes a piece of gear from +`plus` to the next level (`worn`: the one
-- you're wearing). Not shown early: Items.enhanced fires once it's done.
function Items.enhance(id: string, plus: number, worn: boolean)
	send("Enhance", id, plus, worn)
end

-- Binds `id` to hotbar slot `slot` (2-10), or clears it with nil.
function Items.bind(slot: number, id: string?)
	predict(Bag.bind(data, slot, id), "Bind", slot, id)
end

-- Binds `id` to the first free hotbar slot. Returns the slot, if any.
function Items.bindFirstFree(id: string): number?
	local slot = Bag.freeHotbarSlot(data)
	if slot then
		Items.bind(slot, id)
	end
	return slot
end

function Items.swapHotbar(a: number, b: number)
	predict(Bag.swapHotbar(data, a, b), "SwapHotbar", a, b)
end

-- Takes the tool on hotbar slot `slot` in hand, or puts it away if it's
-- already there. Returns false if that slot holds no tool you carry.
function Items.toggleHold(slot: number): boolean
	local id = data.hotbar[Bag.key(slot)]
	local def = if id then ItemDefs.get(id) else nil
	if def == nil or def.kind ~= "Tool" or Bag.count(data, def.id) <= 0 then
		return false
	end
	send("Hold", slot)
	return true
end

return Items
