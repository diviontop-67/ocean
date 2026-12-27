# V1.2 camera-aware client performance — source-level validation

This phase applies the user's reel-inspired idea to actual unnecessary CPU presentation work. Roblox already performs GPU frustum/occlusion culling and identical-mesh instancing. We do not remove gameplay or manually hide authoritative fish because they are off-camera. The audit parent was published as `ab96d0dbf96425d2839b9e0bb95d57263605755c`. All 442 prior media assets, authoritative capture and progression rules, collision/geometry, and approved UI appearance remain protected.

## Measured matched-source scenarios

All numbers below are counts of actual production-module calls in Lune/native-shaped fixtures, not native GPU draw counts, hardware frame rates, or a claim of 400 FPS. Exact baseline and candidate used the same scenario; stress fixtures can exceed a typical play session.

| Scenario | Baseline | Optimized |
|---|---:|---:|
| Phone HUD, 5 seconds, 1,000 actual banked specimens, property writes | 19,939 | 5,588 |
| Same HUD, redundant Visible transitions | 4,064 | 0 |
| Same HUD, full descendant visits | 146,685 | 0 |
| Same HUD, collection rows copied/sorted | 127,000 | 0 |
| Same HUD, navigation samples | 254 | 127 |
| Stationary world LOD, 20 seconds, policy decisions | 12,121 | 0 |
| Independent six-owner camera route, policy calls | 59,432 | 18,768 |
| Same route, clone creations | 560 | 560 |
| Stationary detail, mobile redundant transparency writes | 20,584 | 0 |
| Stationary detail, desktop redundant transparency writes | 19,072 | 0 |
| Six mature plots, forecast-only public updates, attribute writes | 5,040 | 144 |
| Mobile visitor moving pose, rear view, joint writes/20s | 86,400 | 29,040 |
| Desktop visitor moving pose, rear view, joint writes/20s | 115,200 | 36,384 |
| Capped synthetic field fish behind camera, pivots/2s | 4,320 | 36 |
| Same synthetic all-behind remote cargo pod pivots | 3,360 | 0 |
| Same synthetic 48-bone stress, actual transform assignments | 152,064 | 1,728 |
| Decorative ambient desktop/mobile fish pivots/2s | 492 / 100 | 12 / 4 |
| Aquarium exhibit pivots/2s | 183 | 3 |

The synthetic field test measures known-valid conservative camera data. Unknown/unsupported camera properties, VR, near-view geometry, visible or selected/targeted fish, threats, claims/transfers and containment follow the always-awake safety path. Center simulation continues; wake samples the absolute phase rather than recreating or teleporting a model. The independent 120-frame capture sweep verifies that front-facing visual updates remain full-rate and exact identity, cue, marker, reentry and cleanup semantics remain intact.

The world LOD policy keeps distance/hysteresis/caps and structural visibility, not a camera-facing clone churn algorithm. World/visitor geometry and authority unchanged in the six-owner sweep (119,966 periodic assertions; 2,329,206 independent stress assertions), same actual chosen detail allocation and clone count, with native late-stream detection and bounded catch-up. Native-shaped engine signal tests also verify exact transparency restoration and actual event/reparent cleanup.

The existing 103 visible GUI states and actual callback paths were independently compared byte-for-byte as normalized visible widget trees, with five true 1,000-bank-specimen load scenarios and no visual redesign. Mobile touch/keyboard/gamepad, tutorial, map route, damage, challenge and recovery remain responsive. Actual client entry checks verify delayed replica/strict imported-template readiness, safe neutral input on carrier loss/rebind, exact owner focus and safe fallback; no private Studio streaming setting was modified.

## Native limits and testing

- Source counters are evidence only. Actual Roblox client device FPS, frame-time percentiles, input latency, GPU draw counts, memory, thermal behavior, network and real stream-in/stream-out require private Studio/client profiling on target PC and mobile devices. Never promise 400 FPS.
- Published client Camera projection metadata / supported modes must be checked; when necessary properties are unavailable or VR/projection unknown, frustum optimization deliberately fails open. No authoritative action ever depends on camera culling.
- Verify actual private Workspace streaming configuration, strict imports and focused-player model persistence and rejoin, never silently enable or change the old game. Existing renderer culling and physics authority remain native.
- HUD final visual redesign is a subsequent separate milestone; this phase preserves previously audited visual design and leaves all 442 assets unchanged.

### Water, optics and environmental VFX

Across 60 matched source-native operation scenarios, at simulated 15/30/60 Hz, no setter errors; exact two accepted Warning/Active cue calls and cleanup/texture rebind retained. At 60 Hz desktop calm underwater setter attempts fell 8,101→1,368/s, moving shelf 8,302→1,434/s, whirlpool 13,850→2,797/s; mobile calm 3,454→372/s and whirlpool 5,134→800/s. Maximum optics ray calls per frame fell 53→18 desktop and 24→9 mobile, using validated geometry-bound cache/corner retry budget. Visible crest, beam and event occupancy checks preserved; a bounded caustic tile budget intentionally delays new validated cards briefly after camera return or moving into new cells rather than floating stale/unverified tiles. During mobile warning transition max measured FogEnd delta was less than one normalized stud, with steady state difference below .08. All 60 case operation reductions ranged 51.96%–98.41%, and actual optics 2,444 / world409 / motion561 / audio366 checks passed. These are offline measured setter attempts and ray calls, not GPU draw counts or native FPS.

Targeted candidate evidence: pure frustum 315,107 checks, independent geometric adversarial18,513 plus stress58,717; real creature visual3,406; independent captured field/remote pod sweep1,232; actual six-owner world sweep119,966; art/visitor1,253; actual deployed client824 / adapter2,842 before exact integrated gate; all103 normalized visible GUI views identical and 799 actual callbacks plus five real measured budget scenarios. Native actual device baseline and performance proof remain outstanding.
