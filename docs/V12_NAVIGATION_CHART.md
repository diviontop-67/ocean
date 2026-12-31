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
  graded fresh/salt fields, spatially accurate layered terrain relief and continuous generalized density-contour lines, drafting fiducials,
  illustrated compass and public landmark markers, white outlined labels,
  yellow waypoint, gold passage and actual cyan sub heading. Chart terrain
  decorations follow actual source footprints; contours are stylistic and
  not additional measured bathymetry. No external image IDs.
- Actual source geometry: world X −580..580, Z −365..580, north = −Z,
  world chart u=(X+580)/1160 and v=(Z+365)/945. Aspect 1160:945, letterbox
  outside clicks rejected. Main freshwater and compact salt extent drawn
  from canonical region records. Island uses actual original 64-vertex
  authored shore profile and bounded fill bands; compact outline samples
  exact source vertices. Actual top island ring and promenade/harbor peninsula/pontoon footprints, six exact
  plot slots, six permanent StarterHall footprints with real yaw, exact research/service locations, own plot highlighted, public landmark allowlist only. Main region extents still correspond to the actual water/certification model (not an invented map); rectangular habitat-box fills have been removed. The new relief artwork maps 59 public scenery instances from the actual WorldConfig.HabitatSites, grouped into four local habitat atlases. It uses true site positions and rotations, generalized layered footprints and one continuous simplified iso-density contour set per zone, bounded to at most 56 line segments per zone; excludes ResearchMarker, spawn sites, boss/private locations. Contour art is cartographic generalization, NOT measured bathymetry or a traversable/blocked route. The actual floor data are the four zone FloorY values (27/55/125/48 studs). Actual salt/fresh physical separating wall shown as a dashed boundary with one canonical gate aperture; accepted frame's real shallow salinity certification determines access notice. Deep certificate annotation is based on actual pressure boundary and does not lock the whole zone. Coastal drafting offsets do not change land. Shallow/reef/roots/deep visual tones and terrain glyphs use existing art categories, no guessed terrain or discovery. Scale uses studs.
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

## Visual reference research (not included as assets)

- [NOAA nautical cartography](https://nauticalcharts.noaa.gov/learn/nautical-cartography.html) and [US Chart No. 1](https://nauticalcharts.noaa.gov/publications/us-chart-1.html): true positions, scale-dependent chart generalization, shoreline/depth contour distinction, and a clearly labeled scale.
- [Black Salt Games, DREDGE map update](https://www.blacksaltgames.com/games/dredge-update-v-1-1-0-map-markers-more/) and [actual DREDGE gameplay map screenshot](https://tseret.com/comment-utiliser-les-marqueurs-de-carte/): examined the authentic parchment chart, organic island silhouettes, readable grid with discrete marker symbols, and restrained map controls. Existing single-pin interaction retained; no copied art or extra marker/zoom mechanic.
- [Abyss Roblox gameplay minimap coverage](https://progameguides.com/roblox/how-to-find-use-minimap-in-abyss-roblox/): inspected actual seabed texture/silhouette map with named POIs; lesson is artwork tied to geography, not rectangular zone labels or teleportation. [Creator Hub sample minimap](https://create.roblox.com/docs/resources/battle-royale/minimap-system) corroborates actual orientation and input mapping. No reference pixels imported into this game.
- [Rare official map marker notes](https://www.seaofthieves.com/release-notes/2.0.15) support clear purposeful chart markers.

All chart artwork in this implementation is generated by the actual native UI source. The terrain density contours are intentionally not survey-precision bathymetry. Future authored world redesign can deliver richer actual geography; this version preserves the currently scripted world.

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
Source-fixture counts independently rerun on the verified V1.2 audit checkpoint 8aa25a9e651630c1492b22dc92bd9723620894ae. These are not native Studio results.

- `tests/test_v12_ui_map_rules.luau`: 31,022 checks; precise roundtrip,
  viewport/inset/letterbox, heading, source island/region geometry,
  accepted surveys/event state, actual frame/port/dock/gate/floor validation, 59 exact authored scenery sites/no private marker or boss locations, ≤56 contour segments/zone, six correct rotated permanent room footprints, mini terrain subset and actual frame access.
- `tests/test_v12_ui_map_view.luau`: 316 checks, production UI source/theme
  through strict event/absolute-size fixture; actual touch/mouse nonzero
  inset, raw vs GUI coordinate paths, gamepad cursor, drag rejection, actual
  three-stage route, pending/tutorial/session states, same-pin double gesture,
  expedition and unrelated-route rejection, fractional native offset guard,
  actual 632×312 and 640×360 landscape body, responsive modal-derived layout,
  stable tree and teardown. Also verifies actual 844×390 and 720×320 safe layout, tiny detail fade, exact 720×320 touch projection, compact route status, real accepted salinity lock, no bogus dual-cert lock. Source fixture creates 836 full-chart descendants (≤1,120 enforced); compact mode reports five root children (≤310 recursive descendants enforced). Canonical repeated chart opens reuse exact geography by configuration version and mode; noncanonical mutable preview configurations are not part of that cache. No density/contour work or instance allocation during ordinary updates. Tiny chart suppresses fine terrain glyphs/hachures and shrinks noninteractive markers; actual route, gate, position, waypoint, event remain. Hidden widget has no ongoing geometry rebuild.
- Preview generation:
  `lune run tests/test_v12_ui_map_view.luau /tmp/chart_fixture.json`
  then `python tools/overhaul_ui_fixture/render_map_view_fixture.py
  --fixture /tmp/chart_fixture.json --out /tmp/chart_preview`.
  Raster of actual serialized widget tree and actual source world geometry,
  desktop/mobile/844×390 and 720×320 landscape/mini/clean chart using actual Layout.modal body sizes. The original source-raster record reported 32 source-tree scaled-label measurements fitting their explicit text constraints (local substitute font); this audit reran the source fixtures, not the earlier raster preview.
  Local font substitute used in renderer. No fake
  screen image or native Roblox screenshot. Real Studio native input
  behavior, actual screen notch/topbar behavior, gamepad navigation and
  mobile device performance remain required later validation.

No models, Studio imports, publishing or water source changes in this phase.

Future user concept of concentric or semicircular exploration progression is a separate world-layout redesign. Current chart preserves real existing region bounds, gates, physical routes, exact waypoint mapping and actual survey coordinates; no pretend semicircular geometry.
