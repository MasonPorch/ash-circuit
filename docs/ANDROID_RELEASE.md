# Ash Circuit: Android release notes

Ash Circuit is a one-thumb pixel action roguelite for Android phones (portrait). Drag to move,
flick or tap to dash; the weapon attacks on its own. Players fight through 60 stages in six
biomes, draft a new build every run, beat nine phase bosses, and collect gear, heroes and
cosmetics. It plays fully offline with no account.

- Engine: Godot 4.5.1 (standard build, GDScript only, no C#)
- Version: 1.8.0, Android versionCode 30
- Package name: `com.masonporch.ashcircuit` (change it to your own before your first upload;
  Play never lets you change it after that)
- Orientation: portrait, 1080x1920 base, scales to all phone sizes
- Monetization: six optional one-time cosmetic / convenience in-app products. Rewarded ads are
  coded but switched off.


## 1. Open the project

1. Download Godot 4.5.1 (standard, not .NET) from https://godotengine.org/download/archive/4.5.1-stable/
2. Run Godot, choose Import, and pick `project.godot`.
3. The first import takes a minute. Press F5 to play. The editor window is a phone-shaped
   portrait view; the mouse stands in for the thumb.

Project layout:

- `scenes/`, `scripts/`, `shaders/`: the game
- `data/*.json`: stages, enemies, weapons, upgrades, gear, heroes, modes and meta content
- `sprites/`, `art/`, `fonts/`, `audio/`: assets
- `addons/GodotGooglePlayBilling/`: Google Play Billing plugin (MIT, v3.3.0)
- `docs/`: monetization notes, Play listing, privacy policy template, credits

## 2. Android export setup

You need these once per machine:

1. **JDK 17** (for example Eclipse Temurin 17).
2. **Android SDK** through Android Studio (SDK Manager), with the packages Godot 4.5 lists:
   Platform-Tools 35.0.0+, Build-Tools 35.0.0, Android SDK Platform 35, Command-line Tools
   (latest), CMake 3.10.2.4988404 and NDK r28b (28.1.13356709). Command line alternative:
   `sdkmanager --sdk_root=<sdk> "platform-tools" "build-tools;35.0.0" "platforms;android-35" "cmdline-tools;latest" "cmake;3.10.2.4988404" "ndk;28.1.13356709"`
3. In Godot: **Editor > Editor Settings > Export > Android**, set *Java SDK Path* to the JDK
   folder and *Android SDK Path* to the SDK folder.
4. **Project > Install Android Build Template...** once for this project. This creates
   `android/build/`. The Android preset uses a Gradle build, which the billing
   plugin needs.

### Create your own upload keystore

The repo contains no keystore. Create one and keep it, and its passwords, backed up and
private. Losing it means you cannot update the app (unless Play App Signing resets your upload key).

```
keytool -genkeypair -v -keystore ashcircuit-upload.keystore -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

Use the same password for the keystore and the key (Godot needs them to match), letters and
digits only. In **Project > Export > Android**, under *Keystore > Release*, point to that file and
enter the alias `upload` and the password. The `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`,
`_USER` and `_PASSWORD` environment variables work too for command-line builds. Godot saves these in `.godot/export_credentials.cfg`. Keep the keystore private. Play App Signing (on by default for new apps) will
hold the real app signing key; your keystore is only the upload key.

### Package name

In the Android preset, change *Package > Unique Name* from `com.masonporch.ashcircuit` to your
own id (for example `com.yourstudio.ashcircuit`) before the first upload. Nothing else in the code
depends on it.

### Version

*Version > Code* is `30` and *Version > Name* is `1.8.0`. Raise the code by one for every upload.
Also update `VERSION` in `scripts/game.gd` and `application/config/version` in `project.godot` so
the in-game version matches.

## 3. Build the AAB

1. **Project > Export**, select **Android**.
2. Leave *Export Format* on *Export AAB* and *Use Gradle Build* on.
3. Click **Export Project**, untick *Export With Debug*, and save to `builds/AshCircuit.aab`.

Command line equivalent (after the steps above):

```
godot --headless --path . --export-release "Android" builds/AshCircuit.aab
```

The export leaves out `docs/` and `builds/`. Only arm64-v8a is
enabled, which covers current Play devices. Upload the AAB to an internal testing track first.

## 4. Play Billing products

Play only lets you create in-app products after you have uploaded a build that includes the
billing library, so upload the first AAB to internal testing, then:

1. **Monetize > Products > In-app products**: create these six products. The IDs must match
   exactly. All are one-time (non-consumable) products.

| Product ID | Name in game | Suggested price | What it gives |
|---|---|---|---|
| `remove_ads` | Remove Ads | USD 2.99 | Turns ads off when ads are live, plus Ember cape and ember armor |
| `look_night` | Night Circuit | USD 0.99 | Night cape, night armor, night dash trail |
| `look_bone` | Bone Circuit | USD 0.99 | Bone cape, bone armor |
| `look_gold` | Gold Trail | USD 0.99 | Gold dash trail |
| `look_bundle` | Circuit Colors | USD 2.99 | Night, bone and the gold trail (not Remove Ads) |
| `supporter_pack` | Supporter | USD 4.99 | Every color above, ads off when live, one extra draft reroll per run |

   No product changes damage, health or odds. Prices are only suggestions; the game shows the
   price string Google Play returns.

2. **Monetize > Monetization setup > Licensing**: copy the Base64 RSA public key and paste it into
   `PLAY_LICENSE_PUBLIC_KEY_B64` in `scripts/monetization_config.gd`. The game verifies every
   purchase signature against it and grants nothing while it is empty. Build and upload again.
3. **Setup > License testing**: add your test accounts, install from the testing track, and buy
   each product once to check it.

Product IDs, names, descriptions and suggested prices all live in
`scripts/monetization_config.gd`. More detail is in `docs/MONETIZATION.md`.

## 4b. Cloud Save & Account Login Setup (Supabase + Firebase + Google Sign-In)

Ash Circuit includes a built-in **Account & Cloud Save** page (accessible from the Title screen
and Settings) supporting:
- **In-Game Account** (Sign Up / Sign In with Email or Username + Password)
- **Continue with Google** (Google Play Games / Google OAuth ID token)
- **Play as Guest** (instant offline play; can be linked to an account later without losing progress)
- **Transfer Code Backup** (`ASH1:...` compressed + SHA-256 verified transfer string)
- **Android Google Auto-Backup** (`user_data_backup/allow=true` in `export_presets.cfg`)

### Supabase and Firebase keys
Keys go in `scripts/cloud_keys.gd`, which is gitignored. Copy `scripts/cloud_keys.example.gd` to that name and fill in Supabase, Firebase, or both:
```gdscript
const KEYS := {
	"supabase_url": "https://YOUR_PROJECT.supabase.co",
	"supabase_anon_key": "YOUR_SUPABASE_ANON_KEY",
	"firebase_api_key": "YOUR_FIREBASE_WEB_API_KEY",
	"firebase_project_id": "your-firebase-project-id",
	"google_web_client_id": "YOUR_CLIENT_ID.apps.googleusercontent.com",
}
```
- When **both** Supabase and Firebase keys are configured, `AuthService` (`scripts/auth_service.gd`)
  deterministically shards accounts 50/50 across both backends (giving you **100,000 combined free
  Monthly Active Users** and **1.5 GB of cloud save storage**—over **300,000 player saves** on the
  $0 free tiers) and automatically fails over to the secondary backend if one is unreachable.
- When left empty, the Account page runs 100% natively on-device with Android Google Auto-Backup
  and Transfer Codes, so the game works out of the box with zero server setup.

### Supabase SQL Setup (run once in Supabase SQL Editor)
```sql
create table if not exists public.player_saves (
  user_id uuid primary key references auth.users(id) on delete cascade,
  game_id text not null default 'ash_circuit',
  save_json jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.player_saves enable row level security;
create policy "Players manage own save" on public.player_saves
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
```

### Firebase Setup (Authentication + Firestore Rules)
1. In Firebase Console > **Authentication > Sign-in method**, enable **Email/Password** and **Google**.
2. In **Firestore Database > Rules**, publish:
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /ash_circuit_saves/{userId} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```

## 5. Rewarded ads with AdMob (optional)

The shipped build loads no ads and requests no internet permission. If you want one optional
rewarded video after a run (max 3 per day, it grants a draft reroll token):

1. Create an AdMob account, an Android app, and one **Rewarded** ad unit.
2. Install the Poing Godot AdMob plugin (Android) into `addons/admob/` and enable it in
   Project Settings > Plugins. The code calls its `MobileAds`, `RewardedAdLoader` and
   `RewardedAd` classes.
3. In `scripts/monetization_config.gd` set `ADMOB_APP_ID_LIVE` and `ADMOB_REWARDED_LIVE` to your
   IDs and set `ADS_LIVE := true`. Until then Google's test IDs are kept in the file and unused.
4. In the Android preset turn on *Permissions > Internet* (and Access Network State).
5. In Play Console declare "Contains ads", update Data safety (advertising ID, app
   interactions), set up the consent message (UMP) in AdMob for EEA/UK users, add `app-ads.txt`
   to your developer website, and update the privacy policy.

`remove_ads` and `supporter_pack` hide the offer.

## 6. Privacy policy

Play requires a public privacy policy URL for every app with in-app purchases.
`docs/privacy-host/index.html` is a ready template. Replace `YOUR_STUDIO_NAME`, `YOUR_EMAIL`
and `EFFECTIVE_DATE`, host it anywhere public (GitHub Pages, your site), and paste the URL into
Play Console (App content > Privacy policy) and the store listing. If you turn ads on, add the
AdMob section to it.

As shipped the game stores its save on the device only, has no account, analytics or ad SDK, and
collects no personal data. `docs/PLAY_LISTING.md` has the matching Data safety and content rating
answers.

## 7. Store listing

- Text: `docs/PLAY_LISTING.md`
- Graphics: `docs/store_assets/` (icon 512x512, feature graphic 1024x500, six phone screenshots 1080x1920)
- Contact email, website and developer name: fill in your own (`YOUR_EMAIL`, `YOUR_WEBSITE`).
- Category: Game > Action. Target audience: 13+ is a safe choice for a fantasy action game with
  purchases.

## Credits

All art and both fonts are Kenney packs released under CC0 1.0; the music and sound effects are
the project's own. Credits are shown in the game under Settings and listed in
`docs/ART_CREDITS.md`, with the original license files in `docs/licenses/`. Keep them in
the game and in the project.
