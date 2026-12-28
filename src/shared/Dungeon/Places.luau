--!strict
-- The places of the SEKAI experience, and how a server knows which one it is.
--
-- The village and everything round it is the start place. The castle dungeon
-- has a place of its own, so each group gets a private server. Both run the
-- same code from the repo; the dungeon's place is the one whose Workspace
-- has the attribute Dungeon = "Castle". The world finds it by its name
-- (Keep.NAME, "Castle Dungeon"), so its id isn't needed here.
--
-- While there's no such place, and always in Studio, the gate leads to a
-- copy of the dungeon in the same server instead (see DungeonService).

local Workspace = game:GetService("Workspace")

local Places = {}

Places.WORLD = 110962918207968

local ATTRIBUTE = "Dungeon"
local CASTLE = "Castle"

-- In a player's teleport data: where they were before, and the UserId of who
-- invited them to a party. (Anyone can fake teleport data, so it only picks
-- where they stand, and which party is asked whether it invited them.)
Places.CAME_FROM = "cameFrom"
Places.CASTLE_DUNGEON = "CastleDungeon"
Places.JOINS_PARTY = "joinsParty"

-- Whether this server is the castle dungeon's own place.
function Places.isDungeon(): boolean
	return Workspace:GetAttribute(ATTRIBUTE) == CASTLE
end

return table.freeze(Places)
