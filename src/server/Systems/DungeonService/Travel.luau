--!strict
-- Travel: the trip between the world and the dungeon's own place.
--
-- Each group gets a private server: a server id made up here and handed to
-- TeleportAsync, so only this group is ever sent to it. Roblox closes it
-- once they've all left. A teleport can fail; it's tried again for the
-- players still here, always to the same private server.

local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)

local LOOK_AGAIN = 60 -- seconds before looking for the dungeon's place again
local TRIES = 5
local RETRY_TIME = 1
local FLOODED_TIME = 15 -- too many teleports at once: Roblox asks for a longer wait
local GIVE_UP_TIME = 45 -- seconds they may still be here after a teleport began

type Trip = {
	placeId: number,
	options: TeleportOptions,
	tries: { [Player]: number },
	failed: (Player) -> (),
}

local Travel = {}

Travel.NEW = "new" -- a server: a fresh private one

local castleId: number? = nil
local lookedAt = -math.huge
local trips: { [Player]: Trip } = {}

-- The id of the dungeon's own place, or nil if there isn't one (or this is
-- Studio, where teleporting out of a test makes no sense). May yield.
function Travel.castlePlace(): number?
	if RunService:IsStudio() then
		return nil
	end
	if castleId or os.clock() - lookedAt < LOOK_AGAIN then
		return castleId
	end
	lookedAt = os.clock()
	local ok, err = pcall(function()
		local pages = AssetService:GetGamePlacesAsync() :: StandardPages
		while true do
			for _, place in pages:GetCurrentPage() :: { any } do
				if place.Name == Keep.NAME then
					castleId = place.PlaceId
				end
			end
			if castleId or pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	if not ok then
		warn(`[Dungeon] couldn't look up the "{Keep.NAME}" place: {err}`)
	end
	return castleId
end

local function giveUp(player: Player, trip: Trip)
	if trips[player] == trip then
		trips[player] = nil
		if player.Parent == Players then
			trip.failed(player)
		end
	end
end

local function go(players: { Player }, trip: Trip)
	for attempt = 1, TRIES do
		local here: { Player } = {}
		for _, player in players do
			if trips[player] == trip and player.Parent == Players then
				table.insert(here, player)
			end
		end
		if #here == 0 then
			return
		end
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(trip.placeId, here, trip.options)
		end)
		if ok then
			task.delay(GIVE_UP_TIME, function()
				for _, player in here do
					giveUp(player, trip)
				end
			end)
			return
		end
		warn(`[Dungeon] teleport failed (attempt {attempt}/{TRIES}): {err}`)
		task.wait(RETRY_TIME)
	end
	for _, player in players do
		giveUp(player, trip)
	end
end

-- Sends `players` to a place together; `data` arrives with them. `server` is
-- Travel.NEW for a server of their own, the JobId of a running one, or nil
-- for any. `failed` is called for anyone who's still here in the end. Yields
-- until the teleport has begun.
function Travel.send(
	players: { Player },
	placeId: number,
	data: { [string]: string },
	server: string?,
	failed: (Player) -> ()
)
	local options = Instance.new("TeleportOptions")
	if server == Travel.NEW then
		options.ReservedServerId = HttpService:GenerateGUID(false)
	elseif server then
		options.ServerInstanceId = server
	end
	options:SetTeleportData(data)
	local trip: Trip = { placeId = placeId, options = options, tries = {}, failed = failed }
	for _, player in players do
		trips[player] = trip
	end
	go(players, trip)
end

function Travel.start()
	-- (Accepted by Roblox, then failed for this player.)
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		local trip = trips[player]
		if trip == nil then
			return
		end
		local tries = (trip.tries[player] or 0) + 1
		trip.tries[player] = tries
		warn(`[Dungeon] teleport failed for a player ({result.Name}): {message}`)
		local flooded = result.Name == "Flooded"
		if tries >= TRIES or not (flooded or result.Name == "Failure") then
			giveUp(player, trip)
			return
		end
		task.wait(if flooded then FLOODED_TIME else RETRY_TIME)
		go({ player }, trip)
	end)
	Players.PlayerRemoving:Connect(function(player)
		trips[player] = nil
	end)
	if not RunService:IsStudio() then
		task.spawn(Travel.castlePlace) -- so it's known by the time someone's at the gate
	end
end

return Travel
