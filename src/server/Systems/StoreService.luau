--!strict
-- StoreService: the General Store. The storekeeper buys every raw material
-- and sells food and potions; what and for how much is in
-- Shared/Items/StoreStock.
--
-- Pick "shop" when you talk to them (NpcService.action) and the store window
-- opens (Client/Controllers/StoreController). It sends StoreRequest:
--   ("buy", itemId, count)     all of them or none: they have to fit in the
--                              bag and be paid for
--   ("sell", itemId, count)    as many as you have, up to count
--
-- StoreEvent (server -> owner):
--   ("open", storekeeperRoot)
--   ("done", kind, itemId, count, coins)   it went through
--
-- Nothing here yields, so nothing can change between the checks and the
-- trade.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local StoreStock = require(ReplicatedStorage.Shared.Items.StoreStock)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local CoinService = require(script.Parent.CoinService)
local InventoryService = require(script.Parent.InventoryService)
local NpcService = require(script.Parent.NpcService)

local STOREKEEPER = "Storekeeper"
local ACTION = "shop" -- the choice in their talk (NpcDefs)

local StoreService = {}

-- (player, itemId, count) Fire after a trade.
StoreService.sold = Signal.new() :: Signal.Signal<Player, string, number>
StoreService.bought = Signal.new() :: Signal.Signal<Player, string, number>

local storeEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function atCounter(player: Player): boolean
	local keeper = NpcService.rootOf(STOREKEEPER)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return keeper ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and root ~= nil
		and root:IsA("BasePart")
		and (root.Position - keeper.Position).Magnitude <= StoreStock.REACH
end

local function buy(player: Player, itemId: string, count: number)
	local price = StoreStock.costOf(itemId)
	if price == nil then
		return
	end
	if InventoryService.spaceFor(player, itemId) < count then
		noticeRemote:FireClient(player, "Your bag is full.")
		return
	end
	local hadAny = InventoryService.count(player, itemId) > 0
	local cost = price * count
	if not CoinService.spend(player, cost) then
		noticeRemote:FireClient(player, "You don't have enough coins.")
		return
	end
	if not InventoryService.give(player, itemId, count) then
		CoinService.add(player, cost)
		return
	end
	if not hadAny then
		-- The first ones go on a free hotbar key, ready to use.
		InventoryService.addToHotbar(player, itemId)
	end
	storeEvent:FireClient(player, "done", "buy", itemId, count, cost)
	StoreService.bought:fire(player, itemId, count)
end

local function sell(player: Player, itemId: string, count: number)
	local price = StoreStock.payFor(itemId)
	if price == nil then
		return
	end
	local selling = math.min(count, InventoryService.count(player, itemId))
	if selling < 1 or not InventoryService.take(player, itemId, selling) then
		return
	end
	local pay = price * selling
	if not CoinService.add(player, pay) then
		InventoryService.give(player, itemId, selling)
		return
	end
	storeEvent:FireClient(player, "done", "sell", itemId, selling, pay)
	StoreService.sold:fire(player, itemId, selling)
end

local function onRequest(player: Player, kind: unknown, itemId: unknown, count: unknown)
	if not RateLimiter.allow(player, "Store", 8, 8) then
		return
	end
	if
		typeof(itemId) ~= "string"
		or typeof(count) ~= "number"
		or count ~= math.floor(count) -- (also refuses NaN)
		or count < 1
		or not atCounter(player)
	then
		return
	end
	if kind == "buy" and count <= StoreStock.MAX_BUY then
		buy(player, itemId, count)
	elseif kind == "sell" then
		sell(player, itemId, count)
	end
end

function StoreService.init()
	storeEvent = Remotes.get("StoreEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("StoreRequest").OnServerEvent:Connect(onRequest)
	NpcService.action:connect(function(player, npcId, action)
		local keeper = NpcService.rootOf(STOREKEEPER)
		if npcId == STOREKEEPER and action == ACTION and keeper then
			storeEvent:FireClient(player, "open", keeper)
		end
	end)
end

return StoreService
