--!strict
-- SpawnService: puts players' bodies in the world, and back in it a few
-- seconds after they die (Players.RespawnTime).
--
-- Roblox would do that by itself, but from the moment someone joins. Here
-- nobody has a body until they've picked a character in the main menu, so
-- CharacterAutoLoads is off and everything goes through
--
--   SpawnService.spawn(player)    into the world (a fresh body if they had
--                                 one), and keeps them in it from then on
--   SpawnService.remove(player)   out of it, back to the menu
--
-- Everyone gets the same body, dressed like their own avatar (see
-- Shared/AvatarLook). Their avatar is read as they join, while the main
-- menu is up, so picking a character doesn't have to wait for it.
--
-- The dungeon's own place has nothing to stand on until it's built:
-- DungeonService calls holdBack() first and open() once it is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AvatarLook = require(ReplicatedStorage.Shared.AvatarLook)

local LOOK_INTERVAL = 0.25 -- seconds between looks at who needs a new body
local AVATAR_TIME = 6 -- seconds a body waits for the player's avatar at most

local SpawnService = {}

-- Players who should be in the world.
local inWorld: { [Player]: true } = {}
-- Players whose body Roblox is making right now.
local loading: { [Player]: true } = {}
-- os.clock() when they were first seen without a living body.
local downSince: { [Player]: number } = {}
local held = false
-- Everyone's avatar on the standard body, once Roblox has told us.
local looks: { [Player]: HumanoidDescription } = {}
local reading: { [Player]: true } = {}

-- Reads the player's avatar, unless that's done or on its way.
local function readLook(player: Player)
	if looks[player] or reading[player] then
		return
	end
	reading[player] = true
	local look = AvatarLook.describeAsync(AvatarLook.idOf(player))
	reading[player] = nil
	if look and player.Parent == Players then
		looks[player] = look
	end
end

-- What their next body is made from. If their avatar can't be read, they're
-- someone plain, and the next body tries again.
local function lookFor(player: Player): HumanoidDescription
	task.spawn(readLook, player)
	local giveUp = os.clock() + AVATAR_TIME
	while not looks[player] and reading[player] and os.clock() < giveUp do
		task.wait()
	end
	local look = looks[player]
	if look then
		return look
	end
	warn(`[Spawn] couldn't read {player.Name}'s avatar, using a plain one`)
	return AvatarLook.plain()
end

local function isUp(player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return character ~= nil
		and character.Parent ~= nil
		and character:FindFirstChild("HumanoidRootPart") ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
end

local function load(player: Player)
	if loading[player] then
		return
	end
	loading[player] = true
	downSince[player] = nil
	local look = lookFor(player)
	local ok, err = pcall(function()
		player:LoadCharacterWithHumanoidDescriptionAsync(look)
	end)
	local character = player.Character
	if ok and character then
		AvatarLook.tidy(character)
	end
	loading[player] = nil
	if not ok and player.Parent == Players then
		warn(`[Spawn] couldn't make {player.Name}'s body, trying again: {err}`)
	end
	if not inWorld[player] then
		SpawnService.remove(player) -- they went back to the menu meanwhile
	end
end

-- Yields until the body is there (or has failed; it's tried again).
function SpawnService.spawn(player: Player)
	if player.Parent ~= Players then
		return
	end
	inWorld[player] = true
	if not held then
		load(player)
	end
end

function SpawnService.remove(player: Player)
	inWorld[player] = nil
	downSince[player] = nil
	local character = player.Character
	if character then
		player.Character = nil
		character:Destroy()
	end
end

-- Nobody gets a body until open() is called. Call from init().
function SpawnService.holdBack()
	held = true
end

function SpawnService.open()
	held = false
	for player in inWorld do
		task.spawn(load, player)
	end
end

function SpawnService.init()
	Players.CharacterAutoLoads = false
end

function SpawnService.start()
	Players.PlayerRemoving:Connect(function(player)
		inWorld[player] = nil
		downSince[player] = nil
		looks[player] = nil
	end)
	Players.PlayerAdded:Connect(readLook)
	for _, player in Players:GetPlayers() do
		task.spawn(readLook, player)
	end
	-- Anyone in the world without a living body (dead, fallen out of the
	-- map, or Roblox failed to make one) gets a new one after a moment.
	while true do
		task.wait(LOOK_INTERVAL)
		if held then
			continue
		end
		local now = os.clock()
		for player in inWorld do
			if loading[player] then
				continue
			elseif isUp(player) then
				downSince[player] = nil
			elseif downSince[player] == nil then
				downSince[player] = now
			elseif now - downSince[player] >= Players.RespawnTime then
				task.spawn(load, player)
			end
		end
	end
end

return SpawnService
