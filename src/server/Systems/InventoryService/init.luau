--!strict
-- InventoryService: each character's items. The bag (60 slots), the eight
-- equipment slots and the hotbar bindings live in the character's saved
-- data (Types.InventoryData); this service is the only thing that changes
-- them, and it has the final say on every move a client asks for.
--
-- For other systems (server only):
--   give(player, itemId, count?) -> boolean   all or nothing (false if it
--                                             doesn't fit). A new Tool also
--                                             goes on the hotbar: in place of
--                                             a lower-tier one of its kind,
--                                             else on the first free key.
--   take(player, itemId, count?) -> boolean   all or nothing; bag first,
--                                             then worn gear
--   count(player, itemId) -> number           in the bag plus worn
--   spaceFor(player, itemId) -> number        how many more fit
--   findTool(player, tool) -> ItemDef?        best tool of a kind ("Pickaxe")
--   addToHotbar(player, itemId) -> number?    first free hotbar slot (2-10)
--   getEquipped(player, slot) -> ItemDef?     what's worn in "Helmet", ...
--   getHeld(player) -> ItemDef?               the tool in hand, if any
--   hold(player, itemId?) -> boolean          put a tool in hand (nil puts
--                                             it away)
--   dropAt(player, itemId, count, at)         leave items on the ground for
--                                             a player (what a mob drops)
--   changed, equippedChanged, heldChanged     Signal<Player>
--   given                                     Signal<Player, itemId, count>
--   enhanced                                  Signal<Player, itemId, plus>
--
-- Clients ask through the InventoryRequest remote: (seq, action, ...).
--   "Sync"                          send me my inventory
--   "Move", from, to                bag slot to bag slot (stack or swap)
--   "Equip", from                   put on the gear in a bag slot
--   "Unequip", slot, to?            take off, into bag slot `to` if free
--   "DropBag", from, count?         drop (some of) a bag slot
--   "DropEquipped", slot            drop what's worn there
--   "Bind", hotbarSlot, itemId?     bind (or clear) a hotbar key 2-10
--   "SwapHotbar", a, b              swap two hotbar keys
--   "Hold", hotbarSlot              take the tool on that key in hand, or
--                                   put it away if it's already in hand
--   "Enhance", itemId, plus, worn   take a piece of gear from +plus to the
--                                   next level, for its Enhance.cost. By
--                                   item and level, not slot: the bag can
--                                   shift before the server hears of it, and
--                                   pressing twice can't pay twice
-- After any request the owner gets the whole inventory back through
-- InventorySync: { bag, equipped, hotbar, held, ack = last seq handled,
-- notice = a line to show if something didn't work, enhanced = { id, plus }
-- if a piece of gear just reached that level }. The client shows its own
-- moves straight away and takes the server's word when that arrives.
--
-- Player attribute "HeldItem": id of the tool in hand (nil = none).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Enhance = require(ReplicatedStorage.Shared.Items.Enhance)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local CoinService = require(script.Parent.CoinService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillsService = require(script.Parent.SkillsService)
local HeldTool = require(script.HeldTool)
local WorldDrops = require(script.WorldDrops)

type ItemDef = ItemDefs.ItemDef
type CharacterData = Types.CharacterData

-- What a request handler did.
type Outcome = {
	changed: boolean,
	equipped: boolean?, -- worn gear changed
	notice: string?,
}

local InventoryService = {}

-- (player) Fires after anything in a player's inventory changes.
InventoryService.changed = Signal.new() :: Signal.Signal<Player>
-- (player) Fires after a player's worn gear changes.
InventoryService.equippedChanged = Signal.new() :: Signal.Signal<Player>
-- (player) Fires when the tool in a player's hand changes.
InventoryService.heldChanged = Signal.new() :: Signal.Signal<Player>

-- (player, itemId, count) Fires when give() puts something in a bag:
-- gathered, caught, made, bought or rewarded. Not for picking up something
-- from the ground, so dropping it again and again can't fill a quest.
InventoryService.given = Signal.new() :: Signal.Signal<Player, string, number>

-- (player, itemId, plus) Fires when a player enhances a piece of gear.
InventoryService.enhanced = Signal.new() :: Signal.Signal<Player, string, number>

local syncRemote: RemoteEvent
local acks: { [Player]: number } = {}
local syncQueued: { [Player]: boolean } = {}
local notices: { [Player]: string } = {}
local justEnhanced: { [Player]: { id: string, plus: number } } = {}
local held: { [Player]: string } = {}

local function dataFor(player: Player): CharacterData?
	if not PlayerDataService.isLoaded(player) then
		return nil
	end
	return PlayerDataService.getActiveCharacter(player)
end

local function queueSync(player: Player)
	if syncQueued[player] then
		return
	end
	syncQueued[player] = true
	task.defer(function()
		syncQueued[player] = nil
		local data = dataFor(player)
		if data == nil or player.Parent ~= Players then
			return
		end
		local notice = notices[player]
		notices[player] = nil
		local enhanced = justEnhanced[player]
		justEnhanced[player] = nil
		syncRemote:FireClient(player, {
			bag = data.bag,
			equipped = data.equipped,
			hotbar = data.hotbar,
			held = held[player],
			ack = acks[player] or 0,
			notice = notice,
			enhanced = enhanced,
		})
	end)
end

local function notify(player: Player, text: string)
	notices[player] = text
	queueSync(player)
end

-- Puts the tool away if it's no longer in the bag.
local function checkHeld(player: Player, data: CharacterData)
	local id = held[player]
	if id and Bag.count(data, id) <= 0 then
		InventoryService.hold(player, nil)
	end
end

local function afterChange(player: Player, data: CharacterData, equipped: boolean?)
	checkHeld(player, data)
	queueSync(player)
	InventoryService.changed:fire(player)
	if equipped then
		InventoryService.equippedChanged:fire(player)
	end
end

-- Why `player` can't put `def` on (nil if they can).
local function equipProblem(player: Player, data: CharacterData, def: ItemDef): string?
	if def.slot == nil then
		return "That can't be worn."
	end
	if def.class and def.class ~= data.class then
		return `Only a {def.class} can use that.`
	end
	local need = def.requires
	if need and SkillsService.getLevel(player, need.skill) < need.level then
		return `Needs {need.skill} level {need.level}.`
	end
	return nil
end

local function aliveCharacter(player: Player): Model?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character
end

-- The hotbar slot holding a lower-tier tool of the same kind as `def`.
local function lesserToolSlot(data: CharacterData, def: ItemDef): number?
	for slot = 2, Bag.HOTBAR_SLOTS do
		local id = data.hotbar[Bag.key(slot)]
		local other = if id then ItemDefs.get(id) else nil
		if other and other.tool ~= nil and other.tool == def.tool and other.tier < def.tier then
			return slot
		end
	end
	return nil
end

-- Public API -----------------------------------------------------------------

function InventoryService.addToHotbar(player: Player, itemId: string): number?
	local data = dataFor(player)
	local def = ItemDefs.get(itemId)
	if data == nil or def == nil or not ItemDefs.canHotbar(def) then
		return nil
	end
	local existing = Bag.hotbarSlotOf(data, itemId)
	if existing then
		return existing
	end
	local slot = Bag.freeHotbarSlot(data)
	if slot and Bag.bind(data, slot, itemId) then
		afterChange(player, data)
		return slot
	end
	return nil
end

function InventoryService.give(player: Player, itemId: string, count: number?): boolean
	local data = dataFor(player)
	local def = ItemDefs.get(itemId)
	local amount = math.floor(count or 1)
	if data == nil or def == nil or amount < 1 then
		return false
	end
	local hadIt = Bag.count(data, itemId) > 0
	if not Bag.add(data, itemId, amount) then
		return false
	end
	if def.kind == "Tool" and not hadIt and Bag.hotbarSlotOf(data, itemId) == nil then
		local slot = lesserToolSlot(data, def) or Bag.freeHotbarSlot(data)
		if slot then
			Bag.bind(data, slot, itemId)
		end
	end
	afterChange(player, data)
	InventoryService.given:fire(player, itemId, amount)
	return true
end

-- Leaves items on the ground at `at` for `player` to pick up. They're theirs
-- alone at first, like anything they drop themselves (see WorldDrops).
function InventoryService.dropAt(player: Player, itemId: string, count: number, at: Vector3)
	if ItemDefs.get(itemId) == nil or count < 1 then
		warn(`[Inventory] can't drop {count} {itemId}`)
		return
	end
	WorldDrops.spawnAt(player, { id = itemId, n = math.floor(count) }, at)
end

function InventoryService.take(player: Player, itemId: string, count: number?): boolean
	local data = dataFor(player)
	if data == nil then
		return false
	end
	local wornBefore = Bag.count({ bag = {}, equipped = data.equipped, hotbar = {} }, itemId)
	if not Bag.remove(data, itemId, math.floor(count or 1)) then
		return false
	end
	local wornAfter = Bag.count({ bag = {}, equipped = data.equipped, hotbar = {} }, itemId)
	afterChange(player, data, wornAfter ~= wornBefore)
	return true
end

function InventoryService.count(player: Player, itemId: string): number
	local data = dataFor(player)
	return if data then Bag.count(data, itemId) else 0
end

function InventoryService.spaceFor(player: Player, itemId: string): number
	local data = dataFor(player)
	return if data and ItemDefs.get(itemId) then Bag.spaceFor(data, itemId) else 0
end

-- The best tool of `tool` kind the player carries (highest tier, then
-- highest toolPower).
function InventoryService.findTool(player: Player, tool: ItemDefs.ToolKind): ItemDef?
	local data = dataFor(player)
	if data == nil then
		return nil
	end
	local best: ItemDef? = nil
	for _, stack in data.bag do
		local def = ItemDefs.get(stack.id)
		if
			def
			and def.tool == tool
			and (
				best == nil
				or def.tier > best.tier
				or (def.tier == best.tier and def.toolPower > best.toolPower)
			)
		then
			best = def
		end
	end
	return best
end

function InventoryService.getEquipped(player: Player, slot: ItemDefs.EquipSlot): ItemDef?
	local data = dataFor(player)
	local stack = if data then data.equipped[slot] else nil
	return if stack then ItemDefs.get(stack.id) else nil
end

-- What the player's worn gear adds to their stats (see Bag.gearTotals).
function InventoryService.gearTotals(player: Player): { [string]: number }
	local data = dataFor(player)
	return if data then Bag.gearTotals(data) else {}
end

function InventoryService.getHeld(player: Player): ItemDef?
	local id = held[player]
	return if id then ItemDefs.get(id) else nil
end

-- Puts a tool the player carries in their hand (or puts it away with
-- nil). Returns false if they don't have it or it isn't a tool.
function InventoryService.hold(player: Player, itemId: string?): boolean
	local character = player.Character
	if itemId == nil then
		if held[player] == nil then
			return true
		end
		held[player] = nil
		player:SetAttribute("HeldItem", nil)
		if character then
			HeldTool.remove(character)
		end
		queueSync(player)
		InventoryService.heldChanged:fire(player)
		return true
	end
	local data = dataFor(player)
	local def = ItemDefs.get(itemId)
	local alive = aliveCharacter(player)
	if
		data == nil
		or def == nil
		or def.kind ~= "Tool"
		or Bag.count(data, itemId) <= 0
		or alive == nil
	then
		return false
	end
	if held[player] == itemId and HeldTool.isHeld(alive, itemId) then
		return true
	end
	if not HeldTool.attach(alive, def) then
		return false
	end
	held[player] = itemId
	player:SetAttribute("HeldItem", itemId)
	queueSync(player)
	InventoryService.heldChanged:fire(player)
	return true
end

-- Dev command /clearbag: empties the bag (gear stays on).
function InventoryService.clearBag(player: Player): number
	local data = dataFor(player)
	if data == nil then
		return 0
	end
	local count = Bag.used(data)
	table.clear(data.bag)
	afterChange(player, data)
	return count
end

-- Dev command /weapon: gives the weapon if needed and puts it on.
function InventoryService.equipItem(player: Player, itemId: string): (boolean, string?)
	local data = dataFor(player)
	local def = ItemDefs.get(itemId)
	if data == nil or def == nil then
		return false, "not loaded"
	end
	local problem = equipProblem(player, data, def)
	local slotName = def.slot
	if problem or slotName == nil then
		return false, problem
	end
	local worn = data.equipped[slotName]
	if worn and worn.id == itemId then
		return true, nil
	end
	local from: number? = nil
	for slot = 1, Bag.SLOTS do
		local stack = Bag.get(data, slot)
		if stack and stack.id == itemId then
			from = slot
			break
		end
	end
	if from == nil then
		if not Bag.add(data, itemId, 1) then
			return false, "bag full"
		end
		return InventoryService.equipItem(player, itemId)
	end
	Bag.equip(data, from)
	afterChange(player, data, true)
	return true, nil
end

-- Dev command /enhance: everything the player wears to +`plus`, for free.
function InventoryService.setWornPlus(player: Player, plus: number)
	local data = dataFor(player)
	if data == nil then
		return
	end
	local level = Enhance.clean(plus)
	for _, stack in data.equipped do
		stack.plus = if level > 0 then level else nil
	end
	afterChange(player, data, true)
end

-- Requests ---------------------------------------------------------------------

local function isWhole(value: unknown): boolean
	return typeof(value) == "number" and value == math.floor(value) and value == value
end

local HANDLERS: { [string]: (Player, CharacterData, ...any) -> Outcome } = {}

HANDLERS.Sync = function()
	return { changed = false }
end

HANDLERS.Move = function(_player, data, from, to)
	if not Bag.isBagSlot(from) or not Bag.isBagSlot(to) then
		return { changed = false }
	end
	return { changed = Bag.move(data, from, to) }
end

HANDLERS.Equip = function(player, data, from)
	if not Bag.isBagSlot(from) then
		return { changed = false }
	end
	local stack = Bag.get(data, from)
	local def = if stack then ItemDefs.get(stack.id) else nil
	if def == nil then
		return { changed = false }
	end
	local problem = equipProblem(player, data, def)
	if problem then
		return { changed = false, notice = problem }
	end
	local changed = Bag.equip(data, from)
	return { changed = changed, equipped = changed }
end

HANDLERS.Unequip = function(player, data, slotName, to)
	if not Bag.isEquipSlot(slotName) or (to ~= nil and not Bag.isBagSlot(to)) then
		return { changed = false }
	end
	-- Dropping gear onto gear for the same slot puts that one on instead.
	local there = if to then Bag.get(data, to) else nil
	if there and Bag.slotFor(there.id) == slotName then
		local def = ItemDefs.get(there.id)
		local problem = if def then equipProblem(player, data, def) else "Unknown item."
		if problem then
			return { changed = false, notice = problem }
		end
	end
	local changed = Bag.unequip(data, slotName, to)
	return {
		changed = changed,
		equipped = changed,
		notice = if changed then nil else "Your bag is full.",
	}
end

HANDLERS.DropBag = function(player, data, from, count)
	if not Bag.isBagSlot(from) or (count ~= nil and not isWhole(count)) then
		return { changed = false }
	end
	local character = aliveCharacter(player)
	local stack = Bag.get(data, from)
	if character == nil or stack == nil then
		return { changed = false }
	end
	local taken = Bag.takeFrom(data, from, count)
	if taken == nil then
		return { changed = false }
	end
	if not WorldDrops.spawn(player, taken, character) then
		Bag.addStack(data, taken) -- couldn't drop: put it back
		return { changed = false }
	end
	return { changed = true }
end

HANDLERS.DropEquipped = function(player, data, slotName)
	if not Bag.isEquipSlot(slotName) then
		return { changed = false }
	end
	local character = aliveCharacter(player)
	if character == nil or data.equipped[slotName] == nil then
		return { changed = false }
	end
	local taken = Bag.takeEquipped(data, slotName) :: Types.ItemStack
	if not WorldDrops.spawn(player, taken, character) then
		data.equipped[slotName] = taken
		return { changed = false }
	end
	return { changed = true, equipped = true }
end

HANDLERS.Bind = function(_player, data, slot, itemId)
	if not Bag.isHotbarSlot(slot) then
		return { changed = false }
	end
	if itemId == nil then
		return { changed = Bag.bind(data, slot, nil) }
	end
	local def = if typeof(itemId) == "string" then ItemDefs.get(itemId) else nil
	if def == nil or not ItemDefs.canHotbar(def) or Bag.count(data, def.id) <= 0 then
		return { changed = false }
	end
	return { changed = Bag.bind(data, slot, def.id) }
end

HANDLERS.SwapHotbar = function(_player, data, a, b)
	return { changed = Bag.swapHotbar(data, a, b) }
end

HANDLERS.Hold = function(player, data, slot)
	if not Bag.isHotbarSlot(slot) then
		return { changed = false }
	end
	local id = data.hotbar[Bag.key(slot)]
	local def = if id then ItemDefs.get(id) else nil
	if def == nil or def.kind ~= "Tool" then
		return { changed = false }
	end
	if held[player] == def.id then
		InventoryService.hold(player, nil)
	elseif Bag.count(data, def.id) <= 0 then
		return { changed = false, notice = `You don't have a {def.name}.` }
	else
		InventoryService.hold(player, def.id)
	end
	return { changed = false }
end

HANDLERS.Enhance = function(player, data, itemId, plus, worn)
	local def = if typeof(itemId) == "string" then ItemDefs.get(itemId) else nil
	if def == nil or not isWhole(plus) then
		return { changed = false }
	end
	local stack = Bag.findGear(data, def.id, plus, worn == true)
	local cost = Enhance.cost(def, plus)
	if stack == nil or cost == nil then
		return { changed = false }
	end
	for _, material in cost.materials do
		if Bag.count(data, material.item) < material.count then
			local missing = ItemDefs.get(material.item)
			return {
				changed = false,
				notice = `You need more {if missing then missing.name else material.item}.`,
			}
		end
	end
	if not CoinService.spend(player, cost.coins) then
		return { changed = false, notice = "You need more coins." }
	end
	for _, material in cost.materials do
		Bag.remove(data, material.item, material.count)
	end
	local to = plus + 1
	stack.plus = to
	justEnhanced[player] = { id = def.id, plus = to }
	SkillsService.grantXp(player, "Artisanry", cost.xp)
	InventoryService.enhanced:fire(player, def.id, to)
	return { changed = true, equipped = worn == true }
end

local function onRequest(player: Player, seq: unknown, action: unknown, ...: any)
	if isWhole(seq) then
		acks[player] = seq :: number
	end
	if not RateLimiter.allow(player, "Inventory", 20, 30) then
		queueSync(player) -- undo what the client showed early
		return
	end
	local data = dataFor(player)
	local handler = if typeof(action) == "string" then HANDLERS[action] else nil
	if data == nil or handler == nil then
		return
	end
	local ok, outcome = pcall(handler, player, data, ...)
	if not ok then
		warn(`[Inventory] {player.Name} {action}: {outcome}`)
		queueSync(player)
		return
	end
	if outcome.notice then
		notices[player] = outcome.notice
	end
	if outcome.changed then
		afterChange(player, data, outcome.equipped)
	else
		queueSync(player) -- so a move the client showed early is undone
	end
end

-- Picking up a dropped item: as many as fit.
local function pickUp(player: Player, stack: Types.ItemStack): number
	local data = dataFor(player)
	if data == nil then
		return 0
	end
	local added = Bag.addStack(data, stack)
	if added <= 0 then
		notify(player, "Your bag is full.")
		return 0
	end
	afterChange(player, data)
	return added
end

-- Lifecycle --------------------------------------------------------------------

function InventoryService.init()
	syncRemote = Remotes.get("InventorySync")
	WorldDrops.init(pickUp)
	PlayerDataService.activeCharacterChanged:connect(function(player)
		InventoryService.hold(player, nil)
		queueSync(player)
		InventoryService.equippedChanged:fire(player)
	end)
end

function InventoryService.start()
	Remotes.get("InventoryRequest").OnServerEvent:Connect(onRequest)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			-- A new body starts empty-handed.
			if held[player] then
				held[player] = nil
				player:SetAttribute("HeldItem", nil)
				InventoryService.heldChanged:fire(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		acks[player] = nil
		syncQueued[player] = nil
		notices[player] = nil
		justEnhanced[player] = nil
		held[player] = nil
	end)
end

return InventoryService
