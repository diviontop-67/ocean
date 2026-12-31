# Tempest Tide V1.2 source quality gates

Run `bash tools/validate.sh` from the repository root. Lune 0.11.0 and
Python 3.12+ are required. Install the pinned Python dependencies with
python -m pip install -r requirements-test.txt in that interpreter; ffmpeg
must also be available for audio-source validation. On Windows use Git Bash
(not a WSL launcher) with native Windows Python/Lune paths. Default timeout
budgets are 300 seconds per Python or Lune test; timeouts remain failures.
Slow local machines may explicitly set positive LUNE_TEST_TIMEOUT or
PY_TEST_TIMEOUT; CI still has its independent job deadline. The shell gate
requires an existing GNU coreutils timeout command (native Git Bash or
GNU coreutils on Linux; prefixed gtimeout also works). A missing or
incompatible timeout utility, including the Windows system TIMEOUT
command, fails clearly instead of running tests with no time bound. A
timed-out child receives a hard-stop signal after a five-second cleanup
grace if it ignores the initial timeout signal. No prerequisite is
installed by the gate. The source branch contains only V1.2 runtime
and relevant title/school dependencies; previous pirate-only tests and
asset manifests are preserved in the old commit/branch, not silently
skipped from this branch's active test count.

1. Repository hygiene and balanced Markdown fences.
2. Exact declarative deployment (all active sources, protected title/school
   dependencies, authoritative server visibility, seven actual entrypoints);
   source-only rig manifest recreation, retained title provenance.
3. Compile every Luau file under src, tests and tools via an independent Python file inventory and checked nonempty source set. Missing, unreadable or empty required trees fail the gate. Run the pinned
   Roblox-aware analyzer with the exact manifest-derived deployment source map
   (mandatory in CI; optional only for a local development run).
4. Every applicable Python and Lune regression, including fake-only
   Studio bridge failure/identity checks and actual retained title preload/
   deterministic ambient school checks.

Optional: `V12_ASSET_ROOT=<authorized-full-art-checkout> bash tools/validate.sh`
adds a read-only actual GLB/skin/animation/vertex/texture/audio hash audit.
An offline pass does **not** prove native import, permissions, actual
Studio runtime, live persistence, publication or device performance. See
[native handoff](overhaul/NATIVE_IMPORT_HANDOFF.md).

## Static analyzer policy

CI installs official [Lune 0.11.0](https://github.com/lune-org/lune/releases/tag/v0.11.0)
and [Luau LSP 1.70.1](https://github.com/JohnnyMorganz/luau-lsp/releases/tag/1.70.1)
Linux release archives with their exact verified SHA-256 digests. It also
downloads the Roblox definitions at the immutable analyzer release commit
[`0382dc76ca9b73df3c8e7c9cd85a8dd493cbd0ae`](https://github.com/JohnnyMorganz/luau-lsp/tree/0382dc76ca9b73df3c8e7c9cd85a8dd493cbd0ae/scripts)
and validates definitions SHA-256
`2857efa8245485f8c25c19c018ee1ef9b46afab4efd2ea70fc3257cd3faf7080`.
The gate verifies the analyzer version/definition bytes before analysis.

For a local installation use the same binaries and definitions; for example:

```sh
LUNE_BIN=/path/to/lune LUAU_LSP_BIN=/path/to/luau-lsp \
LUAU_DEFINITIONS_PATH=/path/to/globalTypes_1.70.1.d.luau \
LUAU_LSP_REQUIRED=1 bash tools/validate.sh
```

The definition file may also be placed next to the analyzer with the
filename shown above. Set `LUAU_LSP_LOG_DIR` to retain both raw analyzer
logs and the generated source map. Local `SKIP_LUAU_LSP=1` (or an absent
optional local analyzer) explicitly skips analysis; this is **not** release
sign-off. CI sets `LUAU_LSP_REQUIRED=1` and cannot skip.

`check_luau_diagnostics.py` obtains an exact source map through the
actual private deployment auditor, with Roblox platform mode and explicit
source sets. Runtime `src` and headless `tests/tools` diagnostics are tracked
separately; repeated transitive diagnostics across invocations are not
double-counted. The reviewed baseline in `tools/luau_lsp_baseline.json`
comes from exact audited commit
`86d41a74a97d5fcd1d7da7a20e5c5474eda33da3`, excluding the two corrected
undeclared fixture globals and associated obsolete shadow warning (167
production and 449 fixture diagnostic occurrences in the exact invocation).
Baseline entries identify repo-relative file, category, full diagnostic
message and occurrence count; moved source lines and checkout roots are
normalized. A lower overall count cannot hide an unrelated new diagnostic. Stale baseline
occurrences are reported for review. In addition, the separate exact measured
production-site supplement records only still-present blocking diagnostics
at dfc894fa6bbfcaff68958b5cb747b22d36459637 (93 site signatures, 97 occurrences,
measured from pinned analyzer logs; no expanded historical allowance).
It hashes the source line and indentation-relative diagnostic column, not
absolute line numbers. A new same-message warning elsewhere, including a
reappearing stale signature, cannot spend an unrelated production-site
budget. The separate fixture-site supplement records 59 already-reviewed
blocking occurrences at the exact verified 8aa25a9e651630c1492b22dc92bd9723620894ae
checkpoint, from the pinned analyzer logs; its counts can never exceed
the historical fixture baseline. Both groups now require matching source
sites. Identical source lines at identical relative columns still share a
signature and count; known informational lint and adapter diagnostics
retain the prior policy.

New type errors, unknown globals/requires, production shadow/implicit-return
issues and other non-stylistic categories fail the gate. Syntax errors always
fail, even if present in an old baseline. Stylistic lints and specific known
Lune standard-library resolver/fixture engine-global adapters are reported
separately as informational, not silently removed. New arbitrary module
requires or other overwritten globals are not exempt. Normal validation never
regenerates or grows the baseline; any future exact exception or baseline
change requires a separate review of the actual diagnostic evidence.
Tool execution, invalid definitions, malformed output and required missing
analyzer failures are blocking. This is source/static evidence, not a claim
of native Roblox physics, assets, production services or mobile performance.
