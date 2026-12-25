# TEMPEST TIDE — Quality Gates

One-command local gate and CI contract for this repository. No secrets, no
network access, and no Roblox Studio connection are required to run the local
gate.

## Quick start

```bash
bash tools/validate.sh
```

Run from the repo root (or anywhere; the script `cd`s to the repo root). Exit
code is `0` only when every blocking check passes. The script prints per-check
`PASS`/`FAIL`/`SKIP` lines and a final summary table.

Individual tools:

```bash
# Regenerate the asset readiness report from source manifests/ledgers
python tools/audit_assets.py
# Verify the committed report is fresh and has no collisions/missing files/warnings
python tools/audit_assets.py --check
# Also fail on the known required-key authoring backlog
python tools/audit_assets.py --check --strict

# Focused tests
python tests/test_asset_readiness.py
LUNE="C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe"
"$LUNE" run tests/test_underwater_manifest.luau
```

## Verified tool versions

Checked in the Windows Git Bash development environment on 2026-12-25:

| Tool | Version | Path / discovery | Role |
|---|---|---|---|
| Lune | 0.11.0 | `C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe` (also `/c/Users/divya/.rokit/bin/lune.exe`; script auto-discovers `tool-storage/lune-org/lune/*/lune.exe`) | Lune test loop; `@lune/luau` syntax compile |
| Python | 3.12.10 | `C:/Users/divya/AppData/Local/Programs/Python/Python312/python.exe` (`python`; script also probes `python3` and `PYTHON_BIN`) | Python tests; manifest checks; audit; markdown fences |
| luau-lsp | 1.70.1 | `C:/Users/divya/.rokit/tool-storage/johnnymorganz/luau-lsp/1.70.1/luau-lsp.exe` | Optional static analysis (`analyze src tests`) |
| bash | Git Bash 5.x (Windows) / bash (Linux CI) | `bash` | Runs `tools/validate.sh` |

Notes:

- Rokit shims (`lune`, `luau-lsp`, etc. on `PATH`) error with “Failed to find
  tool … in any project manifest” when the repo has no `rokit.toml`. The gate
  therefore invokes the real `tool-storage` binaries directly when present.
- On Windows `python3` may be the Microsoft Store alias stub (exit 9009). The
  gate probes each candidate with `--version`/`-c` and picks the working
  interpreter; set `PYTHON_BIN` to override.
- `luau-lsp` is optional locally. The Lune `luau.compile` syntax check always
  runs when Lune is available.

## Gate checks and pass/fail rules

`tools/validate.sh` runs these checks in order:

