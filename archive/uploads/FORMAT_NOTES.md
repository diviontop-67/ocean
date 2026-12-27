# Archived upload records — format and provenance

These are historical diagnostic exports, not live permission state or
runtime configuration. No asset ownership or permission grant is inferred.

- `perms.raw.txt` is the byte-for-byte original `perms.json` export.
  SHA-256 `0e9f49378ea5eaa7670f9a7fe1c3a357b35e07d792151bb27db20b3853568115`.
  The original fails strict JSON at line 1 column 20,481; its physical line
  lengths are 20,480 / 21 / 20,480 / 0 / 91 bytes. Joining line breaks
  still gives trailing extra data. The only reachable historical copy is
  the same initial project import. Do not guess missing or malformed
  permission records or treat any parsed prefix as authoritative. For
  actual use, obtain a new authorized complete permission export and
  validate it as JSON separately; preserve this raw evidence unchanged.
- Root `_ocean_look_uploads.psv` (previously falsely labeled JSONL) is
  exactly six historical pipe-delimited records, nine fields per row,
  initial field `OK`; SHA-256
  `f41df0c812999524da182d9c5eb3017c3f47124f8e200ac3fa279f89c4bcc91c`.
- Root `_sky_v6_roblox_uploads.psv` is exactly four equivalent
  pipe-delimited historical records; SHA-256
  `dc7a35dcc58c9f120ee1af9cfab4ff203f31c461facb21a2620326239fb58300`.

The PSV files retain the exact original bytes and opaque archival fields;
no invented column semantics. The ocean-look asset ledger references the
corrected path. No runtime scripts, Studio sessions, or permissions were
changed by this archival hygiene repair.
