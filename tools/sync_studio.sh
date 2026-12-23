#!/usr/bin/env bash
# Reliably deploy local Luau sources into the open Roblox Studio place.
# Usage: bash tools/sync_studio.sh [noplay|play|stop]
set -u
cd "$(dirname "$0")/.."
SID="bd590bf2-2d2c-46e2-9d85-3ab82e4e31ce"
MODE="${1:-noplay}"

wait_studio() {
  for i in $(seq 1 25); do
    out=$(mcp__roblox_studio_list_roblox_studios 2>&1)
    if echo "$out" | grep -q "bd590bf2"; then
      if ! echo "$out" | grep -q '"responsive":false'; then
        return 0
      fi
    fi
    sleep 2
  done
  echo "Studio MCP not connected/responsive"; return 1
}

wait_edit() {
  for i in $(seq 1 25); do
    st=$(mcp__roblox_studio_get_studio_state --studio-id "$SID" 2>&1)
    if echo "$st" | grep -q 'Current Studio Mode: Edit'; then
      return 0
    fi
    sleep 1
  done
  return 1
}

lua_edit() {
  local code="$1"
  for t in 1 2 3 4 5; do
    r=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code "$code" 2>&1)
    if echo "$r" | grep -q 'No Roblox Studio instances'; then
      sleep 2; continue
    fi
    if echo "$r" | grep -q 'Target is not reachable'; then
      sleep 2; continue
    fi
    echo "$r" | head -3
    if echo "$r" | grep -q '^Error'; then
      sleep 2; continue
    fi
    return 0
  done
  echo "execute_luau failed after retries"; return 1
}

wait_studio || exit 1
if [ "$MODE" = "stop" ]; then
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --no-is-start >/dev/null 2>&1 || true
  exit 0
fi
if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --no-is-start >/dev/null 2>&1 || true
  wait_edit || { echo "Studio did not return to Edit"; exit 1; }
  sleep 1
fi
wait_studio || exit 1

# Destroy target scripts and verify they are gone.
TARGETS='{"OceanConfig","OceanWaves","OceanRenderer","OceanFoamOverlay","OceanSwim","OceanClient","OceanWeather","StormPresets","OceanSeabedAnimator","OceanHeroVfx"}'
for attempt in 1 2 3; do
  lua_edit "
local rs=game:GetService(\"ReplicatedStorage\")
local f=rs:FindFirstChild(\"OceanShared\")
if not f then f=Instance.new(\"Folder\"); f.Name=\"OceanShared\"; f.Parent=rs end
for _,n in ipairs($TARGETS) do
  for _,parent in ipairs({f, game:GetService(\"StarterPlayer\").StarterPlayerScripts, game:GetService(\"ServerScriptService\")}) do
    local s=parent:FindFirstChild(n); if s then s:Destroy() end
  end
end
local left={}
for _,n in ipairs($TARGETS) do
  for _,parent in ipairs({f, game:GetService(\"StarterPlayer\").StarterPlayerScripts, game:GetService(\"ServerScriptService\")}) do
    if parent:FindFirstChild(n) then left[#left+1]=n end
  end
end
return \"left=\"..table.concat(left,\",\")
" || exit 1
  sleep 1
  left=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code '
local out={}
for _,parent in ipairs({game:GetService("ReplicatedStorage"):FindFirstChild("OceanShared"), game:GetService("StarterPlayer").StarterPlayerScripts, game:GetService("ServerScriptService")}) do
  if parent then
    for _,n in ipairs({"OceanConfig","OceanWaves","OceanRenderer","OceanFoamOverlay","OceanSwim","OceanClient","OceanWeather","StormPresets","OceanSeabedAnimator","OceanHeroVfx"}) do
      if parent:FindFirstChild(n) then out[#out+1]=n end
    end
  end
end
return table.concat(out,",")
' 2>&1 | tail -1)
  if [ -z "$left" ]; then break; fi
  sleep 1
done

python - <<'PY'
import json, os
SID="bd590bf2-2d2c-46e2-9d85-3ab82e4e31ce"
items=[
 ("src/shared/OceanConfig.luau","game.ReplicatedStorage.OceanShared.OceanConfig","ModuleScript","_push_cfg.json"),
 ("src/shared/OceanWaves.luau","game.ReplicatedStorage.OceanShared.OceanWaves","ModuleScript","_push_waves.json"),
 ("src/shared/OceanRenderer.luau","game.ReplicatedStorage.OceanShared.OceanRenderer","ModuleScript","_push_renderer.json"),
 ("src/shared/OceanFoamOverlay.luau","game.ReplicatedStorage.OceanShared.OceanFoamOverlay","ModuleScript","_push_foam.json"),
 ("src/shared/OceanHeroVfx.luau","game.ReplicatedStorage.OceanShared.OceanHeroVfx","ModuleScript","_push_hero.json"),
 ("src/client/OceanSwim.luau","game.ReplicatedStorage.OceanShared.OceanSwim","ModuleScript","_push_swim.json"),
 ("src/client/OceanClient.luau","game.StarterPlayer.StarterPlayerScripts.OceanClient","LocalScript","_push_client.json"),
 ("src/client/OceanSeabedAnimator.luau","game.StarterPlayer.StarterPlayerScripts.OceanSeabedAnimator","LocalScript","_push_seabedanim.json"),
 ("src/storm/StormWeather.luau","game.ReplicatedStorage.OceanShared.OceanWeather","ModuleScript","_push_weather.json"),
 ("src/storm/StormPresets.luau","game.ReplicatedStorage.OceanShared.StormPresets","ModuleScript","_push_weatherpresets.json"),
]
ok=[]
for src,path,cls,out in items:
    if os.path.exists(src):
        args={"file_path":path,"datamodel_type":"Edit","studio_id":SID,"className":cls,
              "edits":[{"old_string":"","new_string":open(src,encoding='utf-8').read()}]}
        json.dump(args,open(out,'w',encoding='utf-8'),ensure_ascii=False)
        ok.append((src,out))
print("prepared", len(ok))
PY

for f in _push_cfg.json _push_waves.json _push_renderer.json _push_foam.json _push_hero.json _push_swim.json _push_client.json _push_seabedanim.json _push_weather.json _push_weatherpresets.json; do
  [ -f "$f" ] || continue
  created=0
  for t in 1 2 3 4; do
    r=$(mcp__roblox_studio_multi_edit "@$f" 2>&1)
    line=$(echo "$r" | head -1)
    if echo "$line" | grep -q 'Created'; then
      echo "$f: $line"; created=1; break
    fi
    if echo "$line" | grep -qE 'Modified|Error'; then
      # Remove the existing script and retry creation.
      sleep 1
    else
      sleep 2
    fi
  done
  if [ "$created" = "0" ]; then echo "$f: FAILED ($line)"; fi
done
rm -f _push_*.json _p*.json _r.json _c.json a?.json args_*.json stage_edit.json _fix_cfg.json

if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  wait_studio || exit 1
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --is-start 2>&1 | head -2
fi
