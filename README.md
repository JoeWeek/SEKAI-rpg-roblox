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

Shared code also has a `Combat/` folder (Warrior moveset, damage and hitbox math), an `Items/` folder (weapon catalog) and `Remotes.luau`, the one place every RemoteEvent is listed. `src/client/Combat` holds client-only effects and placeholder animations.

## Systems

| System | What it does |
|---|---|
| `PlayerDataService` | Loads and saves each account: character slots, and per character its class, skill XP, coins, inventory and bank. Session locking, retries, autosave every 60s, saves on leave and shutdown. |
| `SkillsService` | Skill XP and levels (Combat, Farming, Mining, Foraging, Artisanry). XP for next level = 100 × level^1.5. Total level = sum. |
| `StatsService` | Stats from class + skill levels. Health and Speed are applied to your character; Damage and Defense are used by combat. |
| `CombatService` | Server side of combat: checks every action, finds hits, decides damage. |
| `EquipmentService` | Puts each player's weapon in their right hand and keeps it there (re-attaches if Roblox swaps the hand when the avatar loads). |
| `MobService` | Enemies: health, kills, Combat XP rewards, respawns, Stone Brute's slam. |
| `TestArena` | Spawns 2 Training Dummies and a Stone Brute in front of the spawn. Turn off with `Config.TEST_ARENA`. |
| `DevCommands` | Chat commands for testing, Studio only. |

Tuning numbers live in `src/shared/Config.luau` (skills, stats, saving) and `src/shared/Combat/WarriorKit.luau` (moves).

## Playtesting

**Controls:** Left click attack (hold to combo) · Right click or F heavy · E Ground Slam · R Whirlwind (ultimate, charges as you land hits) · Q dodge. Gamepad and phone buttons work too.

**Studio chat commands** (only work in Studio):

```
/xp combat 5000      add XP to a skill
/level mining 30     set a skill to a level
/resetskills         every skill back to level 1
/newchar             make a new Warrior in a free slot and switch to it
/char 1              switch to the character in slot 1
/whoami              print your account and characters to Output
/weapon KnightBlade  hold a different weapon (/weapon alone lists them)
```

**Saving in Studio:** Studio uses a separate `_Studio` DataStore so tests never touch real players. If the place isn't published or *Game Settings › Security › Enable Studio Access to API Services* is off, it uses a temporary in-memory store instead (Output says so) and nothing persists between playtests.

## Weapons

Weapons are listed in `src/shared/Items/Weapons.luau`. To add one, copy an entry and change its parts, colours and trail. Or build a model in Studio (or import a mesh), give it a part named `Handle` with the blade pointing up, put it in **ReplicatedStorage › Assets › Weapons**, and set the entry's `asset` to the model's name.

In game, the weapon is a model named `Weapon` inside the character, joined to `RightHand` by a Motor6D called `WeaponGrip`. Every weapon uses those same names, so animations made for one sword work for all of them.

## Checks

Every pull request runs these automatically. Run them locally before pushing:

```
stylua src          # auto-format
selene src          # lint
```

All `.luau` files start with `--!strict`.

## Packages

None yet. To add one, uncomment or add it in `wally.toml`, then run `wally install`.
