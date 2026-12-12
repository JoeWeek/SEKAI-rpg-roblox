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

Starter systems (empty for now): `PlayerDataService`, `StatsService`, `SkillsService`.

## Checks

Every pull request runs these automatically. Run them locally before pushing:

```
stylua src          # auto-format
selene src          # lint
```

All `.luau` files start with `--!strict`.

## Packages

None yet. To add one, uncomment or add it in `wally.toml`, then run `wally install`.
