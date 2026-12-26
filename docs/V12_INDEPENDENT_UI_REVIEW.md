# Independent v1.2 UI / HUD source review

Separate reviewer checkpoint after the feature pass. Read all 1,604 lines
of the five new UI modules and their substantive integration boundaries:
`OverhaulUILayout`, `OverhaulUITheme`, `OverhaulUIModel`,
`OverhaulUIController`, `OverhaulUIViews`; actual submarine client
bootstrap/context; server owner commands, aquarium rules/catalog/profile,
plot list generation, capture result/expedition/session fields and crash
escrow. No UI source edits in this review; findings handed to the
designated UI owner and central authority owner for remediation.

## Reproduced / actionable

| Severity | Reproduction and consequence | Recommended correction |
|---|---|---|
| High performance | Canonical `AquariumCatalog.SpecimenCap=1000`. Actual Animals renderer invoked on a synthetic owner view at that cap: 1,000 creature template requests, 1,000 clone calls, 1,000 ViewportFrames and 1,000 WorldModels, 1,002 body rows. Engine-shaped GUI adapter counts actual source code paths; this is not measured Studio FPS. Offscreen rows still allocate their model/UI. | Bounded pages or virtualization, small fixed live 3D thumbnail pool, preserve filter/page/selected specimen and real owner interactions. |
| High UX correctness | Actual native tree contains two separate purchase rows whose buttons are both named `Action`. Controller modal rebuild restores by `selected.Name` and recursive `FindFirstChild`. Test selected SecondPurchase/Action, recursive lookup restored **FirstPurchase/Action**, not intended. With gamepad this can move focus to a different transaction during a real rebuild. | Store stable semantic identity (including row/item/offer identity), only restore exact unique match, otherwise set safe close/back or defined same control; preserve scroll. |
| Medium | Pure actual `U:plotList` accepted a subsequent generation7/owner11 row after generation8/owner12; `U:viewPlot` correctly rejected the stale row directly. The central raw public list is also retained separately for physical visit selection. Reliable ordered normal remote reduces probability, but out-of-order/late list input can display outdated ownership. | Per-slot generation/revision monotonic protection in both view model and central accepted list; never revive old owner. Keep current complete six-plot list, clear only on new canonical generation/session. |
| Low edge device | Standard safe logical touch sizes 320×568, 360×640, 390×844, 640×360, 720×320, 844×390, 1024×600 produced no overlaps among tested active flight buttons. Tiny effective 280×240 reported primary 24×54 and seven overlapping button pairs; 320×300 three overlaps. | Device-safe compact alternate input controls/scale for tiny effective root. This is limited small window/split-screen edge, not a claim normal phone layouts fail. |
| Low consistency | UI compatibility helpers use specimen's base SizeClass; actual `AquariumRules.ApplyOwner`/profile validation use `Catalog.SchoolBestSize` from count/histogram. Current schoolable Pebblefin fits starter tank even large, so not a reproduced wrong current action. | Use same canonical school-best compatibility helper in every exhibit view/tutorial recommendation, avoid future roster mismatch. |

The concerns above are pre-remediation observations. UI and central owners
were sent repro details; their final independent regressions should retain
the corresponding cases. The scratch diagnostic faithfully executed actual
`U`, `L`, and `Views.render` with a bounded engine-shaped GUI/pivot
adapter for source allocation counts; focus collision used real native
Lune GUI Instances.

## Cleared hypotheses / validated boundaries

* Initial suspicion of unconditional four-Hz modal reconstruction was
  disproved after reviewing the entire actual client loop: a 0.25s physical
  context heartbeat computes a semantic key and only forwards on change.
  Controller may still defensively suppress duplicate direct contexts, but
  the current production boot does not rebuild every tick.
* Wide Garage view **includes** a dedicated same-request retry row; compact
  view has a generic pending request panel. Actual preview clone/drag
  connections explicitly clean up on modal rebuild, close and crash.
* Garage is a UI button/carousel, not a physical AquaForge requirement.
  Both UI `canOwnerAction` and actual server `Context.Authorize` gate
  refits/purchases on docked state and shared harbor bounds (which include
  the six plots), not proximity to Forge. Server reconfirms owner, lease,
  generation, dock status and actual inventory/loadout/price requirements.
* ApexHall's apparent Boss requirement fallback in Build menu is not a
  current blocked path: `bankSpecimens` directly unlocks ApexHall/tank
  on the confirmed boss return milestone. Actual earned room/optional tank
  pads use private authoritative catalog/requirements with exact price and
  separately validated physical ownership/proximity. No auto-spend from
  standing on a pad.
* Crash modal uses the actual durable escrow identity, exact quote, count,
  mass and balance flag; matching Docked carrier pending state is required.
  Pending request reuses identical ID/sequence, no client debit or cargo
  restoration. Server confirms actual escrow and generation. Normal launch
  and modal actions blocked until confirmed recovery state clears.
* Actual capture view requires accepted expedition/session and monotonic
  time; vehicle/profile owner/generation/revision and event session checks
  exist. Capture/cargo display uses confirmed receipt and mass/capacity,
  no fabricated collection. Direct public visit model strips private
  records and rejects older same-view generation/revision.
* Native Lune actual UI Theme constructors: panels, text labels, code-native
  icons, bars, scrolling frame and ScreenGui safe-area properties all
  accepted. Full button constructor reaches Lune's engine-signal limitation
  (`SelectionGained` unavailable offline), not a Roblox API error:
  [GuiObject](https://create.roblox.com/docs/reference/engine/classes/GuiObject)
  officially defines SelectionGained/SelectionLost/Interactable and
  [GuiButton](https://create.roblox.com/docs/reference/engine/classes/GuiButton)
  defines pointer/touch/gamepad Activated. This is why actual Studio
  input/focus/gesture validation remains mandatory.
* UI gamepad, touch and keyboard distinct input paths release held
  locomotion/tether/control on modal/device/focus changes. Mode gates block
  stale combat requests after crash; server validates objectives, hit and
  ownership independently. No unsupported game UI art IDs were invented.

## Validation still required in Studio

Actual GUI rendering/physical touch gestures, keyboard and gamepad focus
with core-safe insets, 3D ViewportFrame model import and scaling, mobile
accessibility text-size/transparency, true focus transitions and scrolling
under real updates, full six-player dock/capture/return/owner UI loop,
actual device performance and asset/audio permissions. Offline native
property writes and model/path fixtures are not proof of the engine visuals.
