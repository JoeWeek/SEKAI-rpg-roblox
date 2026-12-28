--!strict
-- Enemy definitions. Server only, so health and rewards can't be read or
-- changed by clients (they only see the Humanoid health bar). Other systems
-- can add their own types with MobService.register.

export type MobAttack = {
	damage: number, -- before the player's Defense
	radius: number, -- slam radius around the mob
	aggroRange: number, -- turns to face players this close
	reach: number, -- starts a slam when a player is this close
	windup: number, -- seconds of warning (red circle) before it lands
	cooldown: number,
}

export type MobType = {
	displayName: string,
	model: ("Dummy" | "Brute")?, -- the placeholder MobBuilder makes
	-- Makes the model instead (standing on groundCFrame). It needs what
	-- MobBuilder's have: a Humanoid at maxHealth, a Head and a PrimaryPart.
	build: ((groundCFrame: CFrame, displayName: string, maxHealth: number) -> Model)?,
	-- Runs when it dies, instead of the body sinking and fading. The body is
	-- removed after respawnTime either way.
	died: ((model: Model) -> ())?,
	maxHealth: number,
	defense: number,
	combatXp: number, -- shared between attackers by damage dealt
	respawnTime: number,
	-- Heals to full after this many seconds without being hit (nil = never).
	regenDelay: number?,
	attack: MobAttack?,
	-- Bosses also pay character XP (BossKill, and BossFirstKill once) to
	-- everyone who damaged them. Regular mobs (nil) give none.
	boss: { id: string, level: number }?,
}

local MobTypes: { [string]: MobType } = {
	TrainingDummy = {
		displayName = "Training Dummy",
		model = "Dummy",
		maxHealth = 300,
		defense = 0,
		combatXp = 30,
		respawnTime = 3,
		regenDelay = 6,
		attack = nil,
	},
	StoneBrute = {
		displayName = "Stone Brute",
		model = "Brute",
		maxHealth = 700,
		defense = 10,
		combatXp = 80,
		respawnTime = 6,
		regenDelay = 10,
		attack = {
			damage = 22,
			radius = 9,
			aggroRange = 24,
			reach = 10,
			windup = 0.9,
			cooldown = 3,
		},
	},
}

return MobTypes
