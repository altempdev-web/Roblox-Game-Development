# Liquid Chugging Simulator

A mobile-first Roblox incremental simulator about chugging increasingly absurd liquids. *Working title.*

This repository holds the game's code. It is synced into Roblox Studio with [Rojo](https://rojo.space), so scripts are edited in a code editor and live-synced into a place file.

## Layout

| Folder | Syncs to in Studio | What goes here |
| --- | --- | --- |
| `src/server` | `ServerScriptService.Server` | Server scripts and services (`*.server.luau`, modules) |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | Client scripts, input, HUD (`*.client.luau`, modules) |
| `src/shared` | `ReplicatedStorage.Shared` | Modules used by both sides, such as `Config` |

File naming follows Rojo's rules: `Name.server.luau` becomes a `Script`, `Name.client.luau` becomes a `LocalScript`, and any other `Name.luau` becomes a `ModuleScript`. A folder with an `init.luau` becomes a module named after the folder.

The mapping lives in `default.project.json`.

## One-time setup

1. **Install Rokit**, the toolchain manager. Follow the instructions at <https://github.com/rojo-rbx/rokit>.
2. **Install the project's tools** from the repository root. This reads `rokit.toml` and installs the pinned Rojo, Selene and StyLua versions:
   ```sh
   rokit install
   ```
3. **Install the Rojo plugin in Roblox Studio.** Run `rojo plugin install`, or get "Rojo" from the Creator Store, then restart Studio.
4. **(Recommended) VS Code extensions.** Opening the folder in VS Code will suggest Rojo, Luau LSP, Selene and StyLua.

## Syncing into Roblox Studio

1. From the repository root, start the Rojo server:
   ```sh
   rojo serve
   ```
2. Open your place in Roblox Studio (a new Baseplate works for a fresh start).
3. Open the **Rojo** plugin from the Plugins tab and click **Connect**. It connects to `localhost:34872` by default.
4. Edit files under `src/`. Changes appear in Studio as soon as you save.

Rojo only manages the instances listed in `default.project.json`. Maps, models and UI built by hand in Studio stay in the place file, so save the place in Studio as usual (and publish it to Roblox to keep a backup).

### Building a place file without Studio

```sh
rojo build -o LiquidChuggingSimulator.rbxl
```

Built place files are ignored by git.

## Linting and formatting

```sh
selene src        # lint
stylua src        # format in place
stylua --check src  # check formatting without changing files
```

Configuration is in `selene.toml` and `stylua.toml` (tabs, 120 columns, double quotes, sorted requires).

## Design docs

The design decisions, original GDD and open questions live outside this repository in the project's shared files. `src/shared/Config.luau` holds placeholder tuning values for the core chug prototype until those numbers are settled.
