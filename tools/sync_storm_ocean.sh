#!/usr/bin/env bash
# Tempest Tide V1.2 private-only source deployment. Historic filename retained
# for existing workflow links. Never publishes, uploads, or auto-selects Studio.
# STUDIO_ID=<exact> TT_EXPECT_PLACE_ID=<id-or-0> TT_EXPECT_GAME_ID=<id-or-0> \
#   TT_SUBMARINE_QA=1 bash tools/sync_storm_ocean.sh noplay
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-noplay}"
case "$MODE" in noplay|play|replay|stop) ;; *) echo "Invalid mode";exit 2;;esac
TT_EXPERIENCE="${TT_EXPERIENCE:-SubmarineV12}"
TT_SUBMARINE_QA="${TT_SUBMARINE_QA:-0}"
if [ "$TT_EXPERIENCE" != SubmarineV12 ];then echo "This branch only deploys SubmarineV12; legacy is preserved on its original branch";exit 2;fi
case "$TT_SUBMARINE_QA" in 0|1) ;; *) echo "Invalid TT_SUBMARINE_QA";exit 2;;esac
if [ "${SKIP_SKY:-0}" != 0 ];then echo "Full V1.2 title and game deployment required";exit 2;fi
SID="${STUDIO_ID:-}"
PLACE="${TT_EXPECT_PLACE_ID:-}"
UNIVERSE="${TT_EXPECT_GAME_ID:-}"
if [ -z "$SID" ];then echo "V1.2 requires an explicit private STUDIO_ID";exit 2;fi
if ! [[ "$PLACE" =~ ^(0|[1-9][0-9]{0,15})$ ]] || ! [[ "$UNIVERSE" =~ ^(0|[1-9][0-9]{0,15})$ ]];then
  echo "Require exact TT_EXPECT_PLACE_ID and TT_EXPECT_GAME_ID (both 0 for unsaved new baseplate)";exit 2
fi
if [ "$PLACE" = 98704929584390 ] || [ "$UNIVERSE" = 10791409101 ];then
  echo "Refusing V1.2 deployment into the original Ocean place or universe";exit 2
fi
if { [ "$PLACE" = 0 ] && [ "$UNIVERSE" != 0 ]; } || { [ "$PLACE" != 0 ] && [ "$UNIVERSE" = 0 ]; };then
  echo "Unsaved or published private identity must be consistent";exit 2
fi
# Fail closed before any edits; exact current Edit identity is checked again
# after stopping any authorized private test.
identity_check() {
 local answer
 if ! answer=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code 'return "TT_PLACE_ID:"..string.format("%.0f",game.PlaceId).." TT_GAME_ID:"..string.format("%.0f",game.GameId)' 2>&1);then return 1;fi
 printf '%s\n' "$answer" | grep -Eq "TT_PLACE_ID:$PLACE TT_GAME_ID:$UNIVERSE([^0-9]|$)"
}
if ! identity_check;then echo "V1.2 Studio place/universe identity not verified; no edits applied";exit 2;fi
python tools/check_v12_deployment.py || exit 2
export STUDIO_ID="$SID" TT_EXPERIENCE TT_SUBMARINE_QA
# The stop command can fail because the session was already stopped. Only
# a successful subsequent state query and exact Edit identity prove success.
stop_rc=0
mcp__roblox_studio_start_stop_play --studio-id "$SID" --no-is-start >/dev/null 2>&1 || stop_rc=$?
wait_edit() {
 local state
 for _ in $(seq 1 25);do
  if state=$(mcp__roblox_studio_get_studio_state --studio-id "$SID" 2>&1) &&
     printf '%s\n' "$state" | grep -Eq '^[[:space:]]*Current Studio Mode: Edit[[:space:]]*$';then return 0;fi
  sleep 1
 done
 return 1
}
if ! wait_edit;then
 echo "Private Studio did not return to verified Edit (stop request exit $stop_rc); no edits applied"
 exit 1
fi
if ! identity_check;then echo "Edit identity changed; no edits applied";exit 2;fi
if [ "$MODE" = stop ];then
 echo "Private Studio confirmed in Edit (stop request exit $stop_rc)"
 exit 0
