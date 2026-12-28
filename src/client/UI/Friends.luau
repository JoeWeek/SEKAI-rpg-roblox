--!strict
-- Friends: the player's Roblox friends who are online, and Roblox's own
-- invitations for the ones who aren't playing.
--
--   Friends.online()           who's online now (yields; kept for 30 seconds)
--   Friends.isFriend(player)   for someone in this server (yields once each)
--   Friends.invite(userId?)    Roblox's invitation to one friend, or its list
--                              of all of them. Yields until it's on screen;
--                              false if this player can't invite here
--
-- Someone who accepts one of those joins this server, and the server then
-- gives them the party's invitation (DungeonService/Party.arrived).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)

export type Friend = {
	id: number,
	name: string,
	playing: boolean, -- in another server of the world
}

local KEEP_TIME = 30 -- seconds; Roblox doesn't look more often either

local player = Players.LocalPlayer

local Friends = {}

local list: { Friend } = {}
local readAt = -math.huge
local known: { [number]: boolean } = {}

function Friends.online(): { Friend }
	if os.clock() - readAt < KEEP_TIME then
		return list
	end
	local ok, found = pcall(player.GetFriendsOnlineAsync, player)
	if not ok then
		return list
	end
	readAt = os.clock()
	list = {}
	for _, friend: any in found :: { any } do
		if typeof(friend.VisitorId) == "number" then
			known[friend.VisitorId] = true
			table.insert(list, {
				id = friend.VisitorId,
				name = friend.DisplayName or friend.UserName or "Friend",
				playing = friend.PlaceId == Places.WORLD and friend.GameId ~= game.JobId,
			})
		end
	end
	return list
end

function Friends.isFriend(other: Player): boolean
	local cached = known[other.UserId]
	if cached ~= nil then
		return cached
	end
	local ok, friends = pcall(player.IsFriendsWithAsync, player, other.UserId)
	if not ok then
		return false
	end
	known[other.UserId] = friends
	return friends
end

function Friends.invite(userId: number?): boolean
	local ok, allowed = pcall(function()
		return if userId
			then SocialService:CanSendGameInviteAsync(player, userId)
			else SocialService:CanSendGameInviteAsync(player)
	end)
	if not ok or not allowed then
		return false
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.LaunchData = `{PartyRules.LAUNCH}{player.UserId}`
	if userId then
		options.InviteUser = userId
	end
	return (pcall(function()
		SocialService:PromptGameInvite(player, options)
	end))
end

return Friends
