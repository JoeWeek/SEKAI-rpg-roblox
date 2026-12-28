--!strict
-- ForgeService: the Smith makes tools, weapons and armour out of what you
-- bring him (Config.FORGING). He never sells anything.
--
-- Pick "forge" when you talk to him (NpcService.action) and the Forge window
-- opens (Client/Controllers/ForgeController). It sends ForgeRequest
-- ("forge", itemId) or ("stop"). Lib/CraftJobs then makes it at his anvil
-- while you stay within Config.FORGE.REACH of him.
--
-- ForgeEvent (server -> owner):
--   ("open", smithRoot, job?)     show the window (job = what's being made)
--   ("progress", job), ("stopped", reason)    see Lib/CraftJobs

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local CraftJobs = require(script.Parent.Parent.Lib.CraftJobs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local NpcService = require(script.Parent.NpcService)

local SMITH = "Smith"
local ACTION = "forge" -- the choice in his talk (NpcDefs)

local ForgeService = {}

-- (player, itemId) Fires when the Smith finishes something for a player.
ForgeService.forged = Signal.new() :: Signal.Signal<Player, string>

local jobs: CraftJobs.Jobs
local forgeEvent: RemoteEvent

local function onRequest(player: Player, kind: unknown, itemId: unknown)
	if not RateLimiter.allow(player, "Forge", 4, 4) then
		return
	end
	if kind == "stop" then
		jobs.stop(player, "stopped")
	elseif kind == "forge" then
		local smith = NpcService.rootOf(SMITH)
		if smith then
			jobs.begin(player, smith, itemId, 1)
		end
	end
end

function ForgeService.init()
	forgeEvent = Remotes.get("ForgeEvent")
	jobs = CraftJobs.new({
		event = forgeEvent,
		recipes = Config.FORGING,
		reach = Config.FORGE.REACH,
		missing = "You don't have the materials for that.",
		tooFar = "Stand by the Smith while he works.",
		made = function(player, recipe)
			ForgeService.forged:fire(player, recipe.item)
		end,
	})
	Remotes.get("ForgeRequest").OnServerEvent:Connect(onRequest)
	NpcService.action:connect(function(player, npcId, action)
		local smith = NpcService.rootOf(SMITH)
		if npcId == SMITH and action == ACTION and smith then
			forgeEvent:FireClient(player, "open", smith, jobs.infoOf(player))
		end
	end)
end

return ForgeService
