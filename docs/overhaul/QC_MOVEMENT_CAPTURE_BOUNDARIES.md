# V1.2 independent movement / bootstrap review

Scope: the actual isolated v1.2 source, after feature development. This is
a distinct code-quality review, not a claim of Studio play or published
multiplayer. Native world assembly, network delays, UI pointer/physics and
persistent backend are explicit deterministic fixtures.

## Review coverage (read in full)
- SubmarineBootstrap.server, SubmarineSessionService, SubmarineWorldAdapter:
  admission/ownership, native world solids and avatar custody, movement
  callbacks, existing owner/gear actions, death/normal dock/disconnect and
  persistent receipt boundary, heartbeat scheduling, teardown.
- SubmarineClient.client, SubmarineClientController, SubmarineInputProtocol:
  actual state/result receipt routes, mouse/touch/gamepad, per-owner command
  budget, sequence/epoch, focus release, phase/expedition transitions.
- SubmarineFlightMath, SubmarineCameraMath, SubmarineCameraController,
  SubmarineConfig, SubmarineInteractionContext and SubmarineAimPresentation:
  bounded independent six-axis/current/attitude motion, collision adapter,
  actual authored station authority, camera lease and external hull envelope,
  local visual-only aim geometry.
- Relevant cross-contract paths in Capture/Encounter, AquariumService,
  ProfileStore/AquariumRules, ResearchProgression and EnvironmentalEvent
  services, UI model and actual existing voyage validator. Cosmetic rig-only
  modeling/animation is independently reviewed by the assigned art/UI owners.

## Verified findings and targeted regressions
- **P1 duplicate identity after ordinary dock pending acknowledgement.**
  Actual cross-service reproduction: after durable capture write loses its
  response, periodic Checkpoint observes storage, normal nondeath return
  finalizes trip and banks specimen before pending capture callback. A
  finalized receipt is intentionally not accessible; previously the
  pending catch became a live RECOVERY creature despite its banked record.
  Now normal dock owner waits accepted pending retrieval, and defensive
  finalized-uncertain handling quarantines the old exact identity. Actual
  test_v12_capture_flight_endtoend: 93 assertions includes intentionally
  adversarial early dock finalize, banked row remains, no recapture.
- **P1 private boss registry exhaustion / inherited progress.** Independent
  reproduction showed 48 departed eligible owners plus ordinary 32 filled
  80/80 registry, and same UID rejoin inherited one plate.
  test_v12_private_boss_lifecycle: 321 passes, 100 owner cycles each restores
  ordinary32, new expedition fresh identity/progress, absent admission
  cleanup, exact accepted pending boss retained exclusively and retired on
  single outcome.
- **P2 local stale expedition and selection ray mismatch.** Verified old
  capture packet accepted after new actual vessel/dock, emitted stale
  request (server denied), old VFX/aim could linger. Previously selection
  ray excluded only avatar/creatures, invisible carrier could obscure
  visible fish. Now actual active exact vehicle owner/world/frame/expedition
  and physical root gate both state and intent; repeated 10-Hz current
  snapshot resynchronizes after cross-remote arrival; eager cleanup terminal
  and new trip, monotonic same-trip ack. Native ray filter includes same
  real world/Terrain, IgnoreWater, RespectCanCollide. Unchanged gamepad
  aim no longer consumes shared request budget. Exact owner/observer VFX
  mount vehicle and accepted cue ID forwarded; mismatch target-only.
  Whole-module fixture test_v12_capture_client_boundaries: 34.
- **P2 gamepad hold escape:** independent actual-controller reproduction
  showed L1/R1 selected gear and never supplied required alternating Roll
  during a Hold in Capture (same buttons rolled in Flight). Vehicle owner
  correcting actual Hold-specific button priority and UI owner matching
  cue; require both directions and restored normal gear selection in final gate.
- **P2 stale accepted owner DTO local side effects** reported to UI/vehicle
  owners; fixed central accepted-only profile/binding/route flow rather
  than using a rejected snapshot. Admission-loss during retained death or
  ordinary pending retrieval routed to the same exact settlement authority
  by vehicle owner; no ordinary release of a known pending death.
- **P2 capture hot-path full profile reads** reported independently by
  aquarium reviewer; dedicated read-only leased compact capture DTO (owner
  changes and parity benchmark) avoids full profile copy/visitor forecast on
  every 10-Hz capture tick.

## Remaining native verification, not invented readiness
Run actual six-player reserved server with unique admissions, native
blockcast/rotation through cove gate and rocks, raw mouse/touch/gamepad
pointer and Hold escape on real devices, camera clearance/roll comfort and
menu/character lifecycle; network delay across independent remotes and
DataStore throttling/lost-ack/lease expiry against test namespace only.
Camera can deliberately retain occluded external view if no geometrically
clear external view exists in tight habitat; native route playtest/profiling
should judge comfort and worst-case ray budget rather than assume pure
math reproduces raycast/streaming. Complete platform loss before any
durable write is an explicit durability limit (not a promise of recovery).
Creature art imports, actual visual quality, Roblox Studio publication and
real monetization are separate and not claimed here.
