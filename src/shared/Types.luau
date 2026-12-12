--!strict
-- Shared type definitions. Anything that crosses the client/server boundary
-- (saved data shape, remote payloads) is typed here so both sides agree.

-- The five skills. Total level = sum of all skill levels.
export type SkillName = "Combat" | "Farming" | "Mining" | "Foraging" | "Artisanry"

-- Stats that skill levels feed into.
export type StatName = "Damage" | "Health" | "Defense" | "Speed" | "Intelligence"

export type ClassName = "Warrior"

export type SkillProgress = {
	level: number,
	xp: number,
}

-- One playable character. Each character progresses from zero and keeps
-- its own coins and bank (no sharing between characters).
export type CharacterData = {
	id: string,
	name: string,
	class: ClassName,
	skills: { [SkillName]: SkillProgress },
	coins: number,
	bank: { [string]: number }, -- itemId -> quantity
}

-- Everything saved for one Roblox account.
export type AccountProfile = {
	version: number, -- bump when the shape changes, and add a migration
	characterSlots: number,
	characters: { CharacterData },
}

-- Contract every server system / client controller follows.
-- init(): set up state, no yielding. start(): run, may yield.
export type Module = {
	init: (() -> ())?,
	start: (() -> ())?,
}

return nil
