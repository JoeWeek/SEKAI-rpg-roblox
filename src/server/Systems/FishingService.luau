--!strict
-- FishingService: casting, bites and catches. Works on any terrain water,
-- best from the pier on the lake.
--
-- With a rod in hand (InventoryService, tool "Rod") the client sends
-- FishingRequest:
--   ("cast", target)   the bobber lands on the water at `target` (checked:
--                      in range, really water). A bite comes after
--                      Config.FISHING.BITE_WAIT seconds.
--   ("hook")           within HOOK_WINDOW of the bite: the fish is hooked.
--                      The server has already picked which fish (weighted
--                      by Config.FISHING.FISH and the player's Luck) and
--                      sends its moves and a random seed for the minigame.
--   ("reel", toggles)  the minigame's button presses. The server replays
--                      them (Shared/Fishing/Minigame) and only gives the
--                      fish if they really land it, and not faster than
--                      they could have been played.
--   ("cancel")         reel the line in.
-- Walking more than LINE_LENGTH from the bobber, putting the rod away or
-- dying reels the line in too.
--
-- FishingEvent (server -> all clients, so everyone sees bobbers and catches):
--   ("cast", player, position)       a bobber lands
--   ("bite", player)                 it dips: a fish is biting
--   ("tug", player)                  a fish is hooked (others see the line fight)
--   ("caught", player, fishId, position)
--   ("ended", player, reason)        the line is out of the water
--                                    ("missed", "escaped", "cancel", "away", "caught")
-- and to the owner only:
--   ("hooked", seed, fish, barSize)  start the minigame

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Minigame = require(ReplicatedStorage.Shared.Fishing.Minigame)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local InventoryService = require(script.Parent.InventoryService)
local SkillsService = require(script.Parent.SkillsService)
local StatsService = require(script.Parent.StatsService)

type FishType = Config.FishType
type Phase = "waiting" | "bite" | "reeling"

type Session = {
	token: number,
	phase: Phase,
	bobber: Vector3,
	fish: FishType?,
	seed: number,
	barSize: number,
	biteAt: number,
	hookedAt: number,
}

-- Extra time allowed for the network on top of HOOK_WINDOW.
local HOOK_SLACK = 0.4
-- A reported fight may run this much faster than real time (frame hitches).
local REPLAY_SPEED_SLACK = 0.8

local FishingService = {}

local sessions: { [Player]: Session } = {}
local nextToken = 0
local random = Random.new()

local fishingEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root
end

local function holdingRod(player: Player): boolean
	local held = InventoryService.getHeld(player)
	return held ~= nil and held.tool == "Rod"
end

local function finite(v: Vector3): boolean
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and math.abs(v.X) < 1e6
		and math.abs(v.Y) < 1e6
		and math.abs(v.Z) < 1e6
end

-- The water surface under `point`, or nil if there's no water there.
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.IgnoreWater = false
local function waterAt(point: Vector3): Vector3?
	waterParams.FilterDescendantsInstances = { Workspace.Terrain }
	local hit =
		Workspace:Raycast(point + Vector3.new(0, 14, 0), Vector3.new(0, -60, 0), waterParams)
	if hit and hit.Material == Enum.Material.Water then
		return hit.Position
	end
	return nil
end
FishingService.waterAt = waterAt

local function endSession(player: Player, reason: string)
	if sessions[player] == nil then
		return
	end
	sessions[player] = nil
	fishingEvent:FireAllClients("ended", player, reason)
end

-- Which fish bites, weighted by each fish's weight and the player's Luck.
local function pickFish(player: Player): FishType
	local stats = StatsService.getStats(player)
	local luck = if stats then math.max(1, stats.Luck) else 10
	local total = 0
	local weights = {}
	for index, fish in Config.FISHING.FISH do
		local weight = fish.weight * (luck / 10) ^ fish.luck
		weights[index] = weight
		total += weight
	end
	local roll = random:NextNumber(0, total)
	for index, fish in Config.FISHING.FISH do
		roll -= weights[index]
		if roll <= 0 then
			return fish
		end
	end
	return Config.FISHING.FISH[1]
end

local function bite(player: Player, token: number)
	local session = sessions[player]
	if session == nil or session.token ~= token or session.phase ~= "waiting" then
		return
	end
	session.phase = "bite"
	session.biteAt = os.clock()
	session.fish = pickFish(player)
	fishingEvent:FireAllClients("bite", player)
	task.delay(Config.FISHING.HOOK_WINDOW + HOOK_SLACK + 0.1, function()
		local now = sessions[player]
		if now and now.token == token and now.phase == "bite" then
			endSession(player, "missed")
		end
	end)
end

local function cast(player: Player, target: unknown)
	if typeof(target) ~= "Vector3" or not finite(target) then
		return
	end
	local root = rootOf(player)
	if root == nil or not holdingRod(player) then
		return
	end
	if sessions[player] then
		endSession(player, "cancel")
		return
	end
	local offset = target - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
	if flat > Config.FISHING.CAST_MAX + 6 or offset.Y > 12 or offset.Y < -40 then
		return
	end
	local surface = waterAt(target)
	if surface == nil then
		noticeRemote:FireClient(player, "Cast into the water.")
		return
	end
	nextToken += 1
	local session: Session = {
		token = nextToken,
		phase = "waiting",
		bobber = surface,
		fish = nil,
		seed = 0,
		barSize = 0,
		biteAt = 0,
		hookedAt = 0,
	}
	sessions[player] = session
	fishingEvent:FireAllClients("cast", player, surface)
	local wait = random:NextNumber(Config.FISHING.BITE_WAIT[1], Config.FISHING.BITE_WAIT[2])
	task.delay(wait, bite, player, session.token)
end

local function hook(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	if session.phase == "waiting" then
		-- Too early: the line comes back empty.
		endSession(player, "cancel")
		return
	end
	if session.phase ~= "bite" then
		return
	end
	if os.clock() - session.biteAt > Config.FISHING.HOOK_WINDOW + HOOK_SLACK then
		endSession(player, "missed")
		return
	end
	local fish = session.fish
	if fish == nil then
		endSession(player, "missed")
		return
	end
	session.phase = "reeling"
	session.hookedAt = os.clock()
	session.seed = random:NextInteger(1, 2 ^ 30)
	session.barSize = Minigame.barSize(SkillsService.getLevel(player, "Fishing"))
	fishingEvent:FireClient(player, "hooked", session.seed, {
		speed = fish.speed,
		dart = fish.dart,
		pull = fish.pull,
	}, session.barSize)
	fishingEvent:FireAllClients("tug", player)
end

local function reel(player: Player, toggles: unknown)
	local session = sessions[player]
	if session == nil or session.phase ~= "reeling" then
		return
	end
	local fish = session.fish
	if fish == nil then
		endSession(player, "escaped")
		return
	end
	-- The presses: tick numbers, in order, not too many.
	if typeof(toggles) ~= "table" then
		endSession(player, "escaped")
		return
	end
	local list = toggles :: { any }
	if #list > Minigame.MAX_TOGGLES then
		endSession(player, "escaped")
		return
	end
	local clean: { number } = {}
	local last = -1
	for index = 1, #list do
		local at = list[index]
		if
			typeof(at) ~= "number"
			or at ~= math.floor(at)
			or at < last
			or at > Minigame.MAX_TICKS
		then
			endSession(player, "escaped")
			return
		end
		clean[index] = at
		last = at
	end
	local won, ticks = Minigame.replay(session.seed, {
		speed = fish.speed,
		dart = fish.dart,
		pull = fish.pull,
	}, session.barSize, clean)
	local elapsed = os.clock() - session.hookedAt
	if not won or elapsed < ticks * Minigame.TICK * REPLAY_SPEED_SLACK then
		endSession(player, "escaped")
		return
	end
	if
		InventoryService.spaceFor(player, fish.item) < 1
		or not InventoryService.give(player, fish.item, 1)
	then
		noticeRemote:FireClient(player, "Your bag is full. The fish slipped back into the water.")
		endSession(player, "escaped")
		return
	end
	SkillsService.grantXp(player, "Fishing", fish.xp)
	sessions[player] = nil
	fishingEvent:FireAllClients("caught", player, fish.item, session.bobber)
	fishingEvent:FireAllClients("ended", player, "caught")
end

local function onRequest(player: Player, kind: unknown, arg: unknown)
	if not RateLimiter.allow(player, "Fishing", 6, 6) then
		return
	end
	if kind == "cast" then
		cast(player, arg)
	elseif kind == "hook" then
		hook(player)
	elseif kind == "reel" then
		reel(player, arg)
	elseif kind == "cancel" then
		endSession(player, "cancel")
	end
end

-- Whether a player has a line in the water, for testing tools.
function FishingService.phaseOf(player: Player): string?
	local session = sessions[player]
	return if session then session.phase else nil
end

function FishingService.init()
	fishingEvent = Remotes.get("FishingEvent")
	noticeRemote = Remotes.get("Notice")
	Remotes.get("FishingRequest").OnServerEvent:Connect(onRequest)
end

function FishingService.start()
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
	-- Reel lines in when their fisher walks off, dies or puts the rod away.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		for player, session in sessions do
			local root = rootOf(player)
			if
				root == nil
				or not holdingRod(player)
				or (root.Position - session.bobber).Magnitude > Config.FISHING.LINE_LENGTH
			then
				endSession(player, "away")
			elseif
				session.phase == "reeling"
				and os.clock() - session.hookedAt > Minigame.MAX_TICKS * Minigame.TICK + 10
			then
				endSession(player, "escaped")
			end
		end
	end)
end

return FishingService
