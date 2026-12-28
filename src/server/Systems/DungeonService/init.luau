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
-- Beating him pays XP at once and raises a chest with each player's own
-- coins and items (Rewards, Chest), and a gate lifts on the way out.
--
-- It's built in code (one file per room, with Lib/Masonry), so it can stand
-- in either of two places:
--   * its own place (Shared/Dungeon/Places), which is nothing but the
--     dungeon. Going in through the summit gate (Gate, Party) saves
--     everyone in the party and teleports them to a private server of it
--     (Travel); leaving saves and teleports back.
--   * a copy in the world's own server, far from the map, built when someone
--     goes in and gone once it's empty. That's what the gate leads to while
--     there's no such place and always in Studio, and what /dungeon uses.
--     Everyone inside shares one run.
--
-- What the client draws is in Client/Controllers (DungeonController,
-- PartyController, DungeonTripController, ChestController); the numbers both
-- follow are in Shared/Dungeon.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Masonry = require(script.Parent.Parent.Lib.Masonry)
local Prompt = require(script.Parent.Parent.Lib.Prompt)
local CastellanService = require(script.Parent.CastellanService)
local Arena = require(script.Parent.CastellanService.Arena)
local CombatService = require(script.Parent.CombatService)
local MobService = require(script.Parent.MobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Chest = require(script.Chest)
local Court = require(script.Court)
local Fittings = require(script.Fittings)
local Gate = require(script.Gate)
local Party = require(script.Party)
local Rewards = require(script.Rewards)
local Shackles = require(script.Shackles)
local Span = require(script.Span)
local Stair = require(script.Stair)
local Travel = require(script.Travel)

local AT = Vector3.new(-6000, 400, -6000) -- far from everything on the map
local GROUP = "Dungeon"
local WAVE_REST = 1.6 -- seconds between waves
local FIRE_REACH = 24 -- studs from the great fire's middle that it heals
local FIRE_HEAL = 0.2 -- share of your health it gives back each second
local FALL_AGAIN = 1.5 -- seconds before the same player can fall again
local SEEN_LATE = 0.05 -- seconds: what a player sees of a blade when we check it
local CHEST_WAIT = CastellanService.BODY_TIME + 0.8 -- after he falls, so his body is gone
local BLACK_TIME = 0.7 -- seconds for a player's screen to go black before a trip
local LEAVE_HOLD = 0.8 -- seconds to hold the key at a way out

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
local chests: { Chest.Chest } = {}
local ownPlace = false -- this server is the dungeon's own place
local spawnPad: SpawnLocation? = nil -- (there only)
local going: { [Player]: true } = {} -- on their way in or out, screen black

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
	if spawnPad then
		spawnPad.CFrame = built.court.respawn * CFrame.new(0, 0.5, 0)
	end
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
		if built.span.hasFallen(root.Position) then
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

-- Something to leave by, `at` a gateway.
local function wayOut(at: Vector3, parent: Instance)
	local prompt = Prompt.new(Prompt.spot(at, parent), Keep.NAME, "Leave", LEAVE_HOLD)
	prompt.Triggered:Connect(function(player)
		DungeonService.leave(player)
	end)
end

-- Raises a chest at `ground`; each player opens their own share of it.
local function raiseChest(ground: CFrame, parent: Instance)
	table.insert(
		chests,
		Chest.new(ground, parent, function(player, model)
			local loot = Rewards.open(player, (ground * CFrame.new(0, 1, 5)).Position)
			if loot then
				event:FireClient(player, "ChestOpened", model, loot)
			end
		end)
	)
end

-- He's beaten: XP now, then the chest where he stood guard, and the way out.
local function won()
	local built = rooms
	if built == nil then
		return
	end
	local party = 0
	for _ in visitors do
		party += 1
	end
	for player in visitors do
		Rewards.win(player, party)
	end
	task.wait(CHEST_WAIT)
	if rooms ~= built or not CastellanService.isBeaten() then
		return
	end
	raiseChest(CFrame.new(built.throne.center + Vector3.new(0, 0.25, 0)), built.folder)
	task.wait(Keep.CHEST.RISE)
	if rooms == built then
		built.throne.exit.open()
		wayOut(built.throne.exitAt, built.throne.folder)
	end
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
	for _, chest in chests do
		chest.destroy()
	end
	table.clear(chests)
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

-- Builds it and starts the run from room `from`. Yields.
local function open(from: number): Rooms
	building = true
	local built = build()
	building = false
	rooms = built
	wayOut(built.stair.backAt, built.folder)
	beat = RunService.Heartbeat:Connect(onBeat)
	startRun(built, from)
	return built
end

-- Going in and out ------------------------------------------------------------------

-- Turns a player's screen black and holds them still, for a trip.
local function hold(player: Player, title: string?)
	going[player] = true
	local _, root = partsOf(player)
	if root then
		root.Anchored = true
	end
	event:FireClient(player, "Depart", title)
end

-- The trip is over (or it failed): they can see and move again.
local function letGo(player: Player)
	going[player] = nil
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
	event:FireClient(player, "Arrived")
end

local function tell(player: Player, text: string)
	Remotes.get("Notice"):FireClient(player, text)
end

-- Saves everyone in `players` and sends those whose save worked to another
-- place (and `server`, see Travel.send). The others, and anyone Roblox can't
-- move, stay here. Yields.
local function travel(
	players: { Player },
	placeId: number,
	data: { [string]: string },
	server: string?
)
	local saved: { Player } = {}
	local left = #players
	for _, player in players do
		task.spawn(function()
			if PlayerDataService.saveNow(player) then
				table.insert(saved, player)
			elseif player.Parent == Players then
				letGo(player)
				tell(player, "Your progress couldn't be saved just now, so you stayed here.")
			end
			left -= 1
		end)
	end
	waitFor(function()
		return left == 0
	end)
	if #saved > 0 then
		Travel.send(saved, placeId, data, server, function(player)
			letGo(player)
			tell(player, "Couldn't travel right now. Try again in a moment.")
		end)
	end
end

-- Takes `player` into the copy of the dungeon in this server, building it
-- (or a fresh one, if the last run was won) as needed. `room` (1 to 5, for
-- testing) goes straight to that room and opens every gate before it. `back`
-- is where they come out again (default: where they are now). Yields.
function DungeonService.enter(player: Player, room: number?, back: CFrame?)
	while building do
		task.wait()
	end
	local _, root = partsOf(player)
	if root == nil then
		return
	end
	if rooms and not ownPlace and CastellanService.isBeaten() and not visitors[player] then
		-- A new run: whoever is still looking round the last one goes home.
		for other, home in table.clone(visitors) do
			visitors[other] = nil
			Rewards.settle(other)
			hold(other)
			task.spawn(function()
				placeAt(other, home)
				letGo(other)
			end)
		end
		close()
	end
	if not visitors[player] then
		visitors[player] = back or root.CFrame * CFrame.new(0, -3, 0)
	end
	local built: Rooms
	if rooms then
		built = rooms
		if room and room > stage then
			startRun(built, room)
		end
	else
		built = open(room or 1)
		if next(visitors) == nil then
			close() -- they left while it was being built
			return
		end
	end
	if visitors[player] then
		placeAt(player, if room then entranceOf(built, room) else checkpoint(built))
	end
end

-- A party goes in by the summit gate. True if that's to the dungeon's own
-- place, so they're leaving this server. Yields.
local function goIn(members: { Player }): boolean
	for _, member in members do
		hold(member, Keep.NAME)
	end
	task.wait(BLACK_TIME)
	local place = Travel.castlePlace()
	if place then
		travel(members, place, {}, Travel.NEW)
		return true
	end
	for _, member in members do
		task.spawn(function()
			DungeonService.enter(member, nil, Gate.outside())
			letGo(member)
		end)
	end
	return false
end

-- Moves `player` to another server of the world, where `host` invited them.
-- Yields.
local function follow(player: Player, server: string, host: number)
	hold(player)
	task.wait(BLACK_TIME)
	travel({ player }, Places.WORLD, { [Places.JOINS_PARTY] = tostring(host) }, server)
end

-- Takes `player` out again, with whatever their chest still held.
function DungeonService.leave(player: Player)
	local back: CFrame? = visitors[player]
	if back == nil or going[player] then
		return
	end
	Rewards.settle(player)
	hold(player)
	if ownPlace then
		task.wait(BLACK_TIME)
		travel({ player }, Places.WORLD, { [Places.CAME_FROM] = Places.CASTLE_DUNGEON })
		return
	end
	visitors[player] = nil
	task.wait(BLACK_TIME)
	placeAt(player, back)
	letGo(player)
	if next(visitors) == nil and not building then
		close()
	end
end

-- Testing: puts `player` at the summit gate. False if there isn't one here.
function DungeonService.toGate(player: Player): boolean
	local outside = Gate.outside()
	if outside then
		placeAt(player, outside)
	end
	return outside ~= nil
end

-- Testing: the party window with the other seats filled, or (`invite`) an
-- invitation. False if there's no gate here.
function DungeonService.sampleParty(player: Player, invite: boolean): boolean
	if not Gate.outside() then
		return false
	end
	if invite then
		Party.sampleInvite(player)
	else
		Party.sample(player)
	end
	return true
end

-- Testing: a chest in front of `player`, with one of everything or (with
-- `ordinary`) what an ordinary clear pays.
function DungeonService.sampleChest(player: Player, ordinary: boolean)
	local _, root = partsOf(player)
	if root then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character :: any }
		local ahead = root.Position + root.CFrame.LookVector * Vector3.new(1, 0, 1) * 13
		local hit = Workspace:Raycast(ahead, Vector3.new(0, -30, 0), params)
		local ground = if hit then hit.Position else ahead - Vector3.new(0, 3, 0)
		for _, chest in chests do
			chest.destroy()
		end
		table.clear(chests)
		Rewards.sample(player, ordinary)
		raiseChest(
			CFrame.lookAlong(ground, -root.CFrame.LookVector * Vector3.new(1, 0, 1))
				* CFrame.Angles(0, math.pi, 0),
			Workspace
		)
	end
