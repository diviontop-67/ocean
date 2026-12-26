# Storm Audio Manifest

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Generated: 2026-12-22 (sources downloaded 2026-12-21) by `tools/storm_audio_prepare.py`. Machine-readable registry: `_asset_ids_audio.json`; licences: `docs/STORM_AUDIO_LEDGER.md`.

## Registry schema (`_asset_ids_audio.json`)

`key -> { assetId, path, duration, channels, loop, category, gain }`

- `assetId`: Roblox audio asset ID as a **string** (or `null` if upload did not complete).
- `path`: project-relative path of the edited final WAV (`assets/audio/final/<key>.wav`).
- `duration`: seconds; `channels`: 1 (mono positional events) or 2 (stereo beds); `loop`: `true` for seamless beds.
- `category`: `wind` | `rain` | `ocean` | `ambience` | `impact` | `foley` | `thunder`.
- `gain`: **linear playback volume multiplier** (0.0-1.0) calibrated so the recommended stack sums with headroom; multiply by your mixer's master/bus gain (e.g. `sound.Volume = baseBus * key.gain`).

## Semantic keys

| key | assetId | loop | ch | dur (s) | category | gain | peak dBFS | RMS dBFS | description |
|---|---|---|---|---|---|---|---|---|---|
| `wind_low` | `127466661994811` | true | 2 | 52.0 | `wind` | 0.85 | -6.78 | -24.5 | Low storm wind body: natural gale with pressure swells plus a sub-low wind layer (CC0 Strong Wind 01 + low-frequency wind); 52 s seamless stereo loop. |
| `wind_high` | `107522628617087` | true | 2 | 30.0 | `wind` | 0.75 | -7.51 | -25.5 | High wind detail: whistling, buffeting gale layer from CC0 Strong Wind 02; 30 s seamless stereo loop. |
| `storm_rumble` | `89016035840223` | true | 2 | 40.0 | `ambience` | 0.9 | -10.98 | -24.0 | Low distant storm rumble: sub-heavy pressure bed from Mixkit 'Deep cinematic wind hum'; 40 s seamless stereo loop. |
| `rain_far` | `125597653339706` | true | 2 | 32.0 | `rain` | 0.85 | -12.54 | -28.0 | Distant heavy rain wash: constant broad rain curtain from a different segment of 'Heavy rain over metal roof', rolled off for distance; 32 s seamless stereo loop. |
| `rain_near` | `71953586252213` | true | 2 | 36.0 | `rain` | 0.7 | -7.66 | -22.5 | Near heavy rain: dense full-band downpour (Mixkit 'Heavy rain over metal roof'); 36 s seamless stereo loop. |
| `ocean_bed` | `87914915014687` | true | 2 | 56.0 | `ocean` | 0.7 | -5.86 | -22.0 | Rough sea surf bed: rolling storm swells and constant whitewater (Mixkit 'Stormy sea waves loop'); 56 s seamless stereo loop. |
| `interior_rain` | `139701914699375` | true | 2 | 34.0 | `rain` | 0.6 | -9.86 | -27.0 | Optional interior rain: heavy rain on car glass heard from inside, muffled (Mixkit 'Heavy rain on car glass interior'); 34 s seamless stereo loop. |
| `wind_gust` | `79258553556158` | false | 1 | 6.5 | `wind` | 0.8 | -4.0 | -18.53 | Single rising storm-gust swell cut from a hurricane wind recording (CC0, 6.5 s). |
| `wind_spray_1` | `139276455371095` | false | 1 | 3.2 | `wind` | 0.7 | -4.0 | -18.66 | Short high-wind gust / spray whip cut from CC0 Strong Wind 02, high-passed (3.2 s). |
| `wind_spray_2` | `98062807975149` | false | 1 | 3.6 | `wind` | 0.7 | -4.0 | -18.65 | Second high-wind gust / spray accent from CC0 Strong Wind 02 (3.6 s). |
| `wake_slosh_1` | `124550191786316` | false | 1 | 1.2 | `ocean` | 0.75 | -4.0 | -28.66 | Short hull wake slosh / water slap against hull (Mixkit 'Sea water splash', 1.2 s). |
| `wake_slosh_2` | `132237471875621` | false | 1 | 1.7 | `ocean` | 0.75 | -4.0 | -23.94 | Heavier bow-wave plunge / slosh (Mixkit 'Jump into the water', 1.7 s). |
| `deck_rain_1` | `109721693061693` | false | 1 | 1.7 | `rain` | 0.65 | -4.0 | -18.15 | Short heavy rain burst on a metal deck/roof surface (1.7 s, cut from 'Heavy rain over metal roof'). |
| `deck_rain_2` | `70831411929414` | false | 1 | 3.6 | `rain` | 0.6 | -4.0 | -25.58 | 3.6 s heavy rain-drops wash burst for deck/close emitter (Mixkit 'Heavy rain drops'; faded, not for hard looping). |
| `wave_impact_1` | `106679641127094` | false | 1 | 7.0 | `ocean` | 0.95 | -2.5 | -22.94 | Large wave crash on a rocky shore: crest, break and whitewater wash from Mixkit 'Sea waves on a rocky shore' (7.0 s). |
| `wave_impact_2` | `125013212639986` | false | 1 | 7.5 | `ocean` | 0.95 | -3.0 | -20.18 | Heavy breaking wave / churning whitewater crash from Mixkit 'Sea waves ambience' (7.5 s). |
| `wave_impact_3` | `85029127238101` | false | 1 | 7.5 | `ocean` | 0.9 | -3.0 | -20.59 | Rough-sea breaker with foamy run-off from Mixkit 'Rough sea waves loop' (7.5 s). |
| `rock_impact_1` | `113866931102242` | false | 1 | 2.8 | `impact` | 0.85 | -1.5 | -25.2 | Rock impact: heavy knock/thud + stone debris cascade and falling stones, soft-clipped (+12 dB drive) for density (2.8 s composite). |
| `rock_impact_2` | `74592023621030` | false | 1 | 2.9 | `impact` | 0.95 | -3.0 | -22.4 | Heavy rock/water impact: stone debris into a large water slam with low thud (2.9 s composite). |
| `hull_creak_1` | `92978440202351` | false | 1 | 7.5 | `foley` | 0.8 | -3.0 | -19.71 | Long low ship hull creak / timber groan (Mixkit 'Ship hull creak', 7.5 s). |
| `hull_creak_2` | `132568377484653` | false | 1 | 2.1 | `foley` | 0.8 | -3.0 | -16.94 | Short sharp ship timber creak (Freesound CC0 'shipcreaks1', 2.1 s). |
| `rigging_1` | `105123656207763` | false | 1 | 3.6 | `foley` | 0.8 | -3.0 | -25.42 | Mooring rope strain / fibres creaking against a cleat (3.6 s). |
| `rigging_2` | `74108230777455` | false | 1 | 4.1 | `foley` | 0.8 | -3.0 | -22.19 | Heavy mooring hawser creak/groan under strain (4.1 s). |
| `thunder_close_1` | `103516960482192` | false | 1 | 6.5 | `thunder` | 1.0 | -1.0 | -22.67 | Close thunder crack + boom (Mixkit 'Strong close thunder explosion'), leading silence trimmed (peak -1 dBFS, no compression). |
| `thunder_close_2` | `135934763853991` | false | 1 | 6.23 | `thunder` | 1.0 | -1.0 | -18.24 | Close fast thunder impact/crack with short boom (Mixkit 'Fast thunder impact'), leading silence trimmed (peak -1 dBFS). |
| `thunder_mid_1` | `91379128775848` | false | 1 | 8.0 | `thunder` | 0.95 | -2.0 | -23.25 | Mid-distance single thunder strike with roll (Mixkit 'Mid strength single thunder'), leading silence trimmed (peak -2 dBFS). |
| `thunder_mid_2` | `100894652962105` | false | 1 | 10.5 | `thunder` | 0.95 | -2.0 | -17.96 | Medium-distance deep thunder rumble/boom (Mixkit 'Thunder deep rumble'), trimmed to 10.5 s (peak -2 dBFS). |
| `thunder_far_1` | `129822760772205` | false | 1 | 7.0 | `thunder` | 0.9 | -3.0 | -19.89 | Distant thunder explosion / deep roll (Mixkit 'Distant thunder explosion'), low-passed for distance (peak -3 dBFS). |
| `thunder_far_2` | `110461749787332` | false | 1 | 7.5 | `thunder` | 0.9 | -3.0 | -23.22 | Distant thunder-storm explosion with a second roll (Mixkit 'Distant thunder storm explosion'), distance-filtered (peak -3 dBFS). |
| `thunder_far_3` | `129960995906866` | false | 1 | 16.0 | `thunder` | 0.9 | -3.0 | -20.26 | Long rolling distant thunder rumble (Mixkit 'Big thunder rumble'), low-passed, up to 16 s (peak -3 dBFS). |

