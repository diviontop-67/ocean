#!/usr/bin/env bash
# Upload Tempest Tide menu runtime assets (images or audio) to Roblox via the
# Open Cloud assets API.
#
# Usage:
#   bash tools/upload_menu_assets.sh <studio_id> "key|file|displayName|description[|assetType]" ...
#
#   file        path relative to assets/menu (legacy, e.g. PanelPaper_Coffee.png)
#               OR repo-root-relative (e.g. assets/menu_audio/wave_variants/wave_splash_a.wav)
#   assetType   Image (default) or Audio
#
# Examples:
#   bash tools/upload_menu_assets.sh "$STUDIO_ID" "menu_panel_paper|PanelPaper_Coffee.png|TempestTide_Menu_PanelPaper|Coffee-stained parchment|Image"
#   bash tools/upload_menu_assets.sh "$STUDIO_ID" "menu_amb_wave_splash_a|assets/menu_audio/wave_variants/wave_splash_a.wav|TempestTide_WaveSplashA|Splash A title wave loop|Audio"
#
# Appends one pipe-delimited record per asset to $OUT_FILE (default: _tmp_menu_uploads.jsonl).
set -u
STUDIO_ID="$1"; shift
OUT_FILE="${OUT_FILE:-_tmp_menu_uploads.jsonl}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BASE="$ROOT/assets/menu"
USER_ID="2891065471"
for spec in "$@"; do
  IFS='|' read -r key file name desc type <<< "$spec"
  asset_type="${type:-Image}"
  case "$asset_type" in
    Image|Audio|Model) ;;
    *) echo "BADTYPE|$key|$file|$asset_type" | tee -a "$OUT_FILE"; continue ;;
  esac
  if [ -f "$ROOT/$file" ]; then
    abs="$ROOT/$file"
  elif [ -f "$BASE/$file" ]; then
    abs="$BASE/$file"
  else
    echo "MISSING|$key|$file" | tee -a "$OUT_FILE"; continue
  fi
  body=$(jq -nc --arg n "$name" --arg d "$desc" --arg u "$USER_ID" --arg t "$asset_type" \
    '{request:{assetType:$t,displayName:$n,description:$d,creationContext:{creator:{userId:$u}}}}')
  files=$(jq -nc --arg p "$abs" '{name:"fileContent",path:$p}')
  out=$(mcp__roblox_studio_open_cloud_invoke /assets/v1/assets POST "$STUDIO_ID" --body "$body" --files "$files" --scopes asset:read --scopes asset:write 2>&1)
  json=$(printf '%s\n' "$out" | grep '^{' | tail -1)
  op=$(printf '%s' "$json" | jq -r '.operationId // empty' 2>/dev/null)
  if [ -z "$op" ]; then
    echo "UPLOADFAIL|$key|$file|$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)" | tee -a "$OUT_FILE"
    continue
  fi
  ok=0
  for attempt in $(seq 1 30); do
    sleep 2
    pout=$(mcp__roblox_studio_open_cloud_invoke "/assets/v1/operations/$op" GET "$STUDIO_ID" --scopes asset:read 2>&1)
    pjson=$(printf '%s\n' "$pout" | grep '^{' | tail -1)
    done_flag=$(printf '%s' "$pjson" | jq -r '.done // false' 2>/dev/null)
    if [ "$done_flag" = "true" ]; then
      aid=$(printf '%s' "$pjson" | jq -r '.response.assetId // empty' 2>/dev/null)
      state=$(printf '%s' "$pjson" | jq -r '.response.state // ""' 2>/dev/null)
      mod=$(printf '%s' "$pjson" | jq -r '.response.moderationResult.moderationState // ""' 2>/dev/null)
      echo "OK|$key|$file|$name|$aid|$op|$state|$mod|$asset_type" | tee -a "$OUT_FILE"
      ok=1
      break
    fi
    if printf '%s' "$pjson" | jq -e '.error or .code' >/dev/null 2>&1; then
      echo "POLLFAIL|$key|$file|$(printf '%s' "$pout" | tr '\n' ' ' | cut -c1-300)" | tee -a "$OUT_FILE"
      ok=1
      break
    fi
  done
  if [ "$ok" = "0" ]; then
    echo "TIMEOUT|$key|$file|$op" | tee -a "$OUT_FILE"
  fi
  sleep 1
done
