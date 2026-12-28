--!strict
-- DungeonService: the castle dungeon, from the gatehouse stair to the
-- Castellan's throne hall.
--
--   Stair     three flights, a Ghost on each landing
--   Shackles  two waves of 3 Ghosts, then an Elite Ghost
--   Span      a broken bridge with swinging blades, 3 Ghosts across it
--   Court     two Elite Ghosts; the great fire lights once they're down
--   Throne    Castellan Morvane (CastellanService)
--
-- Each room's gate lifts when it's cleared. If you die you come back at the
-- start, or beside the great fire once it burns; that fire also heals
-- anyone standing by it. Falling off the bridge costs a share of your
-- health and puts you back at its start.
--
-- It's built in code (one file per room, with Lib/Masonry), so the same
-- code can put it in a place of its own. For now it's built far from the map
-- the first time someone goes in (/dungeon in Studio, see DevCommands), and
-- nothing in the live game leads to it. It's one run for everyone in it, and
-- it goes away once it's empty.
--
-- What the client draws is in Client/Controllers/DungeonController; the
-- numbers both follow are in Shared/Dungeon/Keep.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Masonry = require(script.Parent.Parent.Lib.Masonry)
local CastellanService = require(script.Parent.CastellanService)
local Arena = require(script.Parent.CastellanService.Arena)
local CombatService = require(script.Parent.CombatService)
local MobService = require(script.Parent.MobService)
local Court = require(script.Court)
local Fittings = require(script.Fittings)
local Shackles = require(script.Shackles)
local Span = require(script.Span)
local Stair = require(script.Stair)

local AT = Vector3.new(-6000, 400, -6000) -- far from everything on the map
local GROUP = "Dungeon"
local WAVE_REST = 1.6 -- seconds between waves
local FIRE_REACH = 24 -- studs from the great fire's middle that it heals
local FIRE_HEAL = 0.2 -- share of your health it gives back each second
local FALL_AGAIN = 1.5 -- seconds before the same player can fall again
local SEEN_LATE = 0.05 -- seconds: what a player sees of a blade when we check it

type Rooms = {
	folder: Folder,
	stair: Stair.Stair,
	shackles: Shackles.Shackles,
	span: Span.Span,
	court: Court.Court,
	throne: Arena.Arena,
}

local DungeonService = {}

local event: RemoteEvent
local rooms: Rooms? = nil
local building = false
local stage = 1 -- the room being fought in (Keep.ROOMS)
local run: thread? = nil
local fireBurns = false
local beat: RBXScriptConnection? = nil
-- Players in the dungeon, and where they came from.
local visitors: { [Player]: CFrame } = {}
local cutAt: { [Player]: number } = {} -- when a blade last got them
local fellAt: { [Player]: number } = {}

-- Players ------------------------------------------------------------------------

local function partsOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

local function placeAt(player: Player, ground: CFrame)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	-- Load that part of the world for them first (it may be far away).
	pcall(function()
		player:RequestStreamAroundAsync(ground.Position, 5)
	end)
	if character.Parent then
		character:PivotTo(ground * CFrame.new(0, 4, 0))
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Where a player who died comes back.
local function checkpoint(built: Rooms): CFrame
	return if fireBurns then built.court.respawn else built.stair.start
end

-- Whether anyone alive is between `near` and `far` studs into the room that
-- starts at `entrance` (its frame faces the way you walk).
local function someoneIn(entrance: CFrame, near: number, far: number): boolean
	for player in visitors do
		local _, root = partsOf(player)
		if root then
			local along = -entrance:PointToObjectSpace(root.Position).Z
			if along >= near and along <= far then
				return true
			end
		end
	end
	return false
end

local function waitFor(check: () -> boolean)
	while not check() do
		task.wait(0.2)
	end
end

-- Fighting ------------------------------------------------------------------------

-- Spawns one mob at each spot and waits until they're all beaten.
local function fight(mob: string, spots: { CFrame }, hunts: boolean)
	local left: { Model } = {}
	for _, spot in spots do
		local model = MobService.spawn(mob, spot, GROUP, { respawn = false, hunts = hunts })
		if model then
			table.insert(left, model)
		end
	end
	waitFor(function()
		for _, model in left do
			if MobService.isAlive(model) then
				return false
			end
		end
		return true
	end)
