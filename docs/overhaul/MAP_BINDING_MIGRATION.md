# Map controls: additive profile migration and authority contract

This change is limited to the V1.2 shared 15-action PC binding catalogue and
profile reconciliation. The Map action defaults to **M**, and the ordinary
Menu defaults to **T**. The same existing owner-only remap/reset transaction
applies to Map (including the atomic two-key swap when a requested key is
already bound). Map presentation and the client input dispatcher are separate
UI-phase modules; they have no new economy or server movement authority.

## Migration rules

`AquariumCatalog.ReconcileBindings` accepts exactly one of these inputs:

- Absent entire historical `ControlBindings` field: current defaults.
- Complete old 14-action map with legal unique keys: copy every custom
  assignment. If the old default Menu is M, move only Menu to T, or the first
  free A–Z key if T is already bound. This leaves M available to Map.
  A custom Menu already assigned elsewhere is preserved. If a different
  action legitimately uses M, preserve that action and allocate Map the
  first unused A–Z key. Actual settings/hints must show the confirmed key.
- Complete valid 15-action map: copy unchanged. Migration is idempotent.

Unknown, missing individual, invalid, reserved, non-string, or duplicate key
assignments are rejected; malformed saved profiles are not silently reset.
There are 26 legal letters and only 14 previous bindings, so a validated old
map always has room for the new action. The deterministic fallback does not
require a reserved platform shortcut or an order-dependent table iteration.

`AquariumProfile.Reconcile` applies the above additive field migration in the
existing V1 → V2/legacy-store-safe sequence, inside the actual leased profile
flow. No new profile namespace, starter grant, Coins/XP or cosmetic reward,
receipt, specimen, cargo, purchase, entitlement, or server remote exists for
Map. Existing `Preferences`, gear, aquarium, collection, crash escrow, old
read-only migration archives and receipt history are untouched. New servers
accept both the exact old and current binding shape; current validation
requires the exact new 15-action shape. An older build with the former strict
14-action validator would reject the already migrated new shape instead of
writing over it; any rollback spanning this change would require compatible
reader support, not a silent save reset or data repair. No live save was
loaded or changed in this checkpoint.

## Offline evidence

```sh
../ocean_tools/lune run tests/test_aquarium_v12_map_binding_migration.luau
../ocean_tools/lune run tests/test_aquarium_v12_preferences_metrics.luau
```

The focused test covers the literal old production defaults, collision of T
and M, all 13 non-Menu actions that could previously own M, 300 fixed-seed
valid arbitrary old maps, new/default/reset, custom mapping preservation,
malformed/unknown/duplicate rejection, idempotent V1/V2 conversion, future
schema fail-closed, complete pure profile equality outside ControlBindings,
and actual memory-backed profile lease/service transactions. It exercises an
existing account with a real exhibited fish, banked sale, preferences, migration
archive and a current crash escrow; rejoin persists the new map without any
collection/quote/receipt drift. Valid paid recovery and exact Map remap
before-write and after-write failures reconcile once, reverse the same atomic
swap, preserve preferences, and survive release/rejoin/reset. Invalid persisted
controls deny admission with no write or starter regrant. Native Studio input,
actual device focus and real platform DataStore availability remain separate
acceptance gates.
