# Independent post-feature code review — v1.2 scripting

> Historical review before the V1.2-only branch cleanup. The old mixed-deployment source, tests and asset paths are preserved at commit fe0872b; current setup is in [README](../../README.md) and [native handoff](NATIVE_IMPORT_HANDOFF.md). Do not use historical legacy deployment instructions.


This is a source review of the new v1.2 experience and changed legacy/title/deployment boundary, not native Studio validation. The feature implementation was frozen before cross-domain analysis, and reproduced findings were routed to the actual source owner. A separate regression runs on the source-only publication snapshot.

## Scope and evidence

- All 12 aquarium modules: profile validation/migration, persistence and leasing, exact receipt, eligibility, private plots, weighted cargo, crash decision, upgrades, visitors, research/event and growth. See AQUARIUM_ECONOMY_ACCEPTANCE.md.
- All 12 capture modules: exact registry identity, species/zone/clock/visibility, capture/timeout, game-only creature interactions, owner and vehicle lease, delayed/duplicate receipt, client acceptance and cleanup. See SUBCAPTURE_FINAL_REVIEW.md.
- All 21 submarine modules: actual bootstrap, input/camera/movement/docking, exact crash and departure scope, bounds, DTOs; independently reviewed presentation rig, status, module-origin identity, aim, pods and Garage. See QC_MOVEMENT_CAPTURE_BOUNDARIES.md and UI_IMPLEMENTATION.md.
- All 17 world modules and actual server/client integration: native API lifecycle, navigation, authoring preflight, stream-in/out, culling, aquarium exhibits, effects, audio, rain/sky and event region ownership. See ../V12_WORLD_SCRIPTING_VALIDATION.md.
- All five UI modules and actual production widget/controller handlers: revision/identity, accessibility, modal state, exact transactional quotes, mobile input, collection pagination and semantic focus. See ../V12_INDEPENDENT_UI_REVIEW.md.
- Every modified legacy source entry point/title/menu/voyage config plus exact sync manifest and deployment guards. Source-only package includes provisional machine-readable rig interface fixtures needed for tests, not rejected draft model binaries.

## Reproduced findings and fixes

| Finding | Remediation and targeted evidence |
|---|---|
| Lost response on accepted capture + ordinary dock banked a fish and released the same animal for repeat capture | Exact immutable pending proof waits at normal dock; finalized target quarantined, no duplicate release. Actual lost-response dock/exit receipt tests and six-owner boot regression. |
| Old private boss persisted on departure, exhausting all 80 entity entries and carrying plate progress into a new trip | Remove unclaimed private owner boss; retain exclusive accepted receipt pending and retire on settlement, reset fresh trip. 100 sequential owners, actual registry returns to base32; 321 checks. |
| Network expiry and same stored lease token stranded owner or crash settlement | Exact UID/token/revision renewal, bounded retries/ambiguity, no overwriting another server token, exact normal/death intent stable until durable. 83 lease tests and central outage/rejoin fixture. |
| Old-trip profile/capture/public plot messages and mount origin could update UI or effects | Accepted owner/expedition/frame/sequence and physical carrier match; monotonic plot generation/revision including vacancy; exact opaque visual binding token and actual cue VehicleId. Client boundary and delayed-origin fixtures. |
| Invisible carrier obstructed client selection with clear authoritative world LOS | Actual solid world/Terrain visibility filter maintains physical occlusion. Actual client test. |
| Active Hold escape on gamepad mapped shoulders to gear, no roll | Active valid Hold lease takes priority; normal gear restored on expiry; controller tests. |
| Native epoch rejected by cosmetic status bounds; decorative sonar ignored comfort | Separate synchronized epoch validation; reduced-motion angle freeze/no jump. Actual Unix-time fixture 1.8e9 independently retested. |
| World ambience production pivot path recursively called itself; late texture/LOD/visitor/template paths failed | Native-shaped non-adapter PivotTo call once, bounded replication retry/rebind, missing/withdrawn texture restoration, same-revision visitor route and authored mesh preflight. World presentation tests. |
| Inventory created up to 1,000 simultaneous viewport previews; duplicate names focused unrelated action | Max12 actual previews/page; all items accessible via pagination; exact semantic focus or safe Close fallback. Actual production widget tests. |
| Failed paid crash action silently redrew mandatory choice | Show actual failure; retry exact pending ID or explicit retry after terminal reject; no optimistic debit. UI tests. |
| Snapshot hot path copied full private 1,000-fish collection each capture cadence | Minimal trusted server read; same exact capacity, kg, gear, ownership and visibility; no client grants. Six-owner offline CPU benchmark roughly32.76→2.93ms per snapshot group; 93 parity checks. Not native FPS. |
| New test baseplate could inherit legacy place IDs or directory; sync could select wrong Studio or start Play after partial edit | Current-place-only V1.2 routing/per-place namespace, explicit QA solo no published MemoryStore write, explicit private Studio identity before edits, old Ocean protected, exact source preflight, fail closed on partial edit, truthful admission reason. Private routing20 + legacy lobby59 and mock sync guard tests. |

One remaining documented Stormfront visual gap was completed before the final snapshot: above-water local sky/cloud darkening, region-aware rain, and existing surface crest reinforcement, bounded mobile/comfort budgets and exact restore on exit. The independent world review retested it, preserving actual event/gameplay authority.

## Remaining native acceptance, not hidden failures

- Real Studio imports, published asset IDs and permissions, native avatar appearance, collisions/animation, shaders, sound playback, actual mobile/gamepad comfort, hardware FPS/memory, multiplayer latency and human play remain separate required checks. Offline fixtures use actual Luau modules and native-shaped instances where possible, with explicitly documented adapters for unavailable engine behavior and memory persistence.
- Original visual drafts are provisional; source-only branch provides rig interface JSON to reproduce tests, not art approval. Regenerate actual interface manifests against final models.
- Combined hard server/backend failure before any durable death write cannot prove the lost in-memory event. Normal disconnect, delayed response, orderly shutdown, restored same-token expiry and competing-token fencing are exercised.
- Exceptionally long-lived single servers retain bounded 10,000 capture/20,000 server operation receipt registries. They refuse excess instead of unsafely forgetting receipt identity. A replay-safe future server lifecycle/retirement strategy requires production telemetry, not lossy eviction.
- Static diagnostics are triaged and parse errors must be zero. The dynamic loader/engine fixture and original code are not claimed strictly type-clean.

## Release gate

Separate publisher checkout must pass full validation, exact offline deployment map and static diagnostic review, with source/interface hashes matching the reviewed working copy. Commit only afterward; no main-branch push or public Roblox publishing follows from offline success.

### Final validation checkpoint

The frozen source-only checkout independently compiled 398 Luau files, passed all four Python suites and 117 of 118 Luau suites in its initial full gate. The one failed fixture extracted MenuBootLoader code without its newly factored admission-message helper (a fixture-only issue). The corrected exact-source loading fixture passed 9 assertions, including the full-island reason; direct admission copy and 27,006 UI assertions also passed. Production source had no semantic edits after the full run, only a trailing-whitespace cleanup. The exact 270-destination map, source/interface hashes and staged diff checks pass. A complete clean rerun is reserved before remote push. Mapped Luau LSP reported zero SyntaxError; remaining original and dynamic/type-inference diagnostics are intentionally reported, not called a strict-type pass.
