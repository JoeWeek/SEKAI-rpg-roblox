--!strict
-- The saved data shape: defaults for new accounts and characters, schema
-- migrations, and a repair pass that runs on every load.
--
-- Changing the saved shape:
--   * Adding a field with a safe default: add it to newProfile/newCharacter
--     and to reconcile(). No version bump needed.
--   * Renaming, moving or reinterpreting a field: bump CURRENT_VERSION and
--     add MIGRATIONS[oldVersion] that upgrades old saves. Never edit a
--     migration once it has shipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)

type AccountProfile = Types.AccountProfile
type CharacterData = Types.CharacterData

local Schema = {}

Schema.CURRENT_VERSION = 1

-- MIGRATIONS[n] takes a version-n profile and returns it as version n + 1.
local MIGRATIONS: { [number]: (any) -> any } = {}

local function isFiniteNumber(value: unknown): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

-- Whole number >= 0, or the fallback.
local function cleanCount(value: unknown, fallback: number): number
	if isFiniteNumber(value) then
		return math.max(0, math.floor(value :: number))
	end
	return fallback
end

-- { [string]: positive whole number }, dropping anything malformed.
local function cleanItemMap(value: unknown): { [string]: number }
	local result: { [string]: number } = {}
	if typeof(value) == "table" then
		for itemId, quantity in value :: { [any]: any } do
			local count = cleanCount(quantity, 0)
			if typeof(itemId) == "string" and count > 0 then
				result[itemId] = count
			end
		end
	end
	return result
end

function Schema.deepCopy<T>(value: T): T
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value :: { [any]: any } do
		copy[key] = Schema.deepCopy(child)
	end
	return (copy :: any) :: T
end

function Schema.newCharacter(
	id: string,
	name: string,
	class: Types.ClassName,
	now: number
): CharacterData
	local skillXp: { [Types.SkillName]: number } = {}
	local skillLevelsPaid: { [Types.SkillName]: number } = {}
	for _, skill: Types.SkillName in Config.SKILLS do
		skillXp[skill] = 0
		skillLevelsPaid[skill] = 0
	end
	return {
		id = id,
		name = name,
		class = class,
		createdAt = now,
		lastPlayedAt = now,
		skillXp = skillXp,
		charXp = 0,
		apSpent = 0,
		skillLevelsPaid = skillLevelsPaid,
		activityDone = {},
		activityDay = 0,
		activityCounts = {},
		coins = 0,
		inventory = {},
		bank = {},
	}
end

function Schema.newProfile(now: number): AccountProfile
	return {
		version = Schema.CURRENT_VERSION,
		createdAt = now,
		extraCharacterSlots = 0,
		characters = {},
		lastCharacterId = nil,
	}
end

-- Upgrades an old profile to CURRENT_VERSION. Returns nil plus a reason if
-- it can't (unknown version, or saved by a newer version of the game).
function Schema.migrate(data: any): (any?, string?)
	local version = data.version
	if typeof(version) ~= "number" or version < 1 or version ~= math.floor(version) then
		return nil, "badVersion"
	end
	if version > Schema.CURRENT_VERSION then
		-- A newer server saved this. Loading it here could drop fields this
		-- server doesn't know about, so refuse instead.
		return nil, "newerVersion"
	end
	while data.version < Schema.CURRENT_VERSION do
		local step = MIGRATIONS[data.version]
		if not step then
			return nil, "missingMigration"
		end
		local nextVersion = data.version + 1
		data = step(data)
		data.version = nextVersion
	end
	return data, nil
end

-- Repairs a (migrated) profile in place: fills missing fields with defaults
-- and drops malformed values, so the rest of the game can trust the shape.
function Schema.reconcile(data: any, now: number): AccountProfile
	data.createdAt = cleanCount(data.createdAt, now)
	data.extraCharacterSlots = cleanCount(data.extraCharacterSlots, 0)
	if typeof(data.lastCharacterId) ~= "string" then
		data.lastCharacterId = nil
	end

	local characters: { CharacterData } = {}
	if typeof(data.characters) == "table" then
		for _, raw in ipairs(data.characters) do
			if typeof(raw) == "table" and typeof(raw.id) == "string" then
				local class = if table.find(Config.CLASSES, raw.class)
					then raw.class
					else Config.CLASSES[1]
				local character = Schema.newCharacter(raw.id, "", class, now)
				character.name = if typeof(raw.name) == "string" then raw.name else "Adventurer"
				character.createdAt = cleanCount(raw.createdAt, now)
				character.lastPlayedAt = cleanCount(raw.lastPlayedAt, now)
				character.coins = cleanCount(raw.coins, 0)
				character.inventory = cleanItemMap(raw.inventory)
				character.bank = cleanItemMap(raw.bank)
				local rawXp = if typeof(raw.skillXp) == "table" then raw.skillXp else {}
				local rawPaid = if typeof(raw.skillLevelsPaid) == "table"
					then raw.skillLevelsPaid
					else {}
				for _, skill: Types.SkillName in Config.SKILLS do
					character.skillXp[skill] =
						math.min(cleanCount(rawXp[skill], 0), SkillMath.MAX_XP)
					-- Saves from before character level have no record, so
					-- their skill levels pay out character XP on next load.
					character.skillLevelsPaid[skill] =
						math.clamp(cleanCount(rawPaid[skill], 0), 0, SkillMath.MAX_LEVEL)
				end
				character.charXp = math.min(cleanCount(raw.charXp, 0), CharLevel.MAX_XP)
				character.apSpent = cleanCount(raw.apSpent, 0)
				if typeof(raw.activityDone) == "table" then
					for id, done in raw.activityDone :: { [any]: any } do
						if typeof(id) == "string" and done == true then
							character.activityDone[id] = true
						end
					end
				end
				character.activityDay = cleanCount(raw.activityDay, 0)
				character.activityCounts = cleanItemMap(raw.activityCounts)
				table.insert(characters, character)
			end
		end
	end
	data.characters = characters

	return data :: AccountProfile
end

-- Total character slots for an account (free + bought, capped).
function Schema.characterSlots(profile: AccountProfile): number
	return math.min(
		Config.FREE_CHARACTER_SLOTS + profile.extraCharacterSlots,
		Config.MAX_CHARACTER_SLOTS
	)
end

return Schema
