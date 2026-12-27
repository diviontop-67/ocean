# Radial runtime validation and native HUD evidence

This successor is an integration of the canonical concentric map, physical navigation,
ecology, environmental presentation and chart. Native screenshots from the earlier
isolated QA file are evidence for the predecessor HUD only; the radial world is not
yet tested in Roblox Studio on physical devices. All models and terrain in that
native QA session were temporary blockout art. No real experience or player data
was modified, saved or published.

## Native findings and corrections
- Earlier native startup failed because SubInput is an UnreliableRemoteEvent rather
  than a RemoteEvent. The predecessor corrected the exact preflight class and the
  replacement isolated native QA file successfully reached aquarium and flight.
- Actual boarding, desktop M and R, mobile scan activation, cargo and journal
  interaction were verified in the local QA place.
- Inherited MapMini.Interactable=false disabled its child even when that child
  advertised interaction. A disposable client-only property change demonstrated
  ordinary chart activation; the radial source corrects the actual ancestor state
  with desktop/mobile tests. No QA override is needed in production.
- The boarding tutorial incorrectly routed into Build near the contractor. Source
  correction explicitly routes via the owned boarding marker without sending a
  premature remote or opening unrelated merchant/build UI.
- Sustained movement and the actual capture challenge were not exercised natively,
  because the available keyboard automation cannot hold movement. Source tests
  do not substitute for native device gameplay.
- The updated compact desktop cargo and mobile placement are source-rendered
  until the next isolated native test. Native QA screenshots do not show the
  final high-resolution icon or model assets.

## Scope acceptance
The exact source tests cover physical/swept routes, radial geometry, event disks,
school movement, cash/reward and event authority, weather and optics, dense
chart/minimap mapping, actual client and Bootstrap, and functional GUI interaction.
Measured part/triangle budgets are estimates or instrumented source counts, not
real FPS benchmarks. A real-device frame-time and memory profile remains pending.
