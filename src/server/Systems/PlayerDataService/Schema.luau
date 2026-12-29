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
--
-- Servers with older code can load a save that newer code wrote: old servers
-- stay up for a while after an update, and the dungeon is a second place
-- that's published by itself. So nothing here may drop what it doesn't know:
--   * fields, skills and items it doesn't know are kept as they are
--   * what it can't hold at all (a class, gear slot or bag slot it doesn't
--     have) makes it refuse the save (canHold), like a newer version does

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

Schema.CURRENT_VERSION = 3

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

-- 2 -> 3 (Dec 28): enhanced gear. Item stacks can carry `plus`. Nothing in
-- old saves changes; the new number is so that servers with older code,
-- which would drop every item back to +0, refuse the save instead.
MIGRATIONS[2] = function(data)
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

-- A copy of `value` that DataStores will take, and the paths of what had to
-- be left out: numbers that aren't finite, and anything that isn't plain
-- data. reconcile() puts the default back on the next load.
function Schema.savableCopy<T>(value: T): (T, { string })
	local dropped: { string } = {}
	local function copy(from: any, path: string): any
		local kind = typeof(from)
		if kind == "table" then
			local result = {}
			for key, child in from :: { [any]: any } do
				result[key] = copy(child, `{path}.{key}`)
			end
			return result
		elseif kind == "string" or kind == "boolean" or isFiniteNumber(from) then
			return from
		end
		table.insert(dropped, path)
		return nil
	end
	return copy(value, "profile"), dropped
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
	local attributes: { [Types.AttributeName]: number } = {}
	for _, attribute: Types.AttributeName in Config.ATTRIBUTES do
		attributes[attribute] = 0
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
		attributes = attributes,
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
		receipts = {},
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

-- Whether this server has room for everything in a (migrated) profile. If
-- not, newer code saved it and this server must leave it alone.
function Schema.canHold(data: any): boolean
	if typeof(data.characters) ~= "table" then
		return true
	end
	for _, raw in data.characters do
		if typeof(raw) ~= "table" then
			continue
		end
		if typeof(raw.class) == "string" and not table.find(Config.CLASSES, raw.class) then
			return false
		end
		if typeof(raw.equipped) == "table" then
			for slot in raw.equipped :: { [any]: any } do
				if not Bag.isEquipSlot(slot) then
					return false
				end
			end
		end
		if typeof(raw.bag) == "table" then
			for key in raw.bag :: { [any]: any } do
				if not Bag.isBagSlot(tonumber(key)) then
					return false
				end
			end
		end
	end
	return true
end

-- Copies the entries of `raw` that `known` doesn't have (saved by newer code).
local function keepUnknown(known: { [any]: any }, raw: { [any]: any })
	for key, value in raw do
		if typeof(key) == "string" and known[key] == nil then
			known[key] = value
		end
	end
end

-- Repairs a (migrated) profile in place: fills missing fields with defaults
-- and replaces malformed values, so the rest of the game can trust the shape.
-- Fields it doesn't know stay.
function Schema.reconcile(data: any, now: number): AccountProfile
	data.createdAt = cleanCount(data.createdAt, now)
	data.extraCharacterSlots = cleanCount(data.extraCharacterSlots, 0)
	if typeof(data.lastCharacterId) ~= "string" then
		data.lastCharacterId = nil
	end
	data.settings = PlayerSettings.clean(data.settings)
	data.receipts = cleanItemMap(data.receipts)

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
				local rawAttributes = if typeof(raw.attributes) == "table"
					then raw.attributes
					else {}
				for _, attribute: Types.AttributeName in Config.ATTRIBUTES do
					character.attributes[attribute] = cleanCount(rawAttributes[attribute], 0)
				end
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
				keepUnknown(character.attributes, rawAttributes)
				keepUnknown(character.skillXp, rawXp)
				keepUnknown(character.skillLevelsPaid, rawPaid)
				keepUnknown(character :: any, raw)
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
