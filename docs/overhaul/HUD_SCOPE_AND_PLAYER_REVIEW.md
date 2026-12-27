# Tempest Tide complete HUD design checklist (owner scope)

The owner supplied a 35-screen title/feature checklist during design review, and explicitly asked not to inspect/copy the attached generic reference screenshots. Use titles and suggested elements as scope discovery; reconcile against actual implemented game/GDD and meaningful player needs. No UI for a feature that doesn't exist; don't blindly invent mechanics or expose private/hidden authoritative data. Use the standalone owner-provided mobile HUD ref, not the generic external checklist images. The owner wants bold playful clean typography, thick outlined colorful icons, consistent spacing/layout and a beautiful visible ocean. Keep existing title composition unless owner clearly changes that. Produce individual actual source-backed screenshots for important screens/states rather than a giant collage; do not present mock concepts as actual Studio.

## Latest mobile HUD requirements
- Landscape-only first; visible useful minimap as owner explicitly requested from standalone ref (supersedes old on-demand-only mobile). Click/touch map opens detailed true chart, click/tap yellow marker move, double-click/tap same removes; no huge waypoint sidebar. Actual player location/compass, genuine local signal/event data only. Consider desktop M access and a settings toggle if useful and not in conflict.
- Remove large Continue Voyage banner, top-left Tempest Tide logo and Rootmaze region/depth panel; no enormous permanent quest list. Essential depth/safety info in restrained contextual status/chart when useful.
- Transparent Health/Shield/Cargo status group: no enclosing background or outlined box; individual bars/icons/bold labels remain legible, show exact slots/weight, label Health not Hull.
- Large thumb-friendly Attack control about Roblox jump-button size, easy nearby capture action when ACTUALLY eligible; secondary gadget/sonar/ability buttons with distinctive icon/cooldown, no misleading fixed keyboard lettering on mobile. Capture remains genuine weaken/stabilize→skill minigame→physical net and claw animation→durable onboard fish, not instant capture or always-on redundant button.
- HUD no AI clutter. Ask of every element: is it necessary, would the player want it here, does it improve actual play? Strong original game visual identity, no copied game branding. Existing approved fish/curved shield icons and Garage layout remain reference.

