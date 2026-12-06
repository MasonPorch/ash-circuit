# Monetization

Package: `com.masonporch.ashcircuit` (set in `export_presets.cfg`; the publisher may change it
before the first upload, never after).

All products are one-time (non-consumable) in-app products. There are no subscriptions, coin
packs, consumables, loot boxes or energy timers. The shop shows each product's name, a short
blurb, a preview of the look and only the price string Google Play returns (or Owned / Equipped /
Unavailable). The prices below are suggestions for Play Console; the game never shows or charges
them itself. A purchase is granted only after Play reports `PURCHASED` and the purchase signature
checks out against the app's licensing key.

Config file: `scripts/monetization_config.gd`

Licensing public key: `PLAY_LICENSE_PUBLIC_KEY_B64` in that file. It is empty. Until the key from
Play Console > Monetize > Monetization setup > Licensing is pasted in, every purchase is refused.
There is no debug button that grants a product.

Billing plugin: `addons/GodotGooglePlayBilling` (Godot Google Play Billing 3.3.0, MIT). Its export
plugin injects the billing AAR into Gradle builds only. The Android preset has Gradle on, which is
required for a store build (AAB).

## Products

| Product ID | Play type | Suggested price | What the player gets | What they do not get |
|---|---|---|---|---|
| `remove_ads` | Non-consumable | USD 2.99 | Ads off when ads are live. Ember cape. Ember armor. | Damage, health, odds, reach, i-frames |
| `look_night` | Non-consumable | USD 0.99 | Night cape, night armor, night dash trail | Any combat stat |
| `look_bone` | Non-consumable | USD 0.99 | Bone cape, bone armor | Any combat stat |
| `look_gold` | Non-consumable | USD 0.99 | Gold dash trail | Any combat stat |
| `look_bundle` | Non-consumable | USD 2.99 | Night, bone, and the gold trail | Remove ads, the supporter reroll, any combat stat |
| `supporter_pack` | Non-consumable | USD 4.99 | Every color above, ads off when live, and one extra draft reroll each run | A second convenience, damage, odds, reach, i-frames |

Buying the bundle does not include Remove Ads. Buying Remove Ads does not include the Supporter
reroll. The Supporter pack is the only item that changes a decision, and the change is one extra
shuffle of the same three-card draft, once per run.

Ash, the skill tree, the forge, weapons, heroes and the 21 earned looks are all free and earned by
play. None of them can be bought.

## Ads (optional)

`ADS_LIVE` is false, so the game never loads an ad and never grants an ad reward. Google's test
AdMob IDs are in the config and are not used while that flag is false.

- Google test app id: `ca-app-pub-3940256099942544~3347511713`
- Google test rewarded unit: `ca-app-pub-3940256099942544/5224354917`
- Live app id and live rewarded unit: empty strings (`ADMOB_APP_ID_LIVE`, `ADMOB_REWARDED_LIVE`).

To turn rewarded ads on: create an AdMob app and a rewarded ad unit, paste the live IDs, install
the Poing Godot AdMob plugin under `addons/admob` (the code calls `RewardedAdLoader`, `RewardedAd`
and `MobileAds`), set `ADS_LIVE` to true, turn on `permissions/internet` in the Android preset, and
update the Data safety form and the privacy policy.

Rules the code enforces:

- Rewarded video only. No banners, no interstitials, no rewarded interstitials.
- Offered only on the death or victory screen. Never on the combat HUD and never during a draft.
- Skippable. Play Again never requires it.
- Cap: 3 rewarded views a day, and at most 3 banked reroll tokens. One banked token can be spent
  per later run.
- If the ad does not load, or ads are off, nothing is granted.
- Remove Ads and Supporter hide the offer.

## Play Console checklist

1. Create the app with the package name from `export_presets.cfg`.
2. Upload a signed AAB to a testing track (Play only lets you create products after a build with
   the billing library is uploaded).
3. Create the six in-app products with the IDs above and set prices. Activate them.
4. Paste the licensing public key into `PLAY_LICENSE_PUBLIC_KEY_B64` and build again.
5. Add license testers and buy each product once on a test device.
