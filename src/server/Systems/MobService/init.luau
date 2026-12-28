--!strict
-- MobService: spawns enemies, tracks their health, decides kills and hands
-- out Combat XP and drops, respawns them, and runs their attacks. Mobs that
-- move (MobTypes `walk`) are steered by Walker.
--
-- Enemies live in Workspace.Mobs (combat hitboxes only look there).
-- Health changes only through MobService.damage, which only server code
-- calls (CombatService, after its own hit check).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local SkillsService = require(script.Parent.SkillsService)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Fighters = require(script.Fighters)
local MobBuilder = require(script.MobBuilder)
local MobModels = require(script.MobModels)
local MobTypes = require(script.MobTypes)
local Walker = require(script.Walker)

-- Extras for one spawned mob. They stick to it: a mob that respawns comes
-- back with the same options.
export type SpawnOptions = {
	respawn: boolean?, -- false: gone for good once it dies (default true)
	healthScale: number?, -- times the type's maxHealth (default 1)
	leash: number?, -- how far it may go from where it spawned (mobs that walk)
	-- Mobs that walk: goes for anyone it can see, from any part of the room,
	-- and doesn't give up (the dungeon's waves).
	hunts: boolean?,
}

type MobState = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	typeName: string,
	group: string?, -- who spawned it, so a whole group can be removed at once
	options: SpawnOptions,
	def: MobTypes.MobType,
	groundCFrame: CFrame,
	rootOffset: CFrame, -- root relative to groundCFrame
	alive: boolean,
	damageTaken: number, -- multiplies damage it takes (MobService.setDamageTaken)
	damageBy: { [Player]: number },
	lastHitAt: number,
	nextAttackAt: number,
	attacking: boolean,
	walker: Walker.Walker?,
}

local AI_INTERVAL = 0.2
local TURN_DOT = math.cos(math.rad(6))
local FADE = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- A swing reaches this far above and below the mob's middle.
local STRIKE_HEIGHT = 9
-- How far a mob spawned with `hunts` notices players.
local HUNT_RANGE = 120
-- Share of a mob's health you must have dealt for a roll at its drops.
local DROP_SHARE = 0.05

local MobService = {}

MobService.folder = nil :: Folder?
-- (model, typeName, group it was spawned with)
MobService.mobDied = Signal.new() :: Signal.Signal<Model, string, string?>

-- (player, typeName) Fires for each player who gets credit for a kill: the
-- ones who did enough of the damage to earn drops.
MobService.killed = Signal.new() :: Signal.Signal<Player, string>

-- (model, attacker): a hit that did nothing because the mob takes no damage
-- right now (setDamageTaken 0).
MobService.damageBlocked = Signal.new() :: Signal.Signal<Model, Player?>

-- Set by CombatService: applies a mob's attack to a player (handles dodge
-- i-frames and Defense). Kept as a hook to avoid a circular require.
MobService.damagePlayer = nil :: ((player: Player, rawDamage: number, source: Model) -> ())?

local mobs: { [Model]: MobState } = {}
local combatEvent: RemoteEvent
local random = Random.new()

local function getFolder(): Folder
	local folder = MobService.folder
	assert(folder, "MobService used before init")
	return folder
end

-- Clears the body away after respawnTime and puts a new one in its place. One
-- spawned with respawn = false is only cleared away (after bodyTime).
local function respawnLater(state: MobState)
	local comesBack = state.options.respawn ~= false
	local def = state.def
	local wait = if comesBack then def.respawnTime else def.bodyTime or def.respawnTime
	task.delay(wait, function()
		if mobs[state.model] ~= state then
			return -- despawned while dead
		end
		mobs[state.model] = nil
		state.model:Destroy()
		if comesBack then
			MobService.spawn(state.typeName, state.groundCFrame, state.group, state.options)
		end
	end)
end

-- The body sinks into the ground and fades. Only for models whose parts
-- are all anchored: jointed ones bring their own `died` (see MobTypes).
local function sinkAndFade(state: MobState)
	for _, descendant in state.model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= state.root then
			descendant.CanCollide = false
			TweenService:Create(descendant, FADE, {
				Transparency = 1,
				CFrame = descendant.CFrame * CFrame.new(0, -1.5, 0),
			}):Play()
		end
	end
end

-- The same for a jointed model: its root takes the rest of it down.
local function sinkJointed(state: MobState)
	for _, descendant in state.model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			TweenService:Create(descendant, FADE, { Transparency = 1 }):Play()
		end
	end
	state.root.Anchored = true
	TweenService:Create(state.root, FADE, {
		CFrame = state.root.CFrame - Vector3.new(0, 1.5, 0),
	}):Play()
