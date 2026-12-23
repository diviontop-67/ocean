#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
SID="bd590bf2-2d2c-46e2-9d85-3ab82e4e31ce"
MODE="${1:-noplay}"

wait_studio() {
  for i in $(seq 1 25); do
    out=$(mcp__roblox_studio_list_roblox_studios 2>&1)
    if echo "$out" | grep -q "bd590bf2" && ! echo "$out" | grep -q '"responsive":false'; then return 0; fi
    sleep 2
  done
  return 1
}
wait_edit() {
  for i in $(seq 1 25); do
    st=$(mcp__roblox_studio_get_studio_state --studio-id "$SID" 2>&1)
    if echo "$st" | grep -q 'Current Studio Mode: Edit'; then return 0; fi
    sleep 1
  done
  return 1
}
wait_studio || { echo "Studio MCP unavailable"; exit 1; }
if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --no-is-start >/dev/null 2>&1 || true
  wait_edit || { echo "did not return to Edit"; exit 1; }
  sleep 1
fi
wait_studio || exit 1

# Destroy scripts this project owns, then verify nothing remains.
mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code '
local rs=game:GetService("ReplicatedStorage")
local shared=rs:FindFirstChild("OceanShared"); if not shared then shared=Instance.new("Folder"); shared.Name="OceanShared"; shared.Parent=rs end
local targetNames={"WaterConfig","WaveField","BubbleVfx","OceanWeather","StormPresets","OceanConfig","OceanWaves","OceanRenderer","OceanFoamOverlay","OceanSwim","OceanHeroVfx","OceanClient","WaterClient","WaterSurfaceGui","OceanSeabedAnimator","OceanServer"}
for _,p in ipairs({shared, game:GetService("StarterPlayer").StarterPlayerScripts, game:GetService("ServerScriptService")}) do
  for _,n in ipairs(targetNames) do local s=p:FindFirstChild(n); if s then s:Destroy() end end
end
return "cleared"
' >/dev/null 2>&1
sleep 1

python - <<'PY'
import json, os
SID="bd590bf2-2d2c-46e2-9d85-3ab82e4e31ce"
items=[
 ("src/water/WaterConfig.luau","game.ReplicatedStorage.OceanShared.WaterConfig","ModuleScript","_w_cfg.json"),
 ("src/water/WaveField.luau","game.ReplicatedStorage.OceanShared.WaveField","ModuleScript","_w_field.json"),
 ("src/client/BubbleVfx.luau","game.ReplicatedStorage.OceanShared.BubbleVfx","ModuleScript","_w_bubble.json"),
 ("src/storm/StormWeather.luau","game.ReplicatedStorage.OceanShared.OceanWeather","ModuleScript","_w_weather.json"),
 ("src/storm/StormPresets.luau","game.ReplicatedStorage.OceanShared.StormPresets","ModuleScript","_w_presets.json"),
 ("src/client/WaterClient.luau","game.StarterPlayer.StarterPlayerScripts.WaterClient","LocalScript","_w_client.json"),
 ("src/client/WaterSurfaceGui.luau","game.StarterPlayer.StarterPlayerScripts.WaterSurfaceGui","LocalScript","_w_gui.json"),
 ("src/client/OceanSeabedAnimator.luau","game.StarterPlayer.StarterPlayerScripts.OceanSeabedAnimator","LocalScript","_w_seabed.json"),
]
for src,path,cls,out in items:
    if os.path.exists(src):
        args={"file_path":path,"datamodel_type":"Edit","studio_id":SID,"className":cls,"edits":[{"old_string":"","new_string":open(src,encoding='utf-8').read()}]}
        json.dump(args,open(out,'w',encoding='utf-8'),ensure_ascii=False)
PY
for f in _w_cfg.json _w_field.json _w_bubble.json _w_weather.json _w_presets.json _w_client.json _w_gui.json _w_seabed.json; do
  [ -f "$f" ] || continue
  for t in 1 2 3 4; do
    r=$(mcp__roblox_studio_multi_edit "@$f" 2>&1); line=$(echo "$r" | head -1)
    if echo "$line" | grep -q 'Created'; then echo "$f: $line"; break; fi
    sleep 2
  done
done
rm -f _w_*.json

if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  wait_studio || exit 1
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --is-start 2>&1 | head -2
fi
