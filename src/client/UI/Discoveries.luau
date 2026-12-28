--!strict
-- Discoveries: the places you've found and your collection log, on this
-- client. The server keeps them (DiscoveryService).
--
--   Discoveries.start()     connect to the server (from a controller's start)
--   Discoveries.places()    { [landmarkId]: true } (Shared/World/Landmarks)
--   Discoveries.log()       { [itemId]: true } (Shared/Progression/CollectionLog)
--   Discoveries.changed     fires after either changes
--   Discoveries.happened    (kind, ...) news to show: "place", "region",
--                           "logged", "page"

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

type Found = { [string]: boolean }

local Discoveries = {}

Discoveries.changed = Signal.new() :: Signal.Signal<()>
Discoveries.happened = Signal.new() :: Signal.Signal<string, any, any>

local places: Found = {}
local log: Found = {}
local started = false

function Discoveries.start()
	if started then
		return
	end
	started = true
	Remotes.get("DiscoveryEvent").OnClientEvent:Connect(function(kind: unknown, a: any, b: any)
		if kind == "sync" and typeof(a) == "table" and typeof(b) == "table" then
			places, log = a, b
			Discoveries.changed:fire()
			return
		elseif kind == "place" and typeof(a) == "string" then
			places[a] = true
			Discoveries.changed:fire()
		end
		if typeof(kind) == "string" then
			Discoveries.happened:fire(kind, a, b)
		end
	end)
end

function Discoveries.places(): Found
	return places
end

function Discoveries.log(): Found
	return log
end

return Discoveries
