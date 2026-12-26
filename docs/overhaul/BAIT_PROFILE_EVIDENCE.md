# Reusable bait recipes: durable unlock evidence

The server-only entry point is `AquariumService:GetBaitUnlocks(uid, generation)`.
It returns `nil` without a current, ready plot admission and an active
profile lease. Otherwise it returns a detached
`{ Recipes = { PEBBLEFIN = true, ... }, Revision = durableRevision }`.
Only the six ordinary species are possible. Pebblefin is the free starter
recipe; Miremaw has no recipe.

The source of truth for every other recipe is lifetime
`Quests.Achievements.Counters.BankedSpecies_<species>` evidence, created by
the existing normal unload or paid crash-recovery transaction. A capture
receipt, `FishIndex`, current sealed pod, unresolved escrow, declined crash
cargo, and recurring quest counts alone are not bank evidence. For profiles
from before those lifetime counters, a genuine Stored/Exhibited specimen
or `FirstExhibits[species] == true` is valid positive historical evidence.
An earlier sold fish with no surviving positive evidence is **not** inferred
from discovery; it can be earned again on a normal bank.

If an old Stored/Exhibited ordinary specimen is sold through the already
authenticated sale transaction, preserve its missing lifetime evidence
before removing the specimen row. This is evidence preservation, not a new
bank event. It does not add daily, weekly or monthly quest progress, XP,
Stars, or any sale reward beyond the existing receipt. It does not introduce
an independent write or schema migration. A rejected sale changes nothing.

The small recipe projection is derived only from a confirmed durable
profile revision and cached within that lease entry. The cache is not saved.
Each caller receives a detached map; a read does not clone the profile,
forecast income, perform a checkpoint, acquire or renew a lease, or call
DataStore. An ambiguous write after a genuine bank does not unlock the
recipe until the existing receipt reconciliation confirms that bank. Bait
deployment must still validate current actor, expedition and recipe in its
own server gameplay gate; this proof is never a grant from a client DTO.

Focused offline regression: `lune run tests/test_v12_bait_unlocks.luau`,
using actual AquariumService/ProfileStore and a deterministic in-memory
backend. Covers six independent admissions, durable normal bank including
lost acknowledgement, paid recovery and leave, base sale and legacy proof
preservation, rollover, release/rejoin, stale lease, maximum 1,000-specimen
collection, 2,500 repeated bounded reads, and detached result mutation.
No live account data, Roblox purchase, or Studio deployment was used.
