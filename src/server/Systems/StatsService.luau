--!strict
-- StatsService: works out each player's stats (Damage, Health, Defense,
-- Speed, Intelligence, Crit Chance, Crit Damage) and applies them:
--   Health -> Humanoid.MaxHealth, Speed -> Humanoid.WalkSpeed,
--   Intelligence -> the size of the mana bar (VitalsService).
-- Damage, Defense and the crit stats are read by combat through getStats().
--
-- Every stat = flat value * stat% / 100, with all % bonuses added into
-- stat% (see Shared/Progression/StatMath). Flat values come from the class,
-- the held weapon's damage (raised by the ability points it's rated for),
-- the character level's HP and worn armour; % comes from skill levels,
-- ability points and worn rings and amulets.
--
-- Stats are always computed on the server and never taken from a client.
-- Published as Player attributes Stat_<Name> (final value) and
-- StatPct_<Name> (stat%) so the HUD can show them.
--
-- TODO later: buff bonuses (StatMath's bonusPercent).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local StatMath = require(ReplicatedStorage.Shared.Progression.StatMath)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local EquipmentService = require(script.Parent.EquipmentService)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillsService = require(script.Parent.SkillsService)
local VitalsService = require(script.Parent.VitalsService)

type Stats = Types.Stats
type StatName = Types.StatName

local StatsService = {}

local statsByPlayer: { [Player]: Stats } = {}

local function applyToHumanoid(player: Player, stats: Stats, fullHeal: boolean)
	local model = player.Character
	local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local maxHealth = math.max(1, math.floor(stats.Health + 0.5))
	local ratio = humanoid.Health / math.max(humanoid.MaxHealth, 1)
	humanoid.MaxHealth = maxHealth
	humanoid.Health = if fullHeal then maxHealth else math.clamp(ratio * maxHealth, 1, maxHealth)
	humanoid.WalkSpeed = stats.Speed
end

-- Rounds to 2 decimals for display.
local function tidy(value: number): number
	return math.floor(value * 100 + 0.5) / 100
end

local function recompute(player: Player, fullHeal: boolean)
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil or player.Parent ~= Players then
		return
	end
	local weapon = EquipmentService.getWeapon(player)
	local gearFlat, gearPercent = InventoryService.gearTotals(player)
	local stats, _flat, percent = StatMath.compute({
		class = character.class,
		skillXp = character.skillXp,
		attributes = character.attributes,
		charLevel = CharLevel.levelFromXp(character.charXp),
		weapon = weapon,
		gearFlat = gearFlat :: any,
		bonusPercent = gearPercent :: any,
	})
	statsByPlayer[player] = stats
	for _, stat: StatName in Config.STATS do
		player:SetAttribute(`Stat_{stat}`, tidy((stats :: any)[stat]))
		player:SetAttribute(`StatPct_{stat}`, tidy((percent :: any)[stat]))
	end
	applyToHumanoid(player, stats, fullHeal)
	VitalsService.setMaxMana(player, stats.Intelligence)
end

-- Current stats, or nil if the player hasn't loaded yet.
function StatsService.getStats(player: Player): Stats?
	return statsByPlayer[player]
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(model)
		model:WaitForChild("Humanoid", 10)
		local stats = statsByPlayer[player]
		if stats and player.Character == model then
			applyToHumanoid(player, stats, true)
		end
	end)
end

function StatsService.init()
	PlayerDataService.activeCharacterChanged:connect(function(player)
		recompute(player, true)
	end)
	SkillsService.levelChanged:connect(function(player)
		recompute(player, false)
	end)
	CharacterLevelService.levelChanged:connect(function(player)
		recompute(player, false)
	end)
	CharacterLevelService.attributesChanged:connect(function(player)
		recompute(player, false)
	end)
	EquipmentService.weaponChanged:connect(function(player)
		recompute(player, false)
	end)
	InventoryService.equippedChanged:connect(function(player)
		recompute(player, false)
	end)
end

function StatsService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		statsByPlayer[player] = nil
	end)
end

return StatsService
