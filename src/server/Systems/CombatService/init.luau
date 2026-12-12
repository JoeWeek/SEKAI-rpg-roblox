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
-- Attacks need the sword drawn (dodging doesn't). The client sends "Draw"
-- when the draw animation reaches the hilt, and "Sheathe" to put it away;
-- EquipmentService moves the sword.
--
-- CombatEvent (server -> clients):
--   "Action",    player, moveId              another player's move, for visuals
--   "Hit",       target Model, amount, attacker Player?, big boolean
--   "Dodged",    target Model                attack missed thanks to i-frames
--   "Telegraph", center Vector3, radius, windup   (sent by MobService)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatMath = require(ReplicatedStorage.Shared.Combat.CombatMath)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local EquipmentService = require(script.Parent.EquipmentService)
local MobService = require(script.Parent.MobService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local StatsService = require(script.Parent.StatsService)

type ActionName = WarriorKit.ActionName
type Move = WarriorKit.Move

type CombatState = {
	busyUntil: number, -- os.clock() when the current move ends
	readyAt: { [string]: number }, -- per action
	comboStep: number,
	comboExpiresAt: number,
	ultCharge: number,
	invulnerableUntil: number,
}

-- Network timing forgiveness. A request may arrive up to this early (two
-- packets bunched together); the move is then queued to start exactly when
-- the previous one ends, so this never lets anyone attack faster.
local TIMING_TOLERANCE = 0.15
-- The server checks hits against positions it sees, which trail the
-- player's screen a little; grow hitboxes slightly to make up for it.
local HITBOX_PADDING = 1.5
local MAX_REQUESTS_PER_SECOND = 8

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

local function resolveHit(player: Player, character: Model, move: Move)
	if player.Parent ~= Players or player.Character ~= character then
		return
	end
	local _, root = aliveParts(character)
	local stats = StatsService.getStats(player)
	local folder = MobService.folder
	if root == nil or stats == nil or folder == nil then
		return
	end

	local hits = 0
	for _, target in CombatMath.findTargets(root.CFrame, move, HITBOX_PADDING, folder) do
		local amount = CombatMath.hitDamage(
			stats.Damage,
			move.multiplier,
			MobService.getDefense(target),
			random:NextNumber()
		)
		local dealt = MobService.damage(target, amount, player)
		if dealt > 0 then
			hits += 1
			combatEvent:FireAllClients("Hit", target, dealt, player, move.multiplier >= 2.5)
		end
	end

	if hits > 0 and move.ultCharge > 0 then
		local state = getState(player)
		-- Hitting a crowd charges faster, but not unboundedly.
		setUltCharge(player, state, state.ultCharge + move.ultCharge * math.min(hits, 3))
	end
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
	if now < state.busyUntil - TIMING_TOLERANCE then
		return
	end
	if now < (state.readyAt[action] or 0) - TIMING_TOLERANCE then
		return
	end
	if action == "Ultimate" and state.ultCharge < WarriorKit.ULT_COST then
		return
	end

	-- Start exactly when the last move (and this action's cooldown) allow.
	local startAt = math.max(now, state.busyUntil, state.readyAt[action] or 0)

	local comboStep = 1
	if action == "Light" and startAt <= state.comboExpiresAt then
		comboStep = state.comboStep % #WarriorKit.LIGHT_COMBO + 1
	end
	local move = WarriorKit.moveFor(action, comboStep)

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
		state.invulnerableUntil = startAt + WarriorKit.DODGE_IFRAMES
	end

	fireOthers(player, "Action", player, move.id)
	local delayBy = startAt - now
	for _, hitTime in move.hitTimes do
		task.delay(delayBy + hitTime, resolveHit, player, character, move)
	end
end

-- Damages a player from an enemy attack: dodging (i-frames) avoids it,
-- Defense reduces it. Returns the damage taken.
function CombatService.damagePlayer(player: Player, rawDamage: number, _source: Model?): number
	local character = player.Character
	local humanoid = aliveParts(character)
	if humanoid == nil or character == nil then
		return 0
	end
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
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return CombatService
