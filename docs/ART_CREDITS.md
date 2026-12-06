# Art, font and audio credits

All pixel art in Ash Circuit comes from three Kenney packs on the same 16 px grid and palette
(Tiny Dungeon, Tiny Town and Tiny Ski), plus effects and UI frames drawn for this project in that
palette at the same pixel size. Text uses two Kenney pixel fonts. Every pack is CC0 (commercial
use allowed). No other artist's work is mixed in.

## Tiny Dungeon 1.0

- Author: Kenney (www.kenney.nl)
- Source page: https://kenney.nl/assets/tiny-dungeon
- File downloaded: https://kenney.nl/media/pages/assets/tiny-dungeon/f8422efb44-1674742415/kenney_tiny-dungeon.zip
- Mirror: https://opengameart.org/content/tiny-dungeon
- License: CC0 1.0 Universal, http://creativecommons.org/publicdomain/zero/1.0/
- License file kept at `docs/licenses/kenney_tiny_dungeon_License.txt`
- Commercial use, modification and redistribution are allowed. Attribution is not required; this credit is a courtesy.

The packed tilemap is stored as `sprites/td/tilemap.png` (16 px tiles, index = row * 12 + col).
Sprites are cut from it and scaled with nearest-neighbour only (6x in the field, 8x for heavy foes
and item icons, 12x for bosses, 4x for mites). Tiles used:

- Knight `96`; sword `104` is a separate sprite held in his hand, pre-rotated on the art grid into
  16 headings for the code-driven swing; the same sword alone is the orbit blade. Headstone `65`
  marks a fall. Cosmetic armor/cape colours are a runtime palette swap of the knight's own steel
  and belt pixels. The cream rim, squash/stretch, lean and spawn pop are drawn by
  `shaders/actor.gdshader` on the art-pixel grid (no new art).
- Held sword: the 16 swing headings are drawn by hand on the art grid (0, 22.5 and 45 degrees;
  67.5 is the 22.5 drawing mirrored across the diagonal, the rest are exact quarter turns), using
  only the four colours of Tiny Dungeon sword `104` (two steels, the wood grip and the pack's dark
  outline). The pack sword itself is unchanged for the orbit blade and menu portrait.
- Ground shadow: a 12x5 three-step blob drawn for this project (`sprites/fx/shadow.png`).
- Store screenshots and feature graphic: real game captures plus caption bands set in the Kenney
  fonts below (`tools/store_shots.py`); the feature graphic uses the in-game foe recolours.
- Recolours (palette swaps only, same pixels): husk ghost `121` lilac, elite `97` dusky iron,
  Warden `87` bronze armour, and the white beards of mage `84` and Kiln `111` warm bone, so no foe
  shares the knight's steel ramp.
- Foes: ghost `121` (husk), bat `120` (runner), brute `109` (tank, 8x), mage `84` (ranged),
  slime `108` (splitter; recoloured smaller for mites), visored knight `97` (elite, 8x),
  `87` Warden boss (12x), `111` Kiln boss (12x).
- Field props: pillars `6`/`18`, wall `14`, wall with window `28`, banner `29`, statue `64`,
  headstone `65`, crate `66`, cage `67`, stool `73`, anvil `74`, fences `76`-`78`, barrel `82`,
  chest `89`, rubble `12`/`24`, doorways `4`/`16`.
- Item icons (draft cards, weapons, gear): `29`, `41`, `56`, `64`, `66`, `101`-`107`, `113`-`119`, `125`-`131`.
  Gear helms are the helmet rows of `97`, plates are shield `102`, charms are potions/ring tiles,
  tinted per tier (Ash to Relic).
- Heroes: Wren, Sage of Cinders, Brynn and Mordo are Tiny Dungeon character tiles (`112`, `84`,
  `99` and `100`), recoloured in the pack palette.

## Tiny Town 1.1

- Author: Kenney (www.kenney.nl)
- Source page: https://kenney.nl/assets/tiny-town
- File downloaded: https://kenney.nl/media/pages/assets/tiny-town/a415fbeb49-1735736916/kenney_tiny-town.zip
- License: CC0 1.0 Universal (license file at `docs/licenses/kenney_tiny_town_License.txt`)
- Stored packed as `sprites/td/town.png`; combined with the other packs into
  `sprites/td/tilemap_all.png` (Tiny Dungeon 0-131, Tiny Town 132-263, Tiny Ski 264-395).
