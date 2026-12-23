#!/usr/bin/env bash
# Deploy the storm-ocean stack into the open Studio place using Roblox MCP.
# Usage: bash tools/sync_storm_ocean.sh [noplay|play|stop]
set -u
cd "$(dirname "$0")/.."
SID="${STUDIO_ID:-$(mcp__roblox_studio_list_roblox_studios 2>/dev/null | python -c 'import sys,json
try:
 d=json.load(sys.stdin); print(d["studios"][0]["id"])
except Exception: print("")' 2>/dev/null | tr -d '\r\n')}"
SID="${SID//$'\r'/}"
if [ -z "$SID" ]; then echo "No Roblox Studio instance connected"; exit 1; fi
export STUDIO_ID="$SID"
SKIP_SKY="${SKIP_SKY:-0}"
KEEP_SKY=false
if [ "$SKIP_SKY" = "1" ]; then KEEP_SKY=true; fi
MODE="${1:-noplay}"

lua_edit() {
  local code="$1"
  for t in 1 2 3 4 5; do
    r=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code "$code" 2>&1)
    if echo "$r" | grep -qE 'No Roblox Studio instances|Target is not reachable'; then sleep 2; continue; fi
    echo "$r" | head -4
    if echo "$r" | grep -q '^Error'; then sleep 2; continue; fi
    return 0
  done
  echo "execute_luau failed after retries"; return 1
}

wait_edit() {
  for i in $(seq 1 25); do
    st=$(mcp__roblox_studio_get_studio_state --studio-id "$SID" 2>&1)
    if echo "$st" | grep -q 'Current Studio Mode: Edit'; then return 0; fi
    sleep 1
  done
  return 1
}

# Always stop any active playtest before editing the Edit DataModel.
mcp__roblox_studio_start_stop_play --studio-id "$SID" --no-is-start >/dev/null 2>&1 || true
if [ "$MODE" = "stop" ]; then exit 0; fi
wait_edit || { echo "Studio did not return to Edit"; exit 1; }
sleep 1

# 1. Delete old/stale scripts & flat-water systems; update caustic template.
lua_edit '
local rs=game:GetService("ReplicatedStorage")
local sp=game:GetService("StarterPlayer").StarterPlayerScripts
local ws=game:GetService("Workspace")
local sss=game:GetService("ServerScriptService")
local f=rs:FindFirstChild("OceanShared")
if not f then f=Instance.new("Folder"); f.Name="OceanShared"; f.Parent=rs end
local keepSky='$KEEP_SKY'
local rf=game:GetService("ReplicatedFirst")
for _,parent in ipairs({rf,rs}) do local old=parent:FindFirstChild("Menu"); if old then old:Destroy() end end
for _,n in ipairs({"MenuBoot","HandoffSignals"}) do local old=rf:FindFirstChild(n); if old then old:Destroy() end end
local meOld=sp:FindFirstChild("MenuExperience"); if meOld then meOld:Destroy() end
local rfMenu=Instance.new("Folder"); rfMenu.Name="Menu"; rfMenu.Parent=rf
local rsMenu=Instance.new("Folder"); rsMenu.Name="Menu"; rsMenu.Parent=rs
local killShared={"StormOceanConfig","StormOceanRenderer","StormWeather","StormPresets","StormSkyConfig","StormSkyMotion","OceanWaves","BubbleVfx","StormSpray","StormWaveSet","OceanHeroVfx","StormBoatVfx","StormShoreVfx","StormFoamVfx","StormLightningData","StormAudio","StormAudioAssetOverrides","StormFoleyConfig","StormFoley","OceanWeather","WaterConfig","WaveField","SeaStateProfiles","SeaStateController","StormWeatherDirector","TunnelEnvironment","StormWaterfallVfx","WaterLensDroplets"}
for _,n in ipairs(killShared) do if not (keepSky and (n=="StormWeather" or n=="StormPresets" or n=="StormSkyConfig" or n=="StormSkyMotion")) then local s=f:FindFirstChild(n); if s then s:Destroy() end end end
local killSP={"StormOceanClient","WaterClient","WaterSurfaceGui","OceanClient","OceanSeabedAnimator","StormLightningClient","TunnelClientBoot","DecorativeVfxCuller"}
for _,n in ipairs(killSP) do local s=sp:FindFirstChild(n); if s then s:Destroy() end end
for _,n in ipairs({"WaterSystem","StormOceanClient","OceanFloorSet","StormIsland","StormBoat","StormBoatVfx","StormRockFormations","StormRockProxies","StormFoamVfx","StormShoreBreakers","StormSprayRig","OceanBubbleVfxRig"}) do local s=ws:FindFirstChild(n); if s then s:Destroy() end end
for _,n in ipairs({"StormOceanServer","OceanServer","StormLightningServer","VoyageMenuServer","VoyageLobbyServer","VoyageGameValidator","TunnelEnvironmentServer"}) do local s=sss:FindFirstChild(n); if s then s:Destroy() end end
local oldVoyageShared=rs:FindFirstChild("VoyageShared"); if oldVoyageShared then oldVoyageShared:Destroy() end
local oldVoyageRemotes=rs:FindFirstChild("VoyageRemotes"); if oldVoyageRemotes then oldVoyageRemotes:Destroy() end
local voyageShared=Instance.new("Folder"); voyageShared.Name="VoyageShared"; voyageShared.Parent=rs
local tpl=rs:FindFirstChild("StormWaterAppearance")
if not tpl then
  tpl=Instance.new("SurfaceAppearance"); tpl.Name="StormWaterAppearance"; tpl.Parent=rs
