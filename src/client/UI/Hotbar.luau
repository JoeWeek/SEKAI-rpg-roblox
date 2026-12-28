--!strict
-- The item hotbar, shared by the HUD (which shows only the filled slots)
-- and the Inventory (which shows all ten, so you can bind items to keys).
--
-- Slot 1 is always the primary weapon. Slots 2-10 (keys 2-9 and 0, unless
-- the player changed them in Menu -> Controls) hold consumables and tools you drag onto them in the Inventory. Bindings are
-- saved with your character (see UI/Items and InventoryService). A binding
-- stays when you run out of the item, so it comes back when you get more;
-- until then the HUD hides that slot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Items = require(script.Parent.Items)
local Keybinds = require(script.Parent.Keybinds)

-- What a hotbar slot shows.
export type Item = {
	id: string,
	name: string,
	rarity: ItemDefs.Rarity,
	kind: ItemDefs.ItemKind,
	count: number,
	note: string,
}

local Hotbar = {}

Hotbar.SLOTS = Bag.HOTBAR_SLOTS
-- Each slot's key (UI/Keybinds).
Hotbar.ACTIONS = table.freeze({
	"Hotbar1",
	"Hotbar2",
	"Hotbar3",
	"Hotbar4",
	"Hotbar5",
	"Hotbar6",
	"Hotbar7",
	"Hotbar8",
	"Hotbar9",
	"Hotbar10",
} :: { Keybinds.Action })

-- Fires when a binding, the items behind it or the tool in hand change.
Hotbar.changed = Signal.new() :: Signal.Signal<()>
Items.changed:connect(function()
	Hotbar.changed:fire()
end)

-- What `slot`'s key is called ("1").
function Hotbar.keyText(slot: number): string
	return Keybinds.textFor(Hotbar.ACTIONS[slot])
end

-- Every hotbar key, for ContextActionService:BindAction.
function Hotbar.inputs(): { Enum.KeyCode | Enum.UserInputType }
	return Keybinds.inputs(table.unpack(Hotbar.ACTIONS :: { any }))
end

-- The slot whose key this input is, if any.
function Hotbar.slotFor(input: InputObject): number?
	for slot, action: Keybinds.Action in Hotbar.ACTIONS do
		if Keybinds.matches(action, input) then
			return slot
		end
	end
	return nil
end

-- The id bound to `slot` (2-10), even if you have none left.
function Hotbar.boundId(slot: number): string?
	return Items.data().hotbar[Bag.key(slot)]
end

-- The item bound to `slot` (2-10), if you still have some.
function Hotbar.get(slot: number): Item?
	local id = Hotbar.boundId(slot)
	local def = if id then ItemDefs.get(id) else nil
	local count = if id then Items.count(id) else 0
	if def == nil or count <= 0 then
		return nil
	end
	return {
		id = def.id,
		name = def.name,
		rarity = def.rarity,
		kind = def.kind,
		count = count,
		note = def.note,
	}
end

-- The slot an item is bound to.
function Hotbar.slotOf(id: string): number?
	return Bag.hotbarSlotOf(Items.data(), id)
end

-- The slot of the tool in your hand, if it's on the hotbar.
function Hotbar.heldSlot(): number?
	local held = Items.held()
	return if held then Hotbar.slotOf(held) else nil
end

-- Binds an item to `slot` (2-10), or clears the slot when `id` is nil.
function Hotbar.bind(slot: number, id: string?)
	Items.bind(slot, id)
end

-- Swaps two slots (2-10).
function Hotbar.swap(a: number, b: number)
	Items.swapHotbar(a, b)
end

return Hotbar
