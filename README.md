# Ash Circuit

A one-thumb pixel action roguelite for Android, made in Godot 4. You drag to move and flick to dash, and your weapon attacks on its own. Every run you draft a new build, fight through stages and take on bosses with telegraphed attacks.

![Fight](docs/store_assets/screen_01_fight.png)

## Features

- One-thumb controls built for portrait phones
- 100 stages across 10 biomes, each with its own hazards, particles and music
- Boss fights in phases
- Draft system with 78 upgrades and element set bonuses
- 20 weapons that evolve into stronger forms
- 102 gear pieces in 7 sets, 7 unlockable heroes and a Kiln upgrade tree
- Ascension tiers for post-campaign progression
- Plays fully offline, with optional account and cloud saves
- Optional cosmetic purchases through Google Play Billing

## Tech

- Godot 4.5.1, GDScript (no C#)
- Custom shaders for outlines, hit flashes, darkness and vignette
- Game content is data driven (`data/*.json`: stages, enemies, weapons, gear, heroes)
- Supabase and Firebase REST APIs for accounts and cloud saves
- Android export with Gradle and the Godot Google Play Billing plugin

## Running it

1. Install [Godot 4.5.1](https://godotengine.org/download/archive/4.5.1-stable/) (standard build, not .NET).
2. Clone this repo and import `project.godot`.
3. Press F5. The mouse works as your thumb.

Cloud saves are optional. Copy `scripts/cloud_keys.example.gd` to `scripts/cloud_keys.gd` and add your own keys to turn them on. That file is gitignored.

Android export, signing and Play setup are in [docs/ANDROID_RELEASE.md](docs/ANDROID_RELEASE.md).

## Project layout

```
scenes/    main scene
scripts/   game logic (player, arena, waves, bosses, menus, saves)
shaders/   actor, flash, darkness and vignette shaders
data/      JSON game content
sprites/   art (Kenney packs plus effects drawn for this game)
audio/     music and sound effects
docs/      credits, monetization notes, store listing
```

## Screenshots

| | | |
|---|---|---|
| ![Draft](docs/store_assets/screen_02_draft.png) | ![Boss](docs/store_assets/screen_03_boss.png) | ![Gear](docs/store_assets/screen_05_gear.png) |

## Credits

Art and fonts come from Kenney's Tiny Dungeon, Tiny Town and Tiny Ski packs and Kenney fonts (all CC0). Details are in [docs/ART_CREDITS.md](docs/ART_CREDITS.md). The music and sound effects were made for this game.
