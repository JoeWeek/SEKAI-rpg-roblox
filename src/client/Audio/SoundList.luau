--!strict
-- SoundList: every sound SEKAI plays, by name. Sfx (next to this) plays
-- them; this file is only the list, so a sound can be swapped here without
-- touching any other code.
--
-- Each sound:
--   bus     which volume slider in Menu -> Settings it follows:
--           "UI", "Combat", "World" (footsteps, gathering, fishing, the
--           forge), "Ambience" (birds, wind, the crowd, water, the cave)
--           or "Music" (the songs, which are listed in Music instead)
--   clips   one or more takes; each play picks one at random (never the
--           same take twice in a row). A take is an audio asset id, and
--           optionally `from`/`to` (seconds: play only that part of the
--           file) and `gain` (evens out how loud the files are)
--   volume  how loud this sound sits in the mix (0..1)
--   pitch   random playback speed range, so repeats don't sound copied
--   range   for sounds in the world: full volume within range[1] studs,
--           fading to silence at range[2]
--   limit   at most this many playing at once (default 6)
--   gap     seconds that must pass before it plays again (default 0)
--
-- The ids are Roblox's licensed Pro Sound Effects library (free to use in
-- any experience), Roblox's own UI sounds, AmbientSorcery's matched
-- footstep and UI set from the Creator Store, and Joseph's own recordings
-- (the level-ups, the Ground Slam landing). `gain` comes from measuring
-- each file's loudness (AudioPlayer:GetWaveformAsync), so every take lands
-- near the same level before `volume` is applied: changing `volume` is all
-- it takes to make a sound louder or quieter.
--
-- To swap one: Studio > Toolbox > Creator Store > Audio, right-click a
-- sound > Copy Asset ID, and replace the id (set its gain to 1, then tune
-- `volume` by ear).

export type Bus = "UI" | "Combat" | "World" | "Ambience" | "Music"

export type Clip = {
	id: number,
	from: number?,
	to: number?,
	gain: number?,
}

export type Def = {
	bus: Bus,
	clips: { Clip },
	volume: number,
	pitch: { number }?,
	range: { number }?,
	limit: number?,
	gap: number?,
}

local function c(id: number, from: number?, to: number?, gain: number?): Clip
	return { id = id, from = from, to = to, gain = gain }
end

-- The footstep recordings are 4.7-second walking loops, one per surface,
-- with a step every ~0.6 s. Each step is cut out of its loop: these are
-- where the steps start (the first is skipped, it may be cut short where
-- the loop wraps). `gains` even out the steps within a loop.
local STEP_AT = { 0.59, 1.19, 1.79, 2.38, 2.98, 3.57, 4.18 }
local STEP_GAIN = 2.5 -- the loops sit ~8 dB under the other sounds
local function steps(id: number, gains: { number }, skip: number?): { Clip }
	local clips: { Clip } = {}
	for index, at in STEP_AT do
		if index ~= skip then
			table.insert(clips, c(id, at - 0.005, at + 0.4, gains[index] * STEP_GAIN))
		end
	end
	return clips
end

local function step(clips: { Clip }): Def
	return {
		bus = "World",
		clips = clips,
		volume = 0.26,
		pitch = { 0.94, 1.06 },
		range = { 14, 70 },
		limit = 16,
	}
end

local UI_PITCH = { 0.97, 1.03 }

