# Radial vehicle and local navigation contract

The radial world is a shared geometry contract, not an additional client or
server movement system. Boarding, ownership/lease, fixed-step input, depth
rating, docking and emergency recovery continue to use the existing server
session lifecycle. Old broad rectangular habitat extents are not collision
or water membership tests.

## Actual vehicle movement

- `SubmarineWorldAdapter` supplies the complete oriented root-hull world
  half-extents to `WorldConfig.CanOccupy` and `CanTraverse`. Simultaneous
  turns and translation use a conservative midpoint-oriented sweep, padded
  by the maximum possible corner chord displacement over half the turn.
  Endpoint-only orientation checks are insufficient.
- The shared predicate certifies the continuous union of the fresh-water
  half-disc/apron and separate salt cove, land foundation, the entire gate
  slab and opening, real seabed, surface, center-rated depth and full-hull
  deep-pressure restriction. The original physical blockcast and final
  overlap checks still decide native solid obstruction. Native cast hits
  clip an already-certified sweep to its safe prefix. A rejected combined
  turn may attempt independently certified old-angle translation or a
  stationary turn; it never position-clamps or teleports.
- `GetPartBoundsInBox` is deliberately a broadphase query. The exact generated
  floor subtree `Habitats/RadialSeabed`, and only descendants with **both**
  actual `TT_V12RadialFloor` and `TT_RadialNativeFloor` markers, can be
  ignored as broadphase false positives after analytic full-body floor
  certification. Every other solid remains blocking, even if a floor hit
  was returned first. Native blockcast still sees generated floor wedges.
  Overlap result count is uncapped, not truncated at the first hit.
- All six existing freshwater launch and six salt launch markers retain
  their IDs/poses. The exact certified hull is checked on creation. The
  source does not modify a profile, award, or capture/merchant authority.

Creature motion first uses the ecology service's canonical full-body
`WaterSegment`. Bootstrap provides real native full-box overlap and
Blockcast responses, including the existing measured private Miremaw body
envelope. It retains its separate original native ray callback for visibility.
There is no new target certification restriction or durable transaction.

## Manual chart guidance

A local waypoint is a position and exact owner vehicle / world / expedition
identity, not an autopilot or server coordinate write. The map and local
route planner share `LevelHullExtent(frame,.35)`: a conservative nominal
level all-yaw hull. Every advertised leg must independently pass the
canonical continuous `CanTraverse`.

1. Try a certified direct path.
2. Try an actual shallow certified ascent, cruise and descent.
3. If obstruction is canonical land/region geometry, try a deterministic
   bounded visibility graph around the actual island and shallow basin.
   Its candidate coordinates are merely hints: no graph edge is accepted
   without the same whole-body proof.
4. A cross-water route must use the real, fully cleared gate stages and
   explicitly certified approach, passage and exit legs. The current actual
   side is respected, including a vessel already crossing or clearing the
   passage. Static routes contain at most 12 legs.

The first segment is cached only after certification. A widened certified
corridor permits small live positional deviations without rerunning the
graph on each HUD read; leaving that corridor requires live re-certification.
A newer expedition cannot reuse the old waypoint. If present pose or the
route cannot be certified, the UI retains the local pin but suspends its
guide and line until the vessel returns to a valid position; an invalid new
tap does not replace the existing pin. Native individual prop obstruction
remains physical/manual, not an invented client obstacle-navigation promise.

## Verification boundary

The source fixtures use production WorldConfig, session, adapter,
navigation, input and transaction code with deterministic native-shaped
collision services, not a Roblox Studio native engine simulation. Tests
sample the complete rotating box corners, actual gate and circle boundaries,
surface/floor/pressure/land rejection, all 30 eligible frame/launch
combinations, verified generated-floor broadphase policy, real native cast
response handling, all certified chart legs and repeated cache reads. The
actual six-owner boss hold/escape and full four-voyage capture/receipt
fixture use the radial adapter; original authority and boot tests remain.
Native imported visuals, engine collision/performance at scale, and private
Studio playtest remain separate checks.
