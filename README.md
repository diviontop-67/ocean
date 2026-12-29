# Tempest Tide V1.2

A six-player submarine exploration and living aquarium collection game. This
branch is **V1.2 only**. The former sailing/ship/rod-fishing experiment remains
in the original Ocean branch and its previous commit history; it is not
deployed by this checkout. No game or asset publication is part of source
validation.

## Run the source quality gate

Use Python 3.12, Lune 0.11, Bash and FFmpeg (on PATH). Install the test dependencies in a virtual environment:

```sh
python -m pip install -r requirements-test.txt
bash tools/validate.sh
```

Set `LUNE_BIN` if Lune is not on PATH. Use an exact-byte Git checkout
(`core.autocrlf=false`) for the raw asset and source provenance checks. The gate checks the declarative V1.2
deployment manifest, the exact generated artist rig interfaces, protected
title assets, syntax, Python tests and all applicable Lune tests. The
optional Luau LSP stage reports diagnostics separately from syntax. To audit
actual local authored GLBs, WAVs and PNGs, set `V12_ASSET_ROOT` to the full
authorized art checkout; its absent or provisional art remains a reported
native blocker, not a claim of production readiness.

## Private Studio setup (later, only with approval)

Use a new **private experience/universe**, not the original Ocean project.
Verify the exact Edit DataModel Studio ID, PlaceId and GameId first. For an
unsaved separate baseplate, both IDs are 0. Remove only the confirmed
default Baseplate in that private development copy; it can obstruct the
authored underwater world. Keep the original title frame/pier and approved
title media; import approved V1.2 hero/template models under the exact
registry hierarchy before strict gameplay.

```sh
STUDIO_ID=<verified-session> TT_EXPECT_PLACE_ID=<private-id-or-0> \
TT_EXPECT_GAME_ID=<private-universe-id-or-0> TT_EXPERIENCE=SubmarineV12 \
TT_SUBMARINE_QA=1 bash tools/sync_storm_ocean.sh noplay
```

The historic filename is retained only for workflow compatibility. This
script refuses Legacy, the original Ocean place/universe, wrong identity and
incomplete deployments. It never publishes or uploads. `TT_SubmarineQA` is a
Studio-only memory/fallback fixture; it does not validate imported art,
actual DataStore or reserved-server round trips. Use strict actual assets
and a separate private test experience for those later tests.

- [Runtime and source validation](docs/overhaul/RUNTIME_CONTRACT.md)
- [Current UI, controls and offline integration QA](docs/overhaul/UI_RUNTIME_INTEGRATION_QA.md)
- [Navigation chart and waypoint controls](docs/V12_NAVIGATION_CHART.md)
- [Native test plan](docs/overhaul/SCRIPTING_VALIDATION.md)
- [Legacy cleanup decision ledger](docs/overhaul/LEGACY_CLEANUP_MANIFEST.json)
- [Native asset handoff](docs/overhaul/NATIVE_IMPORT_HANDOFF.md)
- [Licenses and title provenance](CREDITS.md)

The source branch intentionally includes the exact generated provisional rig
manifests and original title authoring inputs rather than claiming new
models/audio have published Roblox IDs. Actual approved art remains in the
authorized authoring workspace; do not replace missing templates with fake
asset IDs or production QA fallback.
