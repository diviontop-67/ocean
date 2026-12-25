#!/usr/bin/env bash
# TEMPEST TIDE local one-command quality gate.
#
# Usage:
#   bash tools/validate.sh
#
# Env overrides (all optional):
#   LUNE_BIN                 path to lune 0.11+
#   PYTHON_BIN               path to Python 3.12+
#   LUAU_LSP_BIN             path to luau-lsp (optional; analyze step)
#   LUAU_LSP_PATHS           space-separated analyze paths (default: "src tests")
#   LUNE_TEST_TIMEOUT        seconds per Lune test (default: 120)
#   PY_TEST_TIMEOUT          seconds per Python test (default: 180)
#   LUAU_LSP_TIMEOUT         seconds for luau-lsp analyze (default: 180)
#   LUAU_DIAGNOSTIC_BASELINE known pre-existing diagnostic baseline (default: 1796)
#   QUALITY_STRICT_DIAGNOSTICS=1  fail when diagnostics > baseline (default: 0/non-blocking)
#   SKIP_LUAU_LSP=1          skip luau-lsp analyze even if available
#
# Exit code 0 only when every blocking check passes. luau-lsp diagnostics are
# non-blocking by default (see docs/QUALITY_GATES.md); syntax errors always fail.

set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || { echo "FAIL: cannot cd to repo root $ROOT"; exit 1; }

if [ -z "${HOME:-}" ]; then
  if [ -n "${USERPROFILE:-}" ] && command -v cygpath >/dev/null 2>&1; then
    HOME="$(cygpath -u "$USERPROFILE")"
  else
    HOME="/c/Users/divya"
  fi
fi

LOG_DIR="$(mktemp -d)"
cleanup() { rm -rf "$LOG_DIR"; }
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0
SUMMARY=()
FAILED_NAMES=()

record_pass() { PASS_COUNT=$((PASS_COUNT + 1)); SUMMARY+=("PASS|$1|$2"); printf '  PASS  %s — %s\n' "$1" "$2"; }
record_fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); FAILED_NAMES+=("$1"); SUMMARY+=("FAIL|$1|$2"); printf '  FAIL  %s — %s\n' "$1" "$2"; }
record_skip() { SKIP_COUNT=$((SKIP_COUNT + 1)); SUMMARY+=("SKIP|$1|$2"); printf '  SKIP  %s — %s\n' "$1" "$2"; }

run_with_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@"
  else
    "$@"
  fi
}

exe_works() {
  local candidate="$1"
  [ -n "$candidate" ] || return 1
  if [ -x "$candidate" ]; then
    "$candidate" --version >/dev/null 2>&1
    return $?
  fi
  if command -v "$candidate" >/dev/null 2>&1; then
    "$candidate" --version >/dev/null 2>&1
    return $?
  fi
  return 1
}

find_lune() {
  local c
  for c in \
    "${LUNE_BIN:-}" \
    "$HOME/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe" \
    "C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe" \
    "$HOME/.rokit/tool-storage/lune-org/lune/0.11.0/lune" \
    "$HOME/.rokit/bin/lune" \
    "lune"; do
    if exe_works "$c"; then printf '%s\n' "$c"; return 0; fi
  done
  for c in "$HOME"/.rokit/tool-storage/lune-org/lune/*/lune.exe; do
    if [ -e "$c" ] && exe_works "$c"; then printf '%s\n' "$c"; return 0; fi
  done
  return 1
}

find_python() {
  local c
  for c in \
    "${PYTHON_BIN:-}" \
    "$HOME/AppData/Local/Programs/Python/Python312/python.exe" \
    "C:/Users/divya/AppData/Local/Programs/Python/Python312/python.exe" \
    "python3" \
    "python"; do
    [ -n "$c" ] || continue
    if "$c" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$c"
      return 0
    fi
  done
  return 1
}

find_luau_lsp() {
  local c
  for c in \
    "${LUAU_LSP_BIN:-}" \
    "$HOME/.rokit/tool-storage/johnnymorganz/luau-lsp/1.70.1/luau-lsp.exe" \
    "C:/Users/divya/.rokit/tool-storage/johnnymorganz/luau-lsp/1.70.1/luau-lsp.exe" \
    "$HOME/.rokit/tool-storage/johnnymorganz/luau-lsp/1.70.1/luau-lsp" \
    "luau-lsp"; do
    if exe_works "$c"; then printf '%s\n' "$c"; return 0; fi
  done
  for c in "$HOME"/.rokit/tool-storage/johnnymorganz/luau-lsp/*/luau-lsp.exe; do
    if [ -e "$c" ] && exe_works "$c"; then printf '%s\n' "$c"; return 0; fi
  done
  return 1
}

