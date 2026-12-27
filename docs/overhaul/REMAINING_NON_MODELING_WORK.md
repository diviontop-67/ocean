# Tempest Tide v1.2 — Remaining non-modeling work

**Scope:** What still needs to be implemented other than creating or revising 3D models and testing. This list excludes all modeling tasks and test plans. It distinguishes already implemented source systems from remaining production integration. The selected HUD is B (Premium Simulator); the ocean is the priority before completing the aquarium tycoon.

## 1. Ocean runtime integration and scripting — highest priority

- [ ] **Import and register the authored ocean assets.** Map the actual approved GLBs to the existing verified template contracts, assign correct names/pivots, bind real Roblox asset references and materials, and preserve the canonical markers. Never replace missing assets with invented IDs.
- [ ] **Make the detailed terrain physically truthful.** Integrate the candidate rock and cliff collision pieces with a compact spatial query for the canonical terrain. Ensure the same geometry constrains submarine movement, fish movement, sonar visibility, route planning, launches and event areas. Keep the intended open passages and separated freshwater/saltwater regions. Do not enable unverified collision candidates as if they were final.
- [ ] **Integrate terrain visuals and streaming.** Activate region/chunk-level near and lower-detail assets based on player distance, coordinate the new seafloor visuals with the existing authoritative floor and water presentation, and avoid duplicate collision/visual surfaces.
- [ ] **Wire dynamic decorative ocean life.** Finish integration of the actual animated jellyfish and existing ambient schools, with bounded mobile/desktop counts, safe habitat placement, offscreen update reduction, and cleanup. Decorative creatures must not create fake catchable encounters.
- [ ] **Attach environmental lighting to actual assets.** Integrate verified crystal emissive materials, a bounded pool of nearby glow lights, underwater optical effects, and the correct distance behavior. Keep the luminous reference look without flooding the entire cave in white light.
- [ ] **Wire the revised habitat and landmark art.** Preserve canonical spawn markers, docks, launch berths, research interactions, Saltglass gate, and map references when the approved art replaces the old visual placeholders.
- [ ] **Integrate the AquaPort surface hub.** Preserve the walkable route from each aquarium to the shared dock, actual NPC positions/interaction radii and real boarding/launch/return states. Use the revised player-facing AquaPort sign; keep internal keys compatible.

## 2. Submarine equipment, capture, and creature behavior scripting

- [ ] **Bind the two equipment slots for every submarine** to their approved visual attachment points, selected loadout, slot equip/unequip and accepted J/K or mobile attack actions. The two game equipment visuals must fit their own hull and not overlap the capture bay.
- [ ] **Complete the internal adaptive net visual driver.** The approved net must start hidden inside the hull, reveal/expand only during a real accepted capture, visibly enclose the fish, retract fully and close the hatch. Choose size using the existing authoritative specimen dimensions and submarine capacity. Keep the visual-only adapter separate from capture eligibility and rewards. Support exact optional imported moving nodes and cleanly fall back if unavailable.
- [ ] **Connect the final creature rigs to native motion.** Preserve scale, species-specific swimming behavior, tail/fin motion, and actual source movement rules while binding the new assets. Miremaw's extra articulated jaw, lure and weak-point visuals need explicit native presentation wiring.
- [ ] **Complete any approved new species integration.** Zebra angelfish is currently a separate verified visual candidate, not a registered collectible. If it is made catchable, explicitly define its habitat, rarity, size/capacity, discovery, economy and collection representation using existing validated systems. Do not add speculative rewards or new species automatically.
- [ ] **Maintain existing capture progression.** The server-side minigame, rarity timing, rewards, capacity and recovery code already exist; the remaining work is to connect the final visual sequence to accepted outcomes and preserve rejection/cancel/escape states.
- [ ] **Wire the final visuals into the submarine dealer and loadout menu.** Actual display previews, stats and current equipped slot state must remain truthful, with compatible or empty slots accurately shown.

## 3. UI, graphics (GFX), and player feedback

- [ ] **Finish native integration of the selected Premium Simulator HUD.** Source and focused/full regression are already completed; bind the approved high-resolution icons through actual authorized assets or the verified local fallback. No made-up image asset IDs.
- [ ] **Use the final model artwork for collection cards.** Refresh the fish index, aquarium collection, expedition cargo, specimen details, locked silhouettes and rarity treatments from the final approved fish, not obsolete illustrations. Keep image-first scrolling galleries and truthful specimen state.
- [ ] **Update the remaining UI art to the selected visual language.** Align all supported menus, garage/dealer, journal, expedition results, aquarium management, quests and crew/lobby screens with B's typography, spacing, crisp icon design and compact panels. Do not add features the game does not have.
- [ ] **Finish full gameplay-state presentation.** Distinct immediate feedback for sonar, damage/shield, captures, escape, cargo full, repair/return, event participation and actual rewards. No gratuitous permanent text, false rarity/identity disclosure, duplicate action buttons or unnecessary UI.
- [ ] **Consistent graphics for hub interactions.** Ensure shop/name signage, clear NPC interaction prompts, actual transaction result states, accessible touch interactions and landscape controls are coherent with the low-poly world.
- [ ] **Finish first-time onboarding presentation.** Keep contextual boarding/sonar/capture/dock instructions short, correct and cancellable; show only at the relevant state.

