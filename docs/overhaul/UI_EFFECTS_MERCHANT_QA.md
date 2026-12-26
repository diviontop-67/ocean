# Current V1.2 interface-effects and merchant integration QA

This checkpoint is active-source UI work and offline fixture evidence, not a live Roblox Studio screenshot or native asset publication. No new model art, final merchant avatar art, monetization, map or waypoint feature is included. The later comprehensive UI redesign remains separately queued.

## Visual effects

- Original code-native icon silhouettes (coin inlay, fish, build, medal, discovery gem, actual equipped control-tool symbol) retain text for meaning. No externally sourced UI textures or IDs.
- One semantic receipt seal replaces the formerly generic coin icon: actual capture/discovery, Coin earnings, expansion, frame or module change, accreditation. An earned Coin amount temporarily replaces the existing wallet income subtitle; it never modifies the economy or adds another persistent widget.
- Routine actions use a single short bounded press tween and one owned tween per node. A real major receipt gets a brief in-badge gleam and rim accent. Reduced motion stops/reset tweens and retains static text and badge. No full-screen flashes, looped reward animation, or reward before server confirmation.
- Actual shield-only loss highlights the shield, not the hull label; real hull damage and low hull retain distinct text/red feedback. No new damage prediction, server state, or permanent HUD clutter.
- Existing original title remains unchanged. Showroom previews continue to use actual authored vehicle assets with carousel and side stats, not placeholder model reconstruction. Current model visuals are drafts pending the separate modeling phase.

## NPC merchant routes

`OverhaulUIModel` consumes the shared `AquariumShared.MerchantCatalog` action partition. User can open the read-only merchant directory or follow a Builder route without buying; physical expansion pads can show their authored price but do not authorize spending. Talk is allowed only for locally observed current nearby merchant; missing actual R15 merchant visual readiness gets a disabled `MERCHANT LOADING` cue. Actual transaction authorization lives on the server, not in UI.

- `FrameDealer`: submarine purchase/select only.
- `FrameEngineer`: level/rank only.
- `UtilityDealer`: utility modules buy/equip/remove only.
- `GearDealer`: actual control gear buy/equip/remove/upgrade only.
- Own `AquariumContractor`: rooms, tanks, decoration placement/rotation/removal and accreditation only.

The UI sends `Actions.openMerchant(id)` through `MerchantOpen` only on explicit context Talk. `applyMerchantState(dto)` validates exact world, owner, admitted plot ID + generation and monotonic revision; it opens the corresponding UI only after the accepted lease arrives, matches the still-pending user action, and current local physical context agrees. Walking out, expired/revoked leases, changed plot identity, crash or undock close the relevant panel and deny mutations locally. Server independently revalidates context/lease for each actual transaction. Pending durable retries retain their immutable request ID; no new spend while away from the appropriate merchant.

Tutorial uses one exact pre-existing arrow/control highlight, including `OwnAquariumContractor`, `UtilityDealer`, `FrameEngineer`, and `OwnRegister` fallback. The actual eligible first module is selected from the same compatibility/grade/price rules as the server, not an invented unlock. Menus preserve unrelated nonupgrade inventory, aquarium care/sale, quest, settings and other read-only navigation.

## Verification

Use `../ocean_tools/lune run tests/test_overhaul_v12_ui.luau` from the isolated overhaul checkout and `../ocean_tools/lune run tools/overhaul_ui_fixture/render_fixture.luau`, followed by `python tools/overhaul_ui_fixture/render_fixture.py`.

- Latest pure UI policy/layout: 27,147 actual checks (11 screen sizes, three input modes, existing gameplay/recovery/transaction assertions plus strict same-category lease, plot/world/generation/revision, pad and menu bypass, expiry, unavailable merchant, and tutorial routing).
- Latest actual production-widget callback harness: 132 checks; 35 serialized native-shaped view fixtures. Includes pending no award, actual `AquariumRules` receipt states, duplicate rejection, shield/hull effects, direct/near-only dealer denial, explicit talk/ack, category separation, leaving/revoke, and existing input/capture/cargo/crash/accessibility/SFX callback tests.
- Cross-agent actual world/economy/UI merchant integration: 621 checks reported in same checkout, includes real contractor marker, lease and canonical decoration category. Root integrated gate remains the final release proof.
- Preview files: `assets/previews/overhaul_ui/reward_coin_confirmed.png`, `reward_new_species.png`, `reward_hull_damage.png`, `garage_manta.png`, `merchant_frame_engineer.png`, `merchant_utility_specialist.png`, `merchant_gear_specialist.png`, `merchant_directory.png`, `tutorial_08_merchant_approach.png`. These are headless source-driven widget renderings with an illustrative world background, not Studio captures. Actual model preview art in the renderer is from the project's current GLBs.
- The final native six-player R15 merchant placement/import, remote lifecycle on live clients, input focus, audio and visual checks on real touch/controller devices, and renderer-specific appearance remain pending. Production does not silently create or use an unverified placeholder salesperson: a missing approved native avatar blocks that merchant's interaction deliberately.

## Later UI phase (not implemented in this checkpoint)

Preserve the title's identity, dark premium marine interface, concise tutorial, and actual vehicle focus. Use the user's real interface reference for strong illustrated/contextual actions and readable reward hierarchy, not proprietary assets, visual clutter or promotion pressure. Abyss gameplay reference confirms compact circular survival/cargo and context-only capture UI; The Forge equipment screenshots confirm dark equipment cards and sparse world interaction; official Mech Arena Hangar reference confirms vehicle-first statistics and energy/role clarity. Full UI design will use actual source-backed previews for every primary screen, clear fixed prices, mobile controls/44px targets and readable contrast.

The proposed minimap is hidden by default, with explicit keyboard M toggle and accessible touch/gamepad affordance, and a map-to-full-chart action. M currently maps to Menu, so input binding/remap migration requires the coordinated next UI phase. A single optional local navigational waypoint should be clamped to actual known world bounds, with a minimal distance/direction arrow only while active and explicit clear/change; no hidden creature/loot spoilers or movement authority. This and monetization are not implemented here.