fi
lua_edit() {
 local code="$1" r
 for _ in 1 2 3 4 5;do
  if r=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code "$code" 2>&1);then
   if ! printf '%s\n' "$r" | grep -qE '^Error|No Roblox Studio instances|Target is not reachable';then
    printf '%s\n' "$r" | sed -n '1,6p';return 0
   fi
  fi
  sleep 2
 done
 echo "execute_luau failed; no Play";return 1
}
# Clear exact stale namespaces/entry roots from a prior PRIVATE development
# copy. Retain imported Templates, approved title meshes and all unknown user
# content. Never clear Terrain, Baseplate, player data, or Roblox assets.
lua_edit '
local rs=game:GetService("ReplicatedStorage")
local sp=game:GetService("StarterPlayer").StarterPlayerScripts
local ws=game:GetService("Workspace")
local sss=game:GetService("ServerScriptService")
local rf=game:GetService("ReplicatedFirst")
local function remove(parent,names) for _,name in ipairs(names)do local x=parent:FindFirstChild(name);if x then x:Destroy()end end end
local function folders(parent,names) for _,name in ipairs(names)do local f=Instance.new("Folder");f.Name=name;f.Parent=parent end end
ws:SetAttribute("TT_GameplayExperience","SubmarineV12")
ws:SetAttribute("TT_SubmarineQA",if '"$TT_SUBMARINE_QA"'==1 then true else nil)
for _,n in ipairs({"TT_SubmarineRuntimeReady","TT_SubmarineRuntimeError","TT_V12WorldSessionId","VoyageRuntimeMode"})do ws:SetAttribute(n,nil)end
local old=ws:FindFirstChild("TempestTideV12World");if old and old:GetAttribute("TT_OverhaulWorld")==true then old:Destroy()end
remove(ws,{"V12Submarines","TT_Greybox","MenuScene","WaterSystem","OceanFloorSet","StormIsland","StormBoat","StormBoatVfx","StormRockFormations","StormRockProxies","StormFoamVfx","StormShoreBreakers","StormSprayRig","OceanBubbleVfxRig","IntroSequence","ExistingShip","WorldRevealVisuals","Tunnel","UnderwaterWorld","UnderwaterHabitats","OceanUnderlay","StormAudioEmitters","StormLightningVFX"})
for _,child in ipairs(ws:GetChildren())do if child:IsA("Folder")and string.sub(child.Name,1,13)=="StormWeather_"then child:Destroy()end end
local clientFolders={"Menu","VoyageShared","OceanShared","UnderwaterShared","SubmarineShared","AquariumShared","SubcaptureShared","OverhaulUI","OverhaulWorldShared"}
remove(rs,clientFolders);remove(rs,{"ShipShared","FishingShared","GameplayShared","GameplayClient","VoyageRemotes","StormWaterAppearance","OceanOverlayAppearance","StormCloudTemplates","StormLightningView"});folders(rs,clientFolders)
local serverFolders={"SubmarineServer","AquariumServer","SubcaptureServer","OverhaulWorldServer"}
remove(sss,serverFolders);remove(sss,{"GameplayServer","TT_GameplayQAHook","StormOceanServer","OceanServer","StormLightningServer","TunnelEnvironmentServer","StormWeatherDirectorServer","ShipSystemServer","UnderwaterServer","FishingService","OceanStateProvider","WorldNetworkAuthority","VoyageMenuServer","VoyageLobbyServer","VoyageGameValidator"});folders(sss,serverFolders)
remove(rf,{"Menu","MenuBoot","HandoffSignals"});folders(rf,{"Menu"})
remove(sp,{"SubmarineClient","MenuExperience","StormOceanClient","WaterClient","WaterSurfaceGui","OceanClient","OceanSeabedAnimator","StormLightningClient","TunnelClientBoot","DecorativeVfxCuller","ShipClient","WorldRevealClient","UnderwaterClient","FishingClient","GameplayClient"})
local tide=rs:FindFirstChild("TempestTide");if tide then
 remove(tide,{"Remotes","WeatherAssets"})
 local v=tide:FindFirstChild("V12");if v then remove(v,{"Remotes"})end
end
ws.Gravity=196.2
pcall(function()ws.StreamingEnabled=false end)
local spawn=ws:FindFirstChild("SpawnLocation")
if spawn and spawn:IsA("SpawnLocation")then spawn.CFrame=CFrame.new(0,6.5,0);spawn.CanCollide=false;spawn.CanTouch=false;spawn.CanQuery=false;spawn.Neutral=true;spawn.Duration=0 end
return "V12 private cleanup complete; imported templates preserved"
'
# Temporary payloads, one for each exact mapped source. No source files are
# changed and a partial push can never start a Play test.
PAYLOAD_DIR=$(mktemp -d)
trap 'rm -rf -- "$PAYLOAD_DIR"' EXIT
python - "$PAYLOAD_DIR" "$SID" <<'PYMAP'
import json, pathlib, sys
directory=pathlib.Path(sys.argv[1])
rows=json.loads(pathlib.Path("tools/v12_deployment_manifest.json").read_text())["sources"]
for i,row in enumerate(rows):
    doc={"file_path":row["destination"],"datamodel_type":"Edit","studio_id":sys.argv[2],"className":row["class"],"edits":[{"old_string":"","new_string":pathlib.Path(row["source"]).read_text(encoding="utf-8")}]}
    (directory/f"_push_{i:03d}.json").write_text(json.dumps(doc,ensure_ascii=False),encoding="utf-8")
print("Prepared",len(rows),"V1.2 source payloads")
PYMAP
deployment_failed=0
for f in "$PAYLOAD_DIR"/_push_*.json;do
  ok=0;line=""
  for _ in 1 2 3 4;do
    if r=$(mcp__roblox_studio_multi_edit "@$f" 2>&1);then
      line=$(printf '%s\n' "$r" | sed -n '1p')
      if printf '%s\n' "$line" | grep -qE 'Created|Modified';then ok=1;break;fi
    else line="Studio bridge rejected edit";fi
    sleep 1
  done
  if [ "$ok" != 1 ];then echo "$(basename "$f"): FAILED ($line)";deployment_failed=1;else echo "$(basename "$f"): $line";fi
done
if [ "$deployment_failed" != 0 ];then echo "V1.2 deployment incomplete; Play will not start. Retry private sync.";exit 1;fi
lua_edit '
local l=game:GetService("Lighting")
pcall(function()l.LightingStyle=Enum.LightingStyle.Realistic;l.PrioritizeLightingQuality=true end)
return "Private V1.2 source deployment complete"
'
if [ "$MODE" = play ] || [ "$MODE" = replay ];then mcp__roblox_studio_start_stop_play --studio-id "$SID" --is-start;fi