end
pcall(function() tpl.ColorMap="rbxassetid://103460126307086" end)
pcall(function() tpl.NormalMap="rbxassetid://118584742704503" end)
pcall(function() tpl.RoughnessMap="rbxassetid://99490818682928" end)
pcall(function() tpl.MetalnessMap="" end)
pcall(function() tpl.EmissiveMask="" end)
pcall(function() tpl.AlphaMode=Enum.AlphaMode.Overlay end)
local oldTpl=rs:FindFirstChild("OceanOverlayAppearance"); if oldTpl then oldTpl:Destroy() end
local oldCloudTpl=rs:FindFirstChild("StormCloudTemplates"); if oldCloudTpl then oldCloudTpl:Destroy() end
local oldLightView=rs:FindFirstChild("StormLightningView"); if oldLightView then oldLightView:Destroy() end
return "cleanup_done"
'

# 2. Push files via multi_edit.
python - <<'PY'
import json, os
SID=os.environ.get("STUDIO_ID","")
items=[
 ("src/shared/OceanWaves.luau","game.ReplicatedStorage.OceanShared.OceanWaves","ModuleScript","_push_waves.json"),
 ("src/water/StormOceanConfig.luau","game.ReplicatedStorage.OceanShared.StormOceanConfig","ModuleScript","_push_scfg.json"),
 ("src/water/StormOceanRenderer.luau","game.ReplicatedStorage.OceanShared.StormOceanRenderer","ModuleScript","_push_srender.json"),
 ("src/client/BubbleVfx.luau","game.ReplicatedStorage.OceanShared.BubbleVfx","ModuleScript","_push_bubbles.json"),
 ("src/storm/StormPresets.luau","game.ReplicatedStorage.OceanShared.StormPresets","ModuleScript","_push_spresets.json"),
 ("src/storm/StormWeather.luau","game.ReplicatedStorage.OceanShared.StormWeather","ModuleScript","_push_sweather.json"),
 ("src/storm/StormSkyConfig.luau","game.ReplicatedStorage.OceanShared.StormSkyConfig","ModuleScript","_push_skyscfg.json"),
 ("src/storm/StormSkyMotion.luau","game.ReplicatedStorage.OceanShared.StormSkyMotion","ModuleScript","_push_skymotion.json"),
 ("src/client/StormSpray.luau","game.ReplicatedStorage.OceanShared.StormSpray","ModuleScript","_push_spray.json"),
 ("src/water/StormWaveSet.luau","game.ReplicatedStorage.OceanShared.StormWaveSet","ModuleScript","_push_swaveset.json"),
 ("src/shared/OceanHeroVfx.luau","game.ReplicatedStorage.OceanShared.OceanHeroVfx","ModuleScript","_push_hero.json"),
 ("src/client/StormBoatVfx.luau","game.ReplicatedStorage.OceanShared.StormBoatVfx","ModuleScript","_push_boatvfx.json"),
 ("src/client/StormShoreVfx.luau","game.ReplicatedStorage.OceanShared.StormShoreVfx","ModuleScript","_push_shorevfx.json"),
 ("src/client/StormFoamVfx.luau","game.ReplicatedStorage.OceanShared.StormFoamVfx","ModuleScript","_push_foamvfx.json"),
 ("src/shared/StormLightningData.luau","game.ReplicatedStorage.OceanShared.StormLightningData","ModuleScript","_push_lightdata.json"),
 ("src/storm/StormAudio.luau","game.ReplicatedStorage.OceanShared.StormAudio","ModuleScript","_push_stormaudio.json"),
 ("src/shared/StormAudioAssetOverrides.luau","game.ReplicatedStorage.OceanShared.StormAudioAssetOverrides","ModuleScript","_push_audiooverride.json"),
 ("src/audio/StormFoleyConfig.luau","game.ReplicatedStorage.OceanShared.StormFoleyConfig","ModuleScript","_push_foleycfg.json"),
 ("src/audio/StormFoley.luau","game.ReplicatedStorage.OceanShared.StormFoley","ModuleScript","_push_foley.json"),
 ("src/client/StormLightningClient.luau","game.StarterPlayer.StarterPlayerScripts.StormLightningClient","LocalScript","_push_lightclient.json"),
 ("src/client/StormOceanClient.luau","game.StarterPlayer.StarterPlayerScripts.StormOceanClient","LocalScript","_push_sclient.json"),
 ("src/server/StormOceanServer.luau","game.ServerScriptService.StormOceanServer","Script","_push_sserver.json"),
 ("src/server/StormLightningServer.luau","game.ServerScriptService.StormLightningServer","Script","_push_lightserver.json"),
 ("src/voyage/VoyageConfig.luau","game.ReplicatedStorage.VoyageShared.VoyageConfig","ModuleScript","_push_vconfig.json"),
 ("src/voyage/VoyageData.luau","game.ReplicatedStorage.VoyageShared.VoyageData","ModuleScript","_push_vdata.json"),
 ("src/voyage/VoyageMenuServer.luau","game.ServerScriptService.VoyageMenuServer","Script","_push_vmenuserver.json"),
 ("src/voyage/VoyageLobbyServer.luau","game.ServerScriptService.VoyageLobbyServer","Script","_push_vlobbyserver.json"),
 ("src/voyage/VoyageGameValidator.luau","game.ServerScriptService.VoyageGameValidator","Script","_push_vgamevalidator.json"),
 ("src/shared/SeaStateProfiles.luau","game.ReplicatedStorage.OceanShared.SeaStateProfiles","ModuleScript","_push_ssprofiles.json"),
 ("src/shared/SeaStateController.luau","game.ReplicatedStorage.OceanShared.SeaStateController","ModuleScript","_push_sscontroller.json"),
 ("src/storm/StormWeatherDirector.luau","game.ReplicatedStorage.OceanShared.StormWeatherDirector","ModuleScript","_push_weatherdirector.json"),
 ("src/client/DecorativeVfxCuller.luau","game.ReplicatedStorage.OceanShared.DecorativeVfxCuller","ModuleScript","_push_vfxculler.json"),
 ("src/server/StormWeatherDirectorServer.luau","game.ServerScriptService.StormWeatherDirectorServer","Script","_push_weatherserver.json"),
 ("src/water/TunnelEnvironment.luau","game.ReplicatedStorage.OceanShared.TunnelEnvironment","ModuleScript","_push_tunnelexe.json"),
 ("src/water/StormWaterfallVfx.luau","game.ReplicatedStorage.OceanShared.StormWaterfallVfx","ModuleScript","_push_waterfallvfx.json"),
 ("src/client/WaterLensDroplets.luau","game.ReplicatedStorage.OceanShared.WaterLensDroplets","ModuleScript","_push_lensdrops.json"),
 ("src/client/TunnelClientBoot.luau","game.StarterPlayer.StarterPlayerScripts.TunnelClientBoot","LocalScript","_push_tunnelboot.json"),
 ("src/server/TunnelEnvironmentServer.luau","game.ServerScriptService.TunnelEnvironmentServer","Script","_push_tunnelserver.json"),
 ("src/menu/MenuTheme.luau","game.ReplicatedFirst.Menu.MenuTheme","ModuleScript","_push_mtheme_rf.json"),
 ("src/menu/MenuBootLoader.luau","game.ReplicatedFirst.Menu.MenuBootLoader","ModuleScript","_push_mboot.json"),
 ("src/menu/MenuAssets.luau","game.ReplicatedFirst.Menu.MenuAssets","ModuleScript","_push_massets.json"),
 ("src/boot/MenuBoot.client.luau","game.ReplicatedFirst.MenuBoot","LocalScript","_push_mbootscript.json"),
 ("src/menu/MenuTheme.luau","game.ReplicatedStorage.Menu.MenuTheme","ModuleScript","_push_mtheme_rs.json"),
 ("src/menu/MenuUI.luau","game.ReplicatedStorage.Menu.MenuUI","ModuleScript","_push_mui.json"),
 ("src/menu/MenuAudio.luau","game.ReplicatedStorage.Menu.MenuAudio","ModuleScript","_push_maudio.json"),
 ("src/menu/MenuSceneConfig.luau","game.ReplicatedStorage.Menu.MenuSceneConfig","ModuleScript","_push_mscfg.json"),
 ("src/menu/MenuSceneBuilder.luau","game.ReplicatedStorage.Menu.MenuSceneBuilder","ModuleScript","_push_msbuild.json"),
 ("src/menu/MenuSceneController.luau","game.ReplicatedStorage.Menu.MenuSceneController","ModuleScript","_push_msctrl.json"),
 ("src/menu/MenuStormVfx.luau","game.ReplicatedStorage.Menu.MenuStormVfx","ModuleScript","_push_mstormvfx.json"),
 ("src/menu/MenuExperience.client.luau","game.StarterPlayer.StarterPlayerScripts.MenuExperience","LocalScript","_push_mexp.json"),
]
if os.environ.get("SKIP_SKY")=="1":
    items=[it for it in items if not (it[0].startswith("src/storm/") or it[0].startswith("src/audio/") or "StormLightning" in it[0])]