echo "TEMPEST TIDE validation gate"
echo "repo: $ROOT"
echo

LUNE="$(find_lune || true)"
PY="$(find_python || true)"
LUAU_LSP="$(find_luau_lsp || true)"
LUNE_TEST_TIMEOUT="${LUNE_TEST_TIMEOUT:-120}"
PY_TEST_TIMEOUT="${PY_TEST_TIMEOUT:-180}"
LUAU_LSP_TIMEOUT="${LUAU_LSP_TIMEOUT:-180}"
LUAU_LSP_PATHS="${LUAU_LSP_PATHS:-src tests}"
LUAU_DIAGNOSTIC_BASELINE="${LUAU_DIAGNOSTIC_BASELINE:-1796}"
QUALITY_STRICT_DIAGNOSTICS="${QUALITY_STRICT_DIAGNOSTICS:-0}"
SKIP_LUAU_LSP="${SKIP_LUAU_LSP:-0}"

if [ -n "$LUNE" ]; then
  echo "tool: lune      $("$LUNE" --version 2>&1 | head -1 | tr -d "\r") ($LUNE)"
else
  echo "tool: lune      NOT FOUND"
fi
if [ -n "$PY" ]; then
  echo "tool: python    $("$PY" --version 2>&1 | head -1 | tr -d "\r") ($PY)"
else
  echo "tool: python    NOT FOUND"
fi
if [ -n "$LUAU_LSP" ]; then
  echo "tool: luau-lsp  $("$LUAU_LSP" --version 2>&1 | head -1 | tr -d "\r") ($LUAU_LSP)"
else
  echo "tool: luau-lsp  not found (analyze step will be skipped; optional)"
fi
echo

# ---------------------------------------------------------------------------
# 1. Repo hygiene
# ---------------------------------------------------------------------------
echo "[1/7] Repo hygiene"
HYGIENE_OK=1
HYGIENE_NOTES=""
for p in README.md HANDOFF.md .gitignore src tests tools assets records docs; do
  if [ ! -e "$p" ]; then
    HYGIENE_OK=0
    HYGIENE_NOTES="$HYGIENE_NOTES missing:$p"
    echo "  missing required path: $p"
  fi
done
if grep -rInE '^(<<<<<<< |>>>>>>> |\|\|\|\|\|\|\|)' src tests tools docs README.md HANDOFF.md >"$LOG_DIR/conflicts.txt" 2>/dev/null; then
  HYGIENE_OK=0
  HYGIENE_NOTES="$HYGIENE_NOTES conflict-markers"
  echo "  conflict markers found:"
  head -10 "$LOG_DIR/conflicts.txt" | sed 's/^/    /'
fi
STRAY="$(find src tests tools docs -type f \( -name '*.orig' -o -name '*.rej' -o -name '*~' \) 2>/dev/null | head -10)"
if [ -n "$STRAY" ]; then
  HYGIENE_OK=0
  HYGIENE_NOTES="$HYGIENE_NOTES stray-backup-files"
  echo "  stray backup files found:"
  printf '%s\n' "$STRAY" | sed 's/^/    /'
fi
if [ "$HYGIENE_OK" -eq 1 ]; then
  DIRTY="$(git status --porcelain 2>/dev/null | wc -l | tr -d '[:space:]')"
  record_pass "Repo hygiene" "required paths present; no conflict markers/backup files; working tree changes=$DIRTY (informational)"
else
  record_fail "Repo hygiene" "$HYGIENE_NOTES"
fi

