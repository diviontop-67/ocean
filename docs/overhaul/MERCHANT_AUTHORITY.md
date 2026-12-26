# V1.2 island merchant-only upgrade access

Latest design: the garage and upgrade categories open only by interacting with real NPC salespeople, not a global upgrade menu. The six shared-island personal aquarium plots, existing inventory/animal management, actual durable transaction prices/earned progression and owned-data migration remain unchanged. No auto-spend, persisted merchant permission, new purchase prices or model assets are introduced by this authority pass.

## Canonical vendor/action contract

`src/aquarium/MerchantCatalog.luau` is the shared semantic action partition. `MerchantAccessService.luau` is server-only ephemeral permission, not a replacement economy. Actual context/remote/visual/UI wiring is owned by the corresponding runtime modules.

| MerchantId | Physical access | Allowed existing owner actions |
| --- | --- | --- |
| `FrameDealer` | Shared island submarine salesman | BuyFrame, SelectFrame |
| `FrameEngineer` | Shared island frame engineer | LevelFrame, PromoteFrame |
| `UtilityDealer` | Shared island utility specialist | BuyModule, EquipModule, RemoveModule |
| `GearDealer` | Shared island gear specialist (fictional game-only capture items) | BuyWeapon, EquipWeapon, RemoveWeapon, UpgradeWeapon |
| `AquariumContractor` | Owner's own physical aquarium plot contractor, exact slot and generation | BuyAccreditation, BuyRoom, BuyTank, RemoveTank, BuyDecoration, RotateDecoration, RemoveDecoration |

A merchant is one actual named NPC and authoritative interact marker. In production the native R15 merchant avatar must actually be present and ready; missing avatar is an honest unavailable/loading interaction, not an invisible substitute. The actual world/character context resolver checks the authoritative marker, current distance/obstruction and exact plot ownership; a neighboring contractor, former price pad, remote menu, dock or generic harbor presence is **not** a valid upgrade purchase route. Visual expansion pads remain discoverability/price cues, not an auto-purchase trigger. Ordinary non-upgrade animal exhibit/store/sell, owner register/treated animal, preferences, earned quests/daily rewards and explicit existing crash recovery retain their own physical/profile authority.

## Server-owned lease and remote contract

The central server creates the one scoped `MerchantOpen` intent route (`MerchantId`, `Generation` only). It authenticates the actual Player/current admitted owner and rebuilds authoritative context from living, unseated actor position, docked current vehicle, actual profile lease and exact plot generation. Request shape/enum and fixed-key rate limits are bounded. The client sends neither price nor owner, plot, marker coordinates, proximity proof, Coins or a granted permission. A visual ProximityPrompt or contextual Talk button requests the server grant; simply standing near the NPC cannot purchase.

- `MerchantCatalog.IsMerchant(id)`, `.RequiresOwnPlot(id)`, `.RequiredMerchant(action)` and `.CanInteract(id,ctx)` have one frozen shared mapping. `ctx` used for authority must be computed by the server, not supplied by the remote.
- `MerchantAccessService.new({Now=serverClock, Duration=90})`, `.Open(uid,gen,id,ctx)` validates current actor and exact `ctx.OwnerUserId`, `PlotId`, `Generation`, `Living`, `Docked`, `NearMerchantId` and owner plot for contractor. Successful Open creates or refreshes one ephemeral merchant lease; no spending or earning occurs.
- `.Authorize(uid,gen,action,ctx)` allows only exact matching current live category grant and actual current near context. Idle read/standing near cannot renew or open a lease. Valid near-category activity refreshes inactivity, not unrelated requests. Wrong merchant, expired grant, departed marker, dead/undocked player, invalid clock or context, changed plot/generation all fail closed for new purchases. `Close` on carrier phase transition and `Remove` on release/disconnect prevent stale rejoin. Current plot ID binds even when numeric slot generations coincidentally match.
- `.Snapshot` produces only copied `{Generation, PlotId, Revision, NearMerchantId?, ActiveMerchantId?, MerchantExpiresAt?}`. Central `MerchantState` adds `WorldSessionId`, `OwnerUserId`, and `Accepted/Reason` only from the actual open outcome. UI must match accepted owner/session/plot/generation/revision and current proximity; explicit successful open only opens the corresponding vendor modal. Local prediction never grants purchase authority.
- The existing `AquariumService.ApplyOwner` continues to validate exact request sequence, action/payload keys, durable profile lease, actual price/requirements/balance/compatibility and idempotent receipt. A committed identical request can still return its previous receipt after departure, with no new spend or reward; a new action cannot use an old receipt or lease. The per-owner atomic transaction, no auto-spend, no neighbor mutation, no old data migration changes remain in force.

## Guided first upgrade

`AquariumRules.TutorialView` derives a single actual eligible target: own `OwnAquariumContractor` for a genuinely affordable Reef Wing/available optional tank, `UtilityDealer` for compatible and affordable next module grade, or `FrameEngineer` only for a legal frame progression when applicable. Collect actual unclaimed Coins at `OwnRegister` if they close the affordability gap, else earn and sell fish through the normal expedition loop. Step completes from an actual paid/durable upgrade counter, not talking/opening a menu or buying a false goal. No `GarageButton` tutorial target, forced purchase, or wall of text.

## Exact scoped verification

- `test_v12_merchant_access.luau`: 219 real Luau checks, including six admitted independent owners; valid open+current purchase; no-open/near-only/wrong category, invalid request context, neighbor/foreign plot, stale generation/same generation different slot, deadline and death/dock/exit, immutable copied DTO, actual earned Coins and durable replay after walking away without a second debit, rejoin with retained paid upgrade but no stale lease, and affordable tutorial targets.
- `test_aquarium_v12_world_ui_integration.luau`: 621 checks using actual WorldBuilder named markers and actual UI model, genuine contractor opens, old pad/direct/foreign contractor purchase denial, actual earned Reef Wing/optional tank/decoration purchase, physical rotation/removal, exact visitor/neighbor isolation, late DeepDome saltwater choice and rejoin persistence. Native Lune engine-shaped QA fallback is not a published/in-Studio model import or real multiplayer playtest.
- Existing `test_aquarium_v12_tutorial_utilities.luau`: 717 checks pass, GDD earned utility/tank/daily track and data invariants unchanged. Additional actual central Bootstrap/native merchant avatar/UI and private Studio checks are separate domain gates before release. No live purchases, external services or persistent user data changed.