end

function DungeonService.init()
	event = Remotes.get("DungeonEvent")
	ownPlace = Places.isDungeon()
	if ownPlace then
		Players.CharacterAutoLoads = false -- until there's something to stand on
	end
	Party.init()
	Rewards.init()
	CastellanService.beaten:connect(won)
end

-- Someone who died, or just came: to the start, or to the great fire.
local function onCharacter(player: Player, character: Model)
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.5) -- after Roblox has put them at their spawn point
	local built = rooms
	if visitors[player] and built and player.Character == character and not going[player] then
		local at = checkpoint(built)
		if (character:GetPivot().Position - at.Position).Magnitude > 12 then
			placeAt(player, at)
		end
	end
end

-- The dungeon's own place: it's there from the start, and everyone in the
-- server is in it.
local function startOwnPlace()
	-- (Someone who joined this place by itself, not through the gate.)
	local public = game.PrivateServerId == "" and not RunService:IsStudio()
	local built = open(1)
	local pad = Instance.new("SpawnLocation")
	pad.Name = "Start"
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanQuery = false
	pad.Transparency = 1
	pad.Neutral = true
	pad.Duration = 0
	pad.Size = Vector3.new(10, 1, 10)
	pad.CFrame = checkpoint(built) * CFrame.new(0, 0.5, 0)
	pad.Parent = built.folder
	spawnPad = pad

	local function came(player: Player)
		if public then
			task.spawn(Travel.send, { player }, Places.WORLD, {}, nil, function(stuck: Player)
				stuck:Kick("This dungeon is entered through the gate on the castle's summit.")
			end)
			return
		end
		visitors[player] = built.stair.start
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
	end
	Players.CharacterAutoLoads = true
	Players.PlayerAdded:Connect(came)
	for _, player in Players:GetPlayers() do
		came(player)
		if not public then
			task.spawn(player.LoadCharacterAsync, player)
		end
	end
