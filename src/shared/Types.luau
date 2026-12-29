--!strict
-- Shared type definitions. Anything that crosses the client/server boundary
-- (saved data shape, remote payloads) is typed here so both sides agree.

-- The six skills. Each skill level adds to its linked stat. Character
-- level is a separate progression (see Shared/Progression/CharLevel).
export type SkillName = "Combat" | "Farming" | "Mining" | "Foraging" | "Artisanry" | "Fishing"

-- A character's stats. Damage, Health and Mana are flat numbers; the rest
-- are percentages (see Config.PERCENT_STATS and StatMath).
export type StatName =
	"Damage"
	| "Strength"
	| "Health"
	| "Defense"
	| "Mana"
	| "Intelligence"
	| "Speed"
	| "CritChance"
	| "CritDamage"

-- What ability points (AP) are spent on (see Config.CLASS_ATTRIBUTES).
export type AttributeName = "Strength" | "Vitality" | "Agility" | "Intelligence" | "Dexterity"

export type ClassName = "Warrior"

-- Features that unlock at a character level (Config.UNLOCK_LEVELS).
export type Feature =
	"DailyQuests"
	| "CollectionLog"
	| "Parties"
	| "Bazaar"
	| "AuctionHouse"
	| "WorldBosses"
	| "HardModeDungeons"

export type Stats = {
	Damage: number,
	Strength: number,
	Health: number,
	Defense: number,
	Mana: number,
	Intelligence: number,
	Speed: number,
	CritChance: number,
	CritDamage: number,
}

-- One pile of an item: `n` of item `id` (see Shared/Items/ItemDefs). Gear
-- never stacks, so it's always n = 1, and it can be enhanced: `plus` is its
-- level, 1 to 10 (nil = +0; see Shared/Items/Enhance).
export type ItemStack = {
	id: string,
	n: number,
	plus: number?,
}

-- Where a character's items are (see Shared/Items/Bag). Saved as is, so
-- every key is a string (DataStores can't hold tables with gaps):
--   bag       slot "1".."60" -> stack (empty slots have no entry)
--   equipped  equipment slot ("Helmet", "Weapon", ...) -> stack
--   hotbar    hotbar slot "2".."10" -> item id (slot 1 is always the weapon)
export type InventoryData = {
	bag: { [string]: ItemStack },
	equipped: { [string]: ItemStack },
	hotbar: { [string]: string },
}

-- A character's quests (see Shared/Quests/QuestLogic).
export type QuestData = {
	-- Quests taken: id -> how far each objective is, in order.
	active: { [string]: { number } },
	done: { [string]: boolean },
	-- The quest the marker follows ("" = the story).
	tracked: string,
	-- The quest board's daily jobs, for day `jobDay` (UTC days since 1970).
	jobDay: number,
	jobs: { [string]: number }, -- taken today -> progress
	jobsDone: { [string]: boolean },
}

-- One playable character. Each character progresses from zero and keeps
-- its own coins, inventory and bank (nothing is shared between characters).
--
-- Skills are saved as total XP only. The level is worked out from the XP
-- curve (see SkillMath), so tuning the curve later can never leave a saved
-- level out of step with its XP.
export type CharacterData = {
	id: string,
	name: string,
	class: ClassName,
	createdAt: number, -- os.time()
	lastPlayedAt: number, -- os.time()
	skillXp: { [SkillName]: number },
	-- Character level, saved as total XP like skills.
	charXp: number,
	-- AP put into each attribute (earned AP comes from the level).
	attributes: { [AttributeName]: number },
	-- Highest level of each skill that has already paid out character XP.
	skillLevelsPaid: { [SkillName]: number },
	-- One-time activity rewards already claimed, as "<Activity>:<key>".
	activityDone: { [string]: boolean },
	-- Daily-limited activity counts for day `activityDay` (UTC days since 1970).
	activityDay: number,
	activityCounts: { [string]: number },
	-- NPCs this character has talked to (NpcId -> true); their first-talk
	-- gift has been handed over.
	npcMet: { [string]: boolean },
	-- What NPCs have taught this character ("Mining", "Smelting"...).
	lessons: { [string]: boolean },
	quests: QuestData,
	-- The collection log: items this character has ever had (id -> true).
	log: { [string]: boolean },
	coins: number,
	-- What the character carries (see InventoryData).
	bag: { [string]: ItemStack },
	equipped: { [string]: ItemStack },
	hotbar: { [string]: string },
	bank: { [string]: number }, -- itemId -> quantity stored (this character only)
}

-- A player's choices from the Menu (see Shared/PlayerSettings, which knows
-- what each may be). Only what they changed from the default is in here.
export type SavedSettings = {
	general: { [string]: number | boolean | string }, -- sound and popups
	computer: { [string]: number | boolean | string }, -- graphics on a computer
	touch: { [string]: number | boolean | string }, -- graphics on a phone or tablet
	keys: { [string]: string }, -- "Dodge/1" -> "Q"; slot 2 is the second key
}

-- Everything saved for one Roblox account.
export type AccountProfile = {
	version: number, -- schema version; see PlayerDataService/Schema
	createdAt: number,
	-- Slots bought with Robux. Total slots = Config.FREE_CHARACTER_SLOTS + this,
	-- so changing the free amount later applies to everyone.
	extraCharacterSlots: number,
	characters: { CharacterData },
	lastCharacterId: string?, -- character to pick automatically on join
	settings: SavedSettings, -- shared by every character
	-- Robux purchases handed over (Roblox's PurchaseId -> os.time()), so none
	-- counts twice; see PurchaseService.
	receipts: { [string]: number },
}

-- What the main menu shows of a character.
export type CharacterSummary = {
	id: string,
	name: string,
	class: ClassName,
	level: number,
	weapon: string?, -- the item id in its Weapon slot
	worn: { [string]: string }, -- the armour that shows: slot -> item id
	lastPlayedAt: number, -- os.time()
}

-- What the main menu shows of an account.
export type AccountSummary = {
	characters: { CharacterSummary },
	slots: number, -- characters it has room for
	selected: string?, -- the character to start on
}

-- Contract every server system / client controller follows.
-- init(): set up state, no yielding. start(): run, may yield.
export type Module = {
	init: (() -> ())?,
	start: (() -> ())?,
}

return nil