| # | Check | What it verifies | Blocking? |
|---|---|---|---|
| 1 | Repo hygiene | Required paths exist (`README.md`, `HANDOFF.md`, `.gitignore`, `src`, `tests`, `tools`, `assets`, `records`, `docs`); no merge-conflict markers (`<<<<<<<`, `>>>>>>>`, `|||||||`) in source/docs; no stray `*.orig`/`*.rej`/`*~` under `src tests tools docs`. Working-tree dirty count is informational only. | Yes |
| 2 | Manifest deployment checks | JSON parses for underwater manifest, custom marine upload manifest, shipprops manifest and every `records/asset_ids/*.json`; declared counts match entries (`logicalKeyCount`, `fileCount`, `uploadedAssetIdCount`, `count`, `pendingCount`, `uploadedCount`); every declared underwater GLB/LOD/texture, ship prop GLB/preview exists; shipprops `templatePath` starts `ReplicatedStorage.TempestTideAssets.` and `uploadStatus == "published"`. | Yes |
| 3 | Asset readiness report | `python tools/audit_assets.py --check` passes: committed `docs/ASSET_READINESS_REPORT.md` matches a fresh render; 0 unexpected duplicate-ID collisions; 0 missing local files; 0 cross-check warnings. The 6 known required-key gaps are reported in the audit output but are non-blocking authoring backlog. | Yes (report staleness / collisions / missing files / warnings) |
| 4 | Markdown fence sanity | Every `*.md` at repo root and under `docs/` has an even count of ` ``` `/`~~~` fence lines (balanced code blocks). | Yes |
| 5 | Luau syntax check | Lune `@lune/luau.compile` compiles every `src/**/*.luau` and `tests/**/*.luau`; any compile error fails with file + first error line. | Yes |
| 6 | Luau static analysis | `luau-lsp analyze $LUAU_LSP_PATHS` (default `src tests`). Any `SyntaxError` line fails. Diagnostic count is informational by default; see baseline policy below. If luau-lsp is missing, reports `SKIP` (not a failure). | Syntax errors only by default; diagnostic count only with `QUALITY_STRICT_DIAGNOSTICS=1` |
| 7 | Python tests | Every `tests/*.py` exits 0 within `PY_TEST_TIMEOUT`. `test_ocean_look_maps.py` needs `numpy` + `pillow` (installed in CI); all other Python tests are stdlib-only. | Yes |
| 8 | Lune tests | Every `tests/*.luau` exits 0 within `LUNE_TEST_TIMEOUT` (default 120 s each). Failing tests print their last 8 output lines. Missing Lune is a failure. | Yes |

Exit code: `0` when `failed=0` (skips do not fail); `1` otherwise. Logs are
written to a temporary directory and removed on exit.

## Configuration

All overrides are optional environment variables:

| Variable | Default | Meaning |
|---|---|---|
| `LUNE_BIN` | auto-discovered | Path to Lune 0.11+ executable |
| `PYTHON_BIN` | auto-discovered | Path to Python 3.8+ (3.12 verified) |
| `LUAU_LSP_BIN` | auto-discovered | Path to luau-lsp executable |
| `LUAU_LSP_PATHS` | `src tests` | Space-separated paths passed to `luau-lsp analyze` |
| `LUAU_LSP_TIMEOUT` | `180` | Seconds allowed for `luau-lsp analyze` |
| `LUNE_TEST_TIMEOUT` | `120` | Seconds per Lune test; also used for the Lune syntax compile |
| `PY_TEST_TIMEOUT` | `180` | Seconds per Python test |
| `LUAU_DIAGNOSTIC_BASELINE` | `1796` | Known pre-existing diagnostic baseline for strict mode |
| `QUALITY_STRICT_DIAGNOSTICS` | `0` | Set to `1` to fail when diagnostics exceed `LUAU_DIAGNOSTIC_BASELINE` |
| `SKIP_LUAU_LSP` | `0` | Set to `1` to skip the optional luau-lsp step |

## Static analysis baseline policy

- **Syntax errors are always blocking.** The gate fails if Lune `luau.compile`
  rejects any file, or if `luau-lsp analyze` reports any `SyntaxError`.
- **Known pre-existing diagnostics are non-blocking by default.** The project
  records a baseline of **1,796** diagnostics (`LUAU_DIAGNOSTIC_BASELINE=1796`).
  `luau-lsp` is run without a Roblox definitions file in this repo, so it emits
  many `Unknown global`/`Unknown type` (`Vector3`, `CFrame`, `Color3`,
  `Instance`, …) plus unused-local/shadow lint messages in pre-existing code; a
  fresh run of `luau-lsp analyze src tests` on this checkout reports ~10,000
  diagnostic lines (10,078 on the recorded 2026-12-25 validation run). The gate
  therefore treats the diagnostic count as
  informational by default and does **not** fail on it.
- **Strict mode is opt-in.** `QUALITY_STRICT_DIAGNOSTICS=1 bash tools/validate.sh`
  fails when diagnostics exceed `LUAU_DIAGNOSTIC_BASELINE`. Expect strict mode
  to fail on the current checkout until a Roblox definitions file is wired into
  `luau-lsp` and/or the baseline is reconciled. Do not raise the baseline to
  hide new errors; fix them or keep strict mode explicit.
- **New code must not add syntax errors.** Before enabling strict mode, consider
  supplying Roblox definitions via a future `--definitions` mapping and
  refreshing the baseline for the chosen analyzer configuration.

## Asset readiness audit (`tools/audit_assets.py`)

The audit dynamically parses, never executes, and never invents IDs:

- `src/shared/EnvironmentAssetCatalog.luau` — `add(key, category, required, {…})`
  entries, `Categories` root paths, `Aliases`.
- `src/shared/StormRockFormationCatalog.luau` — `Formations` (13 formations:
  1 island + 12 outcrops) and their `VisualAssetKey` links into the catalog.
- `assets/models/underwater/asset_manifest.json` and
  `assets/models/underwater/custom_marine_upload_manifest.json` (50 entries:
  31 logical + 19 LOD variants; 1 uploaded, 49 pending).
- `assets/models/shipprops/manifest.json` (5 published models with real IDs,
  mesh IDs, importer map IDs, previews).
- `records/asset_ids/*.json` (22 ledger files) for ID cross-checks and local
  file references.
- `src/underwater/UnderwaterAssetManifest.luau` for the underwater
  `TemplateRoot` (`ReplicatedStorage.TempestTideAssets.Underwater`).

Output: `docs/ASSET_READINESS_REPORT.md` (deterministic, no timestamps).

Rules used in the report:

- **Tier totals** (EnvironmentAssetCatalog, 46 keys):
  - `required`: catalog `required=true` flag (9 keys).
  - `recommended`: non-required key already backed by a real uploaded asset ID
    or an authored local source file (8 keys: 7 existing templates +
    `Ship_Cannon_A`).
  - `optional`: remaining catalog keys (29 keys, including 1 virtual).
- **Separate totals**: required / recommended / optional, underwater manifest
  (50), ship props catalog keys (14) and manifest models (5), monster (2),
  surface events (8), wrecks (4), wildlife (6), sea stacks (5), existing
  templates (7).
- **FISH_SHOAL virtual exception**: `FishShoal_A` (alias `FishShoal`) is
  declared `virtual = true` (status `virtual (runtime_composed)`), has no
  template path or asset ID, and is excluded from required gaps, missing
  template counts, duplicate-ID checks and local-file checks. It is counted as
  the single virtual exception.
- **Required gaps**: required keys with `assetId == null` are listed explicitly
  (currently 6: `Surface_CargoRaft_A`, `Surface_CargoCrate_A`,
  `Surface_Barrel_A`, `Surface_DistressLifeboat_A`, `Bird_Gull_A`,
  `SeaStack_Arch_A`). These are reported, not invented.
- **Local file checks**: every GLB/LOD/texture/preview referenced by the
  parsed manifests must exist on disk (333 files checked; 0 missing).
- **Duplicate ID checks**: distinct keys sharing an `assetId` are collisions
  unless a key explicitly declares `sourceAssetId == assetId` (currently 1
  intentional shared reference: `MenuShipModel` + `ShipVisualModel` both derive
  from `WoodenShip_A` id `99243161071346`). `records/asset_ids/*.json` mirrors
  and cross-ledger reuse are reported as informational, not collisions.
- **Cross-check warnings**: catalog vs shipprops manifest IDs/mesh IDs/ColorMap
  presence in ledgers, custom marine upload vs asset manifest status/ID,
  formation `VisualAssetKey` resolution. Must be 0 for `--check` to pass.

`--check` fails on: stale/missing report, unexpected duplicate-ID collisions,
missing local files, cross-check warnings. `--strict` additionally fails on the
known required-key gaps.

## CI workflow (`.github/workflows/validate.yml`)

Runs on every `push` and `pull_request`, `permissions: contents: read`, no
secrets required, Ubuntu runner, Python 3.12:

1. `actions/checkout@v4`, `actions/setup-python@v5` (3.12), `pip install numpy pillow`.
2. **Best-effort Lune 0.11.0 install**: downloads
   `lune-0.11.0-linux-x86_64.zip` from `lune-org/lune` releases and extracts it
   with Python’s `zipfile`; falls back to `cargo install lune --version 0.11.0 --locked`
   if the download fails. Sets `LUNE_BIN` via `$GITHUB_ENV`.
3. **Best-effort luau-lsp 1.70.1 install** (`continue-on-error`): downloads
   `luau-lsp-linux-x86_64.zip` from `JohnnyMorganz/luau-lsp` releases; sets
   `LUAU_LSP_BIN`. If unavailable, `validate.sh` skips analyze while the Lune
   syntax compile still runs.
4. Runs `bash tools/validate.sh` with `LUAU_DIAGNOSTIC_BASELINE=1796` and
   `QUALITY_STRICT_DIAGNOSTICS=0`.

The workflow executes the exact same checks as the local gate; it does not
require Studio MCP, network access to Roblox, or any GitHub secrets.
