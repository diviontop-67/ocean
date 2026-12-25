# Ocean Look Comparison Matrix — 2026-12-25

Captured in Roblox Studio Local Play (runtime `Client`, single client, quality tier `high`, logical viewport `1274x406`, physical capture `1911x609`) using the in-game Studio-only **Ocean Look Lab** (`OceanLookComparisonController`) and real mouse clicks. The weather stages were switched through the lab's existing `SetStormStage` path; the three looks were switched through `StormOceanRenderer:setLook` via the lab buttons.

## Matched conditions

- **Fixed ship pose:** `ShipRoot` was temporarily anchored at open-ocean pose `(-300, 4, -120)` facing `-Z` (`anchored=true`, `SailFurled=true`, `AnchorState=Raised`, zero linear/angular velocity) for the whole capture session. `camera_pose_log.json` confirms the ship stayed at `-300.000, 4.000, -120.000` for all 12 captures.
- **Camera:** the standard helm chase camera followed the fixed ship. Camera CFrame was logged before every capture; all 12 captures stayed within `0.134` studs position and `0.00076` look-vector delta of the first capture (`-300.000, 25.902, -54.198` / look `0.000, -0.242, -0.970`). No `screen_capture` camera override was relied on.
- **Capture records:** each `CAPTURE COMPARISON` click wrote `OceanComparisonRecord` confirming active `LookId`, `Stage`, resolved sea state, template applied, map IDs, camera CFrame, viewport and server time; all 12 records matched their intended look/stage (`ALL_MATCHED true`) and Reset returned to `NorthAtlanticV6` / `FullStorm`.
- **Capture timing:** FullStorm was captured in a fresh session before any auto EyeRelief/Squall event; stage transitions settled for 5.5 s before capture and look blends settled for 2.1 s.

## Matched captures (3 looks × 4 stages)

| Stage (sea state) | NorthAtlanticV6 | AbyssalGlass | WindCombedSteel |
|---|---|---|---|
| Lull (Rough) | `Lull_NorthAtlanticV6.png` | `Lull_AbyssalGlass.png` | `Lull_WindCombedSteel.png` |
| FullStorm (Huge) | `FullStorm_NorthAtlanticV6.png` | `FullStorm_AbyssalGlass.png` | `FullStorm_WindCombedSteel.png` |
| Squall (VeryHuge) | `Squall_NorthAtlanticV6.png` | `Squall_AbyssalGlass.png` | `Squall_WindCombedSteel.png` |
| EyeRelief (VeryRough) | `EyeRelief_NorthAtlanticV6.png` | `EyeRelief_AbyssalGlass.png` | `EyeRelief_WindCombedSteel.png` |

Contact sheet: `contact_sheet.png` (labels row = stage, column = look; left HUD/lab panel cropped in the sheet only).

Visible result with identical ship pose and camera: V6 remains the deep navy/slate baseline; Abyssal Glass reads smoother and glossier with broad soft silver-blue reflection and restrained foam; Wind-Combed Steel reads rougher with dense wind-aligned ripple ridges and more broken foam/streaks. Stage transitions remain readable in all three looks. Default remains `NorthAtlanticV6`.

## 50-switch leak check

Evidence: `switch_loop_evidence.json`. Two consecutive 50-switch loops were driven by real clicks on the lab look buttons (cycling V6 → Abyssal Glass → Wind-Combed Steel; 0 click failures), with a 2.5 s settle after the final switch and a V6 restore check.

- `OceanNear` MeshParts: **1 → 1 → 1** (before / after / restored)
- `SurfaceAppearance` children under `OceanNear`: **1 → 1 → 1**
- `ReplicatedStorage.TT_OceanLooks` templates: **3 → 3 → 3**
- `Workspace` children / descendants, second loop: **27 / 2472 → 27 / 2472**; no added or removed Workspace children
- Ocean vertices: **841 → 841 → 841**; grid cells **28**
- Maps after first loop: V6 maps `103460126307086 / 118584742704503 / 99490818682928`; Abyssal maps `138364821820287 / 75122607752023 / 84200227392951`; restored V6 maps matched baseline
- Face/triangle count varied 1544–1556 with dynamic cave-mask/region state (vertices fixed at 841); not an instance or material leak.

The first loop's Workspace child count grew once (27 → 28) from a transient non-ocean scene object, while `OceanNear`, its SurfaceAppearance child and the look template folder stayed fixed; the second isolated loop showed zero Workspace child/descendant change. Pure profile/palette stability is additionally covered by `tests/test_ocean_look_switch_loop.luau` (516 checks).

## Navy revision (2026-12-25, post-matrix)

The original matrix above captures the pre-fix material binding, where the generated Abyssal Glass / Wind-Combed Steel `ColorMap` PNGs were opaque grey RGB and, under `SurfaceAppearance.AlphaMode.Overlay`, covered the vertex navy palette with silver-grey.

Fix applied after the matrix:

- `StormOceanLookProfiles`: both new looks now bind the approved V6 alpha-fleck overlay ColorMap (`rbxassetid://103460126307086`) and V6 roughness map (`rbxassetid://99490818682928`); each keeps its unique NormalMap (`75122607752023` / `108774385257248`), UV/scroll profile, foam scalars and wave shape.
- Palette transforms moved to visible navy without crushing luminance: Abyssal Glass `BandTint = rgb(30, 70, 122)`, multipliers `0.94/0.97/1.00/1.02`; Steel `BandTint = rgb(42, 84, 136)`, multipliers `0.96/0.99/1.02/1.04`; bands 1-3 blend toward navy (0.12-0.24), Band0 uses a light 0.03 navy lift so troughs do not quantize to black; Fresnel/Specular references are cool navy-blue.
- `ReplicatedStorage.TT_OceanLooks` templates and `tools/sync_storm_ocean.sh` updated to the same bindings; place saved (v302).
- Verification captures (anchored ship `-300, 4, -120`, FullStorm; plus Abyssal Lull) are in `navy_revision_2026-12-25/`. Sampled FullStorm ocean patch means: V6 `rgb(9.2,10.9,14.2)` lum `10.8`, Abyssal `rgb(9.4,10.4,20.6)` lum `10.9`, Wind `rgb(9.7,14.9,27.8)` lum `14.7`; B/R ratios `1.54 / 2.19 / 2.85`. Both new looks now read as visible navy close to V6 luminance, with distinct smooth vs wind-combed wave structure.


## Caustic look (2026-12-25, place v307)

Added a fourth ocean look, `Caustic`, without changing V6 / Abyssal Glass / Wind-Combed Steel. It reuses the title-menu water assets as a wave-following overlay on `OceanNear`:

- `WaterCausticsA` `rbxassetid://121388592486030` (primary caustic lines, `rgb(205,222,232)`, transparency 0.24)
- `WaterCausticsB` `rbxassetid://100144539724164` (secondary network, `rgb(214,255,248)`, transparency 0.42)
- 44-stud texture tiling, slow caustic scroll `(0.045,-0.028)` / `(-0.024,0.032)`, V6 overlay/roughness base maps, storm-teal palette tint, caustic wake/foam styling.
- Studio `TT_OceanLooks.Caustic` template created; Ocean Look Lab has a fourth **Caustic** button (dynamic layout).
- Verified in Studio via real click: `OceanLookActive=Caustic`, `OceanLookTemplateApplied=Caustic`, template maps V6 Color/Normal/Roughness; caustic line network rendered across the ocean in FullStorm. Capture: `Caustic_FullStorm_2026-12-25.png`.
