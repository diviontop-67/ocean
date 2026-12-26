# Tempest Tide v1.2 navigation chart

The optional mini chart and full chart are real code-native Roblox UI views
using the exact public WorldConfig. This is player-local guidance only. No
teleport, auto-steering, server route command, or private creature/monster
location is created by the chart. The controller owns display toggles/input;
the existing central navigation entry owns accepted-session validation and
waypoint lifecycle.

## Source and visual design
- `src/overhaul_ui/OverhaulUIMapRules.luau` pure public geometry, chart
  transform, pointer conversion, heading, disclosure filters and waypoint
  validation.
- `src/overhaul_ui/OverhaulUIMapView.luau` stable fixed instance tree, shared
  theme, native Frames/labels/controls, transparent canvas input, responsive
  full chart and optional compact map; vibrant fresh teal, salt cobalt,
  graded fresh/salt fields, softly colored habitat contours/drafting fiducials,
  illustrated compass and public landmark markers, white outlined labels,
  yellow waypoint, gold passage and actual cyan sub heading. Chart terrain
  decorations follow actual source footprints; contours are stylistic and
  not additional measured bathymetry. No external image IDs.
- Actual source geometry: world X −165..650, Z −365..400, north = −Z,
  world chart u=(X+165)/815 and v=(Z+365)/765. Aspect 815:765, letterbox
  outside clicks rejected. Main freshwater and compact salt extent drawn
  from canonical region records. Island uses actual original 64-vertex
  authored shore profile and bounded fill bands; compact outline samples
  exact source vertices. Actual top island ring and promenade/harbor peninsula/pontoon footprints, six exact
  plot slots, own plot highlighted, public landmark allowlist only. Main zone bounds are actual region boxes, not
  an assertion of navigable floor or obstacle-free path. Scale uses studs.
- Owner research survey markers only appear if the accepted owner-specific
  descriptor is Available or Completed and matches the exact canonical
  SaltwaterSurvey or DeepGrottoSurvey coordinate. Completed status is actual,
  not inferred from proximity. No creature spawning, hidden boss anchor,
  capture targets or fabricated generic discovery status.
- Actual warning/active event coverage drawn within its authoritative
  region; validated exact session/phase/time and known event types.
  Event title badge is clear without covering the current route. Stale
  descriptor and other region event removed.
- Actual own position, horizontal heading and optional local waypoint;
  route lines use all up to three real central gate approach/exit stages.
  Marked docked destination shows pending pin (no arrow across land);
  tutorial-suspended route shows pin without overriding guidance. No
  guaranteed pathfinding claim. Waypoint text identifies local steering,
  not autopilot.

## Pointer / destination guards
Actual `GuiBase2d.AbsolutePosition` and `InputObject.Position` share
CoreUISafeInsets coordinates: native touch/mouse activation uses zero
extra inset. Explicit raw-screen path converts using the actual
GuiService:GetGuiInset once. Inverse uses actual chart canvas (not
screen rectangle or letterbox). Gamepad cursor uses same selection guard;
no global view-specific input listener. Full chart target input is
selectable/accessible; mini chart click expands rather than sets waypoint.
No visible Clear button or side waypoint card: chart fills actual fitted
modal body with only a slim one-line hint/bearing strip. First accepted
valid click/tap sets or moves the yellow pin. Second valid pointer event
near same accepted pin (mouse ≤0.38s and ≤12px; touch ≤0.45s and ≤16px)
clears locally; unrelated target, invalid water/land, drag, slow press,
different input type, stale session/frame/vehicle/generation/expedition/phase,
or externally observed clear cannot cause a stale double action. Gamepad A
sets and X clears; keyboard Delete explicit clear via controller, no
visible bulky command. The view's local accessible clear callback remains.
Every clicked destination preserves exact XZ while clamping safe waypoint
depth against current accepted hull clearance and the actual floor. Both
direct-call and click validation require valid phase/session, nonland point,
known water region and actual frame certification/depth. Gate slab uses
the physical aperture and hull extents; incompatible frame/land/invalid
point cannot mutate local route. Actual central route cross-checks the
same pure validator. No authoritative physics/collision change.

Roblox docs: [GuiBase2d](https://create.roblox.com/docs/reference/engine/classes/GuiBase2d),
[GuiObject](https://create.roblox.com/docs/reference/engine/classes/GuiObject),
[InputObject](https://create.roblox.com/docs/reference/engine/classes/InputObject),
[UIAspectRatioConstraint](https://create.roblox.com/docs/reference/engine/classes/UIAspectRatioConstraint),
[interactive UI](https://create.roblox.com/docs/tutorials/use-case-tutorials/ui/interactive-ui).

## Actual verification
- `tests/test_v12_ui_map_rules.luau`: 10,715 checks; precise roundtrip,
  viewport/inset/letterbox, heading, source island/region geometry,
  accepted surveys/event state, actual frame/port/dock/gate/floor validation.
- `tests/test_v12_ui_map_view.luau`: 76 checks, production UI source/theme
  through strict event/absolute-size fixture; actual touch/mouse nonzero
  inset, raw vs GUI coordinate paths, gamepad cursor, drag rejection, actual
  three-stage route, pending/tutorial/session states, same-pin double gesture,
  expedition and unrelated-route rejection, fractional native offset guard,
  actual 632×312 and 640×360 landscape body, responsive modal-derived layout,
  stable tree and teardown. Source fixture creates 397 full-chart descendants
  under the final shared theme; compact reduced static tree. Hidden widget
  and closed full chart no ongoing geometry rebuild.
- Preview generation:
  `lune run tests/test_v12_ui_map_view.luau /tmp/chart_fixture.json`
  then `python tools/overhaul_ui_fixture/render_map_view_fixture.py
  --fixture /tmp/chart_fixture.json --out /tmp/chart_preview`.
  Raster of actual serialized widget tree and actual source world geometry,
  desktop/mobile/actual short landscape/mini using actual Layout.modal body sizes.
  Local font substitute used in renderer. No fake
  screen image or native Roblox screenshot. Real Studio native input
  behavior, actual screen notch/topbar behavior, gamepad navigation and
  mobile device performance remain required later validation.

No models, Studio imports, publishing or water source changes in this phase.

Future user concept of concentric or semicircular exploration progression is a separate world-layout redesign. Current chart preserves real existing region bounds, gates, physical routes, exact waypoint mapping and actual survey coordinates; no pretend semicircular geometry.
