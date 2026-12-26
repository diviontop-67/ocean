# Optional manual-selection cinematic soft focus

This feature is a local fictional-game camera presentation only. It does
not alter steering, aim/reticle coordinates, the player or vehicle pose,
capture requests, actual targeting/eligibility, capture authority, or
movement. There is no automatic selection, automatic approach, automatic
capture, hidden entity tracker, new lock HUD, or server/network action.

## Exact source contract

- Rope's capture presentation owns the manual visible selection proof.
  The camera never scans entities or independently chooses a fish.
  Only an explicit actual selected fish can be proposed via
  `SoftFocusProvider(allowed)`. The provider checks the current actor,
  actual visible rendered fish, accepted selection and real eligibility,
  screen visibility and world solid raycast line of sight, current range,
  freshness, session and selection lifecycle. It retires the token on
  loss or when allowed=false. The existing selected-fish Highlight is
  occluded and readable; no duplicate target pointer or persistent overlay.
- `src/submarine/SubmarineSoftFocusRules.luau` implements pure identity,
  freshness, range, one-shot explicit serial, loss/blocked token and
  bounded optional look math. The current accepted WorldSessionId,
  ExpeditionId, VehicleId, FrameId and generation must all match.
  A matching currently visible/eligible true flag and positive exact
  selected serial are required. Server timestamp must be no more than
  0.45 seconds old (0.20 future tolerance); actual accepted actor and
  physical root distance are bounded by the selected fish's narrower
  eligibility distance and a 30-stud ceiling. Inactive/crash/invalid
  identity, stale, bad range, lost proof, same serial with changed target,
  or malformed values fail closed. A lost or manually overridden token
  does not automatically reacquire, even if it later reappears.
- Camera controller requires both an actual provider function and an
  explicit enabled-context callback. Existing AimAssist setting, mirror
  opt-out, profile/native Reduce Motion and context/phase gates must
  permit the optional shot. No additional paid entitlement or settings
  migration. Missing provider/context, failed callback, or hidden target
  means no optional look.
- A valid chosen fish biases **only the final look point** in a plane
  perpendicular to the ordinary camera look. The ordinary chase position,
  collision avoidance, external hull envelope, orbit angle, FOV, damage
  translation, camera sensitivity and actual aim remain independent.
  Apply a smooth exponential ramp, clamp final displacement to 2.4
  studs and the actual visual angle to 5 degrees (including zoom/horizon
  changes). Behind-camera and malformed positions are rejected. Loss and
  player override immediately remove the small optional bias rather than
  continue following an unsighted location. The provider is called at most
  once per eligible camera render and can retire a token without visibility
  rays when disabled; no per-frame identity table allocation for steady
  actor state.
- Manual orbit/zoom gestures call Camera:SuppressSoftFocus themselves;
  the client controller invokes the same on real manual steering/camera
  input, modal/focus loss and existing control boundaries. 0.18-second
  short hold prevents fighting active manual input, and a subsequent
  **fresh deliberate selection** is needed. Zero/dead-zone inputs do not
  dismiss a valid visual focus. Existing normal input protocol untouched.
- Removed the older raw capture-result target world-position displacement
  from camera framing. That projection was not a visible/eligible manual
  selection proof. Existing external base capture shot, valid
  zoom/FOV/collision safety and cinematic closure framing remain. Native
  Reduce Motion also suppresses the preexisting transient closure emphasis
  and damage shake; the normal chase shot remains usable. On release or
  lost camera, optional bias is cleared and existing ownership restoration
  applies. No raw server target-position fallback if the proof is absent.

## Why these guards matter

[Roblox Camera reference](https://create.roblox.com/docs/reference/engine/classes/Camera)
explicitly distinguishes on-screen projection from a real visibility
raycast. [WorldRoot](https://create.roblox.com/docs/reference/engine/classes/WorldRoot)
and [RaycastParams](https://create.roblox.com/docs/reference/engine/datatypes/RaycastParams)
provide the actual bounded ray query and solid collision filtering. Existing
own world+terrain inclusion, ignoring water and respecting actual collidable
solids, avoids arbitrary cosmetic-carrier occlusion. Camera focus follows a
visible selection, not a hidden map marker. [Roblox camera control](https://create.roblox.com/docs/workspace/camera)
documents Scriptable camera ownership and updating its Focus alongside CFrame;
the existing camera lifecycle remains in control.
[Roblox accessibility guidelines](https://create.roblox.com/docs/production/publishing/accessibility)
and [GuiService](https://create.roblox.com/docs/reference/engine/classes/GuiService)
document the native Reduce Motion setting.
[Microsoft Xbox accessibility guidance on visual motion](https://learn.microsoft.com/en-in/gaming/accessibility/xbox-accessibility-guidelines/117)
reinforces avoiding unnecessary automatic camera movement and preserving
player-controlled camera sensitivity. The design is deliberately small,
optional, and manually initiated, never an automatic camera lock.

## Verification status

- `tests/test_v12_submarine_soft_focus.luau`: 4,057 checks including
  1,050 pure displacement-angle cases and the actual CameraController
  through native-shaped camera/raycast fixtures. Verified exact ordinary
  camera position/FOV/root state parity, smooth bounded final look,
  strict identity/range/freshness, stale/replaced/hidden loss, serial
  invalidation, held manual controls, native and profile Reduce Motion,
  preference off/on, disabled context, legacy target ignored, release.
  No native renderer or network/physics mocked as a successful gameplay
  change.
- Existing `tests/test_submarine_v12_camera_transport.luau`: 36,561
  checks passed, preserving exterior hull envelope, six-axis heading,
  collision/transport and actual existing physical route math.
- Targeted Luau LSP with Roblox definitions clean after optimization;
  no new diagnostics in the two exact owned modules.

Final provider/central integration and native Studio touch/gamepad/desktop
feel remain separately verified by their owners before release. Test exact
manual pick in open water, pan/zoom/turn, cover, stale packet, wrong trip,
new target, modal/reduced motion, and immediate ordinary input recovery
on multiple viewport sizes. No claim of Studio footage or native FPS.