for src,path,cls,out in items:
    if not os.path.exists(src):
        print("missing", src); continue
    args={"file_path":path,"datamodel_type":"Edit","studio_id":SID,"className":cls,
          "edits":[{"old_string":"","new_string":open(src,encoding='utf-8').read()}]}
    json.dump(args,open(out,'w',encoding='utf-8'),ensure_ascii=False)
print("prepared")
PY

for f in _push_waves.json _push_scfg.json _push_srender.json _push_bubbles.json _push_spray.json _push_swaveset.json _push_hero.json _push_boatvfx.json _push_shorevfx.json _push_foamvfx.json _push_spresets.json _push_sweather.json _push_skyscfg.json _push_skymotion.json _push_lightdata.json _push_stormaudio.json _push_audiooverride.json _push_foleycfg.json _push_foley.json _push_lightclient.json _push_sclient.json _push_sserver.json _push_lightserver.json _push_vconfig.json _push_vdata.json _push_vmenuserver.json _push_vlobbyserver.json _push_vgamevalidator.json _push_ssprofiles.json _push_sscontroller.json _push_weatherdirector.json _push_vfxculler.json _push_weatherserver.json _push_tunnelexe.json _push_waterfallvfx.json _push_lensdrops.json _push_tunnelboot.json _push_tunnelserver.json _push_mtheme_rf.json _push_mboot.json _push_massets.json _push_mbootscript.json _push_mtheme_rs.json _push_mui.json _push_maudio.json _push_mscfg.json _push_msbuild.json _push_msctrl.json _push_mstormvfx.json _push_mexp.json; do
  [ -f "$f" ] || continue
  ok=0
  for t in 1 2 3 4; do
    r=$(mcp__roblox_studio_multi_edit "@$f" 2>&1)
    line=$(echo "$r" | head -1)
    if echo "$line" | grep -qE 'Created|Modified'; then echo "$f: $line"; ok=1; break; fi
    sleep 1
  done
  [ "$ok" = "1" ] || echo "$f: FAILED ($line)"
