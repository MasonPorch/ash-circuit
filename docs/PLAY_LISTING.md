# Play listing: Ash Circuit

App name: Ash Circuit
Category: Game > Action
Package: `com.masonporch.ashcircuit` (from `export_presets.cfg`; the publisher may change it)
Version: 1.8.0 (versionCode 30)

## Short description (80 characters max)

One-thumb pixel arena. Dash, draft builds, topple 13 bosses across 100 stages.

## Full description

Ash Circuit is a one-thumb action roguelite in crisp pixel art. Drag to move. Flick, or tap, to dash through danger. Your weapon swings on its own, so every decision is where to stand and what to build.

BUILD A NEW KNIGHT EVERY RUN
Every so often the fight stops and you draft one of three arts. Six slots, 78 upgrades, eight elements. Stack fire, frost, shock, blood, shadow, steel, wind or gold to wake set bonuses: burning foes, shattering ice, chain static, execute strikes and more.

20 WEAPONS THAT EVOLVE
Orbit blades, a close hammer, chain lightning, a dash lance, powder bombs, a boomerang, a reaper scythe, spirit wolves, abyssal harpoon, stormflux orbs, void chakrams, starcaller staff and more. Max a weapon, hold its catalyst, and it evolves into one of 20 apex forms for the rest of the run.

100 STAGES, 10 BIOMES, 13 BOSSES
Fight from the Ash Crypt through the Ember Forge, Frost Ruin, Rotmire Bog, Sky Spire and The Void into the Sunken Reliquary, Stormspire Bastion, Voidrift Sanctum and Astral Crucible. Every biome has its own ground, atmospheric particles, music and hazard. Bosses fight in phases, from the Hoard Mimic and the Frost Titan to the Ash King, Trench Leviathan, Tempest Archon, Rift Seraph and the Astral Hierophant. Every attack is telegraphed. Read it, dodge it, punish it.

CINDER ASCENSION I–X & INFINITE SOUL FORGING
Clearing the campaign is just the beginning. Ascend through 10 Cinder Ascension tiers (Ascension I – X) for months of progression with scaling foe density, elite affixes, permanent Ascension perks and increased Ash & Mythic gear drops. Spend spare Ash in the Kiln on Infinite Soul Forging for permanent damage, vitality and reward mastery.

GEAR, 7 HEROES AND A LONG CLIMB
Every first clear drops gear. 102 pieces over six slots and seven tiers, seven gear sets (including Stormforged Regalia and Celestial Vestments), and a unique relic from each boss. Forge new pieces, retemper old ones, and spend ash on the twelve-node Kiln tree plus Infinite Soul Forging. Unlock six more heroes by playing, including Thane the Warden and Lyra the Seer, each with a signature weapon and passive trait.

MODES FOR EVERY DAY
Endless across ten biomes, a Daily Run with a new stage, rule and weapon each day, Boss Rush across all 13 bosses, and Weekly Trials with seven rotating twists and three tiers.

ALWAYS SOMETHING TO EARN
76 feats with titles and looks, daily quests, days-played rewards that never reset, a monster codex with lore for all 38 foe and boss types, run history and the Ash Shrine for your spare ash.

FAIR BY DESIGN
No energy, no timers. Plays offline in Guest mode or syncs across devices with optional Account & Cloud Save (Google, Apple, or in-game account with one-tap account deletion). Weapons, heroes, gear and upgrades are earned, never sold. The optional shop sells colors, turns ads off, and the Supporter pack adds one extra draft reroll per run. Nothing in it adds damage, health or better odds.

## Release notes (1.8.0)

- Expanded campaign to 100 stages across 10 biomes with 4 new bosses (Trench Leviathan, Tempest Archon, Rift Seraph, Astral Hierophant).
- Added Cinder Ascension Tiers I–X and Infinite Soul Forging in the Kiln for months-long endgame progression.
- Added 4 new weapons & evolutions (20 total), 2 new heroes (7 total), 2 new gear sets (7 total), 102 gear pieces, and 76 Feats.
- Visual appeal upgrade: biome-reactive ambient particles, ornate gold/ember banners, dynamic weapon trails, and crisp card borders.
- Optional Account & Cloud Save (Guest, In-Game Account, Google, Sign in with Apple) with self-serve Account Deletion.

## Content rating notes (IARC questionnaire)

- Stylized fantasy violence against fantasy creatures. Pixel art, no blood or gore.
- Optional cloud save account (Guest mode works 100% offline; players can delete their cloud account in-app at any time). No chat, no user-generated content, no location.
- In-app purchases: cosmetic colors, Remove Ads, and a Supporter pack with one extra draft reroll per run. No loot boxes, no gambling, no random paid items.
- Ads: none in this build. If rewarded ads are turned on later, declare "Contains ads".

## Data safety (as shipped, ads off)

- Plays offline in Guest mode with zero data collection.
- Optional Cloud Save stores encrypted account identifier and game save progress in Supabase / Firebase with in-app Account Deletion (`Delete Account`).
- Data shared: No.
- Purchases are processed by Google Play / Apple App Store.

## Store assets (in `store/`)

- `icon_512.png`: 512x512 app icon
- `feature_1024x500.png`: feature graphic
- Phone screenshots, 1080x1920 portrait with a caption band:
  - `screen_01_fight.png`: "CUT THROUGH THE HORDE"
  - `screen_02_draft.png`: "A NEW BUILD EVERY RUN"
  - `screen_03_boss.png`: "TOPPLE THE WARDEN"
  - `screen_04_hammer.png`: "20 WEAPONS, 20 STYLES"
  - `screen_05_gear.png`: "FORGE GEAR, TIER BY TIER"
  - `screen_06_kiln.png`: "100 STAGES, 13 BOSSES"

In the project these live in `docs/store_assets/` and are rebuilt with
`godot --path . --resolution 1080x1620 -- --store` followed by `python3 tools/store_shots.py`.

Privacy policy template to host: `docs/privacy-host/index.html`.
