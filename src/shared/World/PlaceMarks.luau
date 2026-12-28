--!strict
-- The places that get a floating marker in the world (client UI/PlaceMarkers)
-- and what a character has to do first:
--
--   npc       talk to the NPC who works there
--   place     find it (Landmarks.LIST, DiscoveryService)
--   feature   reach the level the feature opens at (Config.UNLOCK_LEVELS)
--
-- Only places with something to do there are in here. Names and positions
-- come from Landmarks, so an id has to be in its LIST or VILLAGE. The icons
-- are the cells of one picture (art/place-icons), left to right and down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)

export type Mark = {
	id: string,
	name: string,
	icon: number, -- its cell in the picture, from 0
	at: Vector3, -- where it floats: over the roof
	near: number, -- gone once you're this close (flat distance)
	far: number, -- and beyond this
	-- "Inside" only shows while you're in the village, "Outside" only while
	-- you're not (one house stands for all of it from out there).
	village: ("Inside" | "Outside")?,
	npc: string?,
	place: string?,
	feature: Types.Feature?,
}

local ANY = math.huge

local names: { [string]: string } = { Village = "The Village" }
local spots: { [string]: Vector3 } = { Village = Vector3.new(0, 0, 10) }
for _, list in { Landmarks.LIST, Landmarks.VILLAGE } :: { { any } } do
	for _, entry in list do
		names[entry.id] = entry.name
		spots[entry.id] = entry.at
	end
end

local function mark(id: string, icon: number, height: number, near: number, more: any): Mark
	local spot = spots[id]
	return table.freeze({
		id = id,
		name = names[id],
		icon = icon,
		at = Vector3.new(spot.X, height, spot.Z),
		near = near,
		far = more.far or ANY,
		village = more.village,
		npc = more.npc,
		place = more.place,
		feature = more.feature,
	})
end

local LIST: { Mark } = {
	mark("Village", 0, 50, 0, { village = "Outside" }),
	mark("Blacksmith", 1, 31, 22, { village = "Inside", npc = "Smith" }),
	mark("GeneralStore", 2, 43, 22, { village = "Inside", npc = "Storekeeper" }),
	mark("AuctionHouse", 3, 48, 28, { village = "Inside", feature = "AuctionHouse" }),
	mark("QuestBoard", 4, 21, 14, { village = "Inside", feature = "DailyQuests" }),
	mark("Yard", 5, 21, 26, { village = "Inside", npc = "CombatTrainer" }),
	-- Inside the quarry's own circle, so only from close by.
	mark("Furnace", 6, 84, 16, { far = 220, npc = "Smith" }),
	mark("Farm", 7, 38, 45, { place = "Farm" }),
	mark("Cabin", 8, 58, 40, { place = "Cabin" }),
	mark("Pier", 9, 22, 35, { place = "Pier" }),
	mark("Quarry", 10, 92, 60, { place = "Quarry" }),
	mark("Cavern", 11, 96, 60, { far = 260, place = "Cavern" }),
	mark("CastleGate", 12, 114, 45, { place = "CastleGate" }),
	mark("SummitGate", 13, 224, 45, { place = "SummitGate" }),
}
table.freeze(LIST)

local PlaceMarks = {
	LIST = LIST,
	IMAGE = "rbxassetid://81945730803327",
	ICON_SIZE = 128, -- pixels a cell
	ICON_COLUMNS = 4,
}

-- How far from its middle the village reaches.
local VILLAGE_RADIUS = 290

function PlaceMarks.inVillage(position: Vector3): boolean
	local middle = spots.Village
	return Vector2.new(position.X - middle.X, position.Z - middle.Z).Magnitude < VILLAGE_RADIUS
end

-- Whether a character of this level, who has found `places` and met the NPCs
-- in `met`, gets this marker.
function PlaceMarks.isUnlocked(
	entry: Mark,
	places: { [string]: boolean },
	met: { [string]: boolean },
	level: number
): boolean
	if entry.npc then
		return met[entry.npc] == true
	elseif entry.place then
		return places[entry.place] == true
	elseif entry.feature then
		return CharLevel.isUnlocked(level, entry.feature)
	end
	return true
end

return PlaceMarks
