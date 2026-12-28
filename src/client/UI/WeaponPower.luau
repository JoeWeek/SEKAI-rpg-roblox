--!strict
-- WeaponPower: how hard weapons hit in your character's hands, for windows
-- to show. Worked out from what the server publishes, the way its own
-- StatMath does.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local StatMath = require(ReplicatedStorage.Shared.Progression.StatMath)

type AttributeName = Types.AttributeName

local player = Players.LocalPlayer

local WeaponPower = {}

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- Rounds to 2 decimals, like the server does.
local function tidy(value: number): number
	return math.round(value * 100) / 100
end

-- Ability points spent on `attribute`.
function WeaponPower.points(attribute: AttributeName): number
	return getNumber(`AP_{attribute}`)
end

-- The weapon you're holding (nil = none).
function WeaponPower.held(): Weapons.Weapon?
	local id = player:GetAttribute("Weapon")
	return if typeof(id) == "string" then Weapons.get(id) else nil
end

-- % of its base damage `weapon` has with your ability points (100 = none).
function WeaponPower.percent(weapon: Weapons.Weapon): number
	local points: { [AttributeName]: number } = {}
	for _, attribute: AttributeName in Config.ATTRIBUTES do
		points[attribute] = WeaponPower.points(attribute)
	end
	return StatMath.weaponPercent(weapon, points)
end

-- The Damage stat's % with the weapon you're holding: your points and every
-- other bonus together.
function WeaponPower.statPercent(): number
	local weapon = WeaponPower.held()
	local percent = if weapon then WeaponPower.percent(weapon) else 100
	return tidy(getNumber("StatPct_Damage") * percent / 100)
end

-- Your Damage stat with `weapon` in hand.
function WeaponPower.damage(weapon: Weapons.Weapon): number
	local statPercent = math.max(100, getNumber("StatPct_Damage"))
	return tidy(weapon.damage * WeaponPower.percent(weapon) / 100 * statPercent / 100)
end

return WeaponPower
