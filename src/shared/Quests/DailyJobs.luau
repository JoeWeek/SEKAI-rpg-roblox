--!strict
-- The daily jobs on the village quest board. Three are up each day (one from
-- each group in GROUPS), the same three for everyone; they change at 00:00
-- UTC. You take them at the board from character level 5
-- (Config.UNLOCK_LEVELS.DailyQuests), and each pays the moment it's done:
-- the DailyQuest activity plus its coins. All three in a day pay
-- DailyAllBonus and ALL_COINS on top (Shared/Progression/Activities).
--
-- Progress counts from when you take the job.

export type Job = {
	id: string,
	title: string,
	from: string, -- who posted it
	text: string, -- the notice
	kind: "Gain" | "Kill",
	ids: { string }, -- any of these items or mob types
	count: number,
	line: string, -- the line on the tracker
	where: string, -- a Landmarks spot
	coins: number,
}

local FISH = { "Perch", "BrookTrout", "SilverPike", "MossbackCarp", "GhostfinEel" }

local GROUPS: { { Job } } = {
	-- Digging, chopping, harvesting
	{
		{
			id = "CopperOrder",
			title = "Copper order",
			from = "The Smith",
			text = "Twelve copper ore, any size, any shape. Dig it, keep it, get paid.",
			kind = "Gain",
			ids = { "CopperOre" },
			count = 12,
			line = "Mine copper ore",
			where = "CopperRocks",
			coins = 120,
		},
		{
			id = "CoalOrder",
			title = "Coal for the winter",
			from = "The Town Hall",
			text = "Cold nights are coming. Whoever digs twelve lumps of coal today has our thanks and our coin.",
			kind = "Gain",
			ids = { "Coal" },
			count = 12,
			line = "Mine coal",
			where = "CopperRocks",
			coins = 120,
		},
		{
			id = "LogOrder",
			title = "Wood wanted",
			from = "The Sawpit",
			text = "Twelve good logs. Small oaks are fine, old oaks are better.",
			kind = "Gain",
			ids = { "Logs" },
			count = 12,
			line = "Chop logs",
			where = "Oaks",
			coins = 120,
		},
		{
			id = "CornOrder",
			title = "Harvest hands",
			from = "Billy",
			text = "Corn's ready. Reckon it was ready last week too. Fifteen ears and we're square.",
			kind = "Gain",
			ids = { "Corn" },
			count = 15,
			line = "Harvest corn",
			where = "CornField",
			coins = 120,
		},
	},
	-- Fishing, foraging, smelting
	{
		{
			id = "FishFry",
			title = "Fish fry tonight",
			from = "The Inn",
			text = "The kitchen needs five fresh fish by supper. Any kind will do.",
			kind = "Gain",
			ids = FISH,
			count = 5,
			line = "Catch fish",
			where = "Lake",
			coins = 150,
		},
		{
			id = "BerryRun",
			title = "Berry run",
			from = "Flynn",
			text = "Our customers adore wild berries! Ten of any kind, freshly picked, would be simply perfect.",
			kind = "Gain",
			ids = { "Berries", "Blackberries", "Elderberries" },
			count = 10,
			line = "Pick berries",
			where = "BerryBushes",
			coins = 130,
		},
		{
			id = "BarOrder",
			title = "Keep the furnace hot",
			from = "The Smith",
			text = "Six bars, copper or iron. The furnace is lit. No excuses.",
			kind = "Gain",
			ids = { "CopperBar", "IronBar" },
			count = 6,
			line = "Smelt bars",
			where = "Furnace",
			coins = 160,
		},
		{
			id = "AppleRun",
			title = "Pie season",
			from = "The Inn",
			text = "Eight apples from the orchard. There may be pie in it for you.",
			kind = "Gain",
			ids = { "Apple" },
			count = 8,
			line = "Pick apples",
			where = "AppleTrees",
			coins = 130,
		},
	},
	-- Fighting
	{
		{
			id = "GhostPatrol",
			title = "Night patrol",
			from = "Tyson",
			text = "Eight ghosts at the castle. Keep them off our fields for one more night.",
			kind = "Kill",
			ids = { "Ghost" },
			count = 8,
			line = "Beat ghosts",
			where = "Ghosts",
			coins = 200,
		},
		{
			id = "BreakTheGuard",
			title = "Break the guard",
			from = "Tyson",
			text = "Two elite ghosts are holding the castle yards. Bring them down. Mind the red.",
			kind = "Kill",
			ids = { "EliteGhost" },
			count = 2,
			line = "Beat elite ghosts",
			where = "EliteGhosts",
			coins = 250,
		},
		{
			id = "CastleSweep",
			title = "Castle sweep",
			from = "The Guild Hall",
			text = "Ten ghosts of any size. Work together, we pay everyone who fights.",
			kind = "Kill",
			ids = { "Ghost", "EliteGhost" },
			count = 10,
			line = "Beat ghosts of any kind",
			where = "Ghosts",
			coins = 220,
		},
	},
}

local byId: { [string]: Job } = {}
for _, group in GROUPS do
	for _, job in group do
		table.freeze(job)
		byId[job.id] = job
	end
	table.freeze(group)
end
table.freeze(FISH)
table.freeze(GROUPS)

local DailyJobs = {
	GROUPS = GROUPS,
	ALL_COINS = 300,
}

-- Which day it is (UTC days since 1970).
function DailyJobs.today(): number
	return os.time() // 86400
end

function DailyJobs.get(id: string): Job?
	return byId[id]
end

-- The jobs up on `day`. Each group goes round its own list, so the set of
-- three takes weeks to repeat.
function DailyJobs.forDay(day: number): { Job }
	local jobs = {}
	for index, group in GROUPS do
		-- Groups move through their lists at different times.
		table.insert(jobs, group[(day + (index - 1) * (day // #group)) % #group + 1])
	end
	return jobs
end

return DailyJobs
