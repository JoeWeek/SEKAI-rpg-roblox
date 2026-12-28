--!strict
-- Where things are in the first region, for the map (M), quest markers and
-- exploration rewards. Positions are world studs; the map picture
-- (art/region1-map.png, uploaded as IMAGE) covers MIN..MAX on X and Z.
--
--   LIST      places you discover by walking up to them: each pays the
--             Landmark activity once, and shows on the map from then on
--   VILLAGE   buildings that are always on the map once you zoom in
--   SPOTS     areas quests point at (ore rocks, fields, the ghosts' yard)
--
-- Move something in the place and its entry here has to follow, except the
-- NPCs: the server publishes where they really stand (see NpcService).

export type Landmark = {
	id: string,
	name: string,
	at: Vector3,
	radius: number, -- how close counts as being there (flat distance)
	level: number, -- what its XP grows with
	maxY: number?, -- places underground: higher than this doesn't count
}

export type Place = {
	id: string,
	name: string,
	at: Vector3,
}

export type Spot = {
	at: Vector3,
	radius: number, -- the marker hides once you're this close
}

local function landmark(
	id: string,
	name: string,
	at: Vector3,
	radius: number,
	level: number,
	maxY: number?
): Landmark
	return { id = id, name = name, at = at, radius = radius, level = level, maxY = maxY }
end

local LIST: { Landmark } = {
	landmark("Farm", "The Farm", Vector3.new(330, 10, 30), 60, 1),
	landmark("Windmill", "Windmill", Vector3.new(505, 18, -150), 45, 1),
	landmark("Orchard", "Orchard", Vector3.new(566, 16, -334), 55, 1),
	landmark("OldMill", "Old Mill", Vector3.new(-626, 12, 21), 50, 1),
	landmark("Cabin", "Woodcutter's Cabin", Vector3.new(-437, 36, -140), 45, 1),
	landmark("Shrine", "Forest Shrine", Vector3.new(-500, 64, -390), 45, 2),
	landmark("Pier", "Fishing Pier", Vector3.new(-311, 8, 565), 50, 1),
	landmark("Quarry", "The Quarry", Vector3.new(60, 66, -545), 70, 1),
	landmark("Cavern", "Mine Cavern", Vector3.new(60, 72, -706), 60, 2, 105),
	landmark("Pass", "Mountain Pass", Vector3.new(762, 20, -90), 50, 3),
	landmark("CastleGate", "Castle Gate", Vector3.new(342, 88, 505), 45, 3),
	landmark("Keep", "The Keep", Vector3.new(539, 114, 502), 45, 5),
	landmark("Chapel", "Ruined Chapel", Vector3.new(515, 92, 612), 40, 5),
	landmark("SummitGate", "Summit Gate", Vector3.new(705, 178, 704), 50, 5),
}

local VILLAGE: { Place } = {
	{ id = "GeneralStore", name = "General Store", at = Vector3.new(110, 10, -88) },
	{ id = "Blacksmith", name = "Blacksmith", at = Vector3.new(39, 10, -98) },
	{ id = "QuestBoard", name = "Quest Board", at = Vector3.new(-26, 9, 46) },
	{ id = "Yard", name = "Training Yard", at = Vector3.new(-10, 7, 204) },
	{ id = "Furnace", name = "Furnace", at = Vector3.new(-5, 67, -537) },
	{ id = "Inn", name = "Inn", at = Vector3.new(-44, 10, -102) },
	{ id = "TownHall", name = "Town Hall", at = Vector3.new(-96, 10, -41) },
	{ id = "Bank", name = "Bank", at = Vector3.new(-52, 10, 108) },
	{ id = "AuctionHouse", name = "Auction House", at = Vector3.new(50, 10, 114) },
	{ id = "GuildHall", name = "Guild Hall", at = Vector3.new(-50, 10, 186) },
	{ id = "Market", name = "Market", at = Vector3.new(138, 9, -1) },
	{ id = "TravelPost", name = "Travel Post", at = Vector3.new(-39, 10, -190) },
}

local SPOTS: { [string]: Spot } = {
	CopperRocks = { at = Vector3.new(60, 68, -545), radius = 70 },
	IronRocks = { at = Vector3.new(40, 66, -700), radius = 60 },
	Oaks = { at = Vector3.new(-400, 36, -110), radius = 45 },
	CornField = { at = Vector3.new(441, 10, 160), radius = 70 },
	WheatField = { at = Vector3.new(421, 14, -240), radius = 70 },
	AppleTrees = { at = Vector3.new(560, 16, -330), radius = 45 },
	BerryBushes = { at = Vector3.new(-425, 34, 180), radius = 60 },
	Blackberries = { at = Vector3.new(-430, 34, 210), radius = 70 },
	WildPlums = { at = Vector3.new(-457, 32, 300), radius = 55 },
	Elderberries = { at = Vector3.new(-602, 8, 7), radius = 45 },
	Lake = { at = Vector3.new(-311, 8, 590), radius = 50 },
	Ghosts = { at = Vector3.new(430, 90, 432), radius = 45 },
	Dummies = { at = Vector3.new(-4, 11, 204), radius = 8 },
	EliteGhosts = { at = Vector3.new(436, 90, 462), radius = 45 },
}

for _, entry in LIST do
	SPOTS[entry.id] = { at = entry.at, radius = math.min(entry.radius, 25) }
	table.freeze(entry)
end
for _, place in VILLAGE do
	SPOTS[place.id] = { at = place.at, radius = 14 }
	table.freeze(place)
end
for _, spot in SPOTS do
	table.freeze(spot)
end
table.freeze(LIST)
table.freeze(VILLAGE)
table.freeze(SPOTS)

local Landmarks = {
	-- The map picture's edges in world studs (north, -Z, is up).
	MIN = -800,
	MAX = 800,
	IMAGE = "rbxassetid://110174014908827",
	-- The RegionExplored activity's key once every place in LIST is found.
	REGION = "Region1",
	LIST = LIST,
	VILLAGE = VILLAGE,
}

function Landmarks.get(id: string): Landmark?
	for _, entry in LIST do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

function Landmarks.spot(id: string): Spot?
	return SPOTS[id]
end

-- Whether someone at `position` has reached `entry`.
function Landmarks.isAt(entry: Landmark, position: Vector3): boolean
	if entry.maxY and position.Y > entry.maxY then
		return false
	end
	local x, z = position.X - entry.at.X, position.Z - entry.at.Z
	return x * x + z * z <= entry.radius * entry.radius
end

-- Where a world position is on the map picture: 0..1 across and down.
-- Outside 0..1 it isn't on this map (inside the dungeon, for one).
function Landmarks.toMap(position: Vector3): Vector2
	local size = Landmarks.MAX - Landmarks.MIN
	return Vector2.new((position.X - Landmarks.MIN) / size, (position.Z - Landmarks.MIN) / size)
end

return Landmarks
