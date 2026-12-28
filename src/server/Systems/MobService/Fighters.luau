--!strict
-- Fighters: which players are fighting right now, anywhere in this server.
-- Hitting a mob (or the boss) counts, and so does being attacked by one,
-- dodged or not. MobSpawner uses it to bring mobs back faster when more
-- players are at it.

local Players = game:GetService("Players")

-- Still fighting this many seconds after the last blow either way.
local STILL_FIGHTING = 10

local Fighters = {}

local lastBlow: { [Player]: number } = {} -- os.clock()

function Fighters.mark(player: Player)
	lastBlow[player] = os.clock()
end

function Fighters.count(): number
	local now = os.clock()
	local count = 0
	for player, at in lastBlow do
		if player.Parent ~= Players or now - at > STILL_FIGHTING then
			lastBlow[player] = nil
		else
			count += 1
		end
	end
	return count
end

return Fighters
