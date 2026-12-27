# Cosmetic creature presentation update budget

This change is **client presentation only**. It never changes server encounter visibility, spawn/capture eligibility, fish movement authority, skills, guard, timers, sonar, rewards, public pod state, or durable receipts. It never destroys, unparents, hides, or changes collisions because of camera direction. Existing ambient-school distance exclusion and real stream-out/removal cleanup still apply.

## Shared frustum contract

`OverhaulWorldShared.VisualFrustum.Capture(camera, vrEnabled)` returns a frozen local descriptor only for a known non-VR perspective camera with vertical FOV, unit `ViewStretch`, valid viewport, valid CFrame and valid vertical/diagonal FOV. Unknown camera properties, malformed input, VR, orthographic, non-vertical FOV or unsupported projection fail open (remain awake). `DefinitelyOutside(view, center, radius[, nearDistance])` is for a static measured sphere. `CanSleep(view, center, radius, previousCenter, previousRadius[, nearDistance])` requires both measured spheres outside the **same** separating plane and guards the complete intervening segment near the camera. Missing previous bound fails open. Near surface protection defaults to 18 studs (minimum 12). Tangencies remain awake.

Roblox `ViewportSize` is the device safe area, not necessarily the fullscreen render area. `FieldOfView` and `DiagonalFieldOfView` describe the fullscreen, so horizontal tangent is derived using both and conservatively widened by the safe-area aspect if that is larger. Add five degrees to each half-angle and 1.25 studs + ten percent to each sphere. If a padded half-angle reaches 90 degrees, disable that axis's side planes instead of narrowing the actual view. No additional world raycasts. Native camera/VR references: [Camera](https://create.roblox.com/docs/reference/engine/classes/Camera), [VRService](https://create.roblox.com/docs/reference/engine/classes/VRService), [camera customization](https://create.roblox.com/docs/workspace/camera).

## Fish-specific behavior

- Ambient schools: fixed-step center continues unchanged (8 Hz). The group sphere encloses each actual scaled rigid model's box and the deterministic static offset + bounded sway. Sleep skips only per-fish cosmetic pivots. First creation, reparent through existing distance policy, and view reentry commit the current absolute-time pose.
- Aquarium exhibits: sphere encloses the actual tank box, complete analytic orbit, pivot-to-box offset and measured deformed rig envelope. Treatment edges and tank identity/removal still update. Unknown geometry and Miremaw exhibit stay awake. No changing specimen counts or tank/cargo semantics.
- Field creatures: only uneventful ordinary `CRUISE` visuals can sleep. Actual selected/targeted fish, claims, transfers, bosses, all attack/hold/recovery/stun states, reactions, flees, and event cues stay awake. Rig bound uses actual imported mesh box, rest bone positions and complete parent-chain reach for rotations appended to measured base translations; unsupported topology or bounds fail open. The real encounter snapshot, accepted VFX description/pool, audio path, authoritative timings, and player input/LOS are never camera-filtered.
- Remote cargo pods: exact marker identity validated every frame even when asleep; local cargo and Miremaw stay awake. Missing/replaced attachment still destroys its stale visual. No logical pod occupancy or durable data changes.
- Capture client binds once at `Enum.RenderPriority.Camera.Value + 2` under a unique owned name and explicitly unbinds on destroy, after the existing submarine camera's `Camera + 1` commit. Ambient and exhibit presentations remain Heartbeat-driven: wake on their next update, not a claim of native zero-render-frame latency. All wake pose and bone samples use actual server time; no animation reset/frozen-time replay.

## Reproducible offline tests

`lune run tests/test_v12_visual_frustum.luau` executes 315,107 independent analytic assertions across 8 aspect ratios, 6 FOVs, safe-area variations, rotated and translated poses, giant sphere/edge intersections, missing/VR/unsupported camera data, old-new crossing and an extreme near-hemisphere. 19,373 accepted outside and 6,547 awake random sphere cases, 17,267 swept sleeps sampled across 17 independent intermediate poses; no true frustum intersections found.

`lune run tests/test_v12_creature_visual_performance.luau` executes actual source and native-shaped Lune fixtures (native Instances where supported, injected engine-only model bounds/pivot/scale). 3,406 assertions cover measured bone chains, actual constructor bind/unbind, exact accepted attack cues, selection/claim/target/boss protection, pod stream-out, tank removal, unchanged ambient center positions/ticks, and absolute current pose on reentry. Two-second, 120-frame **deliberately all-behind-camera fixture**, valid supported camera vs same-code fail-open:

| Cosmetic operation | Fail-open | Eligible sleep |
|---|---:|---:|
| 36 capped field creature pivots | 4,320 | 36 |
| 28 capped synthetic remote cargo pivots (exact artist slot markers) | 3,360 | 0 |
| Motion.Apply calls (field + cargo) | 7,680 | 36 |
| Actual Bone.Transform assignments (synthetic 48-bone rigs) | 152,064 | 1,728 |
| Desktop ambient fish pivots (2 actual schools, 12 fish) | 492 | 12 |
| Mobile ambient fish pivots (1 actual school, 4 fish) | 100 | 4 |
| Aquarium exhibit pivots / motion calls (3 fish) | 183 / 183 | 3 / 3 |

These are operation counts for an isolated intentionally favorable test, not Roblox Studio FPS, native GPU, published asset/skin, or a promise of gameplay-wide savings. First pose is retained; real selected/near/threatening creatures intentionally reduce the sleep ratio. Existing test suites for winning transfer/focus, ecology, retained schools, capture devices, exhibit fit and native world are still applicable.

## Native Studio verification after actual imports

1. On the real desktop/landscape phone camera, verify actual `Camera.FieldOfViewMode`, `FieldOfView`, `DiagonalFieldOfView`, `ProjectionType`, `ViewStretch`, `ViewportSize`, and `VRService.VREnabled` make `VisualFrustum.Capture` non-nil. Orthographic/projection properties have engine rollout considerations: if any required property is unavailable, **no frustum sleep activates** and visuals remain correct. Do not advertise native performance gain from an unsupported camera.
2. Use MicroProfiler with actual approved rigs and identical camera tracks, scene density, device and quality settings, after warmup. Compare steady-state vs turn/reentry frame times and animation/model transform work, not just draw count. Test all six owners' captures/rewards unchanged.
3. Rapid yaw and zoom, portrait/landscape/notched mobile, near giant silhouette straddling edge, live attack/retrieve, deliberate selection, dock/crash/session change, remote pod marker stream-out, tank treatment/place/store, and VR/unsupported camera fallback. No missing threat, hidden selection, false sonar, stale capture cue or lost cargo. Ambient/exhibit wake on next update without animation restart.
