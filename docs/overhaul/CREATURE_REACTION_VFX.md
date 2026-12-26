# Creature encounter and capture visual cue pass (V1.2)

This is presentation-only. No creature stats, hit volumes, attack timestamps,
movement, capture eligibility, reward, persistence, or remote authority have
changed. The VFX cannot establish a hit, latch, successful capture or escape.

## Actual inputs and visual roles

- `CreatureReactionVfxRules` accepts actual server `CreatureRules.Snapshot`
  `Telegraph`, state, timestamp, radius and target. A delayed TELL stays TELL;
  a visual clock never predicts an ACTIVE attack. Expired/invalid snapshots,
  claimed creatures, and stale/incompatible expeditions cannot draw hostile cues.
- Dartfin has directional warning chevrons and short water wake from actual
  motion. Bristleback receives two orthogonal exact-radius warning arcs and an
  active inside-boundary water ripple, not a giant obscuring sphere. Needlefin
  has a narrow biological luminescent flick at the accepted interpolated event
  position. Anchorjaw and Miremaw only show a hold connection in actual HOLDING
  to the correct live carrier collision surface; blocked or missing endpoints
  produce no guessed connection. Glowgill uses gentle luminous traces and two
  small underwater light echoes; ordinary miss/expiry draws a brief actual retreat
  wake, not persistent clutter or a false harmful radius.
- Miremaw Sweep is frontal, using its exact 3-D direction and radius. MudBurst
  uses an exact spherical warning outline and a localized travelling ripple with
  at most two short silt puffs. No full-screen flash or full opaque area.
- The actual boss containment line uses the current imported direct-root
  `TetherVisualAnchor` and real plate position, only when the exact world ray
  is unobstructed. No guessed anchor inside the carrier.
- Retrieval pins the first exact authorized `Pods.MarkerPose` for its specific
  accepted claim/owner/expedition. Early durable occupancy replication must not
  redirect a stale claimed visual toward the next empty capsule. The brief
  sealed-specimen visual is permitted only after the actual durable receipt and
  matching real public pod presence, and the same verified chamber marker. No
  effect during Saving or on a miss, missing marker or wrong expedition.

## Budget and textures

`CreatureReactionVfxClient` retires obsolete effects before allocation. A hard
pool of 4 mobile / 6 desktop sets, each at most 22 noncollidable, nonquery,
nontouch, shadowless anchored Parts, is measured at 88 / 132 total Parts even
through full replacement. Existing model highlights remain for threats not in
the top-priority pool. Reduced motion preserves the same exact warning geometry,
reduces transient movement/glints, and never changes gameplay.

The optional `FX_CreatureWarningRipple`, `FX_CreatureSiltWake` and
`FX_CaptureSecuredGlint` authored `4x4`/`Static` textures are resolved solely from
actual `ReplicatedStorage.TempestTide.V12.Templates.VFX` named holders with
`TT_VerifiedVFX=true` and a real nonempty asset URI. The 512x512 atlas uses
128px cells in row-major order; mobile/reduced motion uses the verified static
or fixed atlas frame. Depth-tested BillboardGui sprites reuse existing pooled
Part anchors. No new texture IDs are fabricated. Missing or unverified uploads
retain native geometry and glints. Native exact danger boundary is mandatory
whether or not decorative art is available. No permanent emitters, lights or
per-effect connections.

## Validation/preview

```sh
lune run tests/test_v12_creature_reaction_vfx.luau
lune run tests/test_v12_capture_client_boundaries.luau
lune run tests/test_v12_creature_reaction_vfx.luau /tmp/creature-vfx-geometry.json
python tools/render_creature_reaction_preview.py --geometry /tmp/creature-vfx-geometry.json --out /tmp/creature-vfx-preview --video
```

The first two tests are actual server-rule/native-shaped client fixture checks,
not a native Roblox render. The exported contact sheets use the actual Part
geometry and transparency, with clearly labeled schematic context. The silent
1280x720 H.264 video steps real CreatureRules at 20 Hz, not a slideshow or
model render; 9 sequences, 421 frames, 21.05 seconds. It includes a separate
confirmed-receipt fixture. The presented no-upload version intentionally shows
native fallback geometry. Actual Studio camera distance, native bloom, texture
asset upload/moderation/alpha, physical model imports, performance and six-client
visual integration remain to be verified in the authorized private experience.