- Used: Bog trees `4`/`16`/`28`, bush `5`, mushrooms `29`, log `106` (biome props, tinted to the
  murky Bog palette at draw time); bomb `105` (Powder Thrower bombs, 4x); arrow `119` (Ash Archer
  arrows, 3x).

## Tiny Ski 1.0

- Author: Kenney (www.kenney.nl)
- Source page: https://kenney.nl/assets/tiny-ski
- File downloaded: https://kenney.nl/media/pages/assets/tiny-ski/22e4573b88-1680201514/kenney_tiny-ski.zip
- License: CC0 1.0 Universal (license file at `docs/licenses/kenney_tiny_ski_License.txt`)
- Stored packed as `sprites/td/ski.png`.
- Used: snowy pines `6`/`18`, bare trees `7`/`19`, rock `81`, snowman `69` (Frost Ruin props); the
  rock is also the falling stone of the Sky Spire (6x). Yetis `78` (Rime Ram, eyes recoloured ice
  blue) and `79` (Frost Revenant, fur recoloured pale blue).

## Biome foes (palette swaps of pack tiles, nearest-neighbour only)

- Tiny Dungeon: Ash Archer `85` (moss tunic), Powder Thrower `88` (soot and ember), Shieldbearer
  `98` (bronze plate; its buckler is pack tile `101` drawn by the game), Bone Caller `99` (grave
  violet), Ash Monk `86` (moss robe), Wisp `121` (cyan), Void Shade `121` (deep violet, 7x),
  Tunneler `123`, Ember Mite `108` (fuse orange, 4x), Weaver `122` (dusk violet), Bog Lurker `124`
  (swamp green), Harpy `120` (sky white/blue). Tiny Ski: Rime Ram `78`, Frost Revenant `79`.

## Bosses and relics (palette swaps of pack tiles, nearest-neighbour only)

- Hoard Mimic: Tiny Dungeon `92` (fanged chest, soot gold). Frost Titan: Tiny Ski `80` (angry yeti,
  glacier blue). Brood Mother: Tiny Dungeon `122` (spider, crimson). Bog Witch: Tiny Dungeon `100`
  (crone, moss). Storm Herald: Tiny Dungeon `96` (full helm, storm gold). Void Lich: Tiny Dungeon `84`
  (wizard, void violet). Ash King: Tiny Dungeon `110` (horned demon, ash grey and ember gold).
- Each relic icon (`art/gear/relic_*.png`) is its boss tile in the same palette at 8x.

## Kenney Fonts

- Author: Kenney (www.kenney.nl)
- Source page: https://kenney.nl/assets/kenney-fonts
- File downloaded: https://kenney.nl/media/pages/assets/kenney-fonts/8d5435c213-1677661710/kenney_kenney-fonts.zip
- License: CC0 1.0 Universal (license file at `docs/licenses/kenney_fonts_License.txt`)
- Used: `Kenney Pixel` (body text, `fonts/KenneyPixel.ttf`) and `Kenney Mini Square`
  (titles, HUD and damage numbers, `fonts/KenneyMiniSquare.ttf`). Rendered without antialiasing.

## Made for this project (same palette, same pixel grid)

- Arena dirt sheet (`sprites/arena/floor.png`): dithered tone patches, cracks and stones, with pack
  rubble tiles `12`/`24` sprinkled in.
- Effects: death poof frames, hit spark, pickup star, coin, hearts, hourglass, ground shadow, foe bolt.
- UI 9-slices (`sprites/ui/`): stone panel, cards, wood/ember/stone buttons, HUD plaque, bar frame, slider grabber.
- Shaders: hit flash, knight armor palette swap, stepped dithered vignette, Void darkness.
- Biome floors (`sprites/arena/floor_forge|frost|bog|sky|void.png`): the same dithered ground
  method as the Crypt sheet, in each biome's palette, with flagstone seams for the Sky Spire and
  snow drifts for the Frost Ruin.
- Hazards and ground effects (lava cracks, ice sheets, poison pools, webs, molten ground, stone
  shadows, grave marks) are drawn at runtime from art-pixel rectangles in the pack palette.

## Audio

- `audio/music.wav` (main theme, Ash Crypt) and the sound effects (`audio/*.wav`) are the
  project's original audio files, unchanged since the first release.
- Biome loops (`audio/music_forge|frost|bog|sky|void.wav`) were synthesised for this project
  (triangle bass, soft pad, pulse/sine arpeggio, noise tick); no samples or third-party music.
  Levels match `music.wav` (same RMS).
