# Tempest Tide v1.2 — scripting validation and Studio handoff

This is the source-level validation guide for the separate submarine/aquarium
experience. It is not a claim that a Roblox place has been imported, published,
or played on native devices. The original surface-voyage mode remains available
for rollback.

## Reproduce the offline checks

Use Python 3.12+, Lune 0.11+, and the repository's normal toolchain:

```sh
python tools/check_v12_deployment.py --sourcemap /tmp/tt-v12-sourcemap.json
python tests/test_v12_deployment.py
LUNE_BIN=/path/to/lune SKIP_LUAU_LSP=1 bash tools/validate.sh
```

On a machine with luau-lsp and Roblox declarations, also run:

```sh
luau-lsp analyze --platform roblox --definitions=/path/to/globalTypes.d.luau \
  --sourcemap=/tmp/tt-v12-sourcemap.json --no-strict-dm-types src
```

The deployment auditor derives the actual map from the audited source
enumeration in the existing sync script without invoking Studio, writing push
payloads or transferring scripts. It checks unique destination paths, source
existence, exactly one destination for every new experience source module, and
server-only authority paths. The test deliberately drops a mapping, duplicates
one, moves an authority module to replicated storage, and supplies an
malformed executable/non-JSON payload; all must fail closed.

Compile and test failures are blocking. Static diagnostics require triage;
the LSP's dynamic engine/standalone loader branches and the legacy code can
produce non-syntax findings. Zero parse errors does not imply strict type
correctness, runtime correctness or a Studio playtest.

## Requirement-to-evidence index

These are the relevant executable tests, not a replacement for running them.
The tests use pure math, native-shaped Lune Roblox instances where supported,
and explicit memory DataStore/world adapters for unavailable engine behavior.

| Area | Executable coverage |
|---|---|
| Actual six-owner bootstrap, mode gate, first and second expedition | `tests/test_submarine_v12_bootstrap_integration.luau` |
| Full-rotation flight, collision, safe docking, damage and camera | `tests/test_submarine_v12_flight.luau`, `tests/test_submarine_v12_camera_transport.luau`, `tests/test_submarine_v12_roles_bindings.luau` |
| Capture, real flight, return, profile ownership and exact durable receipts | `tests/test_v12_capture_flight_endtoend.luau`, `tests/test_v12_capture_aquarium_integration.luau`, `tests/test_v12_timed_capture_windows.luau` |
| Species behaviours, capture devices, giant encounter and abstract arcade control | `tests/test_v12_subcapture.luau`, `tests/test_v12_capture_devices.luau`, `tests/test_v12_creature_choreography.luau`, `tests/test_v12_miremaw_capture.luau`, `tests/test_v12_arcade_control.luau` |
| Actual authoring contracts; visual rig, mount, aim and cue consumers | `tests/test_submarine_v12_rig_ability.luau`, `tests/test_submarine_v12_rig_client_integration.luau`, `tests/test_submarine_v12_module_rig.luau`, `tests/test_submarine_v12_module_client_integration.luau`, `tests/test_submarine_v12_aim_presentation.luau`, `tests/test_submarine_v12_status_presentation.luau` |
| Aquarium economy, upgrades, persistence, preferences, controls and private plots | `tests/test_aquarium_v12_foundation.luau`, `tests/test_aquarium_v12_playthrough.luau`, `tests/test_aquarium_v12_resilience.luau`, `tests/test_aquarium_v12_gear_inventory.luau`, `tests/test_aquarium_v12_tutorial_utilities.luau`, `tests/test_aquarium_v12_runtime_tuning.luau`, `tests/test_aquarium_v12_datastore_budget.luau`, `tests/test_aquarium_v12_preferences_metrics.luau`, `tests/test_aquarium_v12_late_growth.luau` |
| Water compatibility, environmental events, navigation, fauna, visitors and optical budgets | `tests/test_aquarium_v12_research_events.luau`, `tests/test_aquarium_v12_world_ui_integration.luau`, `tests/test_v12_world_config.luau`, `tests/test_v12_visitor_routes.luau`, `tests/test_v12_aquarium_exhibit_fit.luau`, `tests/test_v12_world_optics.luau`, `tests/test_v12_event_visual_rules.luau`, `tests/test_v12_world_presentation_runtime.luau`, `tests/test_v12_world_visual_budget.luau`, `tests/test_v12_world_physical_routes.luau` |
| Actual UI state and callbacks, keyboard/touch/gamepad, local comfort settings | `tests/test_overhaul_v12_ui.luau` |
| Exact deployment and rollback compatibility | `tests/test_v12_deployment.py`, full retained applicable V1.2 regression gate (historical old suites preserved separately) |

## Production asset prerequisites

The source-only asset interface includes the exact machine-readable provisional
frame and cosmetic module rig manifests required by the offline integration
tests. They establish marker identities and transforms, not approval of the
final appearance. Regenerate those manifests and rerun the native-shaped rig
checks after final art revisions. A GLB in a local directory is not equivalent
to a correctly imported Roblox template. Never invent an asset ID.

Production must preflight real imported templates and fail closed if missing.
The explicit Studio-only `TT_SubmarineQA` fixture uses native parts and memory
storage solely to test the standalone implementation. Do not enable that
fixture in the live experience.

## Private Studio gate

1. Preserve the original title/layout, set up an isolated development place,
   and confirm its identity before enabling `TT_GameplayExperience=SubmarineV12`.
2. V1.2 sync requires explicit private STUDIO_ID and TT_EXPECT_PLACE_ID and TT_EXPECT_GAME_ID (both 0 for an unsaved separate baseplate), refuses the original Ocean place and universe, and will not start Play on partial failure. Verify the existing title/loader/audio/camera, hero model replacements, real
   imports, exact pivots, texture materials, rig articulation and correct
   visibility at all native quality levels. Do not use rejected draft art as a
   visual acceptance target.
3. Run a real first session from title to aquarium and first dive with normal
   inputs, not injected success or seeded rewards. Capture, return, unload,
   exhibit, collect, upgrade and launch again. Exercise manual flight, all
   control schemes, timed fish escape, retaliations, crash cargo decision,
   ordinary return and actual persisted reconnection.
4. Simulate six concurrent players with separate plots and actual inputs.
   Confirm no other player's cargo, events, inventory, spending or ownership
   can leak or be modified. Test client disconnect/rejoin, lag and out-of-order
   input. Use only safe private test data.
5. Test mobile, gamepad, keyboard/mouse, low graphics and constrained memory:
   UI readability, acquisition time, actual NPC avatars, cues, moving water
   optics, draw calls, render/physics frame timing and audio playback.
6. Playtest the complete designed progression and economy, every vehicle's
   meaningful role and unlocks, the giant capture, room expansion, event
   feedback, and the attractiveness of the aquarium. Collect real human
   feedback before claiming the game idea is validated.

No live Roblox publication follows from offline test success.
