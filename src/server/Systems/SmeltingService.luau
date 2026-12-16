--!strict
-- SmeltingService: the furnace by the mine (Workspace.Buildings.Smelter's
-- FurnaceMouth part, or any part tagged "Furnace") turns ore and coal into
-- bars.
--
-- Hold the interact key on its prompt. If the Smith has taught you
-- ("Smelting" lesson) the Furnace window opens (Client/Controllers/
-- FurnaceController). There you pick a recipe from Config.SMELTING and how
-- many bars, and the client sends FurnaceRequest ("smelt", furnace, barId,
-- count). The server then makes one bar every recipe.seconds while you stay
-- within Config.FURNACE.REACH of the furnace: each bar uses up its ore and
-- coal as it finishes, flies out of the furnace into your bag and pays
-- Artisanry XP. ("stop"), walking away, running out of ore or a full bag
-- ends the batch. Nothing is lost: a bar only takes its ore when it's done.
--
-- FurnaceEvent (server -> owner):
--   ("open", furnace, job?)       show the window (job = the batch running)
--   ("progress", job)             a batch started or a bar finished
--   ("stopped", reason)           the batch ended ("done", "stopped",
--                                 "away", "materials", "full")
--   job = { bar = id, done = n, total = n, seconds = per bar, startedAt = os.time() }
--
-- The furnace part's "Smelting" attribute counts players smelting at it
-- right now; clients make it glow and throw sparks while it's above 0.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local NpcService = require(script.Parent.NpcService)
local SkillsService = require(script.Parent.SkillsService)

-- Any part with this tag (or named FurnaceMouth under the Smelter) smelts.
local TAG = "Furnace"
local HOLD_TIME = 0.4

type Recipe = Config.SmeltRecipe

type Job = {
	furnace: BasePart,
	recipe: Recipe,
	done: number,
	total: number,
	token: number,
}

local SmeltingService = {}

local furnaces: { [BasePart]: boolean } = {}
local jobs: { [Player]: Job } = {}
local nextToken = 0

local furnaceEvent: RemoteEvent
local gatherEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function notice(player: Player, text: string)
	noticeRemote:FireClient(player, text)
end

local function recipeFor(barId: unknown): Recipe?
	for _, recipe in Config.SMELTING do
		if recipe.bar == barId then
			return recipe
		end
	end
	return nil
end

local function near(player: Player, furnace: BasePart, reach: number): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return false
	end
	return (root.Position - furnace.Position).Magnitude <= reach
end

local function hasInputs(player: Player, recipe: Recipe): boolean
	for _, input in recipe.inputs do
		if InventoryService.count(player, input.item) < input.count then
			return false
		end
	end
	return true
end

local function jobInfo(job: Job): { [string]: any }
	return {
		bar = job.recipe.bar,
		done = job.done,
		total = job.total,
		seconds = job.recipe.seconds,
	}
end

local function countSmelting(furnace: BasePart)
	local count = 0
	for _, job in jobs do
		if job.furnace == furnace then
			count += 1
		end
	end
	furnace:SetAttribute("Smelting", count)
end

local function endJob(player: Player, reason: string)
	local job = jobs[player]
	if job == nil then
		return
	end
	jobs[player] = nil
	countSmelting(job.furnace)
	if player.Parent == Players then
		furnaceEvent:FireClient(player, "stopped", reason)
	end
end

-- Finishes one bar of the player's batch, then queues the next.
local function step(player: Player, token: number)
	local job = jobs[player]
	if job == nil or job.token ~= token then
		return
	end
	local recipe = job.recipe
	if not near(player, job.furnace, Config.FURNACE.REACH) then
		endJob(player, "away")
		return
	end
	if not hasInputs(player, recipe) then
		endJob(player, "materials")
		return
	end
	if InventoryService.spaceFor(player, recipe.bar) < 1 then
		notice(player, "Your bag is full.")
		endJob(player, "full")
		return
	end
	local taken: { { item: string, count: number } } = {}
	for _, input in recipe.inputs do
		if not InventoryService.take(player, input.item, input.count) then
			-- Put back whatever was already taken.
			for _, back in taken do
				InventoryService.give(player, back.item, back.count)
			end
			endJob(player, "materials")
			return
		end
		table.insert(taken, input)
	end
	if not InventoryService.give(player, recipe.bar, 1) then
		for _, back in taken do
			InventoryService.give(player, back.item, back.count)
		end
		endJob(player, "full")
		return
	end
	SkillsService.grantXp(player, "Artisanry", recipe.xp)
	gatherEvent:FireAllClients("collect", job.furnace, player, recipe.bar, 1)

	job.done += 1
	if job.done >= job.total then
		furnaceEvent:FireClient(player, "progress", jobInfo(job))
		endJob(player, "done")
		return
	end
	if not hasInputs(player, recipe) then
		furnaceEvent:FireClient(player, "progress", jobInfo(job))
		endJob(player, "materials")
		return
	end
	furnaceEvent:FireClient(player, "progress", jobInfo(job))
	task.delay(recipe.seconds, step, player, token)