## Intended layering

**Continuous bed stack (all `Looped = true`, stereo, non-positional):**
1. `storm_rumble` — sub/low pressure bed.
2. `wind_low` + `wind_high` — storm wind body plus high whistling detail.
3. `ocean_bed` — rolling rough-sea surf.
4. `rain_far` + `rain_near` (swap `rain_near` -> `interior_rain` below deck) — rain layers.

**One-shot / accent layer (all mono for positional 3D emitters; thunder may be played 2D/global):**
- Waves: `wave_impact_1..3` on hull/rock/sea-surface emitters, staggered 4-12 s apart.
- Impacts: `rock_impact_1..2` on rocks/debris, optionally layered under `wave_impact_1`.
- Foley: `hull_creak_1..2`, `rigging_1..2`, `wake_slosh_1..2`, `deck_rain_1..2`, `wind_gust`, `wind_spray_1..2`.
- Thunder: choose `thunder_close_*` / `thunder_mid_*` / `thunder_far_*` by strike distance; **all leading silence is trimmed, so schedule the strike, then delay playback in code** (`delay_s = distance_m / 343`, roughly 0-1 s close, 1-4 s mid, 3-12 s far). Do not time-stretch thunder; pitch variance of +/-3% is safe.

## Volume / gain recommendations

| key | recommended linear gain | usage note |
|---|---|---|
| `wind_low` | 0.85 | Always-on base wind body. 0.75-0.9 (approx -22 dBFS bus). |
| `wind_high` | 0.75 | On top of wind_low for exposed decks/masts; modulate by altitude/exposure 0.4-0.75. |
| `storm_rumble` | 0.9 | Constant sub/low pressure bed under everything; 0.5-0.9, keep sub energy restrained on phones. |
| `rain_far` | 0.85 | Distance-veiled rain curtain; 0.4-0.8 depending on camera/player exposure. |
| `rain_near` | 0.7 | Close heavy rain on player; 0.5-0.7 outdoors, 0 indoors. |
| `ocean_bed` | 0.7 | Primary sea surface layer; 0.6-0.75, crossfade with interior mixes. |
| `interior_rain` | 0.6 | Optional muffled rain under deck/cabin; 0.5-0.7 interior only. |
| `wind_gust` | 0.8 | Random gust accents over wind_low/wind_high every 6-20 s: 0.6-0.8 (6.5 s natural gust swell). |
| `wind_spray_1` | 0.7 | Short gust/spray accent near breaking crests: 0.5-0.7 (3.2 s). |
| `wind_spray_2` | 0.7 | Short gust/spray accent near breaking crests: 0.5-0.7 (3.6 s). |
| `wake_slosh_1` | 0.75 | Bow/wake slosh near hull waterline: 0.6-0.8. |
| `wake_slosh_2` | 0.75 | Heavier water plunge/slosh: 0.6-0.8. |
| `deck_rain_1` | 0.65 | Short hard-surface rain burst for deck emitters: 0.55-0.7. |
| `deck_rain_2` | 0.6 | Heavier 3.6 s rain burst on deck/metal: 0.55-0.7 (retrigger, don't hard-loop). |
| `wave_impact_1` | 0.95 | Large wave slam on hull/rocks: 0.9-1.0 at 12-40 studs; add slight pitch variation 0.94-1.04. |
| `wave_impact_2` | 0.95 | Whitewater crash follow-up / different breaker: 0.85-0.95. |
| `wave_impact_3` | 0.9 | Rocky-shore breaker: 0.9-1.0 on cliffs/rocks. |
| `rock_impact_1` | 0.85 | Rock debris/stonefall impact: 0.7-0.85, short roll-off (25-60 studs). |
| `rock_impact_2` | 0.95 | Heavy rock/water slam: 0.9-1.0, short roll-off; layer under wave_impact_1 for big hits. |
| `hull_creak_1` | 0.8 | Hull timber stress: 0.65-0.85, played from hull points every 8-25 s. |
| `hull_creak_2` | 0.8 | Hull timber stress variant: 0.65-0.85. |
| `rigging_1` | 0.8 | Rope strain: 0.6-0.8 from mast/rigging points; randomize pitch 0.95-1.06. |
| `rigging_2` | 0.8 | Hawser creak variant: 0.6-0.8. |
| `thunder_close_1` | 1.0 | Close strike: play at 1.0, no delay; pair with brief screen flash; randomize pitch 0.97-1.03. |
| `thunder_close_2` | 1.0 | Close strike variant: 1.0, no delay; use for nearer/large bolts (9 s boom). |
| `thunder_mid_1` | 0.95 | Mid strike: 0.9-0.95, delay = distance/343 m (e.g. 1-3 s), LP by distance optional. |
| `thunder_mid_2` | 0.95 | Mid strike variant: 0.9-0.95, delay 1-4 s. |
| `thunder_far_1` | 0.9 | Distant strike: 0.8-0.9, delay 3-9 s; already low-passed. |
| `thunder_far_2` | 0.9 | Distant roll: 0.8-0.9, delay 4-10 s; natural 0.7 s rise is the approach rumble. |
| `thunder_far_3` | 0.9 | Far long rolling rumble: 0.8-0.9, delay 5-12 s (up to 16 s). |

- `gain` is already encoded per key in `_asset_ids_audio.json`; the values assume the asset files' normalised levels (beds -22 to -29 dBFS RMS, one-shots peak -1 to -4 dBFS).
- Start with master bus ~0.75 and the table gains; duck `wind_high` slightly during close thunder if needed. Thunder close files peak at -1 dBFS by design (dynamics preserved, no compression).
- Roblox usage: create `Sound` instances, set `SoundId = "rbxassetid://<assetId>"`, `Looped = true` for beds, `RollOffMode = Enum.RollOffMode.InverseTapered`, `RollOffMaxDistance` 60-180 studs for positional one-shots, 150-350 for wave impacts; set each `Sound.Volume = busGain * key.gain`.
- For gapless beds, start all looped bed sounds at the same time (or stagger arbitrarily - loops are seamless with equal-power crossfades) and never set `PlaybackSpeed` on beds.

## Upload / format policy

- All finals: 44.1 kHz 16-bit PCM WAV, mono events / stereo beds, <= 20 MB and < 7 min per file.
- Uploaded with Studio MCP `mcp__roblox_studio_open_cloud_invoke` -> `POST /assets/v1/assets` (`assetType: Audio`, creator userId `2891065471`, field `fileContent`), polling `GET /assets/v1/operations/{id}`; asset IDs are written with `--register`.
- Edited by `tools/storm_audio_prepare.py` (download, sha256 verify, EQ, equal-power loop crossfade, silence trim, normalise, export).

## Unverified / notes

- All keys have Roblox asset IDs recorded in `_asset_ids_audio.json`.
- Uploaded audio was not auditioned inside Roblox Studio by this worker (no Studio edits); in-engine loudness/3D balance should be spot-checked in a playtest, especially thunder levels.
- Freesound sources are HQ preview MP3s (transcoded by Freesound from the originals), used for `wind_low`, `wind_high`, `wind_gust`, `wind_spray_1/2`, `hull_creak_2`, `rigging_1/2`; Mixkit masters are 44.1 kHz PCM WAV.
- Mixkit titles and durations were verified against the category listing cards (each used ID's listed title and duration match the downloaded WAV); the licence was verified via the Mixkit licence page/modal rather than per-item badges.
- Six earlier candidates were rejected by Roblox audio moderation (Mixkit 'Thunderstorm and rain loop', 'Rain long loop', 'Light rain looping', 'Rain loop', 'Sea coast breaking waves', 'Sea waves loop') and were replaced with other licensed recordings; the IDs in `_asset_ids_audio.json` are the approved replacements. Rejected/obsolete uploads are not referenced anywhere.
