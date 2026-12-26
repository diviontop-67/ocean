# Tempest Tide v1.2 — creature encounters and capture contract

This documents the **new** submarine vertical slice. Legacy rod fishing, food and
old voyage/monster assets are not capture authority. All game entities and
control gadgets described here are fictional, non-lethal arcade interactions.

## Decisions (GDD §§4, 7–13, 16–24, 33–40)

| Requirement | Implementation |
|---|---|
| Six ordinary species, one boss | `CreatureCatalog` canonical uppercase IDs: PEBBLEFIN, DARTFIN, BRISTLEBACK, NEEDLEFIN, ANCHORJAW, GLOWGILL, MIREMAW. Aquarium catalog projects actual reward attributes; no second economy. Rootmaze stale text does not make marine Needlefin or Glowgill freshwater. |
| Living water and limited cost | 32 actual server-registry target slots from WorldConfig. Pebblefin groups use deterministic center + compact member offsets, distinct IDs. Decorative distant schools use legacy analytic math only, never a specimen. 10 Hz trusted authoritative step, bounded 128 registry and 36 nearby visual targets, six owners. |
| Fish identity | Immutable server-spawn ID; no client-created fish, species/rarity/quality/size, position, Guard or reward. Root authority checks actual water, range, focus, path, session and current specimen capacity. |
| Manual capture | Enter, Aim, Grab, Retrieve, Result/Miss. Actual GUPPY, MANTA, TORTOISE, KRAKEN root-local authored contact geometry. Closure tests moving target center against exactly shared ellipsoid at closure timestamp, then real LOS, species state and capacity. Center <= normalized squared radius .25 is Perfect, valid edge Secure, outside Miss. No RNG after contact. |
| Ship-specific identity | Guppy gentle precision claw + SteadyGrip guidance, Manta faster snap + predictive timing ring and single-use FlashSnap, Tortoise broad scoop + single school token counting only same-school real contained members + WideSweep, Kraken ordinary containment separate from boss tether. Actual trusted RoleScale changes only each frame's relevant behavior. |
| Timed aim window (latest user) | Actual accepted Enter starts immutable per-owner target deadline: Common 5–8s, Uncommon 7–12s, Rare 10–18s by species/device. No reset by cancel/alternate target/reconnect; exact visible countdown, last valid scheduled closure only, safe timeout with real fish escape and personal 8s cooldown/reacquire. Never cancels actual claimed/durable retrieval; separate boss phase timer. |
| Safe failed attempt | 1.25–1.6s reset depending device; no damage from miss. Visible non-damaging escape reaction. Actual telegraphed area or hold hit can interrupt DEPLOY only, never a claimed/secured specimen. Strong fish retaliate against actual provoking owner with normal warning/recovery. Abort releases unsealed attempt unless authenticated durable save pending or attached boss tether. Ordinary timeout/voluntary return preserve earlier confirmed pods. Actual Hull0 Crash sinks briefly, invalidates input and enters the separate exact-trip escrow contract below. |
| Target attacks | Passive Pebblefin; timed Dartfin lunge; Bristleback warning/burst/recovery; moving visible Needlefin water pulse; Anchorjaw Hold with sustained alternating accepted roll+surge and bounded timeout; Glowgill non-damaging flash/escape when bright light/fast approach; private MIREMAW sweep/mud/coil patterns. Shields receive actual damage before hull via submarine authority. |
| Nonlethal controls | Four *fictional game* effects, real equipped slot from leased Aquarium loadout with capacity/level checks. Bubble discrete burst/cooldown, Sonic bounded pulse/stagger, padded tether brief slow, Arc deliberate refreshed hold/heat. Guard zero creates a limited exposed state; Stagger interrupts, doesn't itself grant a catch. Stun resistance and bounded recovery; no PvP or creature death. |
| Boss | Strict actual Aquarium unlock gate, private Deep Grotto encounter plus audited arena. Two separate recovery/exposure plate windows, exact anchor offsets, two deliberate time-bounded game meter sequences, then manual containment in distinct large pod. AFK or ignoring danger cannot complete. Nondeath recall releases unfinished boss and banks earlier sealed ordinary pods; hull-death instead follows the exact-trip escrow choice. |
| Persistent award | Synchronous claim before any yield, same immutable server receipt held through SavePending, actual leased Aquarium acknowledgement, six-player contention resolves to one owner. Actual pod count/size/quality, one discovery, retry/reconnect receipt, dock unload and compatible exhibit. No fake success. |
| Independent pod/fish/mass capacity (latest user) | Actual frame count GUPPY 3/MANTA 2/TORTOISE 7/KRAKEN 2 + separate giant capsule. Canonical game weights use integer grams and fish/size/count, not client mass: 2/3/4.5/4/6/3.5 kg by ordinary species, 240 kg giant, .75/1/1.30 size. Ordinary default budgets 18/10/36/14 kg, giant 320 kg. Only real purchased PodRack increases both count and kg. Mixed-size scoop collects only mutually claimed actual school members fitting remaining weight; histogram sums real counts. Both capacity limits are revalidated in durable transaction. |
| Hull-death cargo escrow (latest user) | Exact server-issued unique expedition identity. Confirmed current-trip catches go to inaccessible durable CrashEscrow, not automatic unload, while previously stored/exhibited stock remains intact. An actual retrieved pre-death pending receipt must reconcile into that same trip before the quote; no stale success toast and no post-finalization receipt. The actual return dock gate blocks new trips until the explicit choice. Quote 10% of in-game wallet at preparation (round up; min 1 coin where cargo exists); no initial debit. Recover explicitly banks all current-trip escrow once, Leave removes only that trip with zero fee. Empty crash resolves without choice. MIREMAW permanent completion only on successfully banked/recovered giant; declined giant can retry. No real-money payment. |
| Controls and accessibility | Actual shared server phase, no direct client capture mode bypass. Explicit target selected by pointer/gamepad, no auto aim or automatic capture. Optional durable local AimAssist draws separate 12% larger dashed guide only; does not affect true volume, input or server outcome. Reduced-motion setting lowers cosmetic pose/effect amplitudes, not timing. |
| Presentation | Strict 21 real named skinned GLB imports (7 x near/mid/far); only explicit QA can use a clearly identified graybox fallback. Client LOD hysteresis, measured imported bone bases, distinct species/phase poses, server-confirmed bounded VFX, observer interest filters, real attachment pod/mount/retrieval positions. No assumed RBX asset IDs. |
| Events | Trusted active environment region/radius/signed world-Y/time: coarser Stormfront sonar display and modest cruise response, Silt Glowgill cue. Nearby actual eligible research sites and active event centers produce at most two clearly differentiated anonymous quantized special echoes before the unchanged real-fish scan. No precise positions, target IDs, fake FirstContact, random reward reroll, rarity shift or guaranteed overlapping boss. |
| Metrics | Local aggregate actual accepted Attempt/MiremawAttempt, Miss once, Success only durable receipt. Actual accepted-use gear proficiency batches; no raw client outcome or external telemetry. |

