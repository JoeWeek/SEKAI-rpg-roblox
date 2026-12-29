--!strict
-- What NPCs say about each quest (QuestDefs has what the quest is).
--
--   offer     the pitch, one entry per box; the last one gets the two
--             answers under it
--   yes       your "I'll do it", and `accepted`, what they say to it
--   no        your "not now", and `declined`
--   active    if you talk to the quest's giver before you're done (leave it
--             out for the Smith and Flynn, who go straight to business)
--   done      when you come back finished (the reward is paid on the first
--             of these)
--
-- Keep each entry to about 140 characters so it fits the box. <Dodge> and
-- the like turn into the key the player has set for that action
-- (Client/UI/Keybinds), and [click|tap] into one or the other (NpcDefs).

export type QuestTalk = {
	offer: { string },
	yes: string,
	accepted: string,
	no: string,
	declined: string,
	active: string?,
	done: { string },
}

local TALKS: { [string]: QuestTalk } = {
	-- Tyson: serious, but inviting --------------------------------------------------
	LearnToFight = {
		offer = {
			"Ghosts walk the old castle in the south-east. Every night they drift a little closer to our fields.",
			"I can't hold them back alone. So show me what you've got. Three training dummies, right over there.",
		},
		yes = "I'm ready.",
		accepted = "[Left-click|Tap Attack] to swing. Keep it held for the full combo. <Dodge> gets you out of trouble. Begin.",
		no = "Not yet.",
		declined = "Then come back when you are. The yard is always open.",
		active = "Three dummies. Don't overthink it. Swing.",
		done = {
			"Good. Rough edges, but those wear off. You kept your feet under you, and that part can't be taught.",
		},
	},
	CopperAndCoal = {
		offer = {
			"That stick won't get you past the castle gate, though. In this village you don't buy a blade. You make it.",
			"See the Smith first, he'll teach you the craft. Then find John up at the quarry, north of here, for copper and coal.",
		},
		yes = "I'll get it done.",
		accepted = "Good. A fighter who knows what went into their sword takes better care of it.",
		no = "Give me a moment.",
		declined = "Take your time. The ghosts won't.",
		active = "The Smith first. Then John at the quarry, for copper and coal. Go on.",
		done = {
			"Look at that! Eight copper, four coal, and not a single complaint. You're hired! I'm joking. Mostly.",
		},
	},

	-- John: inviting and kind, because he'd love you to do his job --------------------
	FireAndTimber = {
		offer = {
			"Now, raw ore makes a lousy sword. See the furnace, just west of here? Two copper and a coal go in, a shiny bar comes out.",
			"The Smith wants four bars, and wood for the grip. Oliver in the west woods can sort you out with an axe.",
		},
		yes = "On it.",
		accepted = "Splendid! And if a few more rocks happen to break on your way out, well, I won't stop you.",
		no = "Maybe later.",
		declined = "Of course, of course. Rest up. The rocks and I will be right here.",
		active = "Four copper bars from the furnace, then wood from Oliver out west. Easy! For you, I mean.",
		done = {
			"Four bars. Clean ones. And good oak.",
			"John had you do his digging, didn't he. Hm. It made you stronger. Don't tell him I said that.",
		},
	},

	-- The Smith: proud of his work, straight to the point ------------------------------
	TheCopperSword = {
		offer = {
			"You're carrying everything a copper sword needs. I could make it for you. I won't. Your hands, your sword.",
			"Four bars, two logs. Work my forge and you walk out with a blade that's yours.",
		},
		yes = "Let's do it.",
		accepted = "Good. Strike while it's hot, and don't rush the edge. Then show Tyson.",
		no = "Not now.",
		declined = "Fine. The forge isn't going anywhere.",
		done = {
			"Let me see it. ... Good weight. Straight edge.",
			"The Smith won't say it, so I will. Well made. Take these potions. From here on, things hit back.",
		},
	},
	GhostsAtTheGate = {
		offer = {
			"Now for what this was all about. The ghosts hold the castle in the south-east, and they're getting bold.",
			"Stop at Flynn's General Store first. Sell what you've gathered, buy what keeps you standing. Then put five of them down.",
		},
		yes = "They're done for.",
		accepted = "Watch their hands. When one rears back, get out of the way with <Dodge>. Never fight more than two at once.",
		no = "I need more time.",
		declined = "Then use it well. Train, forge, eat something.",
		active = "Flynn for supplies, then five ghosts at the castle. Keep moving and you'll be fine.",
		done = {
			"Five down, and you walked back on your own two feet. I've trained people for years who couldn't say that.",
		},
	},
	TheOldGuard = {
		offer = {
			"Those were only the drifters. The big ones in the castle yards are its old guard. Stronger, and they swing wide.",
			"Beat two. Then climb to the summit behind the castle and find the gate up there. I want to know what they're guarding.",
		},
		yes = "Consider it done.",
		accepted = "When the ground turns red, leave it. That's where the swing lands. Everything else you already know.",
		no = "Not today.",
		declined = "Know your limits. That's worth more than courage.",
		active = "Two elite ghosts, then the gate at the summit. Don't stand in the red.",
		done = {
			"So the gate is real. And something behind it still gives the orders. I was afraid of that.",
		},
	},
	TheCastellan = {
		offer = {
			"His name was Morvane, castellan of that keep. He swore he would never leave his post. Dying didn't change his mind.",
			"Go through the summit gate and put him to rest. Take friends if you have them. There's no shame in it.",
		},
		yes = "I'll end it.",
		accepted = "Learn his swings before you try to win. When he throws that chain, put a pillar between you.",
		no = "I'm not ready.",
		declined = "Then train. Forge. Stock up. He's waited this long.",
		active = "Morvane is past the summit gate. Go prepared. A good blade, potions, and friends if you can.",
		done = {
			"Listen. ... Nothing. That's the first quiet night in years, and you gave it to us.",
			"I have nothing left to teach you. I'm proud I got to try. Thank you.",
		},
	},

	-- Billy: a hillbilly, absent-minded, lighthearted -----------------------------------
	HungryCritters = {
		offer = {
			"Say, them critters in the pen been hollerin' all day. Reckon I forgot to feed 'em. Twice.",
			"Could ya fetch me ten ears o' corn? I'd do it myself, but I can't find my sickle. Oh. I gave it to you.",
		},
		yes = "Sure thing, Billy.",
		accepted = "Bless ya! Corn's just south o' the farmhouse. Can't miss it. Well, I have. But you won't.",
		no = "Maybe later.",
		declined = "No trouble at all. I'll likely forget I asked.",
		active = "Ten ears o' corn for the critters. Or was it critters for the corn? Naw. First one.",
		done = {
			"Well I'll be, that's corn alright! The critters thank ya, and so do I. Now what'd I come out here for?",
		},
	},
	FlourForTheInn = {
		offer = {
			"Inn's plum outta flour. And flour ain't nothin' but wheat that's had a real bad day.",
			"I need twelve bundles, but ya gotta have a copper sickle. The Smith'll help ya make one.",
		},
		yes = "I'll cut some.",
		accepted = "Fields are up north by the windmill. Big ol' spinny thing. Just follow the spinnin'.",
		no = "Not right now.",
		declined = "That's alright. Wheat ain't goin' nowhere. It's got roots.",
		active = "Twelve bundles o' wheat, cut with a copper sickle. Wrote it on my hand so I'd remember.",
		done = {
			"Hoo-wee, look at all that gold! Well, not gold gold. Here, this part's real money.",
		},
	},

	-- Oliver: kind, a mentor, excited to teach --------------------------------------------
	KeepTheHearthWarm = {
		offer = {
			"The inn has been burning through firewood, and these arms can only swing so fast. Care for some practice?",
			"Ten logs would keep their hearth warm all week. And you'll find your rhythm, I promise.",
		},
		yes = "I'd like that.",
		accepted = "That's the spirit! Stand square, breathe out, and let the axe do the falling.",
		no = "Another time.",
		declined = "Whenever you're ready. The trees taught me patience.",
		active = "Ten logs for the inn. No hurry. Good work is steady work.",
		done = {
			"Ten, and neatly cut! See how much cleaner the last few are? That's you, learning.",
		},
	},
	WhatTheWoodsGive = {
		offer = {
			"You know the trees now. Ready for my favorite lesson? It's everything that grows between them.",
			"Blackberries, wild plums, elderberries. Six, three and four. Pick by hand, so you feel when they're ripe.",
		},
		yes = "Teach me.",
		accepted = "Brambles and plums line the paths south of here. For elderberries, try the old mill. And yes, you may taste a few.",
		no = "Not today.",
		declined = "Another day, then. They'll still be sweet.",
		active = "Six blackberries, four elderberries, three plums. Slow down and look around. That's half the lesson.",
		done = {
			"Smell that? The whole forest in one basket. You have a forager's eyes now, and nobody can take that back.",
		},
	},

	-- Bobby: patient, authentic --------------------------------------------------------------
	FirstCatch = {
		offer = {
			"You've got the rod. Might as well get it wet.",
			"Catch three fish. Any three. Don't count the time, just the fish.",
		},
		yes = "Alright.",
		accepted = "Good. Cast, then breathe. The float does the talking.",
		no = "Some other day.",
		declined = "That's fine. The lake will keep.",
		active = "Three fish. However long it takes.",
		done = {
			"Three. And you sat still for every one of them. Most folks can't.",
		},
	},
	SomethingDeeper = {
		offer = {
			"There's bigger fish out past the shallows. Silver pike. Mossback carp. The pale eel, if you're lucky.",
			"Land one. Just one. You'll know it when the line goes heavy.",
		},
		yes = "I'll wait for it.",
		accepted = "Small moves. Let it run when it wants to run.",
		no = "Not yet.",
		declined = "Sure. No sense forcing it.",
		active = "Pike, carp or eel. One is enough. Keep your line wet.",
		done = {
			"Ha. There it is. Forty years, and that feeling still hasn't gotten old for me either.",
		},
	},

	-- John, the Smith and Flynn again -----------------------------------------------------------
	IronInTheRock = {
		offer = {
			"You know what this quarry is missing? Iron. And someone wonderful to dig it up.",
			"Make yourself a copper pickaxe with the Smith and bring me eight ore. I'd do it, but, you know. My back.",
		},
		yes = "Fine, John.",
		accepted = "Marvelous! It's deep in the cavern. I'll be cheering you on from here. Quietly. Sitting down.",
		no = "Not now, John.",
		declined = "No pressure at all! I'll just ask again every single time I see you.",
		active = "Eight iron ore, with a copper pickaxe. I believe in you more than I've ever believed in myself.",
		done = {
			"Eight! I counted twice. You've saved me a whole week of pretending to work. Here, you earned this.",
		},
	},
	ToolsOfTheTrade = {
		offer = {
			"You made a sword. Good. A sword opens doors. Tools keep you fed.",
			"Make the full copper set. Pickaxe, axe, sickle. Then show me all three.",
		},
		yes = "I'll make them.",
		accepted = "Eight bars, five logs. Measure twice, strike once.",
		no = "Later.",
		declined = "Suit yourself. Soft tools break soft rocks.",
		done = {
			"Hm. Straight grips. Even edges. ... I'd put my own mark on these. Don't let that go to your head.",
		},
	},
	StockingTheShelves = {
		offer = {
			"May I ask a tiny favor? Our fresh produce shelf is a little empty today, and our customers deserve better!",
			"Six berries and six apples would be perfect. You'd be compensated, of course. We value our partners!",
		},
		yes = "Happy to help.",
		accepted = "Thank you so much! Billy at the farm has a sickle for you if you need one. Have a wonderful harvest!",
		no = "Sorry, not today.",
		declined = "Not a problem at all! Thank you for letting me know.",
		done = {
			"Oh, these are beautiful! On behalf of everyone here at Flynn's, which is me, thank you!",
		},
	},
}

for _, talk in TALKS do
	table.freeze(talk.offer)
	table.freeze(talk.done)
	table.freeze(talk)
end
table.freeze(TALKS)

return TALKS
