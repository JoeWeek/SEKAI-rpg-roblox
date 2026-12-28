--!strict
-- Consumables: using food and potions from the hotbar or the bag, and how
-- long until you can use each again. The server decides (ConsumableService);
-- this asks, and remembers the cooldowns for the HUD.
--
--   Consumables.start()          connect to the server
--   Consumables.use(itemId)      eat or drink one
--   Consumables.cooldown(itemId) seconds left, and out of how many (0, 0 =
--                                ready)
--   Consumables.used             (player, itemId) someone used one

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local HudEvents = require(script.Parent.HudEvents)
local Items = require(script.Parent.Items)
local UiSounds = require(script.Parent.UiSounds)

local Consumables = {}

Consumables.used = Signal.new() :: Signal.Signal<Player, string>

local readyAt: { [string]: number } = {}
local remote: RemoteEvent? = nil

function Consumables.cooldown(itemId: string): (number, number)
	local def = ItemDefs.get(itemId)
	local use = if def then def.use else nil
	local left = (readyAt[itemId] or 0) - os.clock()
	if use == nil or left <= 0 then
		return 0, 0
	end
	return left, use.cooldown
end

function Consumables.use(itemId: string)
	local def = ItemDefs.get(itemId)
	if remote == nil or def == nil or Items.count(itemId) <= 0 then
		return
	end
	if def.use == nil then
		HudEvents.toast:fire(`You can't use a {def.name} yet.`)
	elseif Consumables.cooldown(itemId) > 0 then
		UiSounds.play("Error")
	else
		remote:FireServer(itemId)
	end
end

function Consumables.start()
	local use = Remotes.get("UseItem")
	remote = use
	use.OnClientEvent:Connect(function(who: unknown, itemId: unknown)
		if typeof(who) ~= "Instance" or not who:IsA("Player") or typeof(itemId) ~= "string" then
			return
		end
		local def = ItemDefs.get(itemId)
		if who == Players.LocalPlayer and def and def.use then
			readyAt[itemId] = os.clock() + def.use.cooldown
		end
		Consumables.used:fire(who, itemId)
	end)
end

return Consumables