end

local function lightFire(built: Rooms, quiet: boolean?)
	if fireBurns then
		return
	end
	fireBurns = true
	built.court.fire.set(true)
	if quiet then
		return
	end
	event:FireAllClients("FireLit", built.court.fire.part)
	for player in visitors do
		local humanoid = partsOf(player)
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
		end
	end
end

-- The run itself, a room at a time, from room `from`.
local function play(built: Rooms, from: number)
	local stair, shackles, span, court = built.stair, built.shackles, built.span, built.court
	stage = from
	if stage <= 1 then
		fight("Ghost", stair.ghosts, false)
		stage = 2
	end
	stair.gate.open(from > 1)

	if stage <= 2 then
		waitFor(function()
			return someoneIn(shackles.entrance, 22, 140)
		end)
		for _, wave in shackles.waves do
			fight("Ghost", wave, true)
			task.wait(WAVE_REST)
		end
		fight("EliteGhost", { shackles.elite }, true)
		stage = 3
	end
	shackles.gate.open(from > 2)

	if stage <= 3 then
		waitFor(function()
			return someoneIn(span.start, 0, 190)
		end)
		fight("Ghost", span.ghosts, false)
		stage = 4
	end
	span.gate.open(from > 3)

	if stage <= 4 then
		waitFor(function()
			return someoneIn(court.entrance, 12, 116)
		end)
		fight("EliteGhost", court.elites, true)
		lightFire(built)
		task.wait(1)
		stage = 5
	else
		lightFire(built, true)
	end
	CastellanService.open(built.throne)
	court.gate.open(from > 4)
end

local function startRun(built: Rooms, from: number)
	if run then
		task.cancel(run)
		run = nil
	end
	MobService.despawnGroup(GROUP)
	run = task.spawn(play, built, from)
end

-- What's going on all the time ------------------------------------------------------

