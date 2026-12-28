--!strict
-- ConsumableService: eating and drinking. What each item does is its `use`
-- in Shared/Items/Catalog/Consumables (ItemTypes.Use): health or mana, all
-- at once or spread over some seconds, then a cooldown.
--
-- UseItem remote:
--   client -> server   (itemId)            use one from my bag
--   server -> clients  (player, itemId)    they used one: everyone sees the
--                                          effect, the owner starts the
--                                          cooldown on their hotbar
--
-- Nothing is used up when it wouldn't help: dead, already full, or still
-- cooling down.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local VitalsService = require(script.Parent.VitalsService)

type Vital = "Health" | "Mana"

-- Something still working (bread, tea). One per item: its cooldown is never
-- shorter than its effect.
type Effect = {
	humanoid: Humanoid, -- it ends with the body that ate it
	vital: Vital,
	perSecond: number,
	left: number, -- seconds
	stopsWhenHit: boolean,
	lastHealth: number,
}

local TICK = 0.25 -- seconds between updates of lasting effects
-- The client may press again a moment before its cooldown is over here.
local LEEWAY = 0.1

local ConsumableService = {}

local readyAt: { [Player]: { [string]: number } } = {}
local effects: { [Player]: { [string]: Effect } } = {}

local useRemote: RemoteEvent
local noticeRemote: RemoteEvent

local function aliveHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function restore(player: Player, humanoid: Humanoid, vital: Vital, amount: number)
	if vital == "Health" then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	else
		VitalsService.restore(player, "Mana", amount)
	end
end

local function isFull(player: Player, humanoid: Humanoid, vital: Vital): boolean
	if vital == "Health" then
		return humanoid.Health >= humanoid.MaxHealth
	end
	return VitalsService.isFull(player, "Mana")
end

local function onUse(player: Player, itemId: unknown)
	if typeof(itemId) ~= "string" or not RateLimiter.allow(player, "UseItem", 5, 5) then
		return
	end
	local def = ItemDefs.get(itemId)
	local use = if def then def.use else nil
	local humanoid = aliveHumanoid(player)
	local ready = readyAt[player]
	if def == nil or use == nil or humanoid == nil or ready == nil then
		return
	end
	if InventoryService.count(player, def.id) < 1 then
		return
	end
	local now = os.clock()
	if now < (ready[def.id] or 0) - LEEWAY then
		return
	end
	if isFull(player, humanoid, use.vital) then
		noticeRemote:FireClient(player, `Your {use.vital:lower()} is already full.`)
		return
	end
	if not InventoryService.take(player, def.id, 1) then
		return
	end
	ready[def.id] = now + use.cooldown

	local seconds = use.seconds
	if seconds then
		effects[player][def.id] = {
			humanoid = humanoid,
			vital = use.vital,
			perSecond = use.amount / seconds,
			left = seconds,
			stopsWhenHit = use.stopsWhenHit == true,
			lastHealth = humanoid.Health,
		}
	else
		restore(player, humanoid, use.vital, use.amount)
	end
	useRemote:FireAllClients(player, def.id)
end

local function tick(dt: number)
	for player, running in effects do
		for id, effect in running do
			local humanoid = effect.humanoid
			local hit = effect.stopsWhenHit and humanoid.Health < effect.lastHealth - 0.01
			if hit or aliveHumanoid(player) ~= humanoid then
				running[id] = nil
				continue
			end
			local part = math.min(dt, effect.left)
			restore(player, humanoid, effect.vital, effect.perSecond * part)
			effect.lastHealth = humanoid.Health
			effect.left -= part
			if effect.left <= 0 then
				running[id] = nil
			end
		end
	end
end

local function onPlayerAdded(player: Player)
	readyAt[player] = readyAt[player] or {}
	effects[player] = effects[player] or {}
end

function ConsumableService.init()
	useRemote = Remotes.get("UseItem")
	noticeRemote = Remotes.get("Notice")
	useRemote.OnServerEvent:Connect(onUse)
end

function ConsumableService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		effects[player] = nil
	end)
	-- Back at the main menu. (Cooldowns keep running, here and on screen.)
	PlayerDataService.characterLeaving:connect(function(player)
		if effects[player] then
			table.clear(effects[player])
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= TICK then
			tick(elapsed)
			elapsed = 0
		end
	end)
end

return ConsumableService
