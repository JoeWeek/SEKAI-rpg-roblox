--!strict
-- Shared type definitions. Anything that crosses the client/server boundary
-- (saved data shape, remote payloads) is typed here so both sides agree.

-- The five skills. Total level = sum of all skill levels.
export type SkillName = "Combat" | "Farming" | "Mining" | "Foraging" | "Artisanry"

-- Stats that skill levels feed into.
export type StatName = "Damage" | "Health" | "Defense" | "Speed" | "Intelligence"

export type ClassName = "Warrior"

-- A character's computed stats (from class + skill levels).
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