local SOUNDS: { [string]: Def } = {
	-------------------------------------------------------------------- UI
	UiHover = {
		bus = "UI",
		clips = { c(139800881181209, nil, nil, 1.76) },
		volume = 0.22,
		pitch = UI_PITCH,
		gap = 0.05,
		limit = 2,
	},
	UiClick = {
		bus = "UI",
		clips = { c(88442833509532, nil, nil, 1.5) },
		volume = 0.35,
		pitch = UI_PITCH,
		gap = 0.03,
		limit = 3,
	},
	UiOpen = {
		bus = "UI",
		clips = { c(97861038165143, nil, nil, 2.6) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiClose = {
		bus = "UI",
		clips = { c(110059957735733, nil, nil, 3.6) },
		volume = 0.45,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiInventoryOpen = {
		bus = "UI",
		clips = { c(127877437691780, nil, nil, 1.6) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiInventoryClose = {
		bus = "UI",
		clips = { c(74657965144290, nil, nil, 1.6) },
		volume = 0.45,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiTab = {
		bus = "UI",
		clips = { c(76353543802706, 0.04, nil, 1.15) },
		volume = 0.35,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiEquip = {
		bus = "UI",
		clips = { c(138323438407619, nil, nil, 2.1) },
		volume = 0.45,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiUnequip = {
		bus = "UI",
		clips = { c(81904985537003, nil, nil, 2.1) },
		volume = 0.4,
		pitch = UI_PITCH,
		gap = 0.05,
	},
	UiError = {
		bus = "UI",
		clips = { c(87519554692663, nil, nil, 1.7) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.15,
	},
	UiNotify = {
		bus = "UI",
		clips = { c(105983221709653, nil, nil, 1.8) },
		volume = 0.45,
		pitch = UI_PITCH,
		gap = 0.15,
	},
	UiConfirm = {
		bus = "UI",
		clips = { c(77117485112690, nil, nil, 2.2) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.1,
	},
	UiReward = {
		bus = "UI",
		clips = { c(82803453482376, nil, nil, 2.7) },
		volume = 0.45,
		pitch = UI_PITCH,
		gap = 0.1,
	},
	-- Level ups: Joseph's own two pieces. `from`/`to` cut the silence off
	-- their ends (LevelUpOfFifths starts 0.74 s into its file). No pitch
	-- range: they're music. HudController plays them with their banners.
	-- A skill levelled up: his "LevelUpOfFifths".
	SkillLevelUp = {
		bus = "UI",
		clips = { c(95386351313861, 0.735, 3.3, 0.6) },
		volume = 0.7,
		gap = 0.3,
		limit = 2,
	},
	-- The character levelled up: his "LevelUp0".
	CharLevelUp = {
		bus = "UI",
		clips = { c(97604261825531, nil, 4.2, 0.7) },
		volume = 0.7,
		gap = 0.3,
		limit = 2,
	},
	-- Paper: the quest board and its notes.
	PaperUnroll = {
		bus = "UI",
		clips = { c(9117231544, 0.11, nil, 1.6) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.1,
	},
	PaperTurn = {
		bus = "UI",
		clips = { c(9118835414, nil, nil, 2.4), c(9118835637, nil, nil, 2.4) },
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		gap = 0.08,
	},
	Coins = {
		bus = "UI",
		clips = { c(9113849492, nil, nil, 3) },
		volume = 0.5,
		pitch = UI_PITCH,
		gap = 0.1,
	},

	-------------------------------------------------------------- Movement
	StepGrass = step(steps(136419331652727, { 1, 1.26, 1.26, 1.41, 1.26, 0.89, 1.12 })),
	StepDirt = step(steps(77727540279198, { 2.24, 2.51, 2.51, 2.51, 1.78, 1.78, 2.24 }, 3)),
	StepMud = step(steps(126641432599083, { 2, 3.16, 1.78, 2.51, 1.78, 3.16, 3.98 })),
	StepSand = step(steps(100753939042323, { 0.89, 1, 1, 1.26, 0.89, 1, 1.12 })),
	StepSnow = step(steps(133192114618261, { 1.26, 1.58, 1.12, 0.89, 1.26, 1.58, 1 })),
	StepStone = step(steps(137073058360744, { 1.12, 1.12, 1.12, 0.89, 1.12, 1.12, 0.71 })),
	-- Sprinting on stone (the cobbled roads): one click a step. The stone
	-- steps above are a heel then a toe ~0.07 s apart, a double click that
	-- blurs at a sprint's 8 steps a second. These are the toe clicks alone,
	-- each with its own natural fade (the loop goes silent ~0.15 s after),
	-- so nothing is cut off mid-sound. Gains even out their loudness.
	StepStoneSprint = step({
		c(137073058360744, 0.672, 0.876, 1.36 * STEP_GAIN),
		c(137073058360744, 1.268, 1.472, 1.6 * STEP_GAIN),
		c(137073058360744, 1.869, 2.074, 1.39 * STEP_GAIN),
		c(137073058360744, 2.449, 2.653, 1.13 * STEP_GAIN),
		c(137073058360744, 3.041, 3.245, 1.34 * STEP_GAIN),
		c(137073058360744, 3.641, 3.845, 1.6 * STEP_GAIN),
		c(137073058360744, 4.241, 4.445, 1.28 * STEP_GAIN),
	}),
	StepConcrete = step(steps(117471457171581, { 0.79, 0.89, 0.79, 0.89, 0.89, 0.71, 1 })),
	StepWood = step(steps(135105622039627, { 0.5, 1.41, 1.12, 1.26, 1, 1.12, 0.5 })),
	StepMetal = step(steps(84752055576439, { 1, 1.26, 1.12, 1.26, 0.89, 1, 1.41 })),
	StepMarble = step(steps(114449766924124, { 1, 1.12, 0.89, 2, 1, 1, 1.41 })),
	-- Cloth rustle as you leave the ground.
	Jump = {
		bus = "World",
		clips = { c(9113823745, 0.16, nil, 9), c(9114884726, 0.14, nil, 10) },
		volume = 0.3,
		pitch = { 0.95, 1.08 },
		range = { 14, 60 },
		gap = 0.15,
	},
	-- A hard landing (a long fall), on top of the landing steps.
	LandHeavy = {
		bus = "World",
		clips = {
			c(9113475004, nil, nil, 0.97),
			c(9113474578, nil, nil, 0.82),
			c(9113473249, nil, nil, 0.91),
		},
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		range = { 14, 80 },
		gap = 0.2,
	},
	Splash = {
		bus = "World",
		clips = { c(9117940443, nil, 1.6, 3.2), c(9119293555, 0.01, nil, 5.5) },
		volume = 0.55,
		pitch = { 0.92, 1.08 },
		range = { 12, 90 },
		gap = 0.3,
	},
	SwimLoop = {
		bus = "World",
		clips = { c(134896833025703, nil, nil, 4.3) },
		volume = 0.45,
		range = { 12, 60 },
	},
	ClimbLoop = {
		bus = "World",
		clips = { c(114640039515382, nil, nil, 3.2) },
		volume = 0.45,
		range = { 12, 60 },
	},

	---------------------------------------------------------------- Combat
	SwordDraw = {
		bus = "Combat",
		clips = {
			c(9119743392, nil, nil, 1.19),
			c(9119742750, nil, nil, 1.16),
			c(9119742690, nil, 0.85, 1.19),
		},
		volume = 0.5,
		pitch = { 0.96, 1.04 },
		range = { 12, 90 },
		gap = 0.2,
	},
	SwordSheath = {
		bus = "Combat",
		clips = {
			c(9119747270, 0.1, nil, 0.51),
			c(9119748903, nil, 0.6, 2.09),
			c(9119748925, 0.3, nil, 2.04),
		},
		volume = 0.45,
		pitch = { 0.96, 1.04 },
		range = { 12, 90 },
		gap = 0.2,
	},
	Swing = {
		bus = "Combat",
		clips = {
			c(9126013644, 0.09, nil, 0.88),
			c(9126013382, 0.07, nil, 0.69),
			c(9126014020, 0.04, nil, 0.63),
			c(9126013811, 0.13, nil, 0.89),
			c(9119749145, 0.01, nil, 0.58),
		},
		volume = 0.55,
		pitch = { 0.95, 1.08 },
		range = { 12, 100 },
		limit = 8,
	},
	SwingHeavy = {
		bus = "Combat",
		clips = {
			c(9119751891, 0.05, nil, 3.24),
			c(9119751604, 0.04, nil, 3.27),
			c(9126229255, 0.06, nil, 0.39),
		},
		volume = 0.6,
		pitch = { 0.9, 1.0 },
		range = { 12, 110 },
	},
	-- The Whirlwind's spin (its hits each add a Swing on top).
	SpinWhoosh = {
		bus = "Combat",
		clips = { c(9119226670, 0.17, nil, 1.7), c(9119226861, 0.29, nil, 2.8) },
		volume = 0.6,
		pitch = { 0.95, 1.05 },
		range = { 14, 120 },
	},
	Dodge = {
		bus = "Combat",
		clips = {
			c(9126229255, 0.06, nil, 0.39),
			c(15675028888, 0.06, nil, 0.97),
			c(15675012262, 0.01, nil, 0.94),
		},
		volume = 0.5,
		pitch = { 0.95, 1.1 },
		range = { 12, 90 },
		gap = 0.1,
	},
	ThrowSpin = {
		bus = "Combat",
		clips = { c(9119226670, 0.17, nil, 1.7), c(9119226861, 0.29, nil, 2.8) },
		volume = 0.6,
		pitch = { 1.05, 1.15 },
		range = { 14, 120 },
	},
	Catch = {
		bus = "Combat",
		clips = { c(9119746108, 0.09, 0.6, 0.91) },
		volume = 0.4,
		pitch = { 1.05, 1.15 },
		range = { 12, 90 },
		gap = 0.2,
	},
	-- A blade landing on someone (players).
	HitFlesh = {
		bus = "Combat",
		clips = {
			c(9125619646, 0.04, nil, 0.89),
			c(9125619589, 0.05, nil, 0.98),
			c(9125619811, 0.12, nil, 0.88),
			c(9125619670, 0.04, nil, 1.88),
		},
		volume = 0.75,
		pitch = { 0.94, 1.06 },
		range = { 12, 110 },
		limit = 8,
	},
	-- The Training Dummy: a padded thump.
	HitDummy = {
		bus = "Combat",
		clips = {
			c(9117969420, 0.02, nil, 0.36),
			c(9117969314, 0.01, 0.6, 0.38),
			c(9117967965, nil, 0.6, 0.91),
			c(9117967642, 0.02, 0.6, 1.19),
		},
		volume = 0.7,
		pitch = { 0.94, 1.06 },
		range = { 12, 110 },
		limit = 8,
	},
	-- The Stone Brute: steel on rock.
	HitStone = {
		bus = "Combat",
		clips = {
			c(9118617342, 0.03, nil, 0.27),
			c(9125869504, nil, nil, 3.13),
			c(9125869495, nil, nil, 3.39),
		},
		volume = 0.75,
		pitch = { 0.94, 1.06 },
		range = { 12, 110 },
		limit = 8,
	},
	-- A ringing blade, layered over a critical hit.
	HitCrit = {
		bus = "Combat",
		clips = {
			c(9119746598, 0.01, nil, 0.36),
			c(9119746592, 0.05, nil, 0.33),
			c(9119746759, nil, nil, 0.35),
			c(9119746751, nil, nil, 0.37),
		},
		volume = 0.45,
		pitch = { 1.0, 1.1 },
		range = { 12, 110 },
	},
	-- You got hit.
	Hurt = {
		bus = "Combat",
		clips = {
			c(9113524237, 0.02, nil, 0.35),
			c(9113564874, 0.01, nil, 0.44),
			c(9118167124, 0.34, nil, 1.22),
		},
		volume = 0.75,
		pitch = { 0.94, 1.04 },
		range = { 14, 90 },
		gap = 0.08,
	},
	-- Ground Slam: the leap and the landing.
	SlamJump = {
		bus = "Combat",
		clips = { c(9126229255, 0.06, nil, 0.39) },
		volume = 0.55,
		pitch = { 0.75, 0.82 },
		range = { 14, 120 },
	},
	-- The landing is Joseph's own GroundImpact: a short rush, then the hit
	-- 0.34 s into the clip. SlamFx starts it that early (IMPACT_SOUND_LEAD),
	-- so the hit lands on the animation's "Land" event; a new take with
	-- its hit elsewhere needs that lead changed too.
	SlamImpact = {
		bus = "Combat",
		clips = { c(107949332600522, 0.06, nil, 0.2) },
		volume = 1,
		pitch = { 0.98, 1.02 },
		range = { 20, 200 },
	},
	-- The Stone Brute's ground pound: a warning rumble, then the impact.
	MobWindup = {
		bus = "Combat",
		clips = { c(9118691818, 0.04, nil, 0.44) },
		volume = 0.4,
		pitch = { 0.8, 0.9 },
		range = { 14, 110 },
	},
	MobSlam = {
		bus = "Combat",
		clips = { c(9118588626, 0.24, nil, 0.92), c(9118588971, 0.24, nil, 0.86) },
		volume = 0.85,
		pitch = { 0.78, 0.86 },
		range = { 20, 180 },
	},
	DeathDummy = {
		bus = "Combat",
		clips = { c(9113473249, nil, nil, 0.91), c(9113475004, nil, nil, 0.97) },
		volume = 0.6,
		pitch = { 0.9, 1.0 },
		range = { 14, 120 },
	},
	DeathStone = {
		bus = "Combat",
		clips = { c(9118587973, 0.15, nil, 0.62), c(9118587494, 0.21, nil, 0.88) },
		volume = 0.8,
		pitch = { 0.8, 0.9 },
		range = { 16, 150 },
	},

	-- The castle ghosts (Combat/GhostFx). They form out of a long breath of
	-- wind,
	GhostForm = {
		bus = "Combat",
		clips = { c(9125645897, 0.3, nil, 1.72), c(9125645888, 0.25, nil, 1.97) },
		volume = 0.4,
		pitch = { 0.74, 0.84 },
		range = { 12, 90 },
		limit = 3,
		gap = 0.15,
	},
	-- breathe out as they notice you,
	GhostNotice = {
		bus = "Combat",
		clips = { c(9114572768, 0.2, nil, 10) },
		volume = 0.55,
		pitch = { 0.88, 1.02 },
		range = { 10, 70 },
		limit = 3,
		gap = 0.3,
	},
	-- swipe with the lantern,
	GhostSwipe = {
		bus = "Combat",
		clips = {
			c(9125646252, 0.16, nil, 2.3),
			c(9125646242, 0.16, nil, 2.4),
			c(9125645963, 0.3, nil, 2.1),
		},
		volume = 0.5,
		pitch = { 1.02, 1.16 },
		range = { 12, 90 },
	},
	-- drag the chain and sweep the greatsword (with SwingHeavy, the elite),
	GhostChain = {
		bus = "Combat",
		clips = { c(9113763364, 0.08, nil, 0.71), c(9113763407, 0.06, nil, 1.6) },
		volume = 0.32,
		pitch = { 0.72, 0.82 },
		range = { 12, 90 },
	},
	GhostBlade = {
		bus = "Combat",
		clips = { c(9125989548, 0.5, nil, 1.34) },
		volume = 0.6,
		pitch = { 0.92, 1.02 },
		range = { 14, 120 },
	},
	-- give like smoke when they're hit,
	GhostHit = {
		bus = "Combat",
		clips = {
			c(9125645963, 0.37, nil, 2.1),
			c(9125646252, 0.24, nil, 2.3),
			c(9125646242, 0.24, nil, 2.4),
		},
		volume = 0.6,
		pitch = { 1.28, 1.45 },
		range = { 12, 90 },
	},
	-- and let go with a wail of wind.
	GhostDeath = {
		bus = "Combat",
		clips = { c(9113802218, 1.85, nil, 2.14), c(9113802218, 0, 1.7, 3.6) },
		volume = 0.7,
		pitch = { 0.96, 1.08 },
		range = { 14, 120 },
	},

	-- The Castellan's opening (Combat/CastellanIntro). A wall fire snuffed out,
	FireOut = {
		bus = "Combat",
		clips = {
			c(9125645963, 0.3, nil, 2.1),
			c(9125646252, 0.16, nil, 2.3),
			c(9125646242, 0.16, nil, 2.4),
		},
		volume = 0.9,
		pitch = { 0.6, 0.72 },
		range = { 30, 160 },
	},
	-- the ground shaking (it loops),
	EarthRumble = {
		bus = "Combat",
		clips = { c(9112780462, nil, nil, 4) },
		volume = 0.8,
		pitch = { 0.3, 0.3 },
	},
	-- his breath,
	CastellanBreath = {
		bus = "Combat",
		clips = { c(9114572768, 0.2, nil, 10) },
		volume = 0.6,
		pitch = { 0.55, 0.6 },
		range = { 30, 180 },
		limit = 2,
	},
	-- and his roar.
	CastellanRoar = {
		bus = "Combat",
		clips = { c(9113802218, 1.85, nil, 2.14) },
		volume = 1,
		pitch = { 0.5, 0.52 },
		range = { 40, 220 },
		limit = 2,
	},

	------------------------------------------------------------- Gathering
	PickHit = {
		bus = "World",
		clips = {
			c(9119603662, nil, nil, 0.77),
			c(9118628772, nil, nil, 0.5),
			c(9118622391, nil, nil, 0.53),
			c(9118629282, 0.01, nil, 0.54),
			c(9119039998, 0.01, nil, 0.54),
		},
		volume = 0.7,
		pitch = { 0.92, 1.06 },
		range = { 12, 100 },
		limit = 8,
	},
	RockBreak = {
		bus = "World",
		clips = {
			c(9118587494, 0.21, nil, 0.88),
			c(9118587973, 0.15, nil, 0.62),
			c(9118588165, 0.06, nil, 0.71),
		},
		volume = 0.8,
		pitch = { 0.92, 1.04 },
		range = { 14, 120 },
	},
	Chop = {
		bus = "World",
		clips = {
			c(9120808574, nil, 0.6, 0.71),
			c(9120811299, nil, nil, 0.79),
			c(9120809592, nil, nil, 1.82),
			c(9120808946, nil, 0.6, 0.79),
			c(9120807255, nil, nil, 0.75),
		},
		volume = 0.7,
		pitch = { 0.94, 1.06 },
		range = { 12, 110 },
		limit = 8,
	},
	-- A felled tree: the trunk cracks and creaks as it goes...
	TreeCrack = {
		bus = "World",
		clips = { c(9120258937, 0.08, nil, 0.66) },
		volume = 0.7,
		pitch = { 0.92, 1.04 },
		range = { 16, 180 },
	},
	-- ...and thuds down, the crown crashing through its leaves.
	TreeLand = {
		bus = "World",
		clips = { c(9120871246, 0.48, nil, 0.37) },
		volume = 0.9,
		pitch = { 0.8, 0.9 },
		range = { 18, 180 },
	},
	TreeLeaves = {
		bus = "World",
		clips = { c(9114514963, 0.28, 2.6, 2.4) },
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		range = { 16, 140 },
	},
	-- A sickle through wheat or corn.
	CropCut = {
		bus = "World",
		clips = {
			c(9114515381, 0.03, nil, 1.06),
			c(9114515257, 0.01, nil, 0.94),
			c(9116222962, 0.05, nil, 1.23),
		},
		volume = 0.55,
		pitch = { 0.95, 1.08 },
		range = { 12, 90 },
		limit = 8,
	},
	-- Picking by hand (berries, herbs, mushrooms).
	Forage = {
		bus = "World",
		clips = { c(9114515381, 0.03, 0.7, 1.06), c(9114515257, 0.01, 0.6, 0.94) },
		volume = 0.45,
		pitch = { 1.1, 1.25 },
		range = { 12, 80 },
	},
	-- Items flying into you (the telekinesis pull) and landing in your bag.
	ItemPull = {
		bus = "World",
		clips = { c(15675012262, 0.01, nil, 0.94), c(15674975792, 0.05, nil, 0.85) },
		volume = 0.2,
		pitch = { 1.1, 1.3 },
		range = { 12, 60 },
		gap = 0.08,
	},
	ItemCollect = {
		bus = "UI",
		clips = { c(82803453482376, nil, nil, 2.7) },
		volume = 0.3,
		pitch = { 0.98, 1.06 },
		gap = 0.06,
		limit = 3,
	},

	-- Potions and tea; bread.
	Drink = {
		bus = "World",
		clips = {
			c(9114172109, nil, nil, 5),
			c(9114172114, nil, nil, 1.8),
			c(9114171960, nil, nil, 4.2),
			c(9114171955, nil, nil, 2.8),
		},
		volume = 0.5,
		pitch = { 0.97, 1.05 },
		range = { 10, 50 },
	},
	Eat = {
		bus = "World",
		clips = { c(9114224859, 0.76, 1.4, 3.6) }, -- one good crunch
		volume = 0.5,
		pitch = { 0.86, 0.96 },
		range = { 10, 50 },
	},

	--------------------------------------------------------------- Fishing
	RodCast = {
		bus = "World",
		clips = { c(9126283592, 0.17, nil, 4.2) },
		volume = 0.6,
		pitch = { 0.92, 1.05 },
		range = { 12, 90 },
	},
	ReelOut = {
		bus = "World",
		clips = { c(9114451733, nil, nil, 0.58) },
		volume = 0.35,
		pitch = { 1.0, 1.1 },
		range = { 12, 80 },
	},
	BobberLand = {
		bus = "World",
		clips = { c(9118710042, 0.24, 1.6, 1), c(9119481281, nil, nil, 2.6) },
		volume = 0.45,
		pitch = { 1.05, 1.2 },
		range = { 12, 100 },
	},
	FishBite = {
		bus = "World",
		clips = { c(9118710558, 0.31, 1.8, 2.5), c(9118710361, 0.56, 2.1, 2.5) },
		volume = 0.55,
		pitch = { 1.0, 1.1 },
		range = { 12, 100 },
	},
	ReelLoop = {
		bus = "World",
		clips = { c(9114454019, 0.63, 10, 1.84) },
		volume = 0.4,
		range = { 12, 80 },
	},
	FishCatch = {
		bus = "World",
		clips = { c(9119481281, nil, nil, 2.6) },
		volume = 0.6,
		pitch = { 0.95, 1.05 },
		range = { 12, 100 },
	},
	FishFlop = {
		bus = "World",
		clips = { c(9114447546, 0.16, 1.4, 0.6), c(9114447775, 0.35, 1.6, 2.4) },
		volume = 0.45,
		pitch = { 0.95, 1.1 },
		range = { 12, 70 },
	},
	FishEscape = {
		bus = "World",
		clips = { c(9120548576, 0.16, nil, 1.06) },
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		range = { 12, 90 },
	},

	----------------------------------------------------------------- Forge
	FireIgnite = {
		bus = "World",
		clips = { c(9114447022, 0.24, nil, 1.57) },
		volume = 0.55,
		pitch = { 0.92, 1.05 },
		range = { 10, 90 },
	},
	FurnaceFire = {
		bus = "World",
		clips = { c(9112780462, nil, nil, 4) },
		volume = 0.5,
		range = { 6, 60 },
	},
	SmeltDone = {
		bus = "World",
		clips = { c(9125362690, nil, nil, 1.26), c(9113133597, nil, nil, 1.23) },
		volume = 0.45,
		pitch = { 0.95, 1.05 },
		range = { 10, 80 },
	},
	Anvil = {
		bus = "World",
		clips = {
			c(9113447467, nil, nil, 1.55),
			c(9113445305, nil, nil, 0.92),
			c(9125362690, nil, nil, 1.26),
		},
		volume = 0.5,
		pitch = { 0.95, 1.05 },
		range = { 10, 100 },
	},

	------------------------------------------------------------- Ambience
	-- Beds: long loops that play everywhere outdoors (2D).
	Birds = { bus = "Ambience", clips = { c(9116971175, nil, nil, 2.5) }, volume = 0.55 },
	Wind = { bus = "Ambience", clips = { c(9113286969, nil, nil, 5.4) }, volume = 0.36 },
	CaveTone = { bus = "Ambience", clips = { c(9119643864, nil, nil, 5) }, volume = 0.8 },
	-- Water drops somewhere in the dark (3D, around you in the caves).
	CaveDrip = {
		bus = "Ambience",
		clips = {
			c(9114226496, 0.07, nil, 3.2),
			c(9126190492, 0.3, 2.5, 1.26),
			c(9126190654, 1.56, 4, 1.26),
		},
		volume = 0.4,
		pitch = { 0.85, 1.1 },
		range = { 8, 60 },
	},
	-- Places: loops pinned to a spot in the world.
	MarketCrowd = {
		bus = "Ambience",
		clips = { c(9112766532, nil, nil, 3.05), c(9112766533, nil, nil, 3.3) },
		volume = 0.8,
		range = { 30, 170 },
	},
	Fountain = {
		bus = "Ambience",
		clips = { c(9120557629, nil, nil, 0.81) },
		volume = 0.7,
		range = { 8, 80 },
	},
	River = {
		bus = "Ambience",
		clips = { c(9118187543, nil, nil, 0.49) },
		volume = 0.6,
		range = { 15, 140 },
	},
}

return SOUNDS
