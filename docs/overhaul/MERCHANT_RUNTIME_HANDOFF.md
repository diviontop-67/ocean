# Harbor merchants and contractor

The current V1.2 interaction design requires an actual NPC approach and
explicit Talk interaction before opening a purchase/upgrade panel. The
former unrestricted safe-harbor Garage purchase shortcut and direct
expansion-pad purchase route are removed. Existing physical expansion
pads remain visual previews, not spending triggers.

## Canonical exact categories

Source of truth: `src/aquarium/MerchantCatalog.luau`.

- FrameDealer: submarine catalog / purchase and selection.
- FrameEngineer: frame level and promotion.
- UtilityDealer: utility module purchase, equipment and removal.
- GearDealer: existing fictional capture-game gear ownership and upgrades.
- AquariumContractor: each own aquarium's room/tank/decor and accreditation
  purchase/configuration; no authorization in other players' plots.

Shared island vendor markers are `World.Merchants/<Id>/Interact` and the
actual own contractor is `World.Plots/<PlotId>/Markers/AquariumContractor`.
Their exact positions come from WorldConfig/WorldBuilder, not UI coordinates.
The current shared centers are (-88,6.3,-6), (-29,6.3,6), (29,6.3,-6),
(88,6.3,6) studs respectively. The contractor's plot-local (10,3,-36)
talk marker is in the real plot forecourt. VisitorAvatarFactory clones
actual independently validated R15 templates under the corresponding
vendor/plot parent as `MerchantAvatar_<Id>`, nonblocking. If templates
arrive late, mount listens for real readiness. Strict runtime requires
the genuine current R15 avatar and ready marker; absent/stale clone shows
Merchant Loading rather than allowing an invisible shop. Explicit Studio
QA alone permits actual marker tests before the approved native art pipeline.

## Network/authority

The new reliable RemoteEvents are in
`ReplicatedStorage.TempestTide.V12.Remotes`.

- `MerchantOpen` request contains **only** MerchantId and the actual
  currently admitted plot Generation. The server identifies the real
  authenticated sender, never reads client position, prices, owner keys,
  merchant proximity, or client-granted lease state.
- `MerchantState` is private owner-only accepted state or explicit open
  response: WorldSessionId, OwnerUserId, PlotId, Generation, Revision,
  NearMerchantId, ActiveMerchantId, MerchantExpiresAt, optional Accepted and
  Reason. The UI only opens the category on its pending explicit matching
  request and real local proximity; walking away, expiry, undock, owner
  generation change and disconnect revoke access. The merchant lease is
  ephemeral, not persisted or rewarded.
- Existing `AquariumAction` owns all actual purchases/configuration. Every
  eligible mutation rechecks exact living authenticated owner/lease,
  actual Docked and !DockBusy state, exact current plot and nearest vendor
  within 12 studs, and a clear ray to authoritative solid world geometry.
  MerchantAccessService requires the matching successful interaction;
  existing economy authority separately verifies prices, ownership,
  eligibility, request sequence and durable receipt. Replaying a prior
  committed receipt does not spend twice.

New source deployment rows: shared MerchantCatalog at
`game.ReplicatedStorage.AquariumShared.MerchantCatalog`; server-only
MerchantAccessService at
`game.ServerScriptService.AquariumServer.MerchantAccessService`.
No additional datastore, published model, unverified Roblox asset ID,
external permission, or original Ocean place deployment.

## Verification and remaining native proof

The actual native-shaped six-owner Bootstrap fixture runs the first
capture→dock→exhibit→earn→talk to UtilityDealer→pay for DriveFin→next
launch, and unchanged crash escrow/reconnect/recovery. It checks all four
shared and six own contractor markers, 12-stud radius, correct owner/plot
epoch, stale marker readiness without current R15 rejected, obstruction,
no-open/direct purchase denial, wrong-category purchase, malformed and
cross-owner request isolation, departure/reentry and actual undocked denial.

Offline regression does not prove live Roblox avatar service, native model
import, true physical collision, mobile tap/controller input or engine
performance. In the explicitly approved private Studio test later: ensure
all ten genuine NPCs appear, their avatar bodies never collide or obstruct
walkways, the exact tutorial arrow targets the correct NPC, the text is
concise, blocked/unmounted NPCs never transact, and six distinct users can
approach independently without editing each other's accounts.
