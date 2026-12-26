# Tempest Tide v1.2 — development foundation checkpoint

> Historical review before the V1.2-only branch cleanup. The old mixed-deployment source, tests and asset paths are preserved at commit fe0872b; current setup is in [README](../../README.md) and [native handoff](NATIVE_IMPORT_HANDOFF.md). Do not use historical legacy deployment instructions.


Feature branch from `775b668a676547d565a650189e96033709c9849c`. Legacy is the default experience; the separate V1.2 test path is feature-flagged. This checkpoint contains the first audited gameplay and data foundations, not a release or complete playable place. It deliberately excludes draft art, private design references and local development tooling.

- New server-owned, six-axis submarine motion, input leases, safety and lifecycle; six independent player plots.
- New non-lethal arcade capture and creature state, real closure-time checks, one target per owner, persistence before award.
- Aquarium economy, room/tank compatibility, progression, leases, read-only legacy migration and deterministic six-owner tests.
- First responsive UI, title hero references and runtime bridge; separate client presentation vs server authority.
- Actual Studio import, animation setup, visual review, production playtest, and subsequent systems are pending. Never switch or publish production from this checkpoint.

Validation of the source snapshot: isolated code-only branch regression gate independently passed 76/76 Lune test files, 3/3 Python tests, 325 Luau files compiled with no syntax errors. The gate is offline, uses injected Roblox/data fixtures, and is not a Studio test. Actual script-only deployed-path enumeration checked 235 unique source destinations.
