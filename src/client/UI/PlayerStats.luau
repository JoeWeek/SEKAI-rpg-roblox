--!strict
-- PlayerStats: your character's stats for windows to show, from what the
-- server publishes (StatsService), and what they come to with other gear on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local StatMath = require(ReplicatedStorage.Shared.Progression.StatMath)

type AttributeName = Types.AttributeName
type ItemDef = ItemDefs.ItemDef
type StatName = Types.StatName

local player = Players.LocalPlayer

local PlayerStats = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

function PlayerStats.get(stat: StatName): number
	return getNumber(`Stat_{stat}`)
end

-- Ability points spent on `attribute`.
function PlayerStats.points(attribute: AttributeName): number
	return getNumber(`AP_{attribute}`)
end

-- What you hit for: Damage * (100% + Strength). `more` is what to count on
-- top of your stats (points being tried out).
function PlayerStats.totalDamage(more: { [StatName]: number }?): number
	local extra: { [StatName]: number } = more or {}
	return StatMath.raise(
		PlayerStats.get("Damage") + (extra["Damage" :: StatName] or 0),
		PlayerStats.get("Strength") + (extra["Strength" :: StatName] or 0)
	)
end

-- The size of your mana bar, the same way.
function PlayerStats.totalMana(more: { [StatName]: number }?): number
	local extra: { [StatName]: number } = more or {}
	return StatMath.raise(
		PlayerStats.get("Mana") + (extra["Mana" :: StatName] or 0),
		PlayerStats.get("Intelligence") + (extra["Intelligence" :: StatName] or 0)
	)
end

-- What you'd hit for with `def` in place of `worn` (what's in its slot now).
function PlayerStats.damageWith(def: ItemDef, worn: ItemDef?): number
	local change: { [StatName]: number } = {}
	if def.stats then
		for stat: StatName, value in def.stats do
			change[stat] = value
		end
	end
	if worn and worn.stats then
		for stat: StatName, value in worn.stats do
			change[stat] = (change[stat] or 0) - value
		end
	end
	return PlayerStats.totalDamage(change)
end

return PlayerStats
