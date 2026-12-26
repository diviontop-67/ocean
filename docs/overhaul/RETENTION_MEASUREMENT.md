# Tempest Tide v1.2 — meaningful return goals and measurement

This is a real local instrumentation implementation and a playtest plan, not a
claim of measured live retention. The existing redelivery/escrow/economy
authority remains the sole source of gameplay truth. The default runtime
continues to construct `GameplayMetrics.new({Now=now})`: no analytics-service
lookup, HTTP, remote, upload, publish, or extra persisted analytics fields.

## Primary research and what it means for this game

- [Roblox Creator Hub — Retention](https://create.roblox.com/docs/production/analytics/retention):
  use the platform's first-play cohorts on their correctly matured D1/D7/D30
  dates, then compare comparable release/cohort and acquisition/device groups.
  Missing immature D7/D30 points are not zero. Growth in day 7 comes from
  rewarding progression, goals and variety; day 30 also requires substantial
  endgame goals and reasons to return. Do not substitute server uptime,
  login stamps or local in-memory counters for these platform statistics.
- [Roblox Creator Hub — Onboarding](https://create.roblox.com/docs/production/game-design/onboarding):
  get a new player to the satisfying action quickly, measure actual progression
  drop-off and fix the specific blocker instead of adding distractions.
- [Roblox Creator Hub — Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)
  and [AnalyticsService API](https://create.roblox.com/docs/reference/engine/classes/AnalyticsService):
  onboarding is ordinal; a missing intermediate step is treated as reached if
  a later one is reported. Therefore only emit each consecutive real durable
  milestone, never infer steps from an inventory snapshot or proximity.
- [Roblox Creator Hub — Event types](https://create.roblox.com/docs/production/analytics/event-types),
  [Economy events](https://create.roblox.com/docs/production/analytics/economy-events)
  and [Custom fields](https://create.roblox.com/docs/production/analytics/custom-fields):
  instrument confirmed mutations, not attempts; named events must be stable
  and the number of dimensions bounded. Full transaction/player data is not
  needed for the immediate review. Do not turn on native telemetry without
  the owner's separate approval, appropriate platform configuration and a
  reviewed measurement plan.

## Actual first-session closed-loop measurement

`src/aquarium/GameplayMetrics.luau` already receives the existing actual
server callbacks from `SubmarineBootstrap.server.luau`. The following
ordered measurement is added, using only the **first real admission**
(descriptor `FirstVisit` from the idempotent acquired profile):

| Step | What the event means | Actual evidence |
|---|---|---|
| 1 — Admitted | First accepted first-time game visit | Verified acquisition and admitted owner |
| 2 — Departed | Boarded and entered the world | Accepted carrier Flight phase, valid generation |
| 3 — Secured | First real capture | Durable secured receipt, owner-bound exact expedition format, observed launched generation, actual pod location |
| 4 — Banked | Returned with that capture | Nonempty durable unload with matching specimen and exact expedition ID |
| 5 — Completed | First purposeful exhibit or sale | Successful owner transaction of a matched banked specimen; actual exhibited state or positive sale award plus removed specimen |

This chain is stricter than counting a click, failed capture, a return with
empty cargo, an old recovered pod, an unrelated fish, a duplicate/no-op
transaction, or just reaching a tutorial step. Crash resolution remains an
important separate existing metric, but escrow recovery is not misreported
as a normal first-loop unload. Subsequent legitimate captures in the same
first admission can complete the chain. The first session is not required to
contain a perfect first attempt.

The temporary per-admission proof retains at most 32 secured specimen IDs
and 16 launched generations solely for the receipt join. Duplicate action and
receipt callbacks use the existing bounded 50,000 acknowledgement ledger.
Only numeric aggregate counts/sums/maxima and the five stage/exit counts
leave the local metrics object: no names, IDs, profile data, target/position,
chat, device characteristics, session cross-tracking or raw receipts.
Candidate proof is cleared at completion/departure and teardown. The
bounds deliberately favor undercounting a pathological very long session
rather than inventing a completed step; test-run restart loses RAM metrics.
`FirstSessionSeconds` and `FirstLoopSeconds` are actual elapsed server
seconds capped at 24 hours; no tracking of a person's activity after exit.

Separate local aggregate counters retain actual first sonar milestone,
ordinary successful nonempty unload and specimen/fish totals, confirmed
first species discoveries, distinct Daily/Weekly/Monthly/Achievements/
Archived successful quest claims, and grouped archived reward count where
the durable receipt carries a valid `ClaimCount`. Existing counters for
encounters, actual damage, crash recovery, tutorial reach, sale/collection,
frame/room/utility purchases, daily-claim stamps and admission observations
remain available. These are counts, not rates and not independent players
across servers. Legacy `FirstCatchSeconds` means time since the admission
in which a profile with no prior indexed fish first secured a receipt;
it is not a whole-platform first-session time.

### Admission accrual versus collected income

The profile store already has server-side cap-limited accrual, an idempotent
same-token `AcquireEarned` acknowledgement, and plot admission
`OfflineEarned`. New `AdmissionWithAccrual` and
`AdmissionAccruedCoins` count only the actual positive acknowledged amount,
deduplicated within this server by accepted owner+plot+generation.
`ReturningAdmissionWithAccrual` excludes first-time admissions.
This is **unclaimed aquarium accrual processed at admission**, not necessarily
strictly all time spent offline, nor a wallet grant. Existing
`VisitorCoinsCollected` is the actual successful coin collection award.
Never sum these observations as separate created coins; an optional approved
collection multiplier belongs to the actual collection receipt, not another
award in this instrumentation.

### Native platform analytics adapter (disabled)

`GameplayMetrics.PlatformOnboarding` accepts future explicit
`Enabled=true`, a separately supplied real server `AnalyticsService`, and a
resolver returning the currently connected matching Player. It sends only
the actual Player plus fixed ordinal and fixed stage display name through
Roblox's documented `LogOnboardingFunnelStepEvent` API. It sends no custom
fields, receipt IDs, session IDs or arbitrary values. The default constructor
does not resolve or invoke it. An adapter failure or disconnected/unmatched
player suppresses all subsequent outbound steps for that funnel, preventing
the platform from backfilling an unsent step; local counters continue.
Headless tests used only a fake API to confirm explicit opt-in, correct
three-argument call, and the failure behavior. No engine or network telemetry
was invoked; do not wire the adapter into production until approved.

D1/D7/D30 retention remains a native Creator Hub cohort measurement, not
a feature of this local RAM snapshot. We retain the existing durable
`Day1Return` admission observation (a profile first-play UTC day + 1
condition); it is not denominator-normalized and must not be presented as
native retention. No new D7/D30 identifiers or fake percentages are stored.

## Design and balance review grounded in actual source

The Core loop is intentionally simple: leave the shared home island, catch
a fish, return to dock, choose an exhibit or sale, improve the collection
and ship. The next visit, the same collection is more attractive and has
earned simulational aquarium income. The existing seven-claim daily track
does not require consecutive visits; an absence must never reset permanent
unlocks, a collection, learned controls or earned rewards. Completed
unclaimed periodic rewards are available through the authoritative archived
quest claim path. No streak penalties, externally timed threats to a
collection, pressure notifications, or artificial limited-time collection
completion.

- **First visit:** one reachable Pebblefin in Sunlit Shelf (8-second capture
  window per canonical creature rules, not a promised total play time).
  Actual Guppy berth/region and control tutorial remain intact. A sale is
  immediately useful: Pebblefin base 40 coins, Dartfin 90; the standard fish
  value follows the preexisting size/quality economy rules. Exhibit instead
  creates ongoing simulated visitor income. A first actual exhibit awards
  aquarium XP; repeat/no-op assignment cannot create a second discovery.
  Aim for a first enjoyable loop in the first few minutes in native tests,
  but measure the actual distribution before claiming success.
- **First day / return:** explicit collection of actual cap-limited accrual,
  non-consecutive daily claim and optional short field journal. Starter's
  base ticket is 3 coins. With one standard fitting Pebblefin,
  3 appeal + 1 fitting point = 4 points, floor(4/3)=1 simulated visitor/min
  → 3 coins/min; at six-hour cap this is 1,080 unclaimed coins. Start wallet
  150, first daily stamp 25, ReefWing price 1,200. This means a successful
  new exhibitor can afford the first expansion after an ordinary absence,
  provided **real** aquarium level/other prerequisites are satisfied. A
  fitting standard Dartfin (7+1) alongside the Pebblefin gives 12 points,
  4 visitors/min, 12 coins/min, at most 4,320 base accrued coins in six
  hours. These are illustrative actual formulas for clean/no-decors/no-treat
  starter tanks, not guaranteed real-time earnings, native economy metrics,
  or independent additive rewards. Do not raise the cap merely to inflate
  logins; that would idle-skip the early coin decision.
- **Week/month:** source daily three banked ordinary fish; weekly 12 fish
  plus two distinct banked species and 75 simulated visitors; monthly
  30 banked ordinary fish, two distinct banked species, and a flexible
  aquarium alternative (250 simulated visitors or two displayed species).
  Guppy holds three ordinary pods: nominal 1/4/10 full 3-fish ordinary
  expeditions for the respective counts if each capture is successful,
  ordinary, individually banked, and the player does not abandon cargo.
  Different school capacity can lower later trip counts. Both common first
  species are accessible in Sunlit Shelf; deeper or salt-only species
  should never be required before their actual certificates. No grind
  assumed successful from a repeatable timer. The schedule and exact quest
  catalog are owned by the authoritative retention rules, not by metrics.
- **Long horizon:** varied habitat discovery, all compatible rooms/exhibits,
  the boss trophy and genuinely banked Miremaw before its advanced room,
  fleet roles/upgrades, long-term optional accreditation and safe scenery.
  Existing seven accreditation ranks escalate dramatically (coin prices
  18k→1.7b; ticket rates 18→2.7m) but demand real physical room, variety
  and cumulative visitor proof. These are provisional economy numbers;
  after ordinary progression, ticket multiplication can shorten cost
  barriers significantly. Test the standard and any approved multiplier path
  separately; don't secretly make base progression miserable. Prefer content
  satisfaction and diversity over granting extra passive coins by month.

## Release/player-loop QA

1. Native first-play six-player trial: use fresh profiles without prior
   indexed fish. Check admission, real boarding, successful capture, real
   return/unload, purposeful exhibit/sale; retry/cancel/crash/reconnect
   scenarios cannot invent a completion. Try keyboard, touch, gamepad and
   lower-end mobile. Verify the player learns income and the next objective
   without an intrusive purchase offer.
2. Native returning-player simulation/authorized test: actual profile
   checkpoint, cap-limited accrual over a controlled absent interval,
   one explicit collection, complete current daily/weekly/monthly goals,
   delayed archive claim, same-token ambiguous save retry, server restart
   and different plot generation. No lost earnable rewards or duplicate
   wallet grants.
3. Compare solo achievable choices and longer session goals: a first
   meaningful display or sale within the initial few minutes, replayable
   capture/collection choices, five-minute/15-minute/30-minute sessions,
   earned coin/XP pacing, all four fleet roles, late progression, meaningful
   habitat/variety discoveries. Record crash/recall and first-loop exit
   bottlenecks, not just time online.
4. Only for an authorized published test, read native Creator Hub cohorts
   when mature. Compare D1/D7/D30 separately from local test observations;
   evaluate first-loop conversion and playtime before adding additional
   features. Compare natural day/week/month patterns and comparable cohorts
   without manipulative login incentives. No raw identifier export is needed.

## Verification

- `tests/test_v12_retention_metrics.luau`: 370 checks of the actual durable
  ProfileStore/AquariumService new-player capture/return/exhibit proof,
  multiple candidates and duplicate/no-op/other-trip/owner/wrong-generation
  rejection, positive acknowledged accrual and distinct slot generations,
  grouped claims, time/exit/teardown, no exported IDs, explicit platform
  adapter fake call and failure suppression.
- Existing actual `test_aquarium_v12_preferences_metrics` (436),
  `test_aquarium_v12_lease_recovery` (83),
  `test_v12_timed_capture_windows` (59) and the executed central
  `test_submarine_v12_bootstrap_integration` (223/223) independently passed
  after correcting the server-only capture callback to supply the exact
  durable receipt as a third argument, without changing the client result
  DTO. The actual lost-acknowledgment→reconciled capture→normal dock→same
  specimen exhibit trace produced FirstLoop.Reached = [6, 1, 1, 1, 1]
  for the six admitted first-time owners and one completed first loop.
  The test also verifies actual income→upgrade→second launch and exact
  crash escrow/rejoin/recover. Final project-wide integration gate should
  be rerun after all retention feature owners freeze.
- Native Studio/mobile GPU, actual player cohort retention, and external
  telemetry are explicitly untested/deferred. The current implementation
  makes no claim of retention improvement until measured in a real cohort.
