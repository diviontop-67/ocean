# Active Tempest Tide V1.2 handoff

This branch no longer deploys the pirate-sailing gameplay. The last complete
pre-cleanup source snapshot was `fe0872b277bcd0fef08d70f8b28a560c89745ff9`;
the original Ocean main (baseline `775b668a676547d565a650189e96033709c9849c`)
and historical assets remain in Git history, untouched by the branch cleanup.
Do not deploy or push to main.

## Working constraints
- Six owners, one spacious personal aquarium plot and one authoritative active
  submarine per owner, one shared harbor.
- V1.2-only declarative source mapping in `tools/v12_deployment_manifest.json`.
  Two retained title weather modules and two analytic school/manifest modules
  are explicit shared dependencies; no old sailing/fishing/underwater gameplay
  script is deployed.
- Keep original title board, pier, camera, loading, title sound and voyage
  admission. The only intended title hero replacements are new Guppy and
  aquarium models. Production template registry is
  `ReplicatedStorage.TempestTide.V12.Templates`.
- Source-first work is verified offline. Real art upload/permissions/native
  import, actual Studio/device/network/DataStore gameplay remain separate
  gates. No public game or asset upload/publish without authorization.
- Strict current-place/private-universe routing; guard original Ocean
  PlaceId and GameId. Use QA memory fixture only in a separate private editor
  test. Persisted actual data testing must use a separate authorized test
  experience.
- Actual old profile/fishing store migration remains read-only by
  `src/aquarium/LegacyMigration.luau`. Current V1.2 durability and crash
  recovery rules remain intact; no old source gameplay dependency is needed.

See [README](README.md), [source validation](docs/overhaul/SCRIPTING_VALIDATION.md),
[native handoff](docs/overhaul/NATIVE_IMPORT_HANDOFF.md), and the
[cleanup ledger](docs/overhaul/LEGACY_CLEANUP_MANIFEST.json). Run
`bash tools/validate.sh` before proposing a new commit. Do not run legacy
sync or upload shortcuts from archived documentation. Never force-push.
