--!strict
-- Enemy definitions. Server only, so health and rewards can't be read or
-- changed by clients (they only see the Humanoid health bar). Other systems
-- can add their own types with MobService.register.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ghosts = require(ReplicatedStorage.Shared.Combat.Ghosts)

export type MobAttack = {
	damage: number, -- before the player's Defense
	radius: number, -- slam radius around the mob
	aggroRange: number, -- turns to face players this close
	reach: number, -- starts a slam when a player is this close
	windup: number, -- seconds of warning (red circle) before it lands
	cooldown: number,
}

-- How a mob that moves behaves (see Walker). Distances in studs, speeds in
-- studs per second (players walk at 24).
export type Walk = {
	detect: number, -- notices a player this close, if it can see them
	lose: number, -- gives up on one further away than this
	leash: number, -- never goes further than this from its home
	roamRadius: number, -- drifts this far round its home
	roamSpeed: number,
	chaseSpeed: number,
	stand: number, -- stops this far from the player to attack
}

-- A swing at whoever is in front of it.
export type MobStrike = {
	move: Ghosts.Strike, -- its timing and reach
	damage: number, -- before the player's Defense
	missChance: number, -- 0 to 1, rolled for each player it would hit
	cooldown: number, -- seconds between one ending and the next
}

-- Rolled separately for every player who helped with the kill.
export type Drop = {
	item: string,
	chance: number, -- 0 to 1
	min: number, -- how many
	max: number,
}

export type MobType = {
	displayName: string,
	-- The two tiers of mobs that spawn in the world (nil: neither).
	category: ("Mob" | "EliteMob")?,
	-- Its model in the place: ServerStorage > Mobs > this name. If that's
	-- missing it looks like `model` instead.
	template: string?,
	model: ("Dummy" | "Brute")?, -- the placeholder MobBuilder makes
	hover: number?, -- floats this far off the ground
	body: Vector3?, -- the box hits have to touch (the whole model if left out)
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
	-- Seconds the body stays before it's cleared away, for one that doesn't
	-- come back by itself (respawnTime if left out).
	bodyTime: number?,
	-- Heals to full after this many seconds without being hit (nil = never).
	regenDelay: number?,
	attack: MobAttack?, -- slams the ground without moving
	walk: Walk?, -- moves about; needs a `template` with a jointed rig
	strike: MobStrike?, -- what a mob that walks attacks with
	drops: { Drop }?,
	-- One more roll, for one of these items (each as likely).
	treasure: { chance: number, items: { string } }?,
	-- Bosses also pay character XP (BossKill, and BossFirstKill once) to
	-- everyone who damaged them. Regular mobs (nil) give none.
	boss: { id: string, level: number }?,
}

-- What new players hope an Elite Ghost leaves behind: a first ring or
-- amulet, each good for a different stat (Items/Catalog/Accessories).
local GHOST_ACCESSORIES = {
	"RestlessBand",
	"MournersRing",
	"WispRing",
	"WardensLocket",
	"HollowEye",
	"DriftersCharm",
}

local MobTypes: { [string]: MobType } = {
	TrainingDummy = {
		displayName = "Training Dummy",
		template = "TrainingDummy",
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
		template = "StoneBrute",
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
	-- The ruined castle's ghosts (Region 1). MobSpawner puts them there.
	Ghost = {
		displayName = "Ghost",
		category = "Mob",
		template = "Ghost",
		model = "Dummy",
		hover = 0.2,
		body = Vector3.new(2.6, 5.4, 2.4),
		maxHealth = 100,
		defense = 0,
		combatXp = 30,
		respawnTime = 30,
		bodyTime = 2.5,
		walk = {
			detect = 10,
			lose = 30,
			leash = 48,
			roamRadius = 12,
			roamSpeed = 5,
			chaseSpeed = 17,
			stand = 4.2,
		},
		strike = {
			move = Ghosts.STRIKES.Ghost,
			damage = 5,
			missChance = 0.3,
			cooldown = 1.4,
		},
		drops = {
			{ item = "Ectoplasm", chance = 0.6, min = 1, max = 1 },
			{ item = "Leather", chance = 0.5, min = 1, max = 1 },
		},
	},
	EliteGhost = {
		displayName = "Elite Ghost",
		category = "EliteMob",
		template = "EliteGhost",
		model = "Brute",
		hover = 0.27,
		body = Vector3.new(4.2, 8.2, 3.6),
		maxHealth = 1000,
		defense = 0,
		combatXp = 200,
		respawnTime = 30,
		bodyTime = 2.5,
		walk = {
			detect = 12,
			lose = 32,
			leash = 48,
			roamRadius = 9,
			roamSpeed = 4,
			chaseSpeed = 15,
			stand = 6.5,
		},
		strike = {
			move = Ghosts.STRIKES.EliteGhost,
			damage = 20,
			missChance = 0,
			cooldown = 1.6,
		},
		drops = {
			{ item = "Ectoplasm", chance = 1, min = 3, max = 5 },
			{ item = "Leather", chance = 1, min = 2, max = 3 },
			{ item = "KiteShield", chance = 0.03, min = 1, max = 1 },
		},
		treasure = { chance = 0.08, items = GHOST_ACCESSORIES },
	},
}

return MobTypes