## 4. Animation and visual effects (VFX)

- [ ] **Native animation binding:** import and bind the actual authored fish clips/bones, submarine rig poses and adaptive capture sequence using appropriate native Roblox animation or procedural pose playback. No claim of native animation until it is connected.
- [ ] **Submarine motion presentation:** finish tying thruster visual emitters, visible prop/pod motion, banking/roll, damage or ability effects, and clean docking/launch transitions to actual vehicle states. Keep camera and effects readable on mobile.
- [ ] **Capture sequence polish:** visible claw approach, fish containment, expandable woven net, retraction, closing hatch, cargo confirmation, abort/escape reset and cleanup.
- [ ] **Miremaw encounter presentation:** actual head/jaw/lure and weak-point cues, threatening movement/attack telegraphs and escapable phase feedback. Do not depict an unimplemented literal surface breach or jaw-clamp mechanic as finished.
- [ ] **Water/environment presentation:** source storm/silt/whirlpool/underwater optical systems exist; connect final environment materials and VFX anchors, visible water transition, local storm tint/lightning, bubbles, caustics and crystal glow to real gameplay locations.
- [ ] **Ambient motion:** kelp/reef motion, school fish and atmospheric creatures, distant motion and wet/underwater depth cues, with bounded update costs.
- [ ] **Effects and notification polish:** consistent discovery, acquisition, selection, reward and failure animations, using clearly differentiated visual cues rather than exaggerated clutter.

## 5. Audio

- [ ] **Final audio integration:** tie existing selected sound/music banks to approved final world regions, underwater ambient life, weather, vehicle motions and gameplay actions. Preserve the authentic selected audio manifest.
- [ ] **Complete event-specific sound cues as needed:** capture deploy/handoff/retraction, hatch, damage/shield, sonar, docking and emergency states, creature presence, aquarium/hub interaction and reward feedback.
- [ ] **Mix and spatial placement:** prioritize important gameplay cues, keep underwater ambiguity purposeful, separate ambient vs foreground sounds, and make user audio settings apply correctly. Any genuinely missing audio should be original or authorized.

## 6. Aquarium tycoon — software/integration after the ocean

- [ ] **Connect the final aquarium presentation to existing authoritative systems:** actual build/decorate actions, room and tank management, specimen exhibit/sell, compatibility, income, visitor presentation and prestige/expansion.
- [ ] **Complete any remaining aquarium-specific UI and interaction polish:** inventory, gallery, selection, confirmations, actual costs, empty/full states, and public visits.
- [ ] **Tie underwater-to-aquarium loop together:** expedition results, verified specimen unloading, exhibit/sale transitions, actual aquarium display, future expeditions and owned submarine access.
- [ ] **Review supported progression/content balance:** existing save/recovery, quests, research and retention mechanics are implemented. Consolidate any outstanding experience polish and content balance without inventing new unsupported systems.

## 7. Performance, deployment and release preparation (implementation only)

- [ ] **Final asset registry and import manifests:** reconcile exact source hashes, actual authored template names, approved asset references, optional fallback behavior, and real distribution ownership. Keep superseded review models out of production.
- [ ] **Implement optimized scene budgets:** chunk-level LOD, distance/visibility culling, bounded local lights/particles and animation updates; avoid loading all high-detail coast/terrain assets at once. The source performance milestone was already implemented; the new art must respect it.
- [ ] **Final source integration and packaging:** merge only approved, validated source changes from isolated workspaces, preserve the protected original asset history, and update deployment mappings for the new visual helpers.
- [ ] **Prepare the private Roblox experience for actual native asset imports** with the correct permissions and moderation workflows; no public publishing or invented imported asset references. Production release remains a separate explicit action.

## What is already implemented at source level

- Combined audit fixes and performance optimization are on the verified feature-branch history.
- The radial ocean geography, navigation, ecology and weather source passed the strict full gate (119 Luau, 16 Python).
- The selected Premium Simulator HUD source passed the full strict gate (121 Luau, 17 Python) and the approved desktop/mobile layouts remain pixel-identical to the chosen renders.
- Core submarine piloting, equipment actions, capture minigame, cargo, aquarium progression, save/recovery, multiplayer lobby, journal and collection logic exist. The highest remaining non-modeling work is **the native visual/asset integration and coherent gameplay presentation**, not starting these core systems from scratch.

**Recommended order:** ocean geometry/asset wiring → submarine and capture presentation → creature/ambient/VFX/audio wiring → final ocean HUD/GFX integration → fully connected aquarium tycoon → release preparation.