end

-- Whether `amount` of damage is enough for `player` to share in the kill.
local function earned(state: MobState, player: Player, amount: number): boolean
	return player.Parent == Players and amount >= state.humanoid.MaxHealth * DROP_SHARE
end

-- Rolls the mob's drops for each player who did at least DROP_SHARE of the
-- damage. They land where it died, and for the first minute only their
-- owner sees them.
local function dropItems(state: MobState)
	local drops: { MobTypes.Drop } = state.def.drops or {}
	local treasure = state.def.treasure
	local ground = state.root.Position - Vector3.new(0, state.rootOffset.Y, 0)
	for player, amount in state.damageBy do
		if earned(state, player, amount) then
			for _, drop in drops do
				if random:NextNumber() < drop.chance then
					local count = random:NextInteger(drop.min, drop.max)
					InventoryService.dropAt(player, drop.item, count, ground)
				end
			end
			if treasure and random:NextNumber() < treasure.chance then
				local item = treasure.items[random:NextInteger(1, #treasure.items)]
				InventoryService.dropAt(player, item, 1, ground)
			end
		end
	end
end

local function kill(state: MobState)
	state.alive = false
	if state.walker then
		state.walker.freeze()
	end
	state.humanoid.Health = 0
	state.humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	-- Split the XP reward by share of damage dealt (players still here only).
	local total = 0
	for _, amount in state.damageBy do
		total += amount
	end
	for player, amount in state.damageBy do
		if player.Parent == Players and total > 0 and state.def.combatXp > 0 then
			SkillsService.grantXp(
				player,
				"Combat",
				math.max(1, math.floor(state.def.combatXp * amount / total))
			)
		end
	end

	local boss = state.def.boss
	if boss then
		local options = { key = boss.id, contentLevel = boss.level }
		for player in state.damageBy do
			if player.Parent == Players then
				CharacterLevelService.awardActivity(player, "BossFirstKill", options)
				CharacterLevelService.awardActivity(player, "BossKill", options)
			end
		end
	end

	dropItems(state)
	for player, amount in state.damageBy do
		if earned(state, player, amount) then
			MobService.killed:fire(player, state.typeName)
		end
	end

	local died = state.def.died
	if died then
		task.spawn(died, state.model)
	elseif state.walker then
		state.model:SetAttribute("Dead", true) -- comes apart on each client (GhostController)
	elseif state.model:FindFirstChildWhichIsA("Motor6D", true) then
		sinkJointed(state)
	else
		sinkAndFade(state)
	end

	MobService.mobDied:fire(state.model, state.typeName, state.group)
	respawnLater(state)
end

-- Adds a mob type from another file (a boss keeps its own next to its
-- fight). Call it from init(), before anything spawns.
function MobService.register(typeName: string, def: MobTypes.MobType)
	if MobTypes[typeName] ~= nil then
		warn(`[MobService] mob type {typeName} registered twice`)
	end
	MobTypes[typeName] = def
end

-- Whether `typeName` can be spawned.
function MobService.hasType(typeName: string): boolean
	return MobTypes[typeName] ~= nil
end

-- Every type that can be spawned, in alphabetical order.
function MobService.typeNames(): { string }
	local names: { string } = {}
	for name in MobTypes do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Seconds before a `typeName` that died should be back (its respawnTime),
-- for a spawner that brings mobs back itself (and may shorten it).
function MobService.respawnTime(typeName: string): number
	local def = MobTypes[typeName]
	return if def then def.respawnTime else 0
end

-- A mob that walks swings at whoever is in front of it: it turns to
-- `facing`, winds up (clients show it from "MobStrike"), and the swing lands
-- on everyone still in reach. Returns how long that takes and how long it
-- rests after.
local function swing(state: MobState, strike: MobTypes.MobStrike, facing: Vector3): (number, number)
	local move = strike.move
	local ground = state.root.Position - Vector3.new(0, state.rootOffset.Y, 0)
	combatEvent:FireAllClients(
		"MobStrike",
		state.model,
		ground,
		facing,
		Workspace:GetServerTimeNow()
	)
	task.delay(move.windup, function()
		local damagePlayer = MobService.damagePlayer
		if not state.alive or damagePlayer == nil then
			return
		end
		local from = state.root.Position
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { getFolder() }
		params.RespectCanCollide = true
		local widest = math.cos(math.rad(move.halfAngle))
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if character == nil or root == nil or not root:IsA("BasePart") then
				continue
			end
			local offset = root.Position - from
			local across = Vector3.new(offset.X, 0, offset.Z)
			if
				across.Magnitude > move.reach
				or math.abs(offset.Y) > STRIKE_HEIGHT
				or (across.Magnitude > 1 and across.Unit:Dot(facing) < widest)
			then
				continue
			end
			local wall = Workspace:Raycast(from, offset, params)
			if wall and not wall.Instance:IsDescendantOf(character) then
				continue
			end
			if random:NextNumber() < strike.missChance then
				combatEvent:FireAllClients("Missed", character)
			else
				damagePlayer(player, strike.damage, state.model)
			end
		end
	end)
	return move.length, strike.cooldown
end

-- Spawns a mob of `typeName` standing on `groundCFrame`. `group` tags it
-- (and its respawns) so MobService.despawnGroup can remove them together.
function MobService.spawn(
	typeName: string,
	groundCFrame: CFrame,
	group: string?,
	options: SpawnOptions?
): Model?
	local def = MobTypes[typeName]
	if def == nil then
		warn(`[MobService] unknown mob type {typeName}`)
		return nil
	end
	local opts: SpawnOptions = options or {}
	local maxHealth = math.max(1, math.floor(def.maxHealth * (opts.healthScale or 1) + 0.5))
	local build = def.build
	local real = if build
		then build(groundCFrame, def.displayName, maxHealth)
		else MobModels.build(def, groundCFrame, def.displayName, maxHealth)
	local model = real
		or if def.model == "Brute"
			then MobBuilder.brute(groundCFrame, def.displayName, maxHealth)
			else MobBuilder.dummy(groundCFrame, def.displayName, maxHealth)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	assert(humanoid and root, "mob model needs a Humanoid and PrimaryPart")

	model:SetAttribute("MobType", typeName)
	model:SetAttribute("MobCategory", def.category)
	model:SetAttribute(Ghosts.SPAWNED_AT, Workspace:GetServerTimeNow())
	CollectionService:AddTag(model, "Mob")
	model.Parent = getFolder()

	local state: MobState = {
		model = model,
		humanoid = humanoid,
		root = root,
		typeName = typeName,
		group = group,
		options = opts,
		def = def,
		groundCFrame = groundCFrame,
		rootOffset = groundCFrame:ToObjectSpace(root.CFrame),
		alive = true,
		damageTaken = 1,
		damageBy = {},
		lastHitAt = 0,
		nextAttackAt = os.clock() + 2,
		attacking = false,
		walker = nil,
	}
	mobs[model] = state

	-- (A stand-in made of anchored parts can't walk.)
	local walk = def.walk
	if walk and real then
		root:SetNetworkOwner(nil)
		local strike = def.strike
		if opts.hunts then
			walk = table.clone(walk)
			walk.detect = HUNT_RANGE
			walk.lose = HUNT_RANGE * 2
			walk.leash = HUNT_RANGE * 2
		end
		state.walker = Walker.new({
			model = model,
			humanoid = humanoid,
			root = root,
			walk = walk,
			home = groundCFrame,
			leash = opts.leash or walk.leash,
			wakesAt = os.clock() + Ghosts.FORM_TIME,
			strike = if strike
				then function(facing: Vector3): (number, number)
					return swing(state, strike, facing)
				end
				else nil,
			cameHome = function()
				if state.alive then
					humanoid.Health = humanoid.MaxHealth
					table.clear(state.damageBy)
				end
			end,
		})
	end
	return model
end

-- Removes every mob spawned with `group`, dead or alive, and cancels their
-- respawns. Returns how many were removed.
function MobService.despawnGroup(group: string): number
	local count = 0
	for model, state in mobs do
		if state.group == group then
			state.alive = false -- stops a slam that's mid-windup
			mobs[model] = nil
			model:Destroy()
			count += 1
		end
	end
	return count
end

function MobService.isAlive(model: Model): boolean
	local state = mobs[model]
	return state ~= nil and state.alive
end

function MobService.getDefense(model: Model): number
	local state = mobs[model]
	return if state then state.def.defense else 0
end

-- Multiplies the damage a live mob takes from now on: 0 for a shield, 1.5
-- while it's staggered, 1 for normal. A respawn starts at 1 again.
function MobService.setDamageTaken(model: Model, multiplier: number)
	local state = mobs[model]
	if state then
		state.damageTaken = math.max(0, multiplier)
	end
end

-- Deals `amount` damage (already reduced by Defense) to a mob.
-- Returns the damage actually dealt (0 if it isn't a live mob, or takes
-- none right now).
function MobService.damage(model: Model, amount: number, attacker: Player?): number
	local state = mobs[model]
	if state == nil or not state.alive or amount ~= amount or amount <= 0 then
		return 0
	end
	if attacker then
		Fighters.mark(attacker)
	end
	if state.damageTaken <= 0 then
		MobService.damageBlocked:fire(model, attacker)
		return 0
	end
	amount = math.max(1, amount * state.damageTaken)
	local dealt = math.min(math.floor(amount), math.ceil(state.humanoid.Health))
	state.humanoid.Health -= dealt
	state.lastHitAt = os.clock()
	if attacker then
		state.damageBy[attacker] = (state.damageBy[attacker] or 0) + dealt
	end
	if state.humanoid.Health <= 0 then
		kill(state)
	elseif state.walker and attacker then
		state.walker.hurtBy(attacker)
	end
	return dealt
end

local function nearestPlayer(position: Vector3, range: number): (Player?, BasePart?, number)
	local best: Player?, bestRoot: BasePart?, bestDistance = nil, nil, range
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			local offset = root.Position - position
			local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if distance < bestDistance and math.abs(offset.Y) < 12 then
				best, bestRoot, bestDistance = player, root, distance
			end
		end
	end
	return best, bestRoot, bestDistance
end

local function slam(state: MobState, attack: MobTypes.MobAttack)
	state.attacking = true
	local center =
		Vector3.new(state.root.Position.X, state.groundCFrame.Position.Y, state.root.Position.Z)
	combatEvent:FireAllClients("Telegraph", center, attack.radius, attack.windup)

	task.delay(attack.windup, function()
		state.attacking = false
		state.nextAttackAt = os.clock() + attack.cooldown
		if not state.alive then
			return
		end
		local damagePlayer = MobService.damagePlayer
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if damagePlayer and root and root:IsA("BasePart") then
				local offset = root.Position - center
				if
					Vector3.new(offset.X, 0, offset.Z).Magnitude <= attack.radius
					and offset.Y < 8
				then
					damagePlayer(player, attack.damage, state.model)
				end
			end
		end
	end)
end

local function updateMob(state: MobState, now: number)
	if not state.alive then
		return
	end
	local def = state.def
	local walker = state.walker
	if walker then
		walker.step(now)
		return
	end

	-- Heal to full after a while without being hit, so dummies reset.
	local regenDelay = def.regenDelay
	if
		regenDelay
		and now - state.lastHitAt > regenDelay
		and state.humanoid.Health < state.humanoid.MaxHealth
	then
		state.humanoid.Health = state.humanoid.MaxHealth
		table.clear(state.damageBy)
	end

	local attack = def.attack
	if attack == nil or state.attacking then
		return
	end
	local _, targetRoot, distance = nearestPlayer(state.root.Position, attack.aggroRange)
	if targetRoot == nil then
		return
	end
	-- Turn to face the target (around the vertical axis only), skipping
	-- tiny turns so we don't replicate a new CFrame every tick.
	local ground = state.groundCFrame.Position
	local toTarget =
		Vector3.new(targetRoot.Position.X - ground.X, 0, targetRoot.Position.Z - ground.Z)
	if toTarget.Magnitude > 0.5 and toTarget.Unit:Dot(state.groundCFrame.LookVector) < TURN_DOT then
		state.groundCFrame = CFrame.lookAt(ground, ground + toTarget)
		state.model:PivotTo(state.groundCFrame * state.rootOffset)
	end
	if distance <= attack.reach and now >= state.nextAttackAt then
		slam(state, attack)
	end
end

function MobService.init()
	local folder = Workspace:FindFirstChild("Mobs")
	if folder == nil or not folder:IsA("Folder") then
		local created = Instance.new("Folder")
		created.Name = "Mobs"
		created.Parent = Workspace
		folder = created
	end
	MobService.folder = folder :: Folder
	combatEvent = Remotes.get("CombatEvent")
	-- The damage one character did doesn't pay another one.
	PlayerDataService.characterLeaving:connect(function(player)
		for _, state in mobs do
			state.damageBy[player] = nil
		end
	end)
end

function MobService.start()
	while true do
		task.wait(AI_INTERVAL)
		local now = os.clock()
		for _, state in mobs do
			updateMob(state, now)
		end
	end
end

return MobService
