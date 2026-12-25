# Ocean Look Comparison Matrix — 2026-12-25

Captured in Roblox Studio Local Play (runtime `Client`, single client, quality tier `high`, logical viewport `1274x406`, physical capture `1911x609`) using the in-game Studio-only **Ocean Look Lab** (`OceanLookComparisonController`) and real mouse clicks. The weather stages were switched through the lab's existing `SetStormStage` path; the three looks were switched through `StormOceanRenderer:setLook` via the lab buttons.

## Matched captures (3 looks × 4 stages)

Each PNG was captured with the same explicit world camera (`camera_position = -181.3, 20.7, 8.0`, `look_at = -215.5, 5.7, 44.4`), the same storm preset path, and the same quality tier. Each `CAPTURE COMPARISON` record in `comparison_records.json` confirms the active `LookId`, `Stage`, resolved sea state, template applied, map IDs, camera CFrame, viewport and server time.

| Stage (sea state) | NorthAtlanticV6 | AbyssalGlass | WindCombedSteel |
|---|---|---|---|
| Lull (Rough) | `Lull_NorthAtlanticV6.png` | `Lull_AbyssalGlass.png` | `Lull_WindCombedSteel.png` |
| FullStorm (Huge) | `FullStorm_NorthAtlanticV6.png` | `FullStorm_AbyssalGlass.png` | `FullStorm_WindCombedSteel.png` |
| Squall (VeryHuge) | `Squall_NorthAtlanticV6.png` | `Squall_AbyssalGlass.png` | `Squall_WindCombedSteel.png` |
| EyeRelief (VeryRough) | `EyeRelief_NorthAtlanticV6.png` | `EyeRelief_AbyssalGlass.png` | `EyeRelief_WindCombedSteel.png` |

Contact sheet: `contact_sheet.png` (labels row = stage, column = look; left HUD/lab panel cropped in the sheet only).

Visible result: V6 remains the cold navy/slate baseline; Abyssal Glass reads smoother and glossier with broader soft highlights and restrained foam; Wind-Combed Steel reads rougher with dense wind-aligned ripple ridges and more broken foam/streaks. Stage transitions remain readable in all three looks. Default remains `NorthAtlanticV6`.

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