# ---------------------------------------------------------------------------
# 2. Manifest deployment checks + asset readiness audit
# ---------------------------------------------------------------------------
echo "[2/7] Manifest deployment checks"
if [ -z "$PY" ]; then
  record_fail "Manifest deployment checks" "Python not found (set PYTHON_BIN)"
else
  "$PY" - "$ROOT" >"$LOG_DIR/manifests.txt" 2>&1 <<'PY'
import glob
import json
import os
import sys

root = sys.argv[1]
errors = []


def load(rel):
    path = os.path.join(root, rel)
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except Exception as exc:  # noqa: BLE001 - report any parse failure
        errors.append(f"{rel}: {exc}")
        return None


um = load("assets/models/underwater/asset_manifest.json")
if um is not None:
    assets = um.get("assets", {})
    logical = [k for k, v in assets.items() if v.get("lod") == 0 and v.get("baseKey") is None]
    uploaded = sum(1 for v in assets.values() if v.get("assetId") is not None)
    if um.get("logicalKeyCount") != len(logical):
        errors.append(f"underwater logicalKeyCount {um.get('logicalKeyCount')} != {len(logical)}")
    if um.get("fileCount") != len(assets):
        errors.append(f"underwater fileCount {um.get('fileCount')} != {len(assets)}")
    if um.get("uploadedAssetIdCount") != uploaded:
        errors.append(f"underwater uploadedAssetIdCount {um.get('uploadedAssetIdCount')} != {uploaded}")
    for key, entry in sorted(assets.items()):
        rel = entry.get("file")
        if not rel or not os.path.isfile(os.path.join(root, "assets/models/underwater", rel)):
            errors.append(f"underwater GLB missing for {key}: {rel}")
        for lod_file in (entry.get("lods") or {}).values():
            if not os.path.isfile(os.path.join(root, "assets/models/underwater", lod_file)):
                errors.append(f"underwater LOD missing for {key}: {lod_file}")

cm = load("assets/models/underwater/custom_marine_upload_manifest.json")
if cm is not None:
    items = cm.get("items", [])
    pending = sum(1 for item in items if item.get("assetId") is None)
    uploaded = len(items) - pending
    if cm.get("count") != len(items):
        errors.append(f"custom marine count {cm.get('count')} != {len(items)}")
    if cm.get("pendingCount") != pending:
        errors.append(f"custom marine pendingCount {cm.get('pendingCount')} != {pending}")
    if cm.get("uploadedCount") != uploaded:
        errors.append(f"custom marine uploadedCount {cm.get('uploadedCount')} != {uploaded}")
    for item in items:
        key = item.get("logicalKey", "?")
        rel = item.get("file")
        if not rel or not os.path.isfile(os.path.join(root, "assets/models/underwater", rel)):
            errors.append(f"custom marine GLB missing for {key}: {rel}")
        for rel_tex in (item.get("textures") or {}).values():
            if not os.path.isfile(os.path.join(root, "assets/models/underwater", rel_tex)):
                errors.append(f"custom marine texture missing for {key}: {rel_tex}")

sp = load("assets/models/shipprops/manifest.json")
if sp is not None:
    models = sp.get("models", {})
    if not models:
        errors.append("shipprops manifest has no models")
    for key, model in sorted(models.items()):
        for field in ("outputGlb", "preview"):
            rel = model.get(field)
            if rel and not os.path.isfile(os.path.join(root, rel)):
                errors.append(f"shipprops {key} {field} missing: {rel}")
        template = model.get("templatePath", "")
        if not template.startswith("ReplicatedStorage.TempestTideAssets."):
            errors.append(f"shipprops {key} templatePath unexpected: {template!r}")
        if model.get("uploadStatus") != "published":
            errors.append(f"shipprops {key} uploadStatus not published: {model.get('uploadStatus')!r}")

ledger_files = sorted(glob.glob(os.path.join(root, "records/asset_ids/*.json")))
for ledger in ledger_files:
    try:
        with open(ledger, encoding="utf-8") as handle:
            json.load(handle)
    except Exception as exc:  # noqa: BLE001
        errors.append(f"{os.path.relpath(ledger, root)}: {exc}")