## 35 titles to reconcile with source
1. Main underwater voyage HUD
2. Sonar scanning HUD
3. Creature detection HUD
4. Creature capture HUD
5. Gadget and weapon HUD (fictional arcade nonlethal control only)
6. Submarine damage and emergency HUD
7. Cargo and capacity HUD
8. Navigation map
9. Environmental event HUD
10. Event participation and rewards
11. Exploration objectives HUD
12. Expedition results screen
13. Specimen unloading and decisions
14. Submarine upgrade shop
15. Submarine fleet selection
16. Equipment and loadout screen
17. Main aquarium HUD
18. Aquarium building mode
19. Decoration mode
20. Tank and exhibit management
21. Aquarium visitor and income screen
22. Aquarium prestige and expansion
23. Creature collection catalogue
24. Individual creature details
25. Expedition journal and research
26. Quests and challenges
27. Multiplayer lobby
28. Crew HUD (six-player existing owner/sub model, don't imply shared carrier or fake activities)
29. Aquarium visiting and social HUD
30. Multiplayer contribution screen (actual existing reward proof only)
31. Main menu
32. Settings menu
33. Notification system
34. Tutorial and onboarding overlays
35. Achievements and milestone rewards

Checklist includes suggested optional fields; if absent or unneeded, leave out (e.g. do not fabricate creature names/rarity on unseen sonar contacts, live energy/cooldowns/repair options, premium currency, player data, team credit, visitor happiness, achievements or unlocks unless actually supported). Keep rarity/discovery and exact stats in appropriate collection/inspection/detail panels rather than cluttering main flight. Existing six-player lobby reliability/return fixes, exact capture and recovery, quest/pass policy, UI performance budget preserved. Existing current menu controls were intentionally hidden when unsupported; do not restore nonfunctional controls.

## 12 work packages, two coordinated batches of up to six concurrent workers
A1: main flight HUD layout, responsive landscape + desktop accessible input, status bars.
A2: sonar detection/radar/minimap, actual map and waypoints/region markers.
A3: larger combat/capture/ability input and visual state, skill and physical capture feedback.
A4: damage, emergency/crash recovery, cargo and safe onboarding notifications; actual eligibility.
A5: environmental events/objectives, journal/research/quest/achievement and contextual notices.
A6: independent player audit, responsive/states/visual parity/performance, exact actual screenshots.
B1: docking/expedition results, unload/sell/exhibit decision UX.
B2: Garage/fleet, upgrade shop, loadout (preserve approved vehicle-focused layout).
B3: aquarium main, build/decor, tank/exhibit UX.
B4: visitor/income/prestige/expansion, visitor social and collection/detail galleries.
B5: multiplayer lobby/crew/contribution only actual supported data, main menu/settings.
B6: global notifications, tutorials, achievements, component consistency and independent full UI review. 

Assign exact file ownership and integration boundaries when editing; build from actual production source, avoid conflicting monolithic Controller edits and preserve player authority. Review screen-by-screen against 35 titles with disposition implemented/merged-contextual/not supported, actual bound actions and device cases. This does not mean creating 35 separate redundant modals. Native Studio remains later as authorized; deliver actual source-backed desktop/mobile individual previews for major states, clearly label until native verified.


## Actual read-only scope mapping (against performance candidate)
29 supported screen concepts, five conditional/partial (3, 10, 12, 13, 28), one absent (30). Use existing actual routes instead of 35 permanent overlays:
- 1 flight Status/Controller; 2 accepted SonarReadyAt and timed anonymous echoes; 3 conditional real world visible selection/coarse scan (no omniscient names/rarity list); 4 Enter/Aim/Grab, real CHALLENGE and boss TETHER; 5 two actual equipped slots and ability cooldown, actual gear; 6 Health/Shield/crash recovery quote/actual dock; 7 current trip pods/kg inventory.
- 8 actual MapView/chart/waypoint and new mobile visible mini; 9 real phase/region/time and chart event; 10 conditional exact personal event completion and own quest/research rewards, not shared progress; 11 proof-driven contextual tutorial/guidance and Quests.
- 12 actual AquariumUnloadResult FishCount/Count/MassKg/UnloadedIds/CoinsAwarded/ExpeditionId/trophy; useful compact owner receipt card, do not invent duration/loot. 13 existing bank→stored collection Exhibit/Store/Sell; actual escrow Recover/Leave; do not force pre-bank sell/exhibit or create risk. 14 actual FrameDealer/Engineer/Utility/Gear/Contractor lease/quote; 15 approved 3D Hangar carousel; 16 actual equipment and utility slots/gear capacity.
- 17 aquarium mode own plot quick routes; 18 actual room/tank prerequisites; 19 unlocked deco sockets place/rotate/remove (not invented freeform builder); 20 compatible Tank/Animals detail/exhibit/store/treat/feature; 21 Register actual caps/base income/estimated visitor data; 22 AccreditationView tiers (not rebirth reset).
- 23 Fish Index discovered/unknown grid; 24 selected gallery card and actual specimen metadata; 25 Research actual sites/progress; 26 daily/weekly/monthly/archived Quests; 27 lobby public/invite accepted/reserved/ready real six seats; 28 conditional pre-voyage crew roster/host/invite/countdown, independent submarines in game no fake ship crew panel; 29 Plots visiting directory real read-only visitor route; 30 absent team contribution scoreboard/shared progression, skip (existing per-owner event completion retained).
- 31 approved title scene preserve; 32 actual durable controls/comfort/audio, hide unsupported settings; 33 receipt-bound feedback/actual safe alerts; 34 proof-driven concise single arrow/guidance; 35 actual Quests.Achievements and trophy claims, no duplicate screen if one existing panel suffices.

Wave1 authority constraints from actual source: sonar only accepted `SonarOrigin/SonarRange/ReadyAt` and at most8 bounded timed anonymous displayed echoes after ReturnAt before ExpiresAt; strip raw Rarity Hint/SpeciesId/Name and exact registry position, no map auto-target. Approximate sector/range only. Detection from actual visible selection/LOS; don't use registry CanSee as LOS or show offscreen exact fish arrows. Tutorial can point toward habitat/scan or selected visible target, not leak hidden fish. Two equipped actual slots with Ready/Cooling/Charge/Channel/Overheat/Empty, Heat/ReadyAt/intent exact; energy is loadout capacity/cost only (not live fuel). Attack large button invokes actual selected-slot Tap/Hold/Release against actual selected target and control context, no automatic success/aim or spam; capture large contextual button calls actual allowed Enter/Aim/Grab, actual server checks including kg/range/LOS; challenge only actual `ChallengeHold`/Cancel, timer strip as designed no fake numeric countdown or species/rarity; boss actual tether/roll+thrust. Show secured fish only from genuine durable receipt. Present existing rig gripper/retract honestly; current Guppy single claw, no literal finished dual-net animation until later actual authored model (still queued for modeling). `ReticleScreenPosition` not produced, use actual 3D device volume. No artificial live energy or invented cooldown percent.

### Actual next-wave design constraints
- Minimap local north-up circle, compact ~92px at720×320/640×360, ~110–120 at844×390, right-top safe-area aligned away from Attack/roll/right stick; tap expands true full chart, M also works. Render actual local geometry around actor (~120 studs) analytically clipped to circle, with real route clips/next-leg offscreen bearing, public landmarks, accepted event region intersections, and timed anonymous coarse sonar dots. No whole-world tiny rectangles, no exact unselected creature locations. Pooled fixed widget tree, ≤10Hz accepted state marker refresh, existing performance policy. Roblox UICorner does not clip descendants; avoid fake round mask or changing global ZIndex; implement conservative clipping.
- Retain both current stick/vertical controls and genuine capture/attack interaction. Primary Attack uses actual selected-slot control path; independent Capture when actual contextual CanEnter/CanGrab validated (optimistic client never claims guaranteed catch). Mobile≥72–88px main attack and ≥52–60 capture where reasonable, true secondary targets≥44px. Distinct current illustrated icon per equipped tool (avoid unneeded generic Attack art; may add one original impact/reticle only if needed). Current approved 40 icons and original icon SHA should remain unchanged or exact additive new icon handled with ledger.
- Current Bootstrap.onDock stale raw unload receipt path may arrive after newer session because old completion bool ignored; if adding expedition result summary, scope delivery exact current owner/admission/vehicle/trip and successful matched CompleteDockTransaction, don't alter durable grants; validate bounded duplicate handling and exact result/profile revisions on client. Compact confirmed nonempty Catch Delivered card, FishCount vs Count specimens (not interchangeable), MassKg, banked safe, real CoinsAwarded/trophy only when appropriate. Empty return no giant modal; existing admission recovered pods with nil trip may use exact separate scope, no invented duration/team XP. Actual DockBusy shows Saving/Unloading; no misleading owner action buttons while server gate disallows. Crash recovery remains exact fee/affordability and same request retry.