done
rm -f _push_waves.json _push_scfg.json _push_srender.json _push_bubbles.json _push_spray.json _push_swaveset.json _push_hero.json _push_boatvfx.json _push_shorevfx.json _push_foamvfx.json _push_spresets.json _push_sweather.json _push_skyscfg.json _push_skymotion.json _push_lightdata.json _push_stormaudio.json _push_audiooverride.json _push_foleycfg.json _push_foley.json _push_lightclient.json _push_sclient.json _push_sserver.json _push_lightserver.json _push_vconfig.json _push_vdata.json _push_vmenuserver.json _push_vlobbyserver.json _push_vgamevalidator.json _push_ssprofiles.json _push_sscontroller.json _push_weatherdirector.json _push_vfxculler.json _push_weatherserver.json _push_tunnelexe.json _push_waterfallvfx.json _push_lensdrops.json _push_tunnelboot.json _push_tunnelserver.json _push_mtheme_rf.json _push_mboot.json _push_massets.json _push_mbootscript.json _push_mtheme_rs.json _push_mui.json _push_maudio.json _push_mscfg.json _push_msbuild.json _push_msctrl.json _push_mstormvfx.json _push_mexp.json

# 2b. Force Realistic LightingStyle / prioritised lighting in Edit datamodel.
lua_edit '
local L=game:GetService("Lighting")
local ok,err=pcall(function()
  L.LightingStyle=Enum.LightingStyle.Realistic
  if L:FindFirstChild("PrioritizeLightingQuality")==nil then end
end)
local p=pcall(function() L.PrioritizeLightingQuality=true end)
return "lightingStyle="..tostring(L.LightingStyle).." prio="..tostring(p)
'

# 3. Report hierarchy.
lua_edit '
local rs=game:GetService("ReplicatedStorage")
local sp=game:GetService("StarterPlayer").StarterPlayerScripts
local sss=game:GetService("ServerScriptService")
local out={}
for _,p in ipairs({rs:FindFirstChild("OceanShared"), sp, sss}) do
  if p then for _,c in ipairs(p:GetChildren()) do out[#out+1]=c.Name..":"..c.ClassName end end
end
return table.concat(out,", ")
'

if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --is-start 2>&1 | head -2
fi