local function fell(player: Player, humanoid: Humanoid, built: Rooms, now: number)
	-- (Their own computer may still say they're falling for a moment.)
	if now - (fellAt[player] or 0) < FALL_AGAIN then
		return
	end
	fellAt[player] = now
	-- It hurts, but never kills.
	humanoid.Health = math.max(1, humanoid.Health - humanoid.MaxHealth * Keep.FALL_SHARE)
	event:FireClient(player, "Fell")
	local character = player.Character
	if character then
		character:PivotTo(built.span.start * CFrame.new(0, 4, 0))
	end
end

local function cutBy(
	blade: Fittings.Blade,
	player: Player,
	root: BasePart,
	seen: number,
	now: number
)
	local numbers = Keep.BLADE
	local offset = root.Position - blade.pivot
	-- (The dungeon is never turned, so a blade swings along the world's x.)
	if math.abs(offset.Z) > numbers.THICK then
		return
	end
	local angle = Keep.bladeAngle(blade.period, blade.offset, seen)
	local middle = Vector3.new(math.sin(angle), -math.cos(angle), 0) * numbers.LENGTH
	if Vector3.new(offset.X - middle.X, offset.Y - middle.Y, 0).Magnitude > numbers.REACH then
		return
	end
	if now - (cutAt[player] or 0) < numbers.AGAIN then
		return
	end
	if CombatService.damagePlayer(player, numbers.DAMAGE) > 0 then
		cutAt[player] = now
		local heading = Keep.bladeHeading(blade.period, blade.offset, seen)
		event:FireClient(
			player,
			"Shoved",
			root.Position + Vector3.new(heading * numbers.SHOVE, 0, 0),
			numbers.SHOVE_TIME
		)
	end
end

local function onBeat(dt: number)
	local built = rooms
	if built == nil then
		return
	end
	local now = os.clock()
	local seen = Workspace:GetServerTimeNow() - SEEN_LATE
	local fire = built.court.fire.part.Position
	for player in visitors do
		local humanoid, root = partsOf(player)
		if humanoid == nil or root == nil then
			continue
		end
		if root.Position.Y < built.span.fallBelow then
			fell(player, humanoid, built, now)
			continue
		end
		for _, blade in built.span.blades do
			cutBy(blade, player, root, seen, now)
		end
		if fireBurns and humanoid.Health < humanoid.MaxHealth then
			local offset = root.Position - fire
			if Vector3.new(offset.X, 0, offset.Z).Magnitude < FIRE_REACH then
				humanoid.Health = math.min(
					humanoid.MaxHealth,
					humanoid.Health + humanoid.MaxHealth * FIRE_HEAL * dt
				)
			end
		end
	end
end

-- Building it -----------------------------------------------------------------------

local function build(): Rooms
	local folder = Instance.new("Folder")
	folder.Name = "Dungeon"
	folder.Parent = Workspace
	local function room(name: string): Folder
		task.wait() -- a room at a time, so the server doesn't stall
		local made = Instance.new("Folder")
		made.Name = name
		made.Parent = folder
		return made
	end

	local stair = Stair.build(Masonry.new(room("Stair"), CFrame.new(AT)))
	local shackles = Shackles.build(Masonry.new(room("Shackles"), stair.exit))
	local span = Span.build(Masonry.new(room("Span"), shackles.exit))
	local court = Court.build(Masonry.new(room("Court"), span.exit))
	local throne = Arena.build(court.exit.Position, room("Throne"))

	-- One box round all of it, for the light and the echo inside.
	local zone = Instance.new("Part")
	zone.Name = "Zone"
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	local length = math.abs(throne.center.Z - AT.Z) + 100
	zone.Size = Vector3.new(180, 260, length)
	zone.CFrame = CFrame.new(AT.X, AT.Y + 40, AT.Z + 10 - length / 2)
	CollectionService:AddTag(zone, Keep.TAGS.ZONE)
	zone.Parent = folder

	return {
		folder = folder,
		stair = stair,
		shackles = shackles,
		span = span,
		court = court,
		throne = throne,
	}
end

local function close()
	if run then
		task.cancel(run)
		run = nil
	end
	if beat then
		beat:Disconnect()
		beat = nil
	end
	CastellanService.close()
	MobService.despawnGroup(GROUP)
	local built = rooms
	if built then
		built.folder:Destroy()
		rooms = nil
	end
	table.clear(cutAt)
	table.clear(fellAt)
	fireBurns = false
	stage = 1
end

local function entranceOf(built: Rooms, room: number): CFrame
	if room == 1 then
		return built.stair.start
	elseif room == 2 then
		return built.shackles.entrance
	elseif room == 3 then
		return built.span.start
	elseif room == 4 then
		return built.court.entrance
	end
	return built.throne.entrance
end

-- Takes `player` into the dungeon, building it (or a fresh one, if the last
-- run was won) as needed. `room` (1 to 5, for testing) goes straight to that
-- room and opens every gate before it. Yields.
function DungeonService.enter(player: Player, room: number?)
	local _, root = partsOf(player)
	if root == nil or building then
		return
	end
	if not visitors[player] then
		visitors[player] = root.CFrame
	end
	if rooms and CastellanService.isBeaten() then
		close()
	end
	local built: Rooms
	if rooms then
		built = rooms
		if room and room > stage then
			startRun(built, room)
		end
	else
		building = true
		built = build()
		building = false
		rooms = built
		if next(visitors) == nil then
			close() -- they left while it was being built
			return
		end
		beat = RunService.Heartbeat:Connect(onBeat)
		startRun(built, room or 1)
	end
	placeAt(player, if room then entranceOf(built, room) else checkpoint(built))
end

-- Brings `player` back to where they were.
function DungeonService.leave(player: Player)
	local back: CFrame? = visitors[player]
	if back == nil then
		return
	end
	visitors[player] = nil
	placeAt(player, back * CFrame.new(0, -3, 0))
	if next(visitors) == nil then
		close()
	end
end

function DungeonService.init()
	event = Remotes.get("DungeonEvent")
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		if not visitors[player] then
			return
		end
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.5) -- after Roblox has put them at their spawn point
		local built = rooms
		if visitors[player] and built and player.Character == character then
			placeAt(player, checkpoint(built))
		end
	end)
end

function DungeonService.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		cutAt[player] = nil
		fellAt[player] = nil
		if visitors[player] then
			visitors[player] = nil
			if next(visitors) == nil then
				close()
			end
		end
	end)
end

return DungeonService