if errors:
    print("FAIL: " + "; ".join(errors[:12]))
    if len(errors) > 12:
        print(f"... and {len(errors) - 12} more")
    raise SystemExit(1)

print(
    f"underwater={len(um.get('assets', {}))} custom_marine_items={len(cm.get('items', []))} "
    f"shipprops={len(sp.get('models', {}))} ledgers={len(ledger_files)}"
)
PY
  MANIFEST_EXIT=$?
  if [ "$MANIFEST_EXIT" -eq 0 ]; then
    record_pass "Manifest deployment checks" "$(tail -1 "$LOG_DIR/manifests.txt")"
  else
    echo "  manifest check output:"
    sed 's/^/    /' "$LOG_DIR/manifests.txt" | head -16
    record_fail "Manifest deployment checks" "$(head -1 "$LOG_DIR/manifests.txt")"
  fi

  if run_with_timeout "$PY_TEST_TIMEOUT" "$PY" tools/audit_assets.py --check >"$LOG_DIR/audit.txt" 2>&1; then
    record_pass "Asset readiness report" "$(grep -E 'PASS audit_assets' "$LOG_DIR/audit.txt" | tail -1 | sed 's/^PASS audit_assets: //')"
  else
    echo "  audit output:"
    sed 's/^/    /' "$LOG_DIR/audit.txt" | head -12
    record_fail "Asset readiness report" "stale report or unexpected collision/missing file/warning (run python tools/audit_assets.py)"
  fi
fi

# ---------------------------------------------------------------------------
# 3. Markdown fence sanity
# ---------------------------------------------------------------------------
echo "[3/7] Markdown fence sanity"
if [ -z "$PY" ]; then
  record_skip "Markdown fence sanity" "Python not found"
else
  "$PY" - "$ROOT" >"$LOG_DIR/md_fences.txt" 2>&1 <<'PY'
import os
import sys

root = sys.argv[1]
skip_dirs = {".git", "archive", "_local_research", "node_modules", "__pycache__"}
bad = []
checked = 0
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = sorted(d for d in dirnames if d not in skip_dirs)
    rel_dir = os.path.relpath(dirpath, root)
    if rel_dir == ".":
        targets = [f for f in filenames if f.endswith(".md")]
    elif rel_dir == "docs" or rel_dir.startswith("docs" + os.sep):
        targets = [f for f in filenames if f.endswith(".md")]
    else:
        targets = []
    for name in sorted(targets):
        path = os.path.join(dirpath, name)
        checked += 1
        fences = []
        with open(path, encoding="utf-8", errors="replace") as handle:
            for lineno, line in enumerate(handle, 1):
                stripped = line.strip()
                if stripped.startswith("```") or stripped.startswith("~~~"):
                    fences.append(lineno)
        if len(fences) % 2 != 0:
            bad.append(f"{os.path.relpath(path, root)}: odd fence count {len(fences)} (last at line {fences[-1]})")
if bad:
    for item in bad:
        print("FAIL: " + item)
    raise SystemExit(1)
print(f"checked {checked} markdown files, all fences balanced")
PY
  if [ $? -eq 0 ]; then
    record_pass "Markdown fence sanity" "$(tail -1 "$LOG_DIR/md_fences.txt")"
  else
    sed 's/^/    /' "$LOG_DIR/md_fences.txt" | head -20
    record_fail "Markdown fence sanity" "$(head -1 "$LOG_DIR/md_fences.txt")"
  fi
fi

# ---------------------------------------------------------------------------
# 4. Luau syntax check (Lune luau.compile)
# ---------------------------------------------------------------------------
echo "[4/7] Luau syntax check"
if [ -z "$LUNE" ]; then
  record_fail "Luau syntax check" "lune not found (set LUNE_BIN; see docs/QUALITY_GATES.md)"
else
  cat >"$LOG_DIR/check_syntax.luau" <<'LUAU'
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local root = process.args[1]
local checked = 0
local failures = {}

