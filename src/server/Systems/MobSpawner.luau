--!strict
-- MobSpawner: keeps parts of the map stocked with mobs.
--
-- In the place, each folder in Workspace > MobSpawns is an area:
--
--   MobSpawns
--     <area> (Folder)      attributes, all optional:
--       MobPoint (Part)      Mob = "Ghost", Mobs = 3
--       ElitePoint (Part)    Elite = "EliteGhost", EliteMin = 1, EliteMax = 2
--
-- An area keeps `Mobs` mobs alive, each at one of its MobPoints; one that
-- dies is back after its respawnTime (MobService/MobTypes), at a free point.
-- Elites come as a group of EliteMin to EliteMax at the ElitePoints; once
-- all of them are dead, the next group (a new roll) comes after their
-- respawnTime. Nothing appears right next to a player.
--
-- respawnTime is for one player fighting. The more players in the server are
-- fighting (MobService/Fighters), the sooner everything is back: from 30
-- seconds that makes 25 with two, 21 with three, 17 with five, 11 with ten.
-- It follows them while a mob is still on its way.
--
-- The points are only markers for Studio: move, copy or delete them there.
-- They're taken out of the running game.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.MobService.Fighters)
local MobService = require(script.Parent.MobService)

local FOLDER = "MobSpawns"
local GROUP = "World"
local CLEAR_OF_PLAYERS = 20 -- studs
local TRY_AGAIN = 4 -- seconds, when every free point has a player near it
local FASTER = 0.2 -- each player fighting after the first adds this much speed
local SHORTEST = 10 -- seconds: respawns never get faster than this
local TICK = 0.5

type Kind = {
	mob: string,
	points: { CFrame }, -- on the ground
	used: { [Model]: number }, -- which point each living one came from
}

type Area = {
	name: string,
	mobs: Kind,
	count: number,
	elites: Kind,
	eliteMin: number,
	eliteMax: number,
}

-- Something on its way back.
type Respawn = {
	base: number, -- seconds it takes with one player fighting
	left: number, -- share of the wait still to go, 1 to 0
	bring: () -> (),
}

local MobSpawner = {}

local areas: { Area } = {}
local random = Random.new()
-- Goes up when the spawns are switched off, so respawns still waiting then
-- don't happen.
local round = 0
local running = false
local waiting: { Respawn } = {}

local function numberOf(folder: Instance, name: string, default: number): number
	local value = folder:GetAttribute(name)
	return if typeof(value) == "number" then math.max(0, math.floor(value)) else default
end

local function textOf(folder: Instance, name: string, default: string): string
	local value = folder:GetAttribute(name)
	return if typeof(value) == "string" then value else default
end

local function groundUnder(marker: BasePart): CFrame
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { marker.Parent :: Instance }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(marker.Position, Vector3.new(0, -30, 0), params)
	local at = if hit then hit.Position else marker.Position
	local look = marker.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.01 then CFrame.lookAlong(at, flat.Unit) else CFrame.new(at)
end

local function pointsIn(folder: Instance, name: string): { CFrame }
	local points: { CFrame } = {}
	for _, marker in folder:GetDescendants() do
		if marker:IsA("BasePart") and marker.Name == name then
			table.insert(points, groundUnder(marker))
		end
	end
	return points
end

local function playerNear(at: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and (character:GetPivot().Position - at).Magnitude < CLEAR_OF_PLAYERS then
			return true
		end
	end
	return false
end

-- A random point nothing living came from and no player stands at.
local function freePoint(kind: Kind): number?
	local taken: { [number]: boolean } = {}
	for _, index in kind.used do
		taken[index] = true
	end
	local free: { number } = {}
	for index, point in kind.points do
		if not taken[index] and not playerNear(point.Position) then
			table.insert(free, index)
		end
	end
	return if #free > 0 then free[random:NextInteger(1, #free)] else nil
end

local function spawnOne(kind: Kind, current: number)
	if current ~= round then
		return
	end
	local index = freePoint(kind)
	if index == nil then
		task.delay(TRY_AGAIN, spawnOne, kind, current)
		return
	end
	local model = MobService.spawn(kind.mob, kind.points[index], GROUP, { respawn = false })
	if model then
		kind.used[model] = index
	end
end

local function spawnElites(area: Area)
	local most = math.min(area.eliteMax, #area.elites.points)
	for _ = 1, random:NextInteger(math.min(area.eliteMin, most), most) do
		spawnOne(area.elites, round)
	end
end

-- How long a respawn takes with this many players fighting.
function MobSpawner.respawnTime(base: number, fighters: number): number
	local speed = 1 + FASTER * math.max(0, fighters - 1)
	return math.max(math.min(base, SHORTEST), base / speed)
end

local function bringBack(typeName: string, bring: () -> ())
	table.insert(waiting, { base = MobService.respawnTime(typeName), left = 1, bring = bring })
end

-- Moves every respawn along by `passed` seconds.
local function advance(passed: number)
	local fighters = Fighters.count()
	for index = #waiting, 1, -1 do
		local respawn = waiting[index]
		respawn.left -= passed / MobSpawner.respawnTime(respawn.base, fighters)
		if respawn.left <= 0 then
			table.remove(waiting, index)
			respawn.bring()
		end
	end
end

local function onDied(model: Model)
	for _, area in areas do
		if area.mobs.used[model] then
			area.mobs.used[model] = nil
			bringBack(area.mobs.mob, function()
				spawnOne(area.mobs, round)
			end)
			return
		elseif area.elites.used[model] then
			area.elites.used[model] = nil
			if next(area.elites.used) == nil then
				bringBack(area.elites.mob, function()
					spawnElites(area)
				end)
			end
			return
		end
	end
end

-- Fills every area. Returns how many areas there are.
function MobSpawner.fill(): number
	if running then
		return #areas
	end
	running = true
	for _, area in areas do
		for _ = 1, math.min(area.count, #area.mobs.points) do
			spawnOne(area.mobs, round)
		end
		spawnElites(area)
	end
	return #areas
end

-- Takes every spawned mob away and stops new ones coming (/mobs off).
-- Returns how many were removed.
function MobSpawner.clear(): number
	running = false
	round += 1
	table.clear(waiting)
	for _, area in areas do
		table.clear(area.mobs.used)
		table.clear(area.elites.used)
	end
	return MobService.despawnGroup(GROUP)
end

function MobSpawner.start()
	local folder = Workspace:FindFirstChild(FOLDER)
	if folder == nil then
		return
	end
	for _, child in folder:GetChildren() do
		local eliteMin = numberOf(child, "EliteMin", 1)
		local area: Area = {
			name = child.Name,
			mobs = {
				mob = textOf(child, "Mob", "Ghost"),
				points = pointsIn(child, "MobPoint"),
				used = {},
			},
			count = numberOf(child, "Mobs", 3),
			elites = {
				mob = textOf(child, "Elite", "EliteGhost"),
				points = pointsIn(child, "ElitePoint"),
				used = {},
			},
			eliteMin = eliteMin,
			eliteMax = math.max(eliteMin, numberOf(child, "EliteMax", 2)),
		}
		table.insert(areas, area)
	end
	folder:Destroy()

	MobService.mobDied:connect(onDied)
	MobSpawner.fill()

	while true do
		advance(task.wait(TICK))
	end
end

return MobSpawner
