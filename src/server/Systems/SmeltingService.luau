--!strict
-- SmeltingService: the furnace by the mine (Workspace.Buildings.Smelter's
-- FurnaceMouth part) turns ore into bars.
--
-- Hold the interact key on its prompt: if the Smith has taught you
-- ("Smelting" lesson), the first recipe in Config.SMELTING you have the ore
-- for is used up and one bar flies out of the furnace into your bag, with
-- Artisanry XP.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local NpcService = require(script.Parent.NpcService)
local SkillsService = require(script.Parent.SkillsService)

-- Any part with this tag (or named FurnaceMouth under the Smelter) smelts.
local TAG = "Furnace"
local HOLD_TIME = 1.2

local SmeltingService = {}

local gatherEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function itemName(id: string): string
	local def = ItemDefs.get(id)
	return if def then def.name else id
end

local function smelt(player: Player, furnace: BasePart)
	if not RateLimiter.allow(player, "Smelt", 2, 2) then
		return
	end
	if not NpcService.knows(player, "Smelting") then
		noticeRemote:FireClient(player, "The Smith on North Street can teach you to smelt.")
		return
	end
	for _, recipe in Config.SMELTING do
		if InventoryService.count(player, recipe.ore) >= recipe.oreCount then
			if InventoryService.spaceFor(player, recipe.bar) < 1 then
				noticeRemote:FireClient(player, "Your bag is full.")
				return
			end
			if not InventoryService.take(player, recipe.ore, recipe.oreCount) then
				return
			end
			if not InventoryService.give(player, recipe.bar, 1) then
				-- Put the ore back if the bar didn't fit after all.
				InventoryService.give(player, recipe.ore, recipe.oreCount)
				return
			end
			SkillsService.grantXp(player, "Artisanry", recipe.xp)
			gatherEvent:FireAllClients("collect", furnace, player, recipe.bar, 1)
			return
		end
	end
	local needs = {}
	for _, recipe in Config.SMELTING do
		table.insert(needs, `{recipe.oreCount} {itemName(recipe.ore)}`)
	end
	noticeRemote:FireClient(player, `You need {table.concat(needs, " or ")} to smelt a bar.`)
end

local function addPrompt(furnace: BasePart)
	if furnace:FindFirstChild("SmeltPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SmeltPrompt"
	prompt.ActionText = "Smelt"
	prompt.ObjectText = "Furnace"
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = HOLD_TIME
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = furnace
	prompt.Triggered:Connect(function(player)
		smelt(player, furnace)
	end)
end

function SmeltingService.init()
	gatherEvent = Remotes.get("GatherEvent")
	noticeRemote = Remotes.get("Notice")
end

function SmeltingService.start()
	local buildings = Workspace:WaitForChild("Buildings", 10)
	local smelter = if buildings then buildings:FindFirstChild("Smelter") else nil
	local mouth = if smelter then smelter:FindFirstChild("FurnaceMouth", true) else nil
	if mouth and mouth:IsA("BasePart") then
		addPrompt(mouth)
	end
	for _, tagged in CollectionService:GetTagged(TAG) do
		if tagged:IsA("BasePart") then
			addPrompt(tagged)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(tagged)
		if tagged:IsA("BasePart") then
			addPrompt(tagged)
		end
	end)
	if mouth == nil and #CollectionService:GetTagged(TAG) == 0 then
		warn("[Smelting] no furnace found (Buildings.Smelter.FurnaceMouth)")
	end
end

return SmeltingService
