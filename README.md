# SEKAI

An open-world action MMORPG on Roblox. Code lives here and syncs into Roblox Studio with [Rojo](https://rojo.space).

## First-time setup (Windows or Mac)

1. Install [Rokit](https://github.com/rojo-rbx/rokit) (toolchain manager), then in this folder run:
   ```
   rokit install
   ```
   That installs the exact tool versions in `rokit.toml`: Rojo, Wally, Selene, StyLua, luau-lsp.
2. In Roblox Studio, install the Rojo plugin: `rojo plugin install`
3. Recommended editor: VS Code with the **Rojo**, **Luau Language Server**, **Selene** and **StyLua** extensions.

## Daily workflow

1. In this folder: `rojo serve`
2. In Studio: open your place, Plugins tab → **Rojo** → **Connect**.
3. Edit files in `src/`. Changes appear in Studio instantly.

Edit code in files, not in Studio. Studio-side script edits are overwritten on the next sync.

## Where code goes

| Folder | Shows up in Studio as | What goes there |
|---|---|---|
| `src/shared` | ReplicatedStorage › Shared | Types, config, pure helpers. Visible to clients, so nothing secret. |
| `src/server` | ServerScriptService › Server | Game rules and saving. The server is the authority. |
| `src/server/Systems` | | One module per system (`init()` then `start()`). |
| `src/client` | StarterPlayerScripts › Client | Input, camera, UI, effects. |
| `src/client/Controllers` | | One module per controller, same `init()`/`start()` contract. |
| `art` | (not synced) | Pictures uploaded to Roblox by hand, like the map (`region1-map.png`). |
| `tools` | (not synced) | Studio build tools you paste in by hand, like `Interiors.luau`, which furnishes the walk-in buildings, `GatherSetup.luau`, which makes every oak and every field crop a gathering node and fits each trunk's collider (run it again after adding trees or refilling the fields; lives in ServerStorage.ItemKit.GatherSetup), and `NpcLooks.luau`, which builds the NPCs as standard Roblox avatars (hats, hair and beards from the catalog, body-colour clothes, part-built aprons and straps; lives in ServerStorage.ItemKit.NpcLooks). |

Shared code also has a `Combat/` folder (Warrior moveset, damage and hitbox math), an `Items/` folder (weapon catalog) and `Remotes.luau`, the one place every RemoteEvent is listed. `src/client/Combat` holds client-only effects, placeholder animations and the sword draw.

## Systems

| System | What it does |
|---|---|
| `PlayerDataService` | Loads and saves each account: character slots, and per character its name, class, skill XP, character XP, ability points in each attribute, claimed activity rewards, coins, inventory and bank. Loading an account doesn't start a character; that happens once one is picked. Session locking, retries, autosave every 60s, saves on leave and shutdown (see [Saves](#saves)). |
| `SettingsService` | Loads and saves what the player chose in the Menu (sound, graphics, keys). It's saved on the account, so every character shares it, in the dungeon too. What can be chosen, the defaults and the graphics presets are in `src/shared/PlayerSettings.luau`; only choices that differ from the default are saved. |
| `CharacterSelectService` | The main menu's server side: playing, making and deleting characters, names (Roblox's text filter), and going back to the menu. |
| `PurchaseService` | What's sold for Robux. Hands over each purchase once, and only tells Roblox it's done when it's in the save (see [Selling for Robux](#selling-for-robux)). |
| `SpawnService` | Puts bodies in the world, and back in it after a death. Nobody has one until they've picked a character (`CharacterAutoLoads` is off). Everyone gets the same standard body, whatever their Roblox avatar is: skin colours, face, hair, hats, shirt and pants stay, and body sizes, bundles, odd heads, back, shoulder and waist items and 3D clothes don't (`src/shared/AvatarLook.luau`). |
| `ArmorService` | Shows worn armour and shields on the character, for everyone to see. A helmet hides hair and hats while it's on. |
| `SkillsService` | Skill XP and levels (Combat, Farming, Mining, Foraging, Artisanry, Fishing). Levels 0–100; XP from level L to L+1 = 100 × (L+1)^1.5. Each level adds to a stat (`Config.STAT_PER_SKILL_LEVEL`): Combat +2.5% Strength, Farming +5 Health, Mining +1% Defense, Foraging +0.5% Speed, Artisanry +2.5% Intelligence, Fishing +2.5% Crit Damage and +0.2% Crit Chance. |
| `CharacterLevelService` | Character level 0–200, separate from skills (XP from level L to L+1 = 100 × (L+1)^1.5). XP comes from activities (quests, bosses, dungeons, exploration, collection log; rewards in `src/shared/Progression/Activities.luau`) and skill level-ups, never from regular mobs. Each level gives +5 flat HP, ability points (AP) up to 50, and unlocks features and regions (`Config.UNLOCK_LEVELS`, `Config.REGION_LEVELS`). Players put their AP into Strength, Vitality, Agility, Intelligence and Dexterity (Profile › Attributes, `UI/Windows/Attributes`); what a point adds is set per class in `Config.CLASS_ATTRIBUTES`. The same page takes every point back: free below character level 10, then 100 coins a point (`Config.AP_RESET`). |
| `StatsService` | Every stat is one sum: what the class starts with + skill levels + ability points + worn gear. Damage, Health and Mana are flat numbers; Strength, Defense, Intelligence, Speed, Crit Chance and Crit Damage are percentages (`Config.PERCENT_STATS`). Total damage = Damage × (100% + Strength), the mana bar = Mana × (100% + Intelligence), walk speed = 24 × (100% + Speed), and hits you take are divided by 100% + Defense. An item's `stats` in `src/shared/Items/Catalog` follow the same rule; a weapon's Damage comes from `Items/Weapons.luau`. |
| `CombatService` | Server side of combat: checks every action, finds hits, decides damage (critical hits from Crit Chance and Crit Damage). |
| `EquipmentService` | Gives each player their weapon and its sheath on the left hip, keeps track of whether it's drawn, and rebuilds both if Roblox swaps body parts when the avatar loads. |
| `MobService` | Enemies: health, kills, Combat XP rewards, drops, respawns, Stone Brute's slam. `MobTypes` has every number (an Elite Ghost has an 8% chance to leave one of six beginner rings and amulets). Mobs that move (the ghosts) are steered by `Walker`: roam, chase, go home; walls stop them. Bodies come from the place's ServerStorage > Mobs, or a plain stand-in if it has none. |
| `MobSpawner` | Keeps the ruined castle stocked with ghosts. Each folder in the place's Workspace > MobSpawns is an area: its `MobPoint` and `ElitePoint` parts are the spots (move, copy or delete them in Studio), and its attributes `Mobs`, `EliteMin` and `EliteMax` say how many. A ghost, or a whole elite group, is back 30 seconds after it's beaten, and sooner the more players in the server are fighting (25 s with two, 17 s with five, never under 10 s). Invisible boxes tagged `MobSafeZone` keep ghosts out (the castle gate, the dungeon entrance). |
| `DungeonService` | The castle dungeon: Gatehouse stair, Hall of Shackles, Broken Span, Banner Court and the throne hall. The door at the bottom of the summit gate's stairs (`Gate`) opens the party window, and the way in is its ENTER button: alone you go straight in, a party of up to 4 goes in together after 6 seconds, from wherever each of them is (`Party`, see *Parties*). Your progress is saved first, then `Travel` sends the group to a private server of the dungeon's own place (see *The dungeon's own place*). Without that place, and always in Studio, the dungeon is built far from the map in the same server instead. It spawns each room's ghosts, lifts the gates, swings the blades, puts you back when you fall, and lights the great fire that heals you and becomes your respawn point. Beating the boss pays everyone inside XP and raises a chest (`Chest`) that holds each player's own coins and items; what's in it, and the chances, are at the top of `Rewards`. Then the way out opens. Loot you leave in the chest goes to your bag, or to your bank if the bag is full. One file per room (`Stair`, `Shackles`, `Span`, `Court`), built with `src/server/Lib/Masonry` (stone, stairs, arches, banners, chains) and `Lib/Flames`. Blade, gate and fall numbers are in `src/shared/Dungeon/Keep.luau`. |
| `CoinService` | Gives a character coins, takes them when they pay for something, and keeps the count shown in the windows. |
| `CastellanService` | The dungeon's boss, Castellan Morvane, in the throne hall. `Brain` picks his attacks, `Fight` runs them and decides every hit, `Mover` moves him, `Arena` builds the hall and its 6 pillars, `Body` builds his model from about 500 plain parts (`Head`, `Torso`, `Arms`, `Weapons`, `Mist` for everything below the belt and the cape, `Kit` for the colours and building tools), and `Rig` the ward's anchors. Every number (health, damage, reach, timings, phases) is in `src/shared/Combat/Castellan.luau`. |
| `TestArena` | 2 Training Dummies and a Stone Brute for testing combat. Off by default so the world stays clear for building: type `/arena` in Studio chat to spawn them in front of you. `Config.TEST_ARENA = true` spawns them by the spawn point every playtest. |
| `GatheringService` | Ore rocks (copper, coal, iron), crops (every wheat and corn plant in the farm's fields), berry bushes, apple trees, every oak on the map and hand-picked forage (any Model tagged `GatherNode` with a `NodeType` attribute). Every node is shared by the whole server. Hit it with the right tool until it breaks. Then it vanishes for everyone, the drop flies straight into the bag of whoever broke it, and it grows back later. Nothing is locked behind a skill level: each resource has a **tier** and needs a strong enough tool. A tool of tier N breaks tier N+1 and below (`Config.TOOL_TIERS`: the NPCs' starter tools are tier 0, then Copper I, Bronze II, Iron III, Gold IV). Coal, berries and apples are tier 0, copper, corn and the small oaks (the soft wood the starter axe can cut) tier I, iron, wheat, old oaks and chopping a fruit tree tier II. Oaks need an axe, are solid (an invisible `Collider` cylinder in each trunk) and grow back in stages: a stump, a sapling, a young tree, then full grown (a quarter of them start each server part-grown; they stay solid while they grow). Fruit trees (apple, wild plum) give fruit to a sickle or a hand, and a copper axe or better chops them down for logs plus the fruit still on them; they grow back in stages too. Swinging at something you can't break says why: the wrong tool, too weak a tool or a tree still growing back. Blackberries, elderberries and wild plums are picked by hand with the interact key. Node types, tiers, XP, regrow times and the tree stages are in `Config.GATHERING`. |
| `FishingService` | Fishing (6th skill; its levels raise Crit Damage and, more slowly, Crit Chance). Hold a rod, hold click to wind up and let go to cast into the water; when the float dips, click to hook, then keep the fish inside the green bar (hold click to raise it) until the catch meter fills. 5 fish with fixed odds (`Config.FISHING`: Perch 50%, Brook Trout 25%, Silver Pike 15%, Mossback Carp 7%, Ghostfin Eel 3%); Fishing level makes the bar bigger. The client plays the minigame; the server replays the same fight from the client's button presses (`src/shared/Fishing/Minigame.luau`) and only pays out if that replay is a catch. |
| `QuestBoardService` | "Read notices" on the village quest board opens the board up close: today's three jobs, and up to four villagers who are looking for help. |
| `QuestService` | Quests and daily jobs, saved per character. You take and hand in quests by talking to NPCs. The story is 7 quests, from Tyson's training yard to the Castellan, and 9 side quests teach the rest of the village (`src/shared/Quests/QuestDefs.luau`; what the NPCs say about each is in `QuestTalks`). From character level 5 the board has three jobs a day (`DailyJobs`): they pay the moment they're done and change at 00:00 UTC. Progress comes from the systems themselves (items gained, mobs beaten with at least 5% of the damage, NPCs met, places found, the dungeon cleared). The rules, shared with the client, are in `QuestLogic`. |
| `DiscoveryService` | The first time you walk up to one of the 14 places in `src/shared/World/Landmarks.luau` it pays character XP and goes on your map, and finding them all pays a bonus. It also keeps the collection log (`src/shared/Progression/CollectionLog.luau`): the first time you have an item it's logged, and from character level 5 each entry and each full page pays XP. What you found before that is paid when the log opens. |
| `TrainingYard` | The three training dummies beside Tyson that the first quest sends you to. |
| `NpcService` | Talking to NPCs (Models in Workspace.NPCs with an `NpcId` attribute, or named like one of the NPCs in `NpcDefs`). It picks the conversation, hands over the first-talk gift (Farmer: sickle, Miner: pickaxe, Smith: hammer, Lumberjack: axe, Fisherman: rod) and saves the lessons they teach. An answer can also carry an action for another system: `NpcService.action` fires for it (`forge` opens the Smith's Forge, `shop` the General Store). What they say is in `src/shared/Npc/NpcDefs.luau`, and `Npc/Talk` joins it with what they say about quests. If you lose the tool an NPC gave you and have no better one, they give you another. A model that isn't in `NpcDefs` (the market folk) just stands idle. Every NPC plays the idle, the Smith too (the generated NPC models rest in a T-pose). |
| `SmeltingService` | Once the Smith has taught you smelting, using the furnace by the mine opens the Furnace window: pick a bar and how many, and it smelts them one by one while you stay close (a copper bar takes 2 copper ore and 1 coal, an iron bar 2 iron ore and 1 coal; recipes in `Config.SMELTING`). |
| `ForgeService` | The Smith makes tools, weapons and armour from what you bring him, and never sells any. Ask him to forge something and the Forge window opens: pick one and he hammers it out in a few seconds while you stay close (Copper Sword: 4 copper bars and 2 logs; the leather set that goes with it: 15 leather, which the castle's ghosts drop, and 4 copper bars; every recipe is in `Config.FORGING`). The furnace and the forge share one engine, `src/server/Lib/CraftJobs`: materials only go when the item is done, and each one pays Artisanry XP. |
| `StoreService` | The General Store. The storekeeper buys every raw material from mining, farming, foraging, fishing and fighting, and sells bread, tea and potions. Every price is in `src/shared/Items/StoreStock.luau`. |
| `InventoryService` | Every character's bag, worn gear and hotbar, and every move in them (the rules both sides share are in `src/shared/Items/Bag.luau`). It also enhances gear: click a weapon, armour piece or accessory in the Inventory and press Enhance (`UI/Windows/EnhancePopup`). Each level up to +10 adds 5% of the item's own stats, costs coins and Ectoplasm, pays Artisanry XP and never fails. Gear the Smith makes also takes the ore in its recipe for every level (worked out from `Config.FORGING` and `Config.SMELTING`: 8 Copper Ore for a Copper Sword). The level is saved on the item and stays on it when it's dropped. Every number is at the top of `src/shared/Items/Enhance.luau`. |
| `ConsumableService` | Eating and drinking: a hotbar key, or Use in the Inventory. What each item does is its `use` in `src/shared/Items/Catalog/Consumables.luau`: health or mana, at once or over some seconds, then a cooldown. Nothing is used up when it wouldn't help. |
| `DevCommands` | Chat commands for testing, Studio only. |

On the client, `MainMenuController` runs the main menu (`UI/MainMenu`): your characters, making a new one, and your avatar in the village behind it (the view is set in `src/shared/MenuView.luau`). `BossController` shows the boss: his poses, the red floor warnings (`Combat/Telegraph`), his attack effects (`Combat/CastellanFx`), his opening (`Combat/CastellanIntro`) and the health bar at the top of the screen. `DungeonController` swings the dungeon's blades, lifts its gates and makes it night in there. `PartyController` runs the party: the window at the door (`UI/PartyWindow`, its lists in `UI/PartyList`), the invitation card (`UI/InviteCard`), your party at the left of the screen (`UI/PartyPanel`) and the countdown (`UI/GatherPanel`). `DungeonTripController` shows the black screen of the trip (`UI/Curtain`), and `ChestController` plays the chest (`Combat/ChestFx`). `TreeController` draws the trees' growth stages and the falling tree, and `WindController` sways every leaf tagged `WindShake` near the camera. `SettingsController` loads and saves the player's settings and keys, and `GraphicsController` applies the graphics ones. `HudController` shows character level, XP and AP above the skill bars, and `LevelTagController` draws everyone's level above their character's name (a new color every 10 levels from 50; tiers in `src/shared/Progression/LevelTags.luau`). `MobTagController` draws every mob's name and health bar in the HUD's style. `FurnaceController` and `ForgeController` show one shared window (`UI/CraftWindow`), `StoreController` the General Store, and `ConsumableController` the effects of food and potions (`Combat/UseFx`). `QuestController` runs everything about quests and discoveries on screen: the list at the top right (`UI/QuestTracker`), the marker to follow (`UI/Waypoint`), the signs over NPCs (`UI/NpcMarks`) and the news in the middle of the screen (`UI/Banner`). The windows are `UI/Windows/Quests`, `UI/Windows/Map` and `UI/Windows/CollectionLog` (Profile › Collections). `Audio/Music` plays the background songs: one from the pool, then 5 minutes without music once it has finished, then the next (add songs to `SONGS` there). Once a character has unlocked a place, a small coin floats over it (`UI/PlaceMarkers`): which places, their icons and what unlocks each are in `src/shared/World/PlaceMarks.luau`, and the icons are drawn by `art/place-icons`.

Tuning numbers live in `src/shared/Config.luau` (skills, stats, character level, unlocks, saving), `src/shared/Progression/Activities.luau` (character XP rewards) and `src/shared/Combat/WarriorKit.luau` (moves).

## Playtesting

**Controls:** Left click attack (hold to combo, 3 swings) · hold Right click or F to aim the Sword Throw, let go to throw (200% damage, 10 s cooldown once the sword is back in your hand) · Space or Q cancels a swing or an aim · E Ground Slam · R Whirlwind (ultimate, charges as you land hits: 6 hits of 200% damage on everything within 18 studs) · Q dodge (also gets you out of a throw once the sword is at its furthest, and out of a Ground Slam once it lands) · Z draw or put away the sword · hold Left Shift to sprint (L3 on gamepad, the Run button on touch, which stays on till you tap it again; walk 24 → sprint 40 at Foraging 0, costs stamina, tuned in `Config.luau`) · Left Alt toggles camera lock (Roblox's Shift Lock, moved off Shift) · G talks to NPCs, uses the furnace and quest board, and picks things up · J quests · M map (drag to move it, wheel to zoom). You spawn with the sword sheathed, and your first attack draws it. Gamepad buttons work too, and phones and tablets have their own.

**Phones and tablets:** `src/client/UI/Device.luau` says what the game is played on (`Device.TOUCH`, `Device.PHONE`, `Device.byTouch()`). By touch the attack, skill, dodge and run buttons sit round Roblox's jump button (`UI/TouchButtons`; whoever owns an action adds its button; sliding the thumb that holds one turns the camera, which aims a throw), keycaps go away, and buttons are bigger. A phone also has its own layout: health and mana in the strip beside Roblox's buttons, the hotbar in rows of five, and windows designed for 880×470 (`WindowParts.PHONE_SIZE`) with text no smaller than 14 (`Widgets.textSize`), so give a new window its phone sizes too. To see it in Studio, pick a phone in the Device Emulator before you press Play. In NPC lines, `[left-click|tap Attack]` shows the first words with a mouse and the second by touch.

**Changing keys:** Menu (Tab) › Controls: click a box, then press the key or mouse button you want. Every action has two boxes, a main key and a second one. Backspace empties a box, and a key another action had swaps over. Only Esc, chat (/ and Enter) and a few keys Roblox and Windows keep can't be used. Gamepad and phone buttons stay as they are. The actions and their default keys are in `src/shared/PlayerSettings.luau`, their names in `src/client/UI/Keybinds.luau`; every keycap on screen and every interact prompt follows the player's keys (the server tags interact prompts `InteractPrompt` and `PromptController` does the rest). Walking, jumping and the camera lock are Roblox's own, so `Movement/RobloxKeys` puts the player's keys on them.

**Graphics:** Menu › Graphics: Low, Medium and High set shadows, effects, distant details, glow and moving leaves in one click, and each can be changed on its own, next to brightness, field of view, screen shake and an FPS counter. Computers start on High, phones and tablets on Low, and each keeps its own. Roblox's quality slider (Esc › Settings) still works on top. `GraphicsController` does most of it. An effect that emits its own burst of particles should ask `Combat/EffectLevel` how many (`emitter:Emit(EffectLevel.count(40))`); a particle emitter that just runs is turned down by itself.

**Studio chat commands** (only work in Studio):

```
/xp combat 5000      add XP to a skill
/level mining 30     set a skill to a level
/resetskills         every skill back to level 0
/newchar             make a new Warrior in a free slot and switch to it (skips the menu)
/char 1              switch to the character in slot 1
/whoami              print your account and characters to Output
/weapon KnightBlade  hold a different weapon (/weapon alone lists them)
/enhance 5           everything you wear to +5, for free (0 to 10)
/charlevel 50        set your character level
/charxp 5000         add character XP
/activity DungeonClear 20 castle
                     award an activity's XP as if you finished it
                     (/activity alone lists them)
/resetchar           character level back to 1, activities forgotten
/arena               spawn the practice mobs in front of you
/arena off           remove them
/mobs off            take the castle's ghosts away (/mobs on: back)
/mob elite ghost     spawn one mob in front of you
/dungeon             go into the castle dungeon (/dungeon off: back)
/dungeon 3           skip to a room: 1 stair, 2 hall, 3 bridge, 4 court, 5 boss
/gate                stand at the summit gate; the door is down the stairs
/party               the party window with every seat filled
/party invite        an invitation, as if someone asked you along
/boss                straight to the Castellan (/boss off: back)
/boss win            beat him on the spot, for the chest and the way out
/boss intro          start over from his opening scene
/boss 31             set his health to 31% (65 starts phase 2, 30 phase 3)
/boss hook           his next attack: cleave, hook, slam, ward, whirl or fire
/chest               the dungeon's chest, with one of everything in it
/chest clear         the same, with what one clear pays
/regrow              grow back every gathering node now
/forgetnpcs          NPCs forget you, so their gifts and lessons come again
/quest               do everything the quest you're following asks for
/quest turnin        hand it in from where you stand
/quest reset         forget every quest and job
/find                find every place on the map
/find reset          forget the places and the collection log
/log                 fill the collection log
```

**Saving in Studio:** Studio uses a separate `_Studio` DataStore so tests never touch real players. If the place isn't published or *Game Settings › Security › Enable Studio Access to API Services* is off, it uses a temporary in-memory store instead (Output says so) and nothing persists between playtests.

**Skipping the main menu in Studio:** give Workspace the attribute `SkipMenu` = true (Properties › Attributes) and playtests start as the last character, or the first one there is. It does nothing in the real game.

## Saves

One DataStore key per account, holding all its characters (`PlayerDataService`, shape in `Schema`). Rules to keep it safe:

- **One server at a time.** A save is locked by the server that loaded it. A lock that isn't refreshed for a while counts as crashed.
- **Never load an empty save over a real one.** If loading fails, the player is asked to rejoin instead of starting from nothing.
- **Never drop what you don't know.** The dungeon is a second place that's published by itself, so it can run older code than the world. Fields, skills and items a server doesn't know are kept as they are. If it can't hold something at all (a class, gear slot or bag slot it doesn't have), it refuses the save, so publish both places after every update.
- **The last save is tried again** for a few minutes if Roblox's DataStores are down, and the player can't get an older copy meanwhile.
- **Nothing is shared between characters.** What one character drops, the same player's other character can't pick up.
- Roblox keeps hourly versions of every save for 30 days, so a lost one can be put back by hand (Creator Dashboard, or `ListVersionsAsync`).

## Selling for Robux

Extra character slots are a developer product: each one bought adds a slot, up to `Config.MAX_CHARACTER_SLOTS`. The main menu's last card sells it, with the price Roblox gives for that player. While the id in `Config.PRODUCTS` is 0, the card is just a lock.

To put it on sale:

1. On the [Creator Dashboard](https://create.roblox.com/dashboard/creations), open SEKAI › **Monetization › Developer Products › Create developer product**. It has to belong to SEKAI itself. Leave it unlisted, so it's only sold in the menu, which knows when an account is full. Products can't be deleted, but their price can change any time.
2. Hover over it, **⋯ › Copy Asset ID**, and put the number in `Config.PRODUCTS.CharacterSlot`.
3. Publish **both** places. A server without this code would let Roblox mark a purchase as done without handing anything over.

In Studio, buying is pretend and costs nothing. To sell something else, see the top of `PurchaseService`.

## Parties

Opening the dungeon's door makes you the leader of a party of one. From the window the leader can invite:

- **Players** in the same server. They get a card at the top of the screen with 30 seconds to answer (Y to join, N for not now; both keys can be changed in Menu › Controls).
- **Friends** playing SEKAI in another server. They get the same card. If they join, their progress is saved and they travel to your server, and their seat is kept for 90 seconds.
- **Friends** who aren't playing. That opens Roblox's own invitation. When they arrive they get the card.

*Anyone can join* puts the party on everyone's *Open parties* tab. The leader can also take someone out, call the countdown off, or close the window and wait: the party then sits at the left of the screen, and pressing it opens the window again. Someone who said "not now" can't be asked again for a minute.

The rules' numbers are in `src/shared/Dungeon/PartyRules.luau`; the server side is `DungeonService/Party` and, for friends in other servers, `DungeonService/FarInvite`. The rewards in the window come from the same tables the chest uses.

To test it with several players in Studio, use **Test › Clients and Servers** with 2 to 4 players. Studio has no other servers, so inviting a friend from outside can only be tested in the Roblox app, and only once they're allowed to open the game.

## The dungeon's own place

The castle dungeon runs best as a second place inside the SEKAI experience: each group then gets a private server that closes when they leave. Both places run the same code. Until the second place exists the gate still works, but everyone in a server shares one dungeon.

To make it, once:

1. Open SEKAI in Studio with `rojo serve` running and connected, so it has the latest code. Save it to Roblox first.
2. **File › Publish As**, click SEKAI's tile, then **Add as a new place** (never **Overwrite**), and **Create**.
3. Close that Studio window and open SEKAI again. In **Window › Asset Manager › Places In Experience**, right-click the new place, rename it to exactly `Castle Dungeon` (the gate finds it by that name), and open it.
4. In that window, paste this into the command bar and press Enter. It empties the copy's map, which the dungeon doesn't need, and marks the place as the dungeon. It refuses to run in SEKAI itself.

   ```lua
   assert(game.PlaceId ~= 110962918207968, "This is SEKAI itself: open the Castle Dungeon place") for _, thing in workspace:GetChildren() do if not (thing:IsA("Terrain") or thing:IsA("Camera")) then thing:Destroy() end end workspace.Terrain:Clear() workspace:SetAttribute("Dungeon", "Castle")
   ```

5. Press Play there: you should start at the foot of the dungeon's stair. Stop, then **File › Publish**.

The main menu, the Quests and Map windows and the quest list at the top right belong to the world, so the dungeon's place doesn't have them (`Places.isDungeon`). Whoever comes through the gate carries on as the character they were playing. Pressing Play there in Studio without a saved character makes one up.

After a change to the code, publish both places: open each one with Rojo connected, then **File › Publish**. The dungeon's place keeps its own copy of ServerStorage › Mobs (the ghosts) and ReplicatedStorage › PlaceAssets (the item models), so copy those over too when they change.

In Studio the gate always leads to the dungeon in the same server, so test the trip itself in the Roblox app after publishing both places.

## Weapons

Weapons are listed in `src/shared/Items/Weapons.luau`. To add one, copy an entry and change its parts, colours and trail. Or build a model in Studio (or import a mesh), give it a part named `Handle` with the blade pointing up, put it in **ReplicatedStorage › Assets › Weapons**, and set the entry's `asset` to the model's name.

In game, the weapon is a model named `Weapon` inside the character. It has an invisible part named `Part`, joined to `RightHand` by a Motor6D called `WeaponGrip` with no offset. That's the same setup as the sword in the Moon Animator rig (Easy Weld "Animatable" from `RightHand` to a part called `Part`), so animations made on that rig move the sword the same way in game, and work for every weapon. If you rename the sword part in the rig, change `GRIP_PART` in `Weapons.luau` to match.

**Drawing the sword.** The sword starts in a sheath on the left hip. Drawing plays the animation in `src/shared/Combat/SwordDraw.luau` (made in Moon Animator 2, used as uploaded). At its `drawsword` marker the sword moves from the sheath into the hand. The server reads that animation at startup and places the sheath so the hilt sits exactly where the hand is at that marker, so re-uploading the animation to the same ID moves the sheath to match.

**Swings and the Sword Throw.** The three swings and the throw are Moon Animator 2 animations, used as uploaded; their IDs are in `WarriorKit.luau` and `SwordThrow.luau`. Each swing deals damage at its `hit` keyframe, in a box 10 studs wide and 10 deep in front of you. In the throw, the sword is posed on a joint called `Sword`, so the weapon has a second invisible part with that name (joint `ThrowGrip`). Between the `SwordThrowStart` and `SwordThrowHandEnd` keyframes the weapon follows that part instead of the hand. The server reads the throw animation at startup, follows the same path, and hits anything whose hitbox comes within 2 studs of the blade, once per throw.

**Dodging out of a throw or a slam.** A throw can be dodged out of from `SwordThrow.TURN_TIME`, when the sword is furthest out; it then flies back to the player's hand wherever they've gone, still hits what it passes, and is caught at the same moment as always. The player can't attack until it's back. If you upload a new throw animation whose sword turns at another time, the server prints the new `TURN_TIME` to the Output. The Ground Slam (`dodgeAfterHit` in `WarriorKit.luau`) can be dodged out of from its `Land` keyframe. A dodge pressed up to 0.3 s early waits for the moment.

**The Whirlwind** has no animation yet: `src/client/Combat/WhirlPose.luau` holds the character in a stance with the blade straight out, and `WhirlFx.luau` makes the wind, sized by the move's `range`.

**Mana.** Sword Throw costs 15, Ground Slam 25 and Whirlwind 40 on top of its full charge (`manaCost` in `src/shared/Combat/WarriorKit.luau`); swings and dodges are free. It refills 6% of the bar a second, so about 17 seconds from empty to full. The bar is Mana × (100% + Intelligence): 100 to start with, and each Artisanry level adds 2.5% Intelligence and each Intelligence point 3%.

**Running, sprinting and the sword idle.** Moving on the ground plays the running animation, and it blends into the sprinting animation as a sprint speeds up. Standing still with the sword drawn holds the sword idle pose. All three are Moon Animator 2 animations, used as uploaded; their IDs and tuning are in `LOCOMOTION_ANIMATIONS` in `Config.luau` (code in `src/client/Movement/Locomotion.luau`). The run and sprint play at their normal speed at walk 24 and sprint 40, and a bit faster or slower when you're faster or slower (Foraging, swing slows), between 0.5x and 1.5x. Jumping, falling, climbing, swimming, and standing still with the sword away use Roblox's own animations. The sprint doesn't key the forearms, shins or feet, so the code makes Roblox's walk and run play the running animation underneath, which keeps those almost straight, as in Moon Animator.

Export looping animations and held poses with **Looped** on: Roblox doesn't pass a Looped change made in code on to other players. And close the Moon Animator file you were working in before you start a new one: a new file saves the rig's current pose as its standing pose, and every export from it comes out twisted by that much (this is what broke the first SwordRun upload).

**The Castellan's attacks.** Each one has a length and named events in `ATTACKS` in `src/shared/Combat/Castellan.luau`; his damage, warnings and effects all land on those events. He's animated in code: `src/client/Combat/CastellanPoses.luau` lists the key poses of every move, and `Performer` next to it turns them into motion (curves between the keys, hips before shoulders before blade, arms that reach for a point, cloth and chains that swing on after him). To swap in a Moon Animator one, mark its events with the same names (Twin Cleave: `Hit1`, `Hit2`; Chain Hook: `Throw`; Grave Slam: `Jump`, `Land`; Shackle Ward: `Kneel`; Chain Whirl: `Sweep1` to `Sweep3`; Gravefire: `Ignite`), upload it and set the attack's `animation` to its ID. The server reads the event times from it at startup, so moving an event needs no code change. His skeleton is the Elite Ghost's at 1.7 times the size, with two joints of his own that an animation may leave out: `JawJoint` (from the head, his mouth) and `Cape2Joint` (from the cape, its lower half). To animate him, run `require(game.ServerScriptService.Server.Systems.CastellanService.Body).build(CFrame.new(), "Castellan").Parent = workspace` in SEKAI's command bar, then copy the model to the place you animate in and add a Humanoid with an Animator.

**The Castellan's opening.** The first time a group reaches him the hall's fires turn green, the floor falls into a ravine, and he climbs out of it, about 18 seconds in all. Everyone in the hall sees it together, standing still, and the fight starts when it's over. It's skipped once everyone there has voted for it, with the button, the Interact key or B on a gamepad. After a wipe only a short roar plays. Nothing about it is an uploaded animation:

- `CUES` at the top of `src/client/Combat/CastellanRise.luau` says when each thing happens, in seconds. Move a cue and the motion, cameras, particles and sounds move with it. The length of the whole scene is `OPENING.LENGTH` in `src/shared/Combat/Castellan.luau`, because the server waits that long before it starts the fight.
- `CastellanIntro/Shots` holds the cameras, `CastellanIntro/init` what happens at each cue, `CastellanIntro/HallFires` the fires, `Ravine` the floor and `UI/SceneCard` the black bars, his name and the skip button.

## Item and world models

An item's look (Inventory icon, dropped item, held tool) comes from the first of these that has a model named after the item id:

1. **ReplicatedStorage › Assets › Items** (the repo's `assets/Items`, synced by Rojo; parts only),
2. **ReplicatedStorage › PlaceAssets › Items** (kept in the place itself, not in the repo, because Rojo can't sync a MeshPart's mesh),
3. the item's part-built `icon` in its catalog entry.

The consumables, materials, ores, bars and the gathering tools (sickle, pickaxe, hammer, axe, rod) all live in PlaceAssets. Each model has an invisible 0.2-stud `Handle` as its PrimaryPart and is pivoted at the origin; a tool's `Handle` is its grip with the head along +Y. In the place's **ServerStorage › ItemKit**, `Adopt` turns one of the meshes in `Meshes` into an item model, and `Tools` and `Ores` build the part-made tools, ores and bars.

**Worn armour.** What a helmet, chest piece, leggings or boots look like on the body is in `src/shared/Items/WornLooks.luau`: a list of parts for each item, each one hanging from a body part (`UpperTorso`, `LeftFoot`…) and fitted to the standard body everyone has. To give a new piece a look, write one there and add it to `LOOKS` under the item's id; without one the piece works but doesn't show. A shield needs nothing: it goes on the left arm with its inventory look. `WornArmor` in the same folder puts them on, in the world, the main menu and the Inventory's picture alike.

The world models (fountain, forest shrine, auction house, dungeon entrance, ore rocks, wheat and corn, orchard trees, berry bushes) are built by the modules in the place's **ServerStorage › ItemKit** (`Fountain`, `Shrine`, `AuctionHouse`, `Dungeon`, `Ores`, `Plants`, with shared helpers in `WorldKit` and `Walls`, and AI-made meshes in `Meshes`). The models they replaced are in **ServerStorage › ModelUpgradeBackup**; their CollectionService tags were taken off so the game ignores them, and saved in each one's `RestoreTags` attribute.

Gathering nodes find their resource parts by name, so a new ore rock, crop, bush or tree needs the same names: `Ore` (CopperRock, CoalRock, IronRock), `Crop` plus a `Stubble` (Wheat, Corn), `Berry` (BerryBush, BlackberryBramble, ElderberryShrub) and `Fruit` (AppleTree, WildPlumTree). A forest tree (`Oak` or `OldOak`) needs its trunk part named `Trunk`: reach is measured to the trunk, not the crown. `Plants` also builds the bramble, elder shrub and plum tree, and `Tools` the axe and the rod (the rod has a `RodTip` attachment where the fishing line starts).

**Fire.** Every torch, brazier and campfire uses one model (candles and lanterns keep their small neon flame): **ReplicatedStorage › Assets › Effects › Fire** (the repo's `assets/Effects/Fire.model.json`), a low-poly flame with embers, a glow and a light. It needs no script. Copy it to where the fire should burn, with its pivot on the coals, and size it with Studio's Scale tool, which resizes the particles too: about 0.4 is a torch, 1 a campfire, 2 or more a big brazier. The light's `Brightness` and `Range` don't scale, so set those by hand. `Campfire` next to it is a finished one with stones and logs, and `CoalBed` a handful of coals for a bowl. On the server, `Flames.light` in `src/server/Lib/Flames.luau` puts one on a part and can light it and put it out. `src/client/Controllers/FireController.luau` makes every light tagged `FireLight` flicker. The flame pictures are drawn by `art/fire/make_textures.py`; for a fire in another colour, change the colours at its top.

## Checks

Every pull request runs these automatically. Run them locally before pushing:

```
stylua src          # auto-format
selene src          # lint
```

All `.luau` files start with `--!strict`.

## Packages

None yet. To add one, uncomment or add it in `wally.toml`, then run `wally install`.