end

local function startJob(player: Player, furnace: BasePart, recipe: Recipe, count: number)
	if jobs[player] then
		endJob(player, "stopped")
	end
	nextToken += 1
	local job: Job = {
		furnace = furnace,
		recipe = recipe,
		done = 0,
		total = count,
		token = nextToken,
	}
	jobs[player] = job
	countSmelting(furnace)
	furnaceEvent:FireClient(player, "progress", jobInfo(job))
	task.delay(recipe.seconds, step, player, job.token)
end

local function onRequest(
	player: Player,
	kind: unknown,
	furnace: unknown,
	barId: unknown,
	count: unknown
)
	if not RateLimiter.allow(player, "Furnace", 4, 4) then
		return
	end
	if kind == "stop" then
		endJob(player, "stopped")
		return
	end
	if kind ~= "smelt" then
		return
	end
	if typeof(furnace) ~= "Instance" or not furnace:IsA("BasePart") or not furnaces[furnace] then
		return
	end
	local recipe = recipeFor(barId)
	if recipe == nil then
		return
	end
	if typeof(count) ~= "number" or count ~= count or count < 1 then
		return
	end
	local wanted = math.min(math.floor(count), Config.FURNACE.MAX_BATCH)
	if not NpcService.knows(player, "Smelting") then
		notice(player, "The Smith on North Street can teach you to smelt.")
		return
	end
	if not near(player, furnace, Config.FURNACE.REACH) then
		notice(player, "Stand by the furnace to smelt.")
		return
	end
	if not hasInputs(player, recipe) then
		notice(player, "You don't have the ore and coal for that.")
		return
	end
	if InventoryService.spaceFor(player, recipe.bar) < 1 then
		notice(player, "Your bag is full.")
		return
	end
	startJob(player, furnace, recipe, wanted)
end

local function open(player: Player, furnace: BasePart)
	if not RateLimiter.allow(player, "FurnaceOpen", 2, 2) then
		return
	end
	if not NpcService.knows(player, "Smelting") then
		notice(player, "The Smith on North Street can teach you to smelt.")
		return
	end
	local job = jobs[player]
	furnaceEvent:FireClient(player, "open", furnace, if job then jobInfo(job) else nil)
end

local function addFurnace(furnace: BasePart)
	if furnaces[furnace] then
		return
	end
	furnaces[furnace] = true
	furnace:SetAttribute("Smelting", 0)
	local old = furnace:FindFirstChild("SmeltPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SmeltPrompt"
	prompt.ActionText = "Use furnace"
	prompt.ObjectText = "Furnace"
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = HOLD_TIME
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = furnace
	prompt.Triggered:Connect(function(player)
		open(player, furnace)
	end)
end

-- The batch a player is smelting, for testing tools: bar id, done, total.
function SmeltingService.jobOf(player: Player): (string?, number, number)
	local job = jobs[player]
	if job == nil then
		return nil, 0, 0
	end
	return job.recipe.bar, job.done, job.total
end

function SmeltingService.init()
	furnaceEvent = Remotes.get("FurnaceEvent")
	gatherEvent = Remotes.get("GatherEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("FurnaceRequest").OnServerEvent:Connect(onRequest)
end

function SmeltingService.start()
	Players.PlayerRemoving:Connect(function(player)
		endJob(player, "stopped")
	end)
	local buildings = Workspace:WaitForChild("Buildings", 10)
	local smelter = if buildings then buildings:FindFirstChild("Smelter") else nil
	local mouth = if smelter then smelter:FindFirstChild("FurnaceMouth", true) else nil
	if mouth and mouth:IsA("BasePart") then
		addFurnace(mouth)
	end
	for _, tagged in CollectionService:GetTagged(TAG) do
		if tagged:IsA("BasePart") then
			addFurnace(tagged)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(tagged)
		if tagged:IsA("BasePart") then
			addFurnace(tagged)
		end
	end)
	if mouth == nil and #CollectionService:GetTagged(TAG) == 0 then
		warn("[Smelting] no furnace found (Buildings.Smelter.FurnaceMouth)")
	end
end

return SmeltingService