local function walk(dir)
	local ok, entries = pcall(fs.readDir, dir)
	if not ok then
		return
	end
	for _, name in ipairs(entries) do
		local path = dir .. "/" .. name
		local meta = fs.metadata(path)
		if meta.exists and meta.kind == "dir" then
			walk(path)
		elseif name:sub(-5) == ".luau" then
			checked += 1
			local okRead, source = pcall(fs.readFile, path)
			if not okRead then
				failures[#failures + 1] = path .. ": " .. tostring(source)
			else
				local okCompile, compileErr = pcall(luau.compile, source)
				if not okCompile then
					local msg = tostring(compileErr)
					local firstLine = msg:match("^[^\n]*") or msg
					failures[#failures + 1] = path .. ": " .. firstLine
				end
			end
		end
	end
end

walk(root .. "/src")
walk(root .. "/tests")

if #failures > 0 then
	for _, failure in ipairs(failures) do
		print("FAIL: " .. failure)
	end
	print(string.format("syntax failures: %d / %d files", #failures, checked))
	process.exit(1)
end
print(string.format("compiled %d Luau files with no syntax errors", checked))
LUAU
  run_with_timeout "$LUNE_TEST_TIMEOUT" "$LUNE" run "$LOG_DIR/check_syntax.luau" "$ROOT" >"$LOG_DIR/syntax.txt" 2>&1
  SYNTAX_EXIT=$?
  if [ "$SYNTAX_EXIT" -eq 0 ]; then
    record_pass "Luau syntax check" "$(tail -1 "$LOG_DIR/syntax.txt")"
  else
    sed 's/^/    /' "$LOG_DIR/syntax.txt" | head -20
    record_fail "Luau syntax check" "$(head -1 "$LOG_DIR/syntax.txt")"
  fi
fi

# ---------------------------------------------------------------------------
# 5. Luau static analysis (luau-lsp, optional / non-blocking baseline)
# ---------------------------------------------------------------------------
echo "[5/7] Luau static analysis (luau-lsp)"
if [ "$SKIP_LUAU_LSP" = "1" ]; then
  record_skip "Luau static analysis" "SKIP_LUAU_LSP=1"
elif [ -z "$LUAU_LSP" ]; then
  record_skip "Luau static analysis" "luau-lsp not found (optional; set LUAU_LSP_BIN or install, see docs/QUALITY_GATES.md)"
else
  # shellcheck disable=SC2086
  run_with_timeout "$LUAU_LSP_TIMEOUT" "$LUAU_LSP" analyze $LUAU_LSP_PATHS >"$LOG_DIR/luau_lsp.txt" 2>&1
  LSP_EXIT=$?
  if [ ! -s "$LOG_DIR/luau_lsp.txt" ] && [ "$LSP_EXIT" -ne 0 ]; then
    record_skip "Luau static analysis" "luau-lsp analyze failed to run (exit $LSP_EXIT; timeout or missing definitions)"
  else
    DIAG_COUNT="$(grep -cE '^[A-Za-z0-9_./\\-]+\.luau\([0-9]+,[0-9]+\): ' "$LOG_DIR/luau_lsp.txt" || true)"
    [ -n "$DIAG_COUNT" ] || DIAG_COUNT=0
    SYNTAX_ERRORS="$(grep -c 'SyntaxError' "$LOG_DIR/luau_lsp.txt" || true)"
    [ -n "$SYNTAX_ERRORS" ] || SYNTAX_ERRORS=0
    if [ "$SYNTAX_ERRORS" -gt 0 ]; then
      echo "  syntax errors reported by luau-lsp:"
      grep 'SyntaxError' "$LOG_DIR/luau_lsp.txt" | head -10 | sed 's/^/    /'
      record_fail "Luau static analysis" "$SYNTAX_ERRORS SyntaxError(s) in analyzed paths"
    elif [ "$QUALITY_STRICT_DIAGNOSTICS" = "1" ] && [ "$DIAG_COUNT" -gt "$LUAU_DIAGNOSTIC_BASELINE" ]; then
      record_fail "Luau static analysis" "diagnostics $DIAG_COUNT exceed baseline $LUAU_DIAGNOSTIC_BASELINE (strict mode)"
    else
      if [ "$DIAG_COUNT" -le "$LUAU_DIAGNOSTIC_BASELINE" ]; then
        BASE_NOTE="within baseline $LUAU_DIAGNOSTIC_BASELINE"
      else
        BASE_NOTE="above baseline $LUAU_DIAGNOSTIC_BASELINE, non-blocking"
      fi
      record_pass "Luau static analysis" "0 SyntaxErrors; diagnostics=$DIAG_COUNT ($BASE_NOTE; strict=$QUALITY_STRICT_DIAGNOSTICS)"
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 6. Python tests
# ---------------------------------------------------------------------------
echo "[6/7] Python tests"
if [ -z "$PY" ]; then
  record_fail "Python tests" "Python not found (set PYTHON_BIN)"
else
  PY_TOTAL=0
  PY_FAILED=0
  for f in tests/*.py; do
    [ -e "$f" ] || continue
    PY_TOTAL=$((PY_TOTAL + 1))
    name="$(basename "$f")"
    run_with_timeout "$PY_TEST_TIMEOUT" "$PY" "$f" >"$LOG_DIR/py_${name}.log" 2>&1
    if [ $? -eq 0 ]; then
      printf '    ok    %s\n' "$name"
    else
      PY_FAILED=$((PY_FAILED + 1))
      printf '    FAIL  %s\n' "$name"
      tail -6 "$LOG_DIR/py_${name}.log" | sed 's/^/          /'
    fi
  done
  if [ "$PY_TOTAL" -eq 0 ]; then
    record_fail "Python tests" "no tests/*.py found"
  elif [ "$PY_FAILED" -eq 0 ]; then
    record_pass "Python tests" "$PY_TOTAL/$PY_TOTAL passed"
  else
    record_fail "Python tests" "$((PY_TOTAL - PY_FAILED))/$PY_TOTAL passed, $PY_FAILED failed"
  fi
fi

# ---------------------------------------------------------------------------
# 7. Lune tests
# ---------------------------------------------------------------------------
echo "[7/7] Lune tests"
if [ -z "$LUNE" ]; then
  record_fail "Lune tests" "lune not found (set LUNE_BIN; see docs/QUALITY_GATES.md)"
else
  LUNE_TOTAL=0
  LUNE_FAILED=0
  for f in tests/*.luau; do
    [ -e "$f" ] || continue
    LUNE_TOTAL=$((LUNE_TOTAL + 1))
    name="$(basename "$f")"
    run_with_timeout "$LUNE_TEST_TIMEOUT" "$LUNE" run "$f" >"$LOG_DIR/lune_${name}.log" 2>&1
    if [ $? -eq 0 ]; then
      printf '    ok    %s\n' "$name"
    else
      LUNE_FAILED=$((LUNE_FAILED + 1))
      printf '    FAIL  %s\n' "$name"
      tail -8 "$LOG_DIR/lune_${name}.log" | sed 's/^/          /'
    fi
  done
  if [ "$LUNE_TOTAL" -eq 0 ]; then
    record_fail "Lune tests" "no tests/*.luau found"
  elif [ "$LUNE_FAILED" -eq 0 ]; then
    record_pass "Lune tests" "$LUNE_TOTAL/$LUNE_TOTAL passed"
  else
    record_fail "Lune tests" "$((LUNE_TOTAL - LUNE_FAILED))/$LUNE_TOTAL passed, $LUNE_FAILED failed"
  fi
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo
echo "=== VALIDATION SUMMARY ==="
for entry in "${SUMMARY[@]}"; do
  status="${entry%%|*}"
  rest="${entry#*|}"
  name="${rest%%|*}"
  detail="${rest#*|}"
  printf '[%s] %-28s %s\n' "$status" "$name" "$detail"
done
echo "----------------------------------------"
echo "passed=$PASS_COUNT failed=$FAIL_COUNT skipped=$SKIP_COUNT"
if [ "$FAIL_COUNT" -gt 0 ]; then
  echo "RESULT: FAIL (${FAILED_NAMES[*]})"
  exit 1
fi
echo "RESULT: PASS"
exit 0
