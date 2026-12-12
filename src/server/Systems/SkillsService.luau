--!strict
-- SkillsService: owns skill XP for Combat, Farming, Mining, Foraging and
-- Artisanry. Total level = sum of all skill levels.
--
-- XP is only ever granted by server-side code (a kill the server saw, a
-- harvest the server validated), never because a client asked for it.
--
-- Publishes to clients as Player attributes (public, read-only for them):
--   Xp_<Skill> = total XP, TotalLevel = sum of levels
-- and fires the XpGained remote to the owner for popups.
--
-- TODO later: party XP bonus (+10% per nearby member, max 4).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataService = require(script.Parent.PlayerDataService)

type SkillName = Types.SkillName

local SkillsService = {}

-- (player, skill, amountGained)
SkillsService.xpGained = Signal.new() :: Signal.Signal<Player, SkillName, number>
-- (player, skill, newLevel, oldLevel). Fires on any level change, up or down.
SkillsService.levelChanged = Signal.new() :: Signal.Signal<Player, SkillName, number, number>

local xpGainedRemote: RemoteEvent

local function publishAll(player: Player, character: Types.CharacterData)
	for _, skill: SkillName in Config.SKILLS do
		player:SetAttribute(`Xp_{skill}`, character.skillXp[skill])
	end
	player:SetAttribute("TotalLevel", SkillMath.totalLevel(character.skillXp))
end

function SkillsService.getXp(player: Player, skill: SkillName): number
	local character = PlayerDataService.getActiveCharacter(player)
	return if character then character.skillXp[skill] or 0 else 0
end

function SkillsService.getLevel(player: Player, skill: SkillName): number
	return SkillMath.levelFromXp(SkillsService.getXp(player, skill))
end

function SkillsService.getTotalLevel(player: Player): number
	local character = PlayerDataService.getActiveCharacter(player)
	return if character then SkillMath.totalLevel(character.skillXp) else 0
end

-- Adds XP to the player's active character. Server code only.
-- Returns the XP actually added (0 if nothing changed, e.g. max level).
function SkillsService.grantXp(player: Player, skill: SkillName, amount: number): number
	if not table.find(Config.SKILLS, skill) then
		return 0
	end
	-- Rejects NaN, infinity, negatives and fractions below 1.
	if amount ~= amount or amount == math.huge or amount < 1 then
		return 0
	end
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil or not PlayerDataService.isLoaded(player) then
		return 0
	end

	local before = character.skillXp[skill] or 0
	local after = math.min(before + math.floor(amount), SkillMath.MAX_XP)
	local gained = after - before
	if gained <= 0 then
		return 0
	end
	character.skillXp[skill] = after

	local oldLevel = SkillMath.levelFromXp(before)
	local newLevel = SkillMath.levelFromXp(after)

	player:SetAttribute(`Xp_{skill}`, after)
	if newLevel ~= oldLevel then
		player:SetAttribute("TotalLevel", SkillMath.totalLevel(character.skillXp))
	end
	xpGainedRemote:FireClient(player, skill, gained, after)

	SkillsService.xpGained:fire(player, skill, gained)
	if newLevel ~= oldLevel then
		SkillsService.levelChanged:fire(player, skill, newLevel, oldLevel)
	end
	return gained
end

-- Sets a skill's total XP directly (testing tools, admin fixes). Server only.
function SkillsService.setXp(player: Player, skill: SkillName, xp: number)
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil or not table.find(Config.SKILLS, skill) or xp ~= xp then
		return
	end
	local oldLevel = SkillMath.levelFromXp(character.skillXp[skill] or 0)
	character.skillXp[skill] = math.clamp(math.floor(xp), 0, SkillMath.MAX_XP)
	local newLevel = SkillMath.levelFromXp(character.skillXp[skill])
	publishAll(player, character)
	if newLevel ~= oldLevel then
		SkillsService.levelChanged:fire(player, skill, newLevel, oldLevel)
	end
end

function SkillsService.init()
	xpGainedRemote = Remotes.get("XpGained")

	PlayerDataService.activeCharacterChanged:connect(function(player, character)
		if player.Parent == Players then
			publishAll(player, character)
		end
	end)
end

return SkillsService
