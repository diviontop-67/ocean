# Fixed frame inventory (schema 3)

This is an abstract fictional game inventory change, not a change to game control effects, vehicle physics, energy costs, proficiency requirements, frame prices, or any ability tuning. Each owned frame automatically has two permanent included slots. Players choose a frame, not individual equipped items. The four classes are descriptive current archetypes, not balance bonuses.

| Frame | Class | Slot 1 | Slot 2 | Existing rank-I energy |
|---|---|---|---|---:|
| GUPPY-01 | Collector (starter collection, not maximum cargo) | Bubble Repeater | Bubble Repeater | 4 / 4 |
| MANTA-02 | Scout | Bubble Repeater | Sonic Disruptor | 5 / 6 |
| TORTOISE-03 | Defense (highest existing hull, also largest ordinary capacity) | Sonic Disruptor | Tether Harpoon | 7 / 8 |
| KRAKEN-04 | Attack (deep-pressure/giant specialist) | Tether Harpoon | Arc Lance | 9 / 10 |

## Existing accounts

A strict schema 1 -> 2 -> 3 reconciliation preserves all prior valid owned records, coins, frame and item progression, exact receipt history, and monotonic legacy gear serial. Before conversion, the exact old gear structure is validated. Reserve all compatible same-slot assignments, then reuse the best unassigned matching historical item by level, proficiency, stable ID. Only missing slots receive a deterministic new `FixedGear_<owner>_<frame>_<slot>` included identity; these do not consume or rewind legacy serials. A legacy account with the maximum 24 old items remains valid; at most eight exact frame-included identities can be added. Unused historical items remain in the owner inventory as archived/read-only, never deleted, sold, charged, or granted a refund silently. A newly acquired matching frame may automatically use an unused owned old item; assigned items are never moved between frames. A previously accepted server-only proficiency batch may settle for a still-owned archived item, exactly once. This preserves earned progression without implying archived items can now be independently equipped or upgraded.

A schema-3 mismatch fails closed; it does not trigger a fresh migration or reroll. A schema-2 server cannot reopen schema-3 data; mixed older/new server publishing must be intentionally handled by normal private test/deployment lifecycle. Do not bulk reset account storage or downgrade the saved schema.

## Authority and compatibility

- `GearCatalog.FixedLoadouts` is canonical and immutable. `Gear.Validate` enforces two exact types per owned frame, distinct IDs and global no-duplicate assignment, independently persisted exact frame/slot bindings even for reused legacy identities, exact included ID/owner/frame/slot, unchanged energy budgets. `Gear.GetEquipped` checks the active frame and exact fixed type/identity from durable validated state; no client-supplied loadout is trusted.
- `BuyFrame` performs a single existing frame-price transaction and attaches both included items atomically. `SelectFrame` only selects an already-owned frame and does not create or move gear; existing cargo and docking gates remain. `UpgradeWeapon` may upgrade a fixed assigned item only, using unchanged existing requirements/prices. No separate item purchase.
- Old `BuyWeapon`, `EquipWeapon`, `RemoveWeapon` request shapes remain recognizable strictly to authenticate an exact closed historical receipt replay. Every fresh request returns `FixedLoadout` before authorization or datastore mutation. Unknown input shape/foreign admission remains rejected. Exact old receipt replay returns the stored immutable result/current owner snapshot, not a new purchase or equip effect. Gear Dealer exposes only fixed item upgrades, no retired action grant.
- Owner DTO retains `Inventory`, `Loadouts`, `Catalog`, and exact owned item IDs for existing native cosmetic/HUD paths. `FixedLoadout=true`, `FixedLoadouts[frameId]` gives canonical slot type metadata even for unowned frame preview. `Archived/Assigned/Upgradeable` presentation is read-only. `Role` and `RoleDescription` derive from the canonical frame catalog and frame requirements DTO, not persisted user-editable fields. No unowned item IDs or fabricated asset URIs.

Native Studio visual attachment/vehicle/merchant playtest and real DataStore rollout are separate from source fixture proofs. No real saved account or Roblox place was modified by these tests.