## Runtime mapping
- `ReplicatedStorage.SubcaptureShared`: CreatureCatalog, CaptureRules,
  CreatureRules, MiremawRules, ArcadeControlRules, CreatureMotion,
  CreatureVfxTiming, CreatureVfxClient, SubCaptureClient.
- `ServerScriptService.SubcaptureServer`: CreatureEncounterService,
  SubCaptureService, ArcadeControlService.
- Existing V12 bootstrap owns actual RemoteEvents: SubCaptureRequest,
  SubCaptureState, SubCaptureResult; no duplicate owner.
- `SubCaptureRequest` exact bounded per-action schema: SessionId, Sequence,
  Action, and only required action-specific fields. Sonar, Enter(TargetId),
  Aim(Aim Vector3 local), Grab(optional Aim), Cancel, Reel(Intent), Control
  (actual Slot1/2, deliberate Tap/Hold/Release, explicit TargetId except Release).
- Shared closure uses V12 runtime `+X starboard,+Y up,-Z forward`. Verified
  neutral full contact norm 14 GUPPY, 12 MANTA, 13 TORTOISE, 12 KRAKEN ordinary;
  boss separate 21-stud fictional tether window.
- `SubCaptureService:Handle(uid,payload)`, Step(uidList), Snapshot(uid),
  RemovePlayer(uid), OnCreatureHit(uid,generation,kind),
  VerifyAcceptedGearUse(uid,plotGeneration,itemId,amount,proof),
  FlushGearUse(uid), OnCrash(uid,generation,expeditionId), CrashCargoReady(uid,expeditionId),
  CanSettleRetrievedReceipt(uid,plotGeneration,frameId,receiptId,expeditionId),
  CanSettleCrashReceipt(uid,plotGeneration,frameId,receiptId,expeditionId),
  PendingExpeditionId(uid), MarkCrashResolved(uid,expeditionId). Inputs authenticated in bootstrap, actual stale lease
  rejected by movement/Aquarium state as well.
