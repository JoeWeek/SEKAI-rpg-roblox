--!strict
-- Shared type definitions. Anything that crosses the client/server boundary
-- (saved data shape, remote payloads) is typed here so both sides agree.

-- The five skills. Each skill level adds a % to its linked stat. Character
-- level is a separate progression (see Shared/Progression/CharLevel).
export type SkillName = "Combat" | "Farming" | "Mining" | "Foraging" | "Artisanry"

-- Stats that skill levels feed into.
export type StatName = "Damage" | "Health" | "Defense" | "Speed" | "Intelligence"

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

-- A character's stats (final values, or the % that multiplies each).
export type Stats = {
	Damage: number,
	Health: number,
	Defense: number,
	Speed: number,
	Intelligence: number,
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
	apSpent: number, -- class AP spent (earned AP comes from the level)
	-- Highest level of each skill that has already paid out character XP.
	skillLevelsPaid: { [SkillName]: number },
	-- One-time activity rewards already claimed, as "<Activity>:<key>".
	activityDone: { [string]: boolean },
	-- Daily-limited activity counts for day `activityDay` (UTC days since 1970).
	activityDay: number,
	activityCounts: { [string]: number },
	coins: number,
	inventory: { [string]: number }, -- itemId -> quantity carried
	bank: { [string]: number }, -- itemId -> quantity stored (this character only)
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
}

-- Contract every server system / client controller follows.
-- init(): set up state, no yielding. start(): run, may yield.
export type Module = {
	init: (() -> ())?,
	start: (() -> ())?,
}

return nil
