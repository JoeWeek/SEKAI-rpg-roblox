--!strict
-- SettingsService: saves each player's settings and keys with their account
-- (Menu -> Settings, Graphics and Controls), so they come back next time, on
-- every character and in the dungeon's own place.
--
-- The client asks for them once ("Load") and gets them as soon as the account
-- has loaded, which is before a character is picked. After a change it sends
-- the whole set back ("Save", settings). Settings only ever change what that
-- player sees, hears and presses, so nothing in them is trusted for gameplay;
-- they're still checked against Shared/PlayerSettings, which also caps how
-- much a client can store.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local PlayerDataService = require(script.Parent.PlayerDataService)

local SettingsService = {}

local event: RemoteEvent
-- Players who asked before their account had loaded.
local waiting: { [Player]: true } = {}

local function send(player: Player)
	local profile = PlayerDataService.getProfile(player)
	if profile then
		waiting[player] = nil
		event:FireClient(player, profile.settings)
	else
		waiting[player] = true
	end
end

local function onRequest(player: Player, kind: unknown, settings: unknown)
	if not RateLimiter.allow(player, "Settings", 2, 6) then
		return
	end
	if kind == "Load" then
		send(player)
	elseif kind == "Save" then
		local profile = PlayerDataService.getProfile(player)
		if profile then
			profile.settings = PlayerSettings.clean(settings)
		end
	end
end

function SettingsService.init()
	event = Remotes.get("SettingsEvent")
	Remotes.get("SettingsRequest").OnServerEvent:Connect(onRequest)
	PlayerDataService.profileLoaded:connect(function(player)
		if waiting[player] then
			send(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		waiting[player] = nil
	end)
end

return SettingsService