- Client `SubCaptureClient` chooses actual templates at
  ReplicatedStorage.TempestTide.V12.Templates.Creatures, explicitly selects
  visible IDs, sends only intent, renders server results. Required native
  attachment providers are GetControlOrigin and GetVehicleRoot/GetPodPose.
- Actual capture UI model consumes `Creatures`, selected target, `Volume`,
  `Phase`, `Target`, `Control.Slots/Effects`, `Hold`, `Tether`, `MantaTiming`,
  `Result`, sonar, exact deadline, occupied pod slots, fish count, kg used and
  capacity, plus structured `CargoWeightFull` detail. Local readiness is advisory only.
- Actual Aquarium SavePending remains sealed-exclusive, never duplicates. The
  central crash settlement waits the capture barrier before durable escrow;
  normal dock waits actual pending retrieval before unload. Finalized expedition
  tombstone rejects late acknowledgements; if an already banked ambiguous
  receipt is deliberately hidden by the tombstone, quarantine that immutable
  entity rather than releasing it for duplicate capture.
  Gear use immutable accepted activation batches (max five per durable
  transaction, same receipt/proof on retry). One use per actual deliberate
  activation, not per beam pulse or adjacent sonic target.
- Actual server `SearchLight` boolean action, movement lease GetControlIntent
  and ClearMovementModifier are owned by SubmarineSessionService.

## Abuse/failure review

| Path tested/reviewed | Boundary |
|---|---|
| Unowned/empty slot, invalid energy or level | leased owner GetEquippedGear and canonical GDD energy parity |
| NaN, long IDs, unexpected/price/Guard fields, invalid action, old session/sequence | cheap per-owner rate + exact schema, finite normalized vectors |
| Forged client contact, rear/outside/obstructed capture | current actual pose, selected registry target + closure volume + LOS |
| Race on target / school token | synchronous immutable claim, exact same receipt, no yield before claim |
| Ambiguous committed write / reconnect | same receipt replay, pending claim, durable status query, old unresolved/finalized ID quarantined not reassigned |
| Private boss owner leaves, admission disappears, or starts fresh trip | exact private expedition identity; unclaimed entity immediately removed, no inherited plate progress or exhausted registry; accepted exclusive pending receipt retained until outcome, then retired |
| Stale client expedition, invisible carrier and late ack | local capture UI/input only matching actual accepted active vehicle + world/owner/frame/expedition and current root; eager terminal cleanup, repeated current snapshots resync; exact solid world/Terrain LOS filter, monotonic same-trip acknowledgment |
| Late receipt after death escrow / stale decision | exact immutable expedition, central pending barrier, durable finalized tombstone, matching actual dock gate, explicit idempotent game-coin recovery or leave; no cross-owner recovery |
| Free pod slots but weight budget exhausted | canonical server mass, exact histogram, greedy actual members, revalidate at durable mutation; client never supplies weight |
| Indefinite stun/auto-capture | separate Guard/Stagger/recovery/immunity, manual capture still required |
| Malformed held action / no refresh | bounded rate, stale neutral intent, finite channel/hold expiry |
| Fake gear proficiency | private immutable actual-effect proof, bounded batch, leased atomic save |
| Client VFX/ambient/assist as authority | cosmetic only; server has no path reading them |
| Other players' public pod/impact visuals | actual replicated durable marker attrs, observer distance cap, no private profile exposure |

## Verification (headless/Lune, not Studio)
- `tests/test_v12_subcapture.luau`: 539 assertions (rotation, exact closure,
  Guard/Stagger timing, claims, moving target, LOS, invalid/stale, pending save,
  cancel and actual outcome records).
