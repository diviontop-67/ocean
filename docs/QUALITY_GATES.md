# Tempest Tide V1.2 source quality gates

Run `bash tools/validate.sh` from the repository root. Lune 0.11.0 and
Python 3.12+ are required. The source branch contains only V1.2 runtime
and relevant title/school dependencies; previous pirate-only tests and
asset manifests are preserved in the old commit/branch, not silently
skipped from this branch's active test count.

1. Repository hygiene and balanced Markdown fences.
2. Exact declarative deployment (all active sources, protected title/school
   dependencies, authoritative server visibility, seven actual entrypoints);
   source-only rig manifest recreation, retained title provenance.
3. Luau syntax compilation and optional static diagnostics.
4. Every applicable Python and Lune regression, including fake-only
   Studio bridge failure/identity checks and actual retained title preload/
   deterministic ambient school checks.

Optional: `V12_ASSET_ROOT=<authorized-full-art-checkout> bash tools/validate.sh`
adds a read-only actual GLB/skin/animation/vertex/texture/audio hash audit.
An offline pass does **not** prove native import, permissions, actual
Studio runtime, live persistence, publication or device performance. See
[native handoff](overhaul/NATIVE_IMPORT_HANDOFF.md).
