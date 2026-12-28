--!strict
-- CraftJobs: making things one after another at a station. The furnace
-- (SmeltingService) and the Smith's anvil (ForgeService) both run on this.
--
--   local jobs = CraftJobs.new({
--       event = Remotes.get("FurnaceEvent"), -- tells the owner (below)
--       recipes = Config.SMELTING, -- what can be made here
--       reach = 18,                -- studs you may be from the station
--       missing = "You don't have the ore and coal for that.",
--       tooFar = "Stand by the furnace to smelt.",
--       busyAttribute = "Smelting", -- on the station: players working at it
--       made = function(player, recipe) end, -- after each one
--   })
--   jobs.begin(player, station, itemId, count)
--   jobs.stop(player, reason)
--
-- A job makes one thing every recipe.seconds while the player stays within
-- reach. Each uses up its inputs as it finishes, flies from the station into
-- the bag and pays Artisanry XP. Walking away, running out or a full bag
-- ends the job. Nothing is lost: the inputs only go when it's done.
--
-- The event (server -> owner):
--   ("progress", job)      a job started or one more is done
--   ("stopped", reason)    it ended ("done", "stopped", "away",
--                          "materials", "full")
--   job = { item = id, done = n, total = n, seconds = for each }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local InventoryService = require(script.Parent.Parent.Systems.InventoryService)
local PlayerDataService = require(script.Parent.Parent.Systems.PlayerDataService)
local SkillsService = require(script.Parent.Parent.Systems.SkillsService)

type Recipe = Config.CraftRecipe

export type JobInfo = { item: string, done: number, total: number, seconds: number }

export type Options = {
	event: RemoteEvent,
	recipes: { Recipe },
	reach: number,
	missing: string, -- shown when they don't have what it needs
	tooFar: string, -- shown when they're out of reach
	busyAttribute: string?,
	made: ((Player, Recipe) -> ())?,
}

export type Jobs = {
	begin: (player: Player, station: BasePart, itemId: unknown, count: number) -> (),
	stop: (player: Player, reason: string) -> (),
	infoOf: (player: Player) -> JobInfo?,
	isNear: (player: Player, station: BasePart) -> boolean,
}

type Job = {
	station: BasePart,
	recipe: Recipe,
	done: number,
	total: number,
}

local CraftJobs = {}

local function hasInputs(player: Player, recipe: Recipe): boolean
	for _, input in recipe.inputs do
		if InventoryService.count(player, input.item) < input.count then
			return false
		end
	end
	return true
end

-- Swaps the inputs for the finished thing, or changes nothing.
local function makeOne(player: Player, recipe: Recipe): (boolean, string)
	if not hasInputs(player, recipe) then
		return false, "materials"
	end
	if InventoryService.spaceFor(player, recipe.item) < 1 then
		return false, "full"
	end
	local taken: { { item: string, count: number } } = {}
	local problem: string? = nil
	for _, input in recipe.inputs do
		if not InventoryService.take(player, input.item, input.count) then
			problem = "materials"
			break
		end
		table.insert(taken, input)
	end
	if problem == nil and not InventoryService.give(player, recipe.item, 1) then
		problem = "full"
	end
	if problem then
		for _, back in taken do
			InventoryService.give(player, back.item, back.count)
		end
		return false, problem
	end
	return true, "done"
end

function CraftJobs.new(options: Options): Jobs
	local running: { [Player]: Job } = {}
	local event = options.event
	local gatherEvent = Remotes.get("GatherEvent")
	local noticeRemote = Remotes.get("Notice")

	local function infoFor(job: Job): JobInfo
		return {
			item = job.recipe.item,
			done = job.done,
			total = job.total,
			seconds = job.recipe.seconds,
		}
	end

	local function isNear(player: Player, station: BasePart): boolean
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
			return false
		end
		return (root.Position - station.Position).Magnitude <= options.reach
	end

	local function countAt(station: BasePart)
		local attribute = options.busyAttribute
		if attribute == nil then
			return
		end
		local count = 0
		for _, job in running do
			if job.station == station then
				count += 1
			end
		end
		station:SetAttribute(attribute, count)
	end

	local function stop(player: Player, reason: string)
		local job = running[player]
		if job == nil then
			return
		end
		running[player] = nil
		countAt(job.station)
		if player.Parent == Players then
			event:FireClient(player, "stopped", reason)
		end
	end

	-- Finishes one, then queues the next. (`job` is checked against the one
	-- running, so a step left over from an ended job does nothing.)
	local function step(player: Player, job: Job)
		if running[player] ~= job then
			return
		end
		if not isNear(player, job.station) then
			stop(player, "away")
			return
		end
		local recipe = job.recipe
		local ok, reason = makeOne(player, recipe)
		if not ok then
			if reason == "full" then
				noticeRemote:FireClient(player, "Your bag is full.")
			end
			stop(player, reason)
			return
		end
		SkillsService.grantXp(player, "Artisanry", recipe.xp)
		gatherEvent:FireAllClients("collect", job.station, player, recipe.item, 1)
		local made = options.made
		if made then
			made(player, recipe)
		end
		if running[player] ~= job then
			return -- something in there ended it
		end

		job.done += 1
		event:FireClient(player, "progress", infoFor(job))
		if job.done >= job.total then
			stop(player, "done")
		elseif not hasInputs(player, recipe) then
			stop(player, "materials")
		else
			task.delay(recipe.seconds, step, player, job)
		end
	end

	local function begin(player: Player, station: BasePart, itemId: unknown, count: number)
		local recipe: Recipe? = nil
		for _, listed in options.recipes do
			if listed.item == itemId then
				recipe = listed
				break
			end
		end
		if recipe == nil then
			return
		end
		if not isNear(player, station) then
			noticeRemote:FireClient(player, options.tooFar)
			return
		end
		if not hasInputs(player, recipe) then
			noticeRemote:FireClient(player, options.missing)
			return
		end
		if InventoryService.spaceFor(player, recipe.item) < 1 then
			noticeRemote:FireClient(player, "Your bag is full.")
			return
		end
		stop(player, "stopped")
		local job: Job = { station = station, recipe = recipe, done = 0, total = count }
		running[player] = job
		countAt(station)
		event:FireClient(player, "progress", infoFor(job))
		task.delay(recipe.seconds, step, player, job)
	end

	Players.PlayerRemoving:Connect(function(player)
		stop(player, "stopped")
	end)
	-- Back at the main menu, or on to another character (and another bag).
	PlayerDataService.characterLeaving:connect(function(player)
		stop(player, "stopped")
	end)

	return {
		begin = begin,
		stop = stop,
		infoOf = function(player: Player): JobInfo?
			local job = running[player]
			return if job then infoFor(job) else nil
		end,
		isNear = isNear,
	}
end

return CraftJobs