- `tests/test_v12_capture_aquarium_integration.luau`: 45 (actual AquariumService
  + ProfileStore, six-way contention, lost **after durable write** response,
  own receipt replay, foreign reject, unload/exhibit/visitor forecast).
- `tests/test_v12_miremaw_capture.luau`: 24 (actual world population, private
  eligibility, two actual manual plate sequences, AFK/snap failure, final
  containment only).
- `tests/test_v12_arcade_control.luau`: 40 (actual equipped starter + persistent
  proficiency, all fictional control profiles, charge/obstruction/refresh,
  spam and malformed requests, no automatic award).
- `tests/test_v12_capture_devices.luau`: 55 (all frame devices, ability and role
  scaling, actual same-school token, event scope/sonar, deterministic pose/VFX,
  optional guide does not expand authority).
- `tests/test_v12_creature_choreography.luau`: 23 (actual timed hold release,
  no chained damage, control interrupt, light discipline, miss recovery,
  preclosure interrupted but already claimed specimen protected).
- `tests/test_v12_capture_flight_endtoend.luau`: 93 (actual submarine session
  service, WorldConfig and real leased AquariumService, six profiles; actual
  held test-player flight inputs → sonar → moving target → manual capture →
  exact pod/mass → voluntary return/dock → living exhibit. Second trip true
  shield-first Hull0 Crash and bounded sink during lost-after-write receipt,
  waits exact pending barrier before escrow; 10% in-game quote, no automatic
  charge, no stale success, late duplicate rejected, no reboard; explicit
  Recover with lost acknowledgement deducts once. Third actual crash, explicit
  Leave removes only its new cargo for no fee; earlier exhibit/recovered stock
  and five other owners unaffected. Fourth trip adversarial normal-dock
  finalize before ambiguous capture acknowledgment, exact banked row remains
  while same creature is quarantined rather than available for duplicate
  ownership). Native assembly and backend are explicit
  deterministic test doubles, not native Studio play.
- `tests/test_v12_capture_mass_escrow_contract.luau`: 35 (mixed actual school
  selection fitting weight, exact histogram, free-slots-but-overweight deny,
  immutable expedition identity and pending barrier). Cross-domain actual
  `tests/test_aquarium_v12_cargo_crash.luau`: 151 (integer mass, actual leased
  durable escrow, rejoin, exact fee/leave, stale receipts/migration).
- `tests/test_v12_private_boss_lifecycle.luau`: 321 (100 sequential owner
  churn restores canonical 32 ordinary population, same UID / new expedition
  fresh boss, absent admission cleanup, actual accepted pending boss receipt
  retains exclusivity through departure then retires once).
- `tests/test_v12_capture_client_boundaries.luau`: 34 (whole actual client
  module with deterministic native-shaped environment, active exact trip/
  frame/world/owner/root guard, stale/early/late packet and ack, terminal
  cleanup, same solid filter as server, idle-pad remote budget, exact own/
  observer accepted VFX mount token and target-only fallback).
- `tests/test_v12_sonar_specials.luau`: 133 (actual canonical world, real research
  availability and actual environmental scheduler signed-Y cylinder, bounded
  anonymous special clues, no change to real fish proof, wrong/locked/completed/
  distant/stale/foreign suppression).
- `tests/test_v12_timed_capture_windows.luau`: 59 (actual deadline/non-renewal, reconnect, real fish escape cooldown/reacquire, exact close boundary, other-owner claim safe, crash/pending immutable receipt and actual local timeout aggregate).
- Native client modules syntax/compile checked; actual imported fish body
  rendering, 21 verified revised GLB imports, root pose/mesh/attachment mapping,
  remote VFX, mobile touch/gamepad, physical devices, published multiplayer
  and human fun/balance playtest remain required. No live place/data touched.

## Art checkpoint (not approved final)
The initial Pebblefin/Dartfin Blender outputs demonstrated three LODs,
lightweight skin, five loops, texturing/re-import and strict atlas bytes,
but the user rejected the simple mascot art direction. They are draft
checkpoints, **not a production visual-approval claim**. Once the script gate
freezes, adapt prior original authored marine models/anatomical rigs into the
user's more mature, organic stylized Abyss-inspired direction with a new color
and surface-detail pass, clear species-specific anatomy, source and actual
render/re-import QA. Do not assume a local GLB is an uploaded Roblox asset.
