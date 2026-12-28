--!strict
-- MobService: spawns enemies, tracks their health, decides kills and hands
-- out Combat XP, respawns them, and runs simple attack AI.
--
-- Enemies live in Workspace.Mobs (combat hitboxes only look there).
-- Health changes only through MobService.damage, which only server code
-- calls (CombatService, after its own hit check).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local SkillsService = require(script.Parent.SkillsService)
local MobBuilder = require(script.MobBuilder)
local MobTypes = require(script.MobTypes)

-- Extras for one spawned mob. They stick to it: a mob that respawns comes
-- back with the same options.
export type SpawnOptions = {
	respawn: boolean?, -- false: gone for good once it dies (default true)
	healthScale: number?, -- times the type's maxHealth (default 1)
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
}

local AI_INTERVAL = 0.2
local TURN_DOT = math.cos(math.rad(6))

local MobService = {}

MobService.folder = nil :: Folder?
-- (model, typeName, group it was spawned with)
MobService.mobDied = Signal.new() :: Signal.Signal<Model, string, string?>

-- (model, attacker): a hit that did nothing because the mob takes no damage
-- right now (setDamageTaken 0).
MobService.damageBlocked = Signal.new() :: Signal.Signal<Model, Player?>

-- Set by CombatService: applies a mob's attack to a player (handles dodge
-- i-frames and Defense). Kept as a hook to avoid a circular require.
MobService.damagePlayer = nil :: ((player: Player, rawDamage: number, source: Model) -> ())?

local mobs: { [Model]: MobState } = {}
local combatEvent: RemoteEvent

local function getFolder(): Folder
	local folder = MobService.folder
	assert(folder, "MobService used before init")
	return folder
end

-- Clears the body away after respawnTime and, unless it was spawned with
-- respawn = false, puts a new one in its place.
local function respawnLater(state: MobState)
	task.delay(state.def.respawnTime, function()
		if mobs[state.model] ~= state then
			return -- despawned while dead
		end
		mobs[state.model] = nil
		state.model:Destroy()
		if state.options.respawn ~= false then
			MobService.spawn(state.typeName, state.groundCFrame, state.group, state.options)
		end
	end)
end

-- The body sinks into the ground and fades. Only for models whose parts
-- are all anchored: jointed ones bring their own `died` (see MobTypes).
local function sinkAndFade(state: MobState)
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, descendant in state.model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= state.root then
			descendant.CanCollide = false
			TweenService:Create(descendant, info, {
				Transparency = 1,
				CFrame = descendant.CFrame * CFrame.new(0, -1.5, 0),
			}):Play()
		end
	end
end

local function kill(state: MobState)
	state.alive = false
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

	local died = state.def.died
	if died then
		task.spawn(died, state.model)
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
	local model = if build
		then build(groundCFrame, def.displayName, maxHealth)
		elseif def.model == "Brute" then MobBuilder.brute(
			groundCFrame,
			def.displayName,
			maxHealth
		)
		else MobBuilder.dummy(groundCFrame, def.displayName, maxHealth)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	assert(humanoid and root, "mob model needs a Humanoid and PrimaryPart")

	model:SetAttribute("MobType", typeName)
	CollectionService:AddTag(model, "Mob")
	model.Parent = getFolder()

	mobs[model] = {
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
	}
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
