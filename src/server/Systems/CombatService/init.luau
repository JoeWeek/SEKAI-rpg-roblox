--!strict
-- CombatService: the server side of combat. The server decides everything
-- that matters; the client only says which button was pressed.
--
-- Flow for an attack:
--   1. Client presses a key, plays the swing at once (feels instant) and
--      fires CombatRequest(action).
--   2. Here: rate limit, check the action name, the character is alive, not
--      already mid-move, the cooldown is ready (and ultimate charge).
--   3. At the move's hit time, find enemies in the hitbox around the
--      character's position *on the server*, work out damage from the
--      player's Damage stat, and apply it through MobService.
--   4. Tell every client about the hit (damage numbers) and the move
--      (so other players see the swing).
--
-- The client never sends a target or a damage number, so it can't fake one.
--
-- Dodging costs stamina and abilities cost mana (VitalsService, and each
-- move's manaCost); with too little they do nothing. The Sword Throw pays
-- when it's let go, so giving up on aiming one is free.
--
-- Attacks need the sword drawn (dodging doesn't). The client sends "Draw"
-- when the draw animation reaches the hilt, and "Sheathe" to put it away;
-- EquipmentService moves the sword.
--
-- Swings land their hit on the animation's "hit" marker (MoveTimings).
-- Jumping ("Cancel") or dodging stops a swing; a hit it hadn't landed
-- yet doesn't land. Dodging also cuts short what's left of a Ground Slam
-- once it has hit.
--
-- Sword throw: "Throw" when the button goes down starts aiming (you're
-- busy, nothing else works); "ThrowRelease" when it comes up throws. The
-- sword's path comes from the throw animation (ThrowPath), worked out here,
-- never from the client. Jumping or dodging while aiming cancels it. Once
-- the sword is furthest out, dodging gets the player moving again and the
-- sword flies back to wherever they are, still hitting what it passes; they
-- can't attack until it's back.
--
-- CombatEvent (server -> clients):
--   "Action",    player, moveId              another player's move, for visuals
--   "Hit",       target Model, amount, attacker Player?, big boolean,
--                crit boolean (a critical hit: Crit Chance / Crit Damage)
--   "Dodged",    target Model                attack missed thanks to i-frames
--   "Missed",    target Model                a mob's swing went wide by luck
--   "Telegraph", center Vector3, radius, windup   (sent by MobService)
--   "MobStrike", mob Model, ground Vector3, facing Vector3, startedAt
--                (server time) a ghost's swing, for GhostController

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatMath = require(ReplicatedStorage.Shared.Combat.CombatMath)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local StatMath = require(ReplicatedStorage.Shared.Progression.StatMath)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local EquipmentService = require(script.Parent.EquipmentService)
local MobService = require(script.Parent.MobService)
local Fighters = require(script.Parent.MobService.Fighters)
local PlayerDataService = require(script.Parent.PlayerDataService)
local StatsService = require(script.Parent.StatsService)
local VitalsService = require(script.Parent.VitalsService)
local MoveTimings = require(script.MoveTimings)
local ThrowPath = require(script.ThrowPath)

type ActionName = WarriorKit.ActionName
type Move = WarriorKit.Move

-- A thrown sword in the air.
type Flight = {
	at: CFrame, -- the Handle now
	time: number, -- seconds into the throw animation
	-- Set once the player has dodged out of the throw: where the sword was
	-- then, and when. It flies to their hand from there.
	home: { from: CFrame, leftAt: number }?,
}

type CombatState = {
	busyUntil: number, -- os.clock() when the current move ends
	readyAt: { [string]: number }, -- per action
	comboStep: number,
	comboExpiresAt: number,
	ultCharge: number,
	invulnerableUntil: number,
	-- The move playing now. A cancel clears `moveToken`, and hits still to
	-- come from that move check it and drop out.
	move: Move?,
	moveToken: {}?,
	lastJumpCancel: number,
	aimingSince: number?, -- holding the throw button since then
	-- From then on (os.clock()) a dodge cuts the current move short.
	dodgeFrom: number,
	hitsLeft: number, -- hits the current move hasn't landed yet
	flight: Flight?,
	swordBackAt: number, -- the thrown sword is back in the hand (os.clock())
}

-- Network timing forgiveness. A request may arrive up to this early (two
-- packets bunched together); the move is then queued to start exactly when
-- the previous one ends, so this never lets anyone attack faster.
local TIMING_TOLERANCE = 0.15
-- The server checks hits against positions it sees, which trail the
-- player's screen a little; grow hitboxes slightly to make up for it.
local HITBOX_PADDING = 1.5
local MAX_REQUESTS_PER_SECOND = 8
-- A real jump takes about half a second before you can jump again, so
-- jump-cancels can't come faster than this.
local JUMP_CANCEL_GAP = 0.45
-- A sword flying home is checked for hits at least this often along its way
-- (studs), up to this many times a frame.
local HOME_STEP = 1
local HOME_MAX_STEPS = 40

local CombatService = {}

local states: { [Player]: CombatState } = {}
local combatEvent: RemoteEvent
local random = Random.new()

local function getState(player: Player): CombatState
	local state = states[player]
	if state == nil then
		state = {
			busyUntil = 0,
			readyAt = {},
			comboStep = 0,
			comboExpiresAt = 0,
			ultCharge = 0,
			invulnerableUntil = 0,
			move = nil,
			moveToken = nil,
			lastJumpCancel = 0,
			aimingSince = nil,
			dodgeFrom = math.huge,
			hitsLeft = 0,
			flight = nil,
			swordBackAt = 0,
		}
		states[player] = state
	end
	return state
end

local function aliveParts(character: Model?): (Humanoid?, BasePart?)
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	return humanoid, root
end

local function fireOthers(except: Player, ...: any)
	for _, other in Players:GetPlayers() do
		if other ~= except then
			combatEvent:FireClient(other, ...)
		end
	end
end

local function setUltCharge(player: Player, state: CombatState, value: number)
	state.ultCharge = math.clamp(value, 0, WarriorKit.ULT_MAX)
	player:SetAttribute("UltCharge", state.ultCharge)
end

-- The level of `move` for `player`. Abilities don't level up yet, so every
-- move is at level 1 (the Sword Throw's 200%).
local function abilityLevel(_player: Player, _move: Move): number
	return 1
end

-- Damages each target with `move` and charges the ultimate for the hits.
local function damageTargets(player: Player, targets: { Model }, move: Move)
	local stats = StatsService.getStats(player)
	if stats == nil or #targets == 0 then
		return
	end
	local multiplier = WarriorKit.multiplierAt(move, abilityLevel(player, move))
	local damage = StatMath.totalDamage(stats)
	local hits = 0
	for _, target in targets do
		local amount = CombatMath.hitDamage(
			damage,
			multiplier,
			MobService.getDefense(target),
			random:NextNumber()
		)
		local crit = CombatMath.isCrit(stats.CritChance, random:NextNumber())
		if crit then
			amount = CombatMath.critHit(amount, stats.CritDamage)
		end
		local dealt = MobService.damage(target, amount, player)
		if dealt > 0 then
			hits += 1
			combatEvent:FireAllClients(
				"Hit",
				target,
				dealt,
				player,
				multiplier >= WarriorKit.BIG_HIT,
				crit
			)
		end
	end

	if hits > 0 and move.ultCharge > 0 then
		local state = getState(player)
		-- Hitting a crowd charges faster, but not unboundedly.
		setUltCharge(player, state, state.ultCharge + move.ultCharge * math.min(hits, 3))
	end
end

local function resolveHit(player: Player, character: Model, move: Move, token: {})
	if player.Parent ~= Players or player.Character ~= character then
		return
	end
	local state = getState(player)
	if state.moveToken ~= token then
		return -- cancelled (jumped or dodged out of it) before the hit
	end
	state.hitsLeft -= 1
	local _, root = aliveParts(character)
	local folder = MobService.folder
	if root == nil or folder == nil then
		return
	end
	damageTargets(player, CombatMath.findTargets(root.CFrame, move, HITBOX_PADDING, folder), move)
end

-- Ends the move playing now if jumping or dodging may stop it (a swing, or
-- aiming a throw). Hits it hasn't landed yet won't land. Returns true if it
-- stopped one.
local function cancelMove(player: Player, state: CombatState, now: number): boolean
	local move = state.move
	local aiming = state.aimingSince ~= nil
	if move == nil or not (move.cancelable or aiming) or now >= state.busyUntil then
		return false
	end
	state.move = nil
	state.moveToken = nil
	state.aimingSince = nil
	state.busyUntil = now
	fireOthers(player, "Action", player, "Cancel")
	return true
end

-- A dodge out of the end of a move: a Ground Slam that has hit, or a throw
-- whose sword is on its way back.
local function dodgeOut(player: Player, character: Model, state: CombatState, now: number)
	local move, token = state.move, state.moveToken
	if
		move == nil
		or token == nil
		or now >= state.busyUntil
		or now < state.dodgeFrom - TIMING_TOLERANCE
	then
		return
	end
	-- The dodge got here just ahead of the hit, which the player has already
	-- seen land: land it before they're gone.
	for _ = 1, state.hitsLeft do
		resolveHit(player, character, move, token)
	end
	local flight = state.flight
	if flight and flight.home == nil then
		flight.home = { from = flight.at, leftAt = flight.time }
	end
	state.move = nil
	state.moveToken = nil
	state.busyUntil = now
	fireOthers(player, "Action", player, "Cancel")
end

-- Sword throw ---------------------------------------------------------------

-- The sword has left the hand: follow it along the animation's path and
-- damage every enemy whose hitbox comes within HIT_RANGE studs of it, once
-- each. If the player dodges out on its way back, it flies to their hand
-- instead, wherever they are.
local function startFlight(player: Player, character: Model, token: {})
	local state = getState(player)
	if state.moveToken ~= token or player.Character ~= character then
		return
	end
	local _, root = aliveParts(character)
	local folder = MobService.folder
	local weapon = character:FindFirstChild(Weapons.MODEL_NAME)
	if root == nil or folder == nil or weapon == nil or not weapon:IsA("Model") then
		return
	end
	local handle = weapon.PrimaryPart
	local grip = weapon:FindFirstChild(SwordThrow.GRIP_PART)
	local weld = if handle then handle:FindFirstChild(SwordThrow.WELD) else nil
	if
		handle == nil
		or grip == nil
		or not grip:IsA("BasePart")
		or weld == nil
		or not weld:IsA("Weld")
	then
		return
	end
	local path = ThrowPath.build(grip, root)
	if path == nil then
		warn("[SwordThrow] couldn't work out the sword's path; no damage this throw")
		return
	end

	-- The sword as a line down its length, relative to the flying grip.
	local line = CombatMath.swordLine(weapon, handle)
	local reach = SwordThrow.HIT_RANGE + line.radius
	-- Where the character stood when the sword left: the path is fixed from
	-- here, so turning or moving afterwards can't sweep the sword around.
	local origin = root.CFrame
	local move = WarriorKit.moveFor("Throw", 1)
	local struck: { [Model]: true } = {}
	local startedAt = os.clock()
	local index = 1
	local flight: Flight = {
		at = origin * path[1].cframe * weld.C0,
		time = ThrowPath.releaseTime(),
	}
	state.flight = flight
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if state.flight ~= flight or player.Character ~= character or character.Parent == nil then
			connection:Disconnect()
			return
		end
		local elapsed = os.clock() - startedAt
		local fresh: { Model } = {}
		local function sweep(handleAt: CFrame)
			flight.at = handleAt
			local from, to = handleAt * line.from, handleAt * line.to
			for _, target in CombatMath.targetsNearLine(from, to, reach, folder) do
				if not struck[target] then
					struck[target] = true
					table.insert(fresh, target)
				end
			end
		end

		flight.time = ThrowPath.releaseTime() + elapsed
		local home = flight.home
		if home then
			-- (On the server the weapon never leaves the hand, so the Handle
			-- is where the sword has to end up.)
			local last = flight.at
			local goal = SwordThrow.homeward(home.from, home.leftAt, handle.CFrame, flight.time)
			local distance = (goal.Position - last.Position).Magnitude
			local steps = math.clamp(math.ceil(distance / HOME_STEP), 1, HOME_MAX_STEPS)
			for step = 1, steps do
				sweep(last:Lerp(goal, step / steps))
			end
		else
			while index <= #path and path[index].time <= elapsed do
				sweep(origin * path[index].cframe * weld.C0)
				index += 1
			end
		end
		damageTargets(player, fresh, move)
		if (home and flight.time >= SwordThrow.CATCH_TIME) or index > #path then
			state.flight = nil
			connection:Disconnect()
		end
	end)
end

-- The throw button was let go: the rest of the animation plays, the sword
-- leaves the hand at its SwordThrowStart keyframe and is back at
-- SwordThrowHandEnd. You can't act until then, except to dodge out of it
-- once the sword is on its way back.
local function releaseThrow(player: Player)
	local state = getState(player)
	local since = state.aimingSince
	if since == nil then
		return
	end
	state.aimingSince = nil
	local now = os.clock()
	local character = player.Character
	local _, root = aliveParts(character)
	if character == nil or root == nil then
		state.busyUntil = now
		return
	end
	local move = WarriorKit.moveFor("Throw", 1)
	-- (They had enough when they started aiming, and it only refills.)
	if not VitalsService.trySpend(player, "Mana", move.manaCost) then
		state.move = nil
		state.moveToken = nil
		state.busyUntil = now
		fireOthers(player, "Action", player, "Cancel")
		return
	end
	-- How far the wind-up got before the button was let go (it waits at
	-- AIM_TIME while held).
	local wound = math.clamp(now - since, 0, SwordThrow.AIM_TIME)
	local leavesIn = math.max(0, ThrowPath.releaseTime() - wound)
	local token = {}
	state.move = move
	state.moveToken = token
	state.busyUntil = now + leavesIn + ThrowPath.flightTime()
	-- The cooldown starts once the sword is back in the hand.
	state.swordBackAt = state.busyUntil
	state.readyAt.Throw = state.busyUntil + move.cooldown
	state.hitsLeft = 0
	state.dodgeFrom = now + SwordThrow.TURN_TIME - wound
	task.delay(leavesIn, startFlight, player, character, token)
end

local function onCombatRequest(player: Player, rawAction: unknown)
	if
		not RateLimiter.allow(player, "Combat", MAX_REQUESTS_PER_SECOND, MAX_REQUESTS_PER_SECOND)
	then
		return
	end
	if rawAction == "Draw" or rawAction == "Sheathe" then
		EquipmentService.setDrawn(player, rawAction == "Draw")
		return
	end
	if rawAction == "Cancel" then
		local state = getState(player)
		local now = os.clock()
		if state.aimingSince ~= nil then
			-- Stopped aiming a throw: that never helps anyone attack faster.
			cancelMove(player, state, now)
		elseif now - state.lastJumpCancel >= JUMP_CANCEL_GAP and cancelMove(player, state, now) then
			-- Jumped out of a swing. Jumps can't come faster than a real jump
			-- allows, so this can't be spammed to attack faster.
			state.lastJumpCancel = now
		end
		return
	end
	if rawAction == "ThrowRelease" then
		releaseThrow(player)
		return
	end
	if typeof(rawAction) ~= "string" or not table.find(WarriorKit.ACTIONS, rawAction :: any) then
		return
	end
	local action: ActionName = rawAction :: any

	local data = PlayerDataService.getActiveCharacter(player)
	if data == nil or data.class ~= "Warrior" or StatsService.getStats(player) == nil then
		return
	end
	local character = player.Character
	local humanoid = aliveParts(character)
	if humanoid == nil or character == nil then
		return
	end
	if action ~= "Dodge" and not EquipmentService.isDrawn(player) then
		return
	end

	local state = getState(player)
	local now = os.clock()
	-- Dodging costs stamina; without enough, nothing happens.
	local dodgeCost = Config.VITALS.DODGE_STAMINA_COST
	if action == "Dodge" and not VitalsService.has(player, "Stamina", dodgeCost) then
		return
	end
	-- Dodging stops a swing (the dodge's own cooldown limits how often).
	if
		action == "Dodge"
		and now >= (state.readyAt.Dodge or 0) - TIMING_TOLERANCE
		and not cancelMove(player, state, now)
	then
		dodgeOut(player, character, state, now)
	end
	-- With the thrown sword still in the air there's nothing to attack with.
	local freeAt = if action == "Dodge"
		then state.busyUntil
		else math.max(state.busyUntil, state.swordBackAt)
	if now < freeAt - TIMING_TOLERANCE then
		return
	end
	if now < (state.readyAt[action] or 0) - TIMING_TOLERANCE then
		return
	end
	if action == "Ultimate" and state.ultCharge < WarriorKit.ULT_COST then
		return
	end
	-- (A combo's swings are all free.)
	local manaCost = WarriorKit.moveFor(action, 1).manaCost
	if not VitalsService.has(player, "Mana", manaCost) then
		return
	end

	-- Start exactly when the last move (and this action's cooldown) allow.
	local startAt = math.max(now, freeAt, state.readyAt[action] or 0)

	local comboStep = 1
	if action == "Light" and startAt <= state.comboExpiresAt then
		comboStep = state.comboStep % #WarriorKit.LIGHT_COMBO + 1
	end
	local move = WarriorKit.moveFor(action, comboStep)

	if action == "Throw" then
		-- Aiming: the wind-up plays and waits while the button is held. The
		-- cooldown starts when it's let go ("ThrowRelease").
		state.aimingSince = startAt
		state.busyUntil = math.huge
		state.move = move
		state.moveToken = {}
		state.dodgeFrom = math.huge
		return
	end

	VitalsService.trySpend(player, "Mana", manaCost)
	state.busyUntil = startAt + move.duration
	state.readyAt[action] = startAt + move.cooldown
	if action == "Light" then
		state.comboStep = comboStep
		state.comboExpiresAt = state.busyUntil + WarriorKit.COMBO_WINDOW
	end
	if action == "Ultimate" then
		setUltCharge(player, state, state.ultCharge - WarriorKit.ULT_COST)
	end
	if action == "Dodge" then
		VitalsService.trySpend(player, "Stamina", dodgeCost)
		state.invulnerableUntil = startAt + WarriorKit.DODGE_IFRAMES
	end

	local token = {}
	state.move = move
	state.moveToken = token

	fireOthers(player, "Action", player, move.id)
	local delayBy = startAt - now
	local hitTimes = MoveTimings.hitTimes(move)
	state.hitsLeft = #hitTimes
	state.dodgeFrom = if move.dodgeAfterHit then startAt + hitTimes[#hitTimes] else math.huge
	for _, hitTime in hitTimes do
		task.delay(delayBy + hitTime, resolveHit, player, character, move, token)
	end
end

-- Whether an attack landing on `player` right now would miss because they're
-- dodging (i-frames).
function CombatService.isDodging(player: Player): boolean
	return os.clock() < getState(player).invulnerableUntil
end

-- Damages a player from an enemy attack: dodging (i-frames) avoids it,
-- Defense reduces it. Returns the damage taken.
function CombatService.damagePlayer(player: Player, rawDamage: number, _source: Model?): number
	local character = player.Character
	local humanoid = aliveParts(character)
	if humanoid == nil or character == nil then
		return 0
	end
	Fighters.mark(player)
	local state = getState(player)
	if os.clock() < state.invulnerableUntil then
		combatEvent:FireAllClients("Dodged", character)
		return 0
	end
	local stats = StatsService.getStats(player)
	local amount = CombatMath.damageTaken(rawDamage, if stats then stats.Defense else 0)
	humanoid:TakeDamage(amount)
	combatEvent:FireAllClients("Hit", character, amount, nil, false)
	return amount
end

-- Weapons (the sword, drawn or in its sheath) are handled by EquipmentService.
local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function()
		local state = getState(player)
		state.busyUntil = 0
		state.invulnerableUntil = 0
		state.move = nil
		state.moveToken = nil
		state.aimingSince = nil
		state.flight = nil
		state.swordBackAt = 0
	end)
end

function CombatService.init()
	combatEvent = Remotes.get("CombatEvent")
	Remotes.get("CombatRequest").OnServerEvent:Connect(onCombatRequest)

	MobService.damagePlayer = function(player, rawDamage, source)
		CombatService.damagePlayer(player, rawDamage, source)
	end

	PlayerDataService.activeCharacterChanged:connect(function(player)
		setUltCharge(player, getState(player), 0)
	end)
end

function CombatService.start()
	task.spawn(MoveTimings.load)
	task.spawn(ThrowPath.load)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return CombatService
