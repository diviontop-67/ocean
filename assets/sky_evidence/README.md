# Storm Sky Evidence — Before / After Fixed-Camera & Tier Screenshots

Capture host: Roblox Studio desktop (1911x609 viewport), place "Ocean in progress" (placeId 98704929584390).

## Before (pre-implementation baseline, 2026-12-22 ~04:12)
Saved from the delivered prior build: 28 sky cards (18 clouds / 10 curtains), 0 hero meshes,
`curl`-free cards, disabled ceiling/mammatus/scud, invalid Lighting env scales clamped to 1.00/1.00.
- `before/wall.png`    camera (0,24,55) → look (0,130,-600)
- `before/zenith.png`  camera (0,18,35) → look (0,650,-100)
- `before/side.png`    camera (55,22,0) → look (-500,70,0)
- `before/default.png` default gameplay camera (spawn trough)

## After (final build, 2026-12-22 05:45–06:30)
High tier (`StormQualityTier=high`, storm preset): 23 cards (13 clouds + 10 curtains),
19 sculpted 3D hero cloud MeshParts (100,500 tris), 341 active particles, V2 skybox/cards,
valid Lighting env diffuse 0.42 / specular 0.20, brightness 2.02, atmosphere haze 2.40.
- `after/high_wall.png`       camera (0,24,55) → look (0,130,-600)
- `after/high_zenith.png`     camera (0,18,35) → look (0,650,-100)
- `after/high_default.png`    default gameplay camera (storm swell guard active)
- `after/high_lightning.png`  fixed wall camera during in-cloud flash activity
- `after/high_flash_peak.png` fixed wall camera at flash peak revealing cloud texture/depth
- `after/high_rare_bolt.png`  fixed wall camera with visible cloud-to-sea hero bolt (forced test burst)

Low tier (`StormQualityTier=low`, storm preset): 14 cards (7 clouds + 7 curtains),
10 sculpted 3D hero cloud MeshParts (52,100 tris), 61 active particles.
- `after/low_wall.png`        camera (0,24,55) → look (0,130,-600), StormQualityTier=low (Level21 engine graphics)
- `after/low_default.png`     default gameplay camera, StormQualityTier=low

## True engine low-graphics-quality test (Performance Simulator)
Setting `StudioDeviceSimulatorService:SetSimulatorControlAsync("Performance","graphics-play-quality","2")`
(Engine QualityLevel.Level02) with StormQualityTier=high, storm preset, fixed wall camera:
- `after/graphics_low_wall.png` — storm ceiling, textured cumulonimbus wall, rain streaks,
  island rocks, lightning-lit cloud detail all remain readable at engine Level02.
- Client telemetry at Level02: **Fps=35**, UpdateMs=5.10, StormSkyMs=1.15, cards=23, hero=19.
- Same scene at engine Level21: Fps=18, UpdateMs=5.59–6.25, StormSkyMs=1.28–1.62.
- Graphics quality restored to Level21 after the test.

## MicroProfiler evidence
- `microprofiler_high.txt` — LibMP capture, high tier
- `microprofiler_low.txt`  — LibMP capture, low tier
