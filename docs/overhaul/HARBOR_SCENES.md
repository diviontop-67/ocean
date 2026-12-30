# Local camera direction

Original blocking informed by fwjelaa (FWJ STUDIOS). No native shoot or asset IDs.
HarborScenes.Shots holds seconds, captions and optional cue names. The adapter owns one
client. Begin only on confirmed events, with opt-in for Welcome, Floor and Habitat.
Supply a unique player and character, server-confirmed subject and generation. Use one
tick on the existing client clock while playing. Pass the returned token to skip on
tap, Back or Escape. Call close at world exit. A replaced token cannot restore a newer shot.
Keep movement and UI untouched. Reserve a safe caption strip above touch controls.
The adapter must reject a hidden subject, invalid generation, death, modal, unadmitted owner,
unavailable camera or missing actor. Resolve both views from the current streamed subject,
never saved map coordinates. Check the camera-to-subject ray and near plane before rendering.
Return nil for unverified anchors. Clear owned captions, pose overlays and audio in clear.
The scene driver is supplied separately pending those anchor and camera ownership checks.

| Moment | Start, performance and eyeline | Reveal and return |
|---|---|---|
| Welcome | Wide sea against island, guide in full figure at the rail. Wave at 2.2s toward player. | Drift to boarding view along guide gaze by 6.2s. Return control view at 8s. |
| Exhibit | Confirm the exact new specimen visibly swimming in its owned tank. Start close through front glass. | Widen on its path to include tank edges. Ease back from 2.4 to 3s. Use existing exhibit success toast if unloaded. |
| Floor | Start outside lift facing the entry. No actor or physical door movement. | Follow lintel toward actual sign, hold to 3.2s and restore at 4s. |
| Habitat | Start at walk-through threshold looking along glazing. Fish stay on their normal paths. | Tilt with fish overhead to glass by 4.6s, hold to 4.8s and restore at 6s. |
| Research | On verified journal discovery keep the current camera. Frame the selected specimen inline. | Reveal entry at 0.15s, let the label settle and clear by 2.5s. |

The first 6 percent holds the establishing angle. The next 71 percent uses smooth cubic
travel. The last fifth returns to the original camera transform. Test clipping, safe crop,
camera handoff, input, actor clearance and subtitle size at 30 fps on each native device.
