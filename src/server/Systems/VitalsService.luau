--!strict
-- VitalsService: each player's stamina and mana (health is the Humanoid's).
--
-- Published as Player attributes Stamina, MaxStamina, Mana and MaxMana for
-- the HUD. Numbers live in Config.VITALS.
--
-- Stamina
--   Sprinting drains SPRINT_STAMINA_PER_SECOND while you really move. The
--   client says when it starts and stops sprinting (SprintState remote);
--   the server only drains while the character is actually moving, and
--   stops the sprint when stamina runs out (the client sees Stamina hit 0
--   and slows down).
--   Dodging costs DODGE_STAMINA_COST: CombatService calls trySpend.
--   Refills at STAMINA_REGEN per second, starting STAMINA_REGEN_DELAY
--   seconds after you last spent any.
-- Mana
--   Refills MANA_REGEN_PERCENT of the bar per second. Abilities spend it
--   (their manaCost in WarriorKit): CombatService calls trySpend. The bar is
--   as big as Mana * (100% + Intelligence): StatsService calls setMaxMana.
--
-- Both refill completely when your character (re)spawns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)

export type Vital = "Stamina" | "Mana"

type VitalState = {
	stamina: number,
	mana: number,
	lastStaminaSpend: number, -- os.clock()
	sprinting: boolean,
	published: { [Vital]: number },
}

local VITALS = Config.VITALS
local TICK = 0.1 -- seconds between updates (and attribute writes)
local MOVING_SPEED = 2 -- studs per second of horizontal movement that counts as moving

local VitalsService = {}

local states: { [Player]: VitalState } = {}

local function valueOf(state: VitalState, vital: Vital): number
	return if vital == "Stamina" then state.stamina else state.mana
end

-- The most this player can have (the published MaxStamina or MaxMana).
local function maxOf(player: Player, vital: Vital): number
	local most = player:GetAttribute("Max" .. vital)
	if typeof(most) == "number" then
		return most
	end
	return if vital == "Stamina" then VITALS.MAX_STAMINA else VITALS.MAX_MANA
end

-- Writes the attribute if the rounded value changed.
local function publish(player: Player, state: VitalState, vital: Vital)
	-- Rounded down, so a client never thinks it can pay for something the
	-- server will refuse.
	local value = math.floor(valueOf(state, vital) * 10) / 10
	if state.published[vital] ~= value then
		state.published[vital] = value
		player:SetAttribute(vital, value)
	end
end

local function refill(player: Player, state: VitalState)
	state.stamina = VITALS.MAX_STAMINA
	state.mana = maxOf(player, "Mana")
	state.sprinting = false
	publish(player, state, "Stamina")
	publish(player, state, "Mana")
end

local function isMoving(player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return false
	end
	local velocity = root.AssemblyLinearVelocity
	return Vector2.new(velocity.X, velocity.Z).Magnitude > MOVING_SPEED
end

local function tick(dt: number)
	local now = os.clock()
	for player, state in states do
		if state.sprinting and isMoving(player) then
			state.stamina = math.max(0, state.stamina - VITALS.SPRINT_STAMINA_PER_SECOND * dt)
			state.lastStaminaSpend = now
			if state.stamina <= 0 then
				state.sprinting = false
			end
		elseif now - state.lastStaminaSpend >= VITALS.STAMINA_REGEN_DELAY then
			state.stamina = math.min(VITALS.MAX_STAMINA, state.stamina + VITALS.STAMINA_REGEN * dt)
		end
		local maxMana = maxOf(player, "Mana")
		state.mana = math.min(maxMana, state.mana + maxMana * VITALS.MANA_REGEN_PERCENT / 100 * dt)
		publish(player, state, "Stamina")
		publish(player, state, "Mana")
	end
end

local function onSprintState(player: Player, rawSprinting: unknown)
	if typeof(rawSprinting) ~= "boolean" then
		return
	end
	if not RateLimiter.allow(player, "SprintState", 10, 10) then
		return
	end
	local state = states[player]
	if state == nil then
		return
	end
	-- (The client waits for SPRINT_RESTART_STAMINA after running dry.)
	state.sprinting = rawSprinting and state.stamina > 0
end

local function onPlayerAdded(player: Player)
	if states[player] then
		return
	end
	local state: VitalState = {
		stamina = VITALS.MAX_STAMINA,
		mana = maxOf(player, "Mana"),
		lastStaminaSpend = 0,
		sprinting = false,
		published = {},
	}
	states[player] = state
	player:SetAttribute("MaxStamina", VITALS.MAX_STAMINA)
	player:SetAttribute("MaxMana", maxOf(player, "Mana")) -- (stats can come first)
	refill(player, state)
	player.CharacterAdded:Connect(function()
		if states[player] == state then
			refill(player, state)
		end
	end)
end

-- Sets how much mana the player can hold. What a bigger bar adds starts
-- empty, or taking a ring off and on would be free mana.
function VitalsService.setMaxMana(player: Player, amount: number)
	local most = math.max(1, math.floor(amount + 0.5))
	player:SetAttribute("MaxMana", most)
	local state = states[player]
	if state then
		state.mana = math.min(state.mana, most)
		publish(player, state, "Mana")
	end
end

-- True if the player has at least `amount` of `vital` right now.
function VitalsService.has(player: Player, vital: Vital, amount: number): boolean
	local state = states[player]
	return state ~= nil and valueOf(state, vital) >= amount
end

-- True if the player's `vital` can't go any higher.
function VitalsService.isFull(player: Player, vital: Vital): boolean
	return VitalsService.has(player, vital, maxOf(player, vital))
end

-- Spends `amount` of `vital` if the player has that much; false (and
-- nothing spent) if not.
function VitalsService.trySpend(player: Player, vital: Vital, amount: number): boolean
	local state = states[player]
	if state == nil or valueOf(state, vital) < amount then
		return false
	end
	if vital == "Stamina" then
		state.stamina -= amount
		state.lastStaminaSpend = os.clock()
	else
		state.mana -= amount
	end
	publish(player, state, vital)
	return true
end

-- Gives back `amount` of `vital`, up to the most they can have.
function VitalsService.restore(player: Player, vital: Vital, amount: number)
	local state = states[player]
	if state == nil or amount ~= amount or amount <= 0 then
		return
	end
	local most = maxOf(player, vital)
	if vital == "Stamina" then
		state.stamina = math.min(most, state.stamina + amount)
	else
		state.mana = math.min(most, state.mana + amount)
	end
	publish(player, state, vital)
end

function VitalsService.init()
	Remotes.get("SprintState").OnServerEvent:Connect(onSprintState)
end

function VitalsService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= TICK then
			tick(elapsed)
			elapsed = 0
		end
	end)
end

return VitalsService
