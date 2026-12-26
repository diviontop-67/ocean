# V1.2 interface implementation and acceptance evidence

## Design and scope

Original Tempest Tide controls, not a recreation or asset import from any
reference game. The approved title/menu keeps its composition and uses the
mode-specific submarine/aquarium hero art only. The gameplay interface uses a
restrained dark aqua instrument style with large context actions, one tutorial
arrow, circular bottom-left hull status, and precise shield/pod information.
The garage is a direct UI carousel accessible in the actual safe harbor/docked
context, not a required walk to a physical shop.

Reference decisions:
- [Abyss (official Roblox experience)](https://www.roblox.com/games/127794225497302/Abyss):
  preserve exploration visibility and contextual capture controls. The
  [actual Abyss gameplay screenshots](https://techwiser.com/roblox-abyss-beginners-guide/)
  show the bottom-left circular survival instrument, compact utility controls
  and one active capture challenge; translate their hierarchy, not artwork.
- [Mech Arena (official Mech info and Hangar)](https://mecharena-support.plarium.com/hc/en-us/articles/12538459799196-General-info-about-Mechs)
  and [equipment info](https://mecharena-support.plarium.com/hc/en-us/articles/13895067286812-General-info-about-Weapons):
  prominent individual vehicle, distinct practical roles, readable side stats,
  and explicit compatible equipment/energy limits, without copied assets,
  prices, icons or monetization.
- [Steal An Egg (official Roblox experience)](https://www.roblox.com/games/107778070777162/Steal-An-Egg)
  and user-supplied UI video: visible collection/reward progress, concise
  one-action prompts and genuine ownership changes; no copied art, trade,
  monetization or unsupported claim-all action.
- [Roblox safe screen geometry](https://create.roblox.com/docs/ui/on-screen) and
  [accessibility](https://create.roblox.com/docs/production/publishing/accessibility):
  safe insets, thumb-size targets, distinct text and color states, reduced
  motion, actual remappable controls, no new asset IDs or advisory auto-aim.

## Actual source contracts

- `OverhaulUILayout`: adaptive keyboard, gamepad and touch geometry, context
  modal dimensions, one non-overlapping tutorial pointer.
- `OverhaulUIModel`: owner/world/vehicle/generation and actual expedition-ID
  gates; private/public data separation; monotonic plot generation/revision
  including actual reserve/activate/vacancy transitions; one durable owner
  command with identical retry; no client reward/capture/economy grant;
  12-specimen pagination; true compatible physical tank and upgrade context.
- `OverhaulUITheme`, `OverhaulUIViews`, `OverhaulUIController`: native
  original presentation and input callbacks. All required frame, gear,
  survey, event, quest, collection, room, aquarium, and comfort actions use
  actual server DTOs. Garage models mount only real equipped items through
  verified native template/marker validation, with bounded rotate/drag/zoom.
  Pod and kg capacities, mixed-school counts, separate giant capsule, and
  exact server-confirmed receipts remain distinct. At-sea cargo is read-only.
  Physical expansion rows show actual price/requirements; no approach auto-spend.
- Zero hull is the real server crash phase, with controls and temporary
  capture interaction blocked. The visible sink caption does not hide the
  carrier. Matching durable crash escrow decisions quote actual fish count,
  kg and price only: explicit Recover or Leave; stable retry ID for uncertain
  acknowledgement; terminal rejection visibly explains failure; board remains
  blocked until authoritative carrier clearance.
- First expedition uses actual server milestones: board, move, sonar,
  catch, return, exhibit/sell, collect income, and upgrade. One world or
  control cue only, 2–5 words; garage step targets the actual button. Touch
  FAR/NEAR changes real bounded capture aim reach only in AIM; steering
  selection restores actual depth movement; focus/seat/modal release clears
  held input.
- Semantic gamepad focus restoration resolves unique full ancestor paths,
  not ambiguous generic Action/Details/Claim descendant names.

## Executed acceptance checks

In the isolated overhaul checkout, run:

```sh
../ocean_tools/lune run tests/test_overhaul_v12_ui.luau
../ocean_tools/lune run tools/overhaul_ui_fixture/render_fixture.luau
python tools/overhaul_ui_fixture/render_fixture.py
```

Verified at UI source freeze: **27,006 pure UI assertions**, including actual
canonical economy, escrow, accreditation, plot state, expedition and tutorial
rules, responsive geometry, 1,000 specimen records reachable over 84 pages;
**83 actual instantiated production-widget callback assertions**, including
12-live-preview cap, keyboard/touch/gamepad paging, exact gamepad focus,
explicit escrow fee and retries, touch capture depth and stale controls,
owned/visitor access and actual comfort setting actions. 27 source-driven
view fixtures. Luau compilation and git diff whitespace check pass.

The independent native rig review also exercised actual author data, model
imports/marker fixtures, both native axes, exact equipped gear and pod markers,
and evaluated the status/gear replication fixes at synchronized epoch 1.8e9.
Refer to the parent integrated gate for full repository results. No live
Studio or actual platform FPS/memory performance has been established.

## Visual fixtures (not Studio screenshots)

`assets/previews/overhaul_ui/` contains actual production GUI node-tree
fixtures; each has its own labeled illustrative backdrop. The garage asset
reference images are headless Blender renders of the actual procedural game GLBs,
not generated mock-up submarines. Re-render with:

```sh
blender --background -t 1 --python tools/overhaul_ui_fixture/render_garage_art.py
python tools/overhaul_ui_fixture/render_fixture.py
```

Review `desktop_exploration.png`, `phone_capture.png`,
`landscape_capture.png`, `garage_manta.png`, `garage_phone.png`,
`crash_sink.png`, `crash_recovery.png`, `expedition_cargo.png`,
`expansion_pad.png`, and `tutorial_single_arrow_storyboard.jpg`.

Live Studio acceptance still requires the real imported templates, actual
six-player session and input devices. Validate touch joystick/control
spacing, focus navigation, viewport rendering with equipped gear, native
overlay occlusion, crash sink and choice/rejoin, owner/guest interactions,
and first tutorial completion with actual controller and persisted profile.
