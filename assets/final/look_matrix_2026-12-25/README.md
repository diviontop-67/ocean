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
