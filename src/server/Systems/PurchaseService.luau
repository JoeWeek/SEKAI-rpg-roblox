--!strict
-- PurchaseService: what players buy with Robux (developer products).
--
-- Roblox tells the server about every purchase through ProcessReceipt: right
-- after buying, and again each time the player joins until the server has
-- answered "granted". It has to be right:
--   * "granted" is only answered once the purchase is in their save
--   * the save remembers each purchase (AccountProfile.receipts), so one
--     that's told twice counts once
--   * a product this server doesn't know is left for one that does. (With no
--     ProcessReceipt at all, Roblox would call it granted and the player
--     would have paid for nothing. That's why it's set in init(), and why
--     both places need this code before anything goes on sale.)
--
-- To sell something: make the product on the Creator Dashboard, put its id
-- in Config.PRODUCTS, and in the system it belongs to, from init():
--   PurchaseService.sell(Config.PRODUCTS.CharacterSlot, function(player, profile)
--       profile.extraCharacterSlots += 1
--   end)
-- The client opens Roblox's buy window (MarketplaceService:PromptProductPurchase).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataService = require(script.Parent.PlayerDataService)

-- Puts what was bought into the player's save. Runs once per purchase and
-- must not yield. The player may be in the main menu.
export type Grant = (player: Player, profile: Types.AccountProfile) -> ()

type Receipt = { PurchaseId: string, PlayerId: number, ProductId: number }

local PurchaseService = {}

-- Seconds a purchase waits for the buyer's save to load.
local LOAD_WAIT = 60

local grants: { [number]: Grant } = {}

function PurchaseService.sell(productId: number, grant: Grant)
	if productId > 0 then
		assert(grants[productId] == nil, `product {productId} is sold twice`)
		grants[productId] = grant
	end
end

local function loadedProfile(player: Player): Types.AccountProfile?
	local waitUntil = os.clock() + LOAD_WAIT
	while player.Parent == Players and os.clock() < waitUntil do
		local profile = PlayerDataService.getProfile(player)
		if profile then
			return profile
		end
		task.wait(0.2)
	end
	return nil
end

-- True once what was bought is in the buyer's save. Yields.
function PurchaseService.process(receipt: Receipt): boolean
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local grant = grants[receipt.ProductId]
	if grant == nil then
		warn(`[Purchase] product {receipt.ProductId} isn't in Config.PRODUCTS; left for later`)
		return false
	end
	local profile = if player then loadedProfile(player) else nil
	if player == nil or profile == nil then
		return false
	end
	if profile.receipts[receipt.PurchaseId] == nil then
		profile.receipts[receipt.PurchaseId] = os.time()
		grant(player, profile)
	end
	return PlayerDataService.saveNow(player)
end

function PurchaseService.init()
	MarketplaceService.ProcessReceipt = function(receipt)
		local ok, granted = pcall(PurchaseService.process, receipt :: any)
		if not ok then
			warn(`[Purchase] {receipt.PurchaseId}: {granted}`)
		end
		return if ok and granted
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return PurchaseService