end

-- In the dungeon, or on the way in or out.
local function isBusy(player: Player): boolean
	if visitors[player] or going[player] then
		return true
	end
	return false
end

-- The world: the summit gate, and whoever comes back through it.
local function startWorld()
	local function watch(player: Player)
		-- Back from the dungeon's own place: they start at the gate.
		local data = player:GetJoinData().TeleportData
		local returning = typeof(data) == "table"
			and (data :: any)[Places.CAME_FROM] == Places.CASTLE_DUNGEON
		player.CharacterAdded:Connect(function(character)
			if returning then
				returning = false
				character:WaitForChild("HumanoidRootPart", 10)
				task.wait(0.5)
				local outside = Gate.outside()
				while outside == nil and player.Character == character do
					task.wait(0.2) -- the server has only just started
					outside = Gate.outside()
				end
				if outside and player.Character == character then
					placeAt(player, outside)
				end
			else
				onCharacter(player, character)
			end
		end)
	end
	local function came(player: Player)
		watch(player)
		task.spawn(Party.arrived, player)
	end
	Players.PlayerAdded:Connect(came)
	for _, player in Players:GetPlayers() do
		came(player)
	end
	local door = Gate.start(Party.atDoor)
	if door then
		Party.start(door, {
			enter = goIn,
			follow = follow,
			busy = isBusy,
		})
	end
end

function DungeonService.start()
	Travel.start()
	Players.PlayerRemoving:Connect(function(player)
		cutAt[player] = nil
		fellAt[player] = nil
		going[player] = nil
		if visitors[player] then
			visitors[player] = nil
			if next(visitors) == nil and not ownPlace and not building then
				close()
			end
		end
	end)
	if ownPlace then
		startOwnPlace()
	else
		startWorld()
	end
end

return DungeonService
