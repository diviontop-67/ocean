# Title-screen wave ambience variants

Three original, seamless stereo 44.1 kHz / 16-bit WAV loops for the TEMPEST TIDE title-screen bed. They replace the old `menu_amb_wind_surf` "low surf + low drone" bed as the default, so the player can pick a splashier, more comfortable wave sound from Settings (`WaveSound`).

- Origin: 100% original offline procedural synthesis in `tools/gen_menu_wave_variants.py` (numpy + stdlib `wave` only). No external samples, no copyrighted material.
- Design: **no low drone, rumble or hum** — every loop is high-passed at 150 Hz (3rd order); measured energy below 110 Hz is 0.0% of total. Content is a soft rolling surf body (band-limited pink noise, ~155 Hz–2.4 kHz) shaped by gentle swells, a delayed foam-hiss wash (~1.7–7.4 kHz, rolled off above 8.6 kHz and again above 11 kHz), band-passed splash-break bursts, short lapping/plashing ticks and soft resonant bubble chirps (≥ 420 Hz).
- Seamless loop: raw material is synthesized `N + 1.8..2.2 s` long, then an equal-power (sin/cos) crossfade blends the tail into the head. A loop rotation is chosen so the wrap step (`seamRatio = seamJump / innerStepRms`) and edge RMS (`edgeRmsRatio`) sit at ~1.0.
- Loudness: RMS 0.102–0.110 (≈ −19.2 to −19.8 dBFS), peak ≤ 0.860 (≤ −1.3 dBFS). Gentle soft-knee limiting only touches the rare highest transient peaks.

| Variant | File | Duration | Peak | RMS | Seam ratio | Local seam ratio | Edge RMS ratio | Max step | Centroid | Asset ID |
|---|---|---|---|---|---|---|---|---|---|---|
| Splash A | `wave_splash_a.wav` | 26.0 s | 0.857 | 0.102 | 1.000 | 0.123 | 1.000 | 0.493 | 1721 Hz | 117686961454265 |
| Splash B | `wave_splash_b.wav` | 30.0 s | 0.859 | 0.110 | 1.000 | 0.384 | 1.000 | 0.717 | 1940 Hz | 127432314350270 |
| Splash C | `wave_splash_c.wav` | 26.0 s | 0.849 | 0.104 | 1.000 | 0.162 | 1.000 | 0.595 | 2423 Hz | 129766773925715 |

Feel:
- **Splash A** — calm lapping with gentle foamy splashes; softest and roundest, 8 slow swells with a light break on alternating swells.
- **Splash B** — medium rolling harbor breakers with bright fizz; 6 bigger swells, stronger foam hiss and fuller splash breaks.
- **Splash C** — lively choppy water with frequent small splashes; 15 short washes, chop modulation, many small plashing ticks and bubbles.

Roblox assets (uploaded via Open Cloud, `assetType: "Audio"`, creator userId `2891065471`):

| Asset key | Display name | Asset ID | State | Moderation at upload |
|---|---|---|---|---|
| `menu_amb_wave_splash_a` | `TempestTide_WaveSplashA` | `rbxassetid://117686961454265` | Active | Reviewing |
| `menu_amb_wave_splash_b` | `TempestTide_WaveSplashB` | `rbxassetid://127432314350270` | Active | Reviewing |
| `menu_amb_wave_splash_c` | `TempestTide_WaveSplashC` | `rbxassetid://129766773925715` | Active | Reviewing |

Full upload records and metrics are in `_asset_ids_menu_audio_wave.json` (repo root) and `wave_variants_manifest.json` (this folder).

Integration contract:
- `MenuAudio.WAVE_VARIANTS` / `MenuAudio.WAVE_DEFAULT = "Splash A"`.
- Settings key `WaveSound` with values `"Splash A"`, `"Splash B"`, `"Splash C"`.
- `MenuExperience` / `MenuUI` call `audio:setWaveVariant(settings.WaveSound)`; the live bed asset is swapped in place (playing state, fade level and volume preserved).
- `MenuAudio` default bed gain is `0.82` (harbor layer stays `0.38`). If the selected splash asset ID is missing, the bed falls back to `menu_amb_wind_surf` (`rbxassetid://93393539976415`).

Regenerate / verify:

```bash
python tools/gen_menu_wave_variants.py            # regenerate all 3 loops + manifest
python tools/gen_menu_wave_variants.py --validate # metrics + seam/loudness/spectral checks
```
