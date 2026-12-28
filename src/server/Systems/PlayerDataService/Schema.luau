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
local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)

type AccountProfile = Types.AccountProfile
type CharacterData = Types.CharacterData

local Schema = {}

Schema.CURRENT_VERSION = 2

-- MIGRATIONS[n] takes a version-n profile and returns it as version n + 1.
local MIGRATIONS: { [number]: (any) -> any } = {}

-- 1 -> 2 (Dec 15): items. Each character's `inventory` (itemId -> count,
-- never used) becomes `bag` (slot -> stack), and the class's starter
-- weapon, which used to be given out fresh every session, becomes a real
-- item worn in the Weapon slot.
MIGRATIONS[1] = function(data)
	if typeof(data.characters) == "table" then
		for _, character in data.characters do
			if typeof(character) == "table" then
				local bag = {}
				local slot = 1
				if typeof(character.inventory) == "table" then
					for itemId, count in character.inventory do
						if
							typeof(itemId) == "string"
							and typeof(count) == "number"
							and count >= 1
						then
							bag[tostring(slot)] = { id = itemId, n = math.floor(count) }
							slot += 1
						end
					end
				end
				character.inventory = nil
				character.bag = bag
				local starter = Weapons.STARTER[character.class]
				character.equipped = if starter then { Weapon = { id = starter, n = 1 } } else {}
				character.hotbar = {}
			end
		end
	end
	return data
end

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

-- { [string]: true }, dropping anything else.
local function cleanFlags(value: unknown): { [string]: boolean }
	local result: { [string]: boolean } = {}
	if typeof(value) == "table" then
		for key, flag in value :: { [any]: any } do
			if typeof(key) == "string" and flag == true then
				result[key] = true
			end
		end
	end
	return result
end

local function newQuests(): Types.QuestData
	return { active = {}, done = {}, tracked = "", jobDay = 0, jobs = {}, jobsDone = {} }
end

-- Quests taken, finished and tracked. Ids that no longer exist stay in the
-- save (a removed quest may come back); QuestService skips them.
local function cleanQuests(value: unknown): Types.QuestData
	local result = newQuests()
	if typeof(value) ~= "table" then
		return result
	end
	local raw = value :: { [string]: any }
	result.done = cleanFlags(raw.done)
	if typeof(raw.active) == "table" then
		for id, progress in raw.active :: { [any]: any } do
			if typeof(id) == "string" and typeof(progress) == "table" then
				local counts: { number } = {}
				for _, count in ipairs(progress) do
					table.insert(counts, cleanCount(count, 0))
				end
				result.active[id] = counts
			end
		end
	end
	if typeof(raw.tracked) == "string" then
		result.tracked = raw.tracked
	end
	result.jobDay = cleanCount(raw.jobDay, 0)
	-- Not cleanItemMap: a job just taken is at 0.
	if typeof(raw.jobs) == "table" then
		for id, count in raw.jobs :: { [any]: any } do
			if typeof(id) == "string" then
				result.jobs[id] = cleanCount(count, 0)
			end
		end
	end
	result.jobsDone = cleanFlags(raw.jobsDone)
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
	-- Every character starts with its class's weapon in hand.
	local equipped: { [string]: Types.ItemStack } = {}
	local starter = Weapons.STARTER[class]
	if starter then
		equipped.Weapon = { id = starter, n = 1 }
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
		npcMet = {},
		lessons = {},
		quests = newQuests(),
		log = {},
		coins = 0,
		bag = {},
		equipped = equipped,
		hotbar = {},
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
		settings = PlayerSettings.empty(),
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
	data.settings = PlayerSettings.clean(data.settings)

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
				local items = Bag.clean(raw)
				character.bag = items.bag
				character.equipped = items.equipped
				character.hotbar = items.hotbar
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
				character.npcMet = cleanFlags(raw.npcMet)
				character.lessons = cleanFlags(raw.lessons)
				character.quests = cleanQuests(raw.quests)
				character.log = cleanFlags(raw.log)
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
