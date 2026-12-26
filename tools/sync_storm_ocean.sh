#!/usr/bin/env bash
# Deploy the full TEMPEST TIDE stack (storm ocean, ship/intro, tunnel/waterfall,
# menu UI/frame, voyage backend) into the open Studio place using Roblox MCP.
#
# Usage: STUDIO_ID=<sid> bash tools/sync_storm_ocean.sh [noplay|play|replay|stop]
# Env:   SKIP_SKY=1 preserves the sky/weather/lightning modules (fast deploy).
#        TT_EXPERIENCE=SubmarineV12 selects the isolated six-player V1.2 runtime.
#        TT_SUBMARINE_QA=1 enables explicit Studio-only in-memory fixtures.
#        V1.2 requires explicit STUDIO_ID and TT_EXPECT_PLACE_ID (0 for an unsaved baseplate).
#        Default retains the existing legacy experience; this script never publishes.
set -u
TT_EXPERIENCE="${TT_EXPERIENCE:-Legacy}"
case "$TT_EXPERIENCE" in Legacy|SubmarineV12) ;; *) echo "Invalid TT_EXPERIENCE";exit 2;; esac
TT_SUBMARINE_QA="${TT_SUBMARINE_QA:-0}"
case "$TT_SUBMARINE_QA" in 0|1) ;; *) echo "Invalid TT_SUBMARINE_QA";exit 2;; esac
if [ "$TT_SUBMARINE_QA" = 1 ] && [ "$TT_EXPERIENCE" != SubmarineV12 ]; then echo "QA requires SubmarineV12";exit 2;fi
export TT_EXPERIENCE TT_SUBMARINE_QA
cd "$(dirname "$0")/.."
# Never auto-select the first open Studio for the overhaul. The original
# Ocean production place is deliberately protected during V12 development.
if [ "$TT_EXPERIENCE" = SubmarineV12 ]; then
  if [ -z "${STUDIO_ID:-}" ]; then echo "V1.2 requires an explicit private STUDIO_ID"; exit 2; fi
  if ! [[ "${TT_EXPECT_PLACE_ID:-}" =~ ^(0|[1-9][0-9]{0,15})$ ]]; then echo "V1.2 requires an explicit TT_EXPECT_PLACE_ID"; exit 2; fi
  if [ "$TT_EXPECT_PLACE_ID" = 98704929584390 ]; then echo "Refusing V1.2 deployment into the original Ocean place"; exit 2; fi
  if [ "${SKIP_SKY:-0}" = 1 ]; then echo "V1.2 requires full deployment, not SKIP_SKY"; exit 2; fi
  if ! identity=$(mcp__roblox_studio_execute_luau --studio-id "$STUDIO_ID" --datamodel-type Edit --code 'return "TT_PLACE_ID:"..string.format("%.0f",game.PlaceId)' 2>&1); then
    echo "V1.2 Studio place identity could not be verified; no edits applied"; exit 2
  fi
  if ! printf '%s\n' "$identity" | grep -Eq "TT_PLACE_ID:$TT_EXPECT_PLACE_ID([^0-9]|$)"; then
    echo "V1.2 Studio place identity could not be verified; no edits applied"; exit 2
  fi
  # Verify every deployed source before touching a private place. Never start
  # a Play test after a failed or partially applied V1.2 deployment.
  python tools/check_v12_deployment.py || exit 2
  set -e
fi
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
    if ! r=$(mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Edit --code "$code" 2>&1); then
      sleep 2; continue
    fi
    if echo "$r" | grep -qE 'No Roblox Studio instances|Target is not reachable'; then sleep 2; continue; fi
    echo "$r" | head -6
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

# 1. Clean old/stale scripts & runtime systems; create folders/templates.
lua_edit '
local rs=game:GetService("ReplicatedStorage")
local sp=game:GetService("StarterPlayer").StarterPlayerScripts
local ws=game:GetService("Workspace")
local sss=game:GetService("ServerScriptService")
local rf=game:GetService("ReplicatedFirst")
local keepSky='$KEEP_SKY'
local selectedExperience="'$TT_EXPERIENCE'"
local submarineQA="'$TT_SUBMARINE_QA'"=="1"
local isV12=selectedExperience=="SubmarineV12"
ws:SetAttribute("TT_GameplayExperience",if isV12 then "SubmarineV12"else nil)
ws:SetAttribute("TT_SubmarineQA",if isV12 and submarineQA then true else nil)
for _,n in ipairs({"TT_SubmarineRuntimeReady","TT_SubmarineRuntimeError","TT_V12WorldSessionId"})do ws:SetAttribute(n,nil)end
-- Runtime-only roots; never delete the imported V12 Templates registry.
for _,n in ipairs({"TempestTideV12World","V12Submarines"})do local o=ws:FindFirstChild(n);if o and (n=="V12Submarines"or o:GetAttribute("TT_OverhaulWorld")==true)then o:Destroy()end end
for _,n in ipairs({"SubmarineShared","AquariumShared","SubcaptureShared","OverhaulUI","OverhaulWorldShared"})do local old=rs:FindFirstChild(n);if old then old:Destroy()end;local f=Instance.new("Folder");f.Name=n;f.Parent=rs end
for _,n in ipairs({"SubmarineServer","AquariumServer","SubcaptureServer","OverhaulWorldServer"})do local old=sss:FindFirstChild(n);if old then old:Destroy()end;local f=Instance.new("Folder");f.Name=n;f.Parent=sss end
local oldSub=sp:FindFirstChild("SubmarineClient");if oldSub then oldSub:Destroy()end

for _,parent in ipairs({rf,rs}) do local old=parent:FindFirstChild("Menu"); if old then old:Destroy() end end
for _,n in ipairs({"MenuBoot","HandoffSignals"}) do local old=rf:FindFirstChild(n); if old then old:Destroy() end end
local rfMenu=Instance.new("Folder"); rfMenu.Name="Menu"; rfMenu.Parent=rf
local rsMenu=Instance.new("Folder"); rsMenu.Name="Menu"; rsMenu.Parent=rs

local oldOcean=rs:FindFirstChild("OceanShared"); if oldOcean then oldOcean:Destroy() end
local ocean=Instance.new("Folder"); ocean.Name="OceanShared"; ocean.Parent=rs
local oldShip=rs:FindFirstChild("ShipShared"); if oldShip then oldShip:Destroy() end
local ship=Instance.new("Folder"); ship.Name="ShipShared"; ship.Parent=rs
local oldUnderwater=rs:FindFirstChild("UnderwaterShared"); if oldUnderwater then oldUnderwater:Destroy() end
local underwater=Instance.new("Folder"); underwater.Name="UnderwaterShared"; underwater.Parent=rs
local oldFishing=rs:FindFirstChild("FishingShared"); if oldFishing then oldFishing:Destroy() end
local fishing=Instance.new("Folder"); fishing.Name="FishingShared"; fishing.Parent=rs
for _,n in ipairs({"GameplayShared","GameplayClient"}) do local old=rs:FindFirstChild(n); if old then old:Destroy() end end
local gpShared=Instance.new("Folder"); gpShared.Name="GameplayShared"; gpShared.Parent=rs
local gpClient=Instance.new("Folder"); gpClient.Name="GameplayClient"; gpClient.Parent=rs
local oldGpServer=sss:FindFirstChild("GameplayServer"); if oldGpServer then oldGpServer:Destroy() end
local gpServer=Instance.new("Folder"); gpServer.Name="GameplayServer"; gpServer.Parent=sss
local oldQaHook=sss:FindFirstChild("TT_GameplayQAHook"); if oldQaHook then oldQaHook:Destroy() end
local oldTtGreybox=ws:FindFirstChild("TT_Greybox"); if oldTtGreybox then oldTtGreybox:Destroy() end

local killSP={"StormOceanClient","WaterClient","WaterSurfaceGui","OceanClient","OceanSeabedAnimator","StormLightningClient","TunnelClientBoot","DecorativeVfxCuller","MenuExperience","ShipClient","WorldRevealClient","UnderwaterClient","FishingClient","GameplayClient"}
for _,n in ipairs(killSP) do local s=sp:FindFirstChild(n); if s then s:Destroy() end end

for _,n in ipairs({"WaterSystem","StormOceanClient","OceanFloorSet","StormIsland","StormBoat","StormBoatVfx","StormRockFormations","StormRockProxies","StormFoamVfx","StormShoreBreakers","StormSprayRig","OceanBubbleVfxRig","IntroSequence","ExistingShip","WorldRevealVisuals","Tunnel","UnderwaterWorld","UnderwaterHabitats","OceanUnderlay","StormAudioEmitters","StormLightningVFX"}) do
  local s=ws:FindFirstChild(n); if s then s:Destroy() end
end
for _,child in ipairs(ws:GetChildren()) do
  if child:IsA("Folder") and string.sub(child.Name,1,13)=="StormWeather_" then child:Destroy() end
end

for _,n in ipairs({"StormOceanServer","OceanServer","StormLightningServer","VoyageMenuServer","VoyageLobbyServer","VoyageGameValidator","TunnelEnvironmentServer","StormWeatherDirectorServer","ShipSystemServer","UnderwaterServer","FishingService","OceanStateProvider","WorldNetworkAuthority"}) do
  local s=sss:FindFirstChild(n); if s then s:Destroy() end
end

local oldVoyageShared=rs:FindFirstChild("VoyageShared"); if oldVoyageShared then oldVoyageShared:Destroy() end
local oldVoyageRemotes=rs:FindFirstChild("VoyageRemotes"); if oldVoyageRemotes then oldVoyageRemotes:Destroy() end
local voyageShared=Instance.new("Folder"); voyageShared.Name="VoyageShared"; voyageShared.Parent=rs

local tide=rs:FindFirstChild("TempestTide")
if not tide then tide=Instance.new("Folder"); tide.Name="TempestTide"; tide.Parent=rs end
local weatherAssets=tide:FindFirstChild("WeatherAssets")
if weatherAssets then weatherAssets:Destroy() end
weatherAssets=Instance.new("Folder"); weatherAssets.Name="WeatherAssets"; weatherAssets.Parent=tide
local remotes=tide:FindFirstChild("Remotes")
if remotes then remotes:Destroy() end
remotes=Instance.new("Folder"); remotes.Name="Remotes"; remotes.Parent=tide
for _,rn in ipairs({"HelmInput","IntroStateChanged","IntroShipSternCleared","WaterfallLensEvent","ShipIntroReady","ShipBowImpact","ShipHullImpact","ShipSternClear"}) do
  local ev=Instance.new("RemoteEvent"); ev.Name=rn; ev.Parent=remotes
end

-- Sky templates: dark CaveSky + StormOceanSky (plain StormGrey open gradient;
-- clouds are runtime CloudCards, never a painted cloud skybox image).
local caveFace="rbxassetid://74824568540475"
local cave=Instance.new("Sky"); cave.Name="CaveSky"
cave.SkyboxBk=caveFace; cave.SkyboxDn=caveFace; cave.SkyboxFt=caveFace
cave.SkyboxLf=caveFace; cave.SkyboxRt=caveFace; cave.SkyboxUp=caveFace
cave.CelestialBodiesShown=false; cave.StarCount=0; cave.SunAngularSize=0; cave.MoonAngularSize=0
cave.Parent=weatherAssets
local storm=Instance.new("Sky"); storm.Name="StormOceanSky"
storm.SkyboxRt="rbxassetid://88441351756671"
storm.SkyboxLf="rbxassetid://88441351756671"
storm.SkyboxUp="rbxassetid://80154768900085"
storm.SkyboxDn="rbxassetid://130165588077738"
storm.SkyboxBk="rbxassetid://88441351756671"
storm.SkyboxFt="rbxassetid://88441351756671"
storm.CelestialBodiesShown=false; storm.StarCount=0; storm.SunAngularSize=0; storm.MoonAngularSize=0
storm.Parent=weatherAssets

-- Water SurfaceAppearance template (V6 PBR maps).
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

-- Revision 4 pre-authored ocean look templates. Roblox does not allow most
-- SurfaceAppearance map properties to be changed reliably at runtime, so each
-- look is configured here in Studio and the client selects one prebuilt clone.
local looks=rs:FindFirstChild("TT_OceanLooks")
if looks==nil then
  looks=Instance.new("Folder"); looks.Name="TT_OceanLooks"; looks.Parent=rs
end
local function setLookTemplate(name, colorMap, normalMap, roughnessMap)
  local sa=looks:FindFirstChild(name)
  if sa~=nil and not sa:IsA("SurfaceAppearance") then sa:Destroy(); sa=nil end
  if sa==nil then
    sa=Instance.new("SurfaceAppearance"); sa.Name=name; sa.Parent=looks
  end
  pcall(function() sa.ColorMap=colorMap end)
  pcall(function() sa.NormalMap=normalMap end)
  pcall(function() sa.RoughnessMap=roughnessMap end)
  pcall(function() sa.MetalnessMap="" end)
  pcall(function() sa.EmissiveMask="" end)
  pcall(function() sa.AlphaMode=Enum.AlphaMode.Overlay end)
  return sa
end
setLookTemplate("NorthAtlanticV6",
  "rbxassetid://103460126307086",
  "rbxassetid://118584742704503",
  "rbxassetid://99490818682928")
-- Navy revision (2026-12-25): the uploaded grey ColorMaps were opaque RGB and
-- AlphaMode.Overlay washed the vertex navy ramp out to silver. Reuse the V6
-- approved alpha-fleck overlay ColorMap and roughness map for both new looks;
-- their unique normal maps, UV/foam profiles and navy palette transforms keep
-- Abyssal Glass and Wind-Combed Steel distinct.
setLookTemplate("AbyssalGlass",
  "rbxassetid://103460126307086",
  "rbxassetid://75122607752023",
  "rbxassetid://99490818682928")
setLookTemplate("WindCombedSteel",
  "rbxassetid://103460126307086",
  "rbxassetid://108774385257248",
  "rbxassetid://99490818682928")
-- Caustic look: title-menu water look with wave-following caustic line overlay
-- (renderer adds WaterCausticsA/B Textures only for this look). Base uses the
-- approved V6 overlay/roughness maps plus V6 normal.
setLookTemplate("Caustic",
  "rbxassetid://103460126307086",
  "rbxassetid://118584742704503",
  "rbxassetid://99490818682928")

for _,n in ipairs({"OceanOverlayAppearance","StormCloudTemplates","StormLightningView"}) do
  local old=rs:FindFirstChild(n); if old then old:Destroy() end
end

-- Path A physically scaled units: 1 stud = 0.28 m -> real gravity ~35.02 studs/s^2.
ws.Gravity = if isV12 then 196.2 else 35.02
-- Runtime-created world systems (menu scene at y=3000, ocean, tunnel, ship, underwater)
-- require Instance Streaming OFF; validate separately before ever enabling it.
pcall(function()
  ws.StreamingEnabled = false
end)
if ws:FindFirstChild("SpawnLocation") then
  local sp0=ws:FindFirstChild("SpawnLocation")
  if sp0:IsA("BasePart") then
    sp0.CFrame=if isV12 then CFrame.new(0,6.5,0)else CFrame.new(-420, 7, 400)
    sp0.CanCollide=false
    sp0.CanTouch=false
    sp0.CanQuery=false
    sp0.Neutral=true
    sp0.Duration=0
  end
end
return "cleanup_done gravity="..tostring(ws.Gravity)
'

# 2. Prepare push payloads (all modules/scripts).
python - <<'PY'
import glob, json, os
SID=os.environ.get("STUDIO_ID","")
items=[
 ("src/shared/OceanWaves.luau","game.ReplicatedStorage.OceanShared.OceanWaves","ModuleScript"),
 ("src/shared/WorldNetProtocol.luau","game.ReplicatedStorage.OceanShared.WorldNetProtocol","ModuleScript"),
 ("src/client/WorldStateMirror.luau","game.ReplicatedStorage.OceanShared.WorldStateMirror","ModuleScript"),
 ("src/server/OceanStateProvider.luau","game.ServerScriptService.OceanStateProvider","ModuleScript"),
 ("src/server/WorldNetworkAuthority.server.luau","game.ServerScriptService.WorldNetworkAuthority","Script"),
 ("src/shared/PhysicsUnits.luau","game.ReplicatedStorage.OceanShared.PhysicsUnits","ModuleScript"),
 ("src/shared/WaveMath.luau","game.ReplicatedStorage.OceanShared.WaveMath","ModuleScript"),
 ("src/shared/OceanVisualSampling.luau","game.ReplicatedStorage.OceanShared.OceanVisualSampling","ModuleScript"),
 ("src/shared/OceanOpticsMath.luau","game.ReplicatedStorage.OceanShared.OceanOpticsMath","ModuleScript"),
 ("src/shared/OceanWaveEvents.luau","game.ReplicatedStorage.OceanShared.OceanWaveEvents","ModuleScript"),
 ("src/shared/OceanWaveTransport.luau","game.ReplicatedStorage.OceanShared.OceanWaveTransport","ModuleScript"),
 ("src/client/OceanReflectionController.luau","game.ReplicatedStorage.OceanShared.OceanReflectionController","ModuleScript"),
 ("src/shared/WaveSpectrumBuilder.luau","game.ReplicatedStorage.OceanShared.WaveSpectrumBuilder","ModuleScript"),
 ("src/shared/WaterSurfaceSampler.luau","game.ReplicatedStorage.OceanShared.WaterSurfaceSampler","ModuleScript"),
 ("src/shared/WaveDebug.luau","game.ReplicatedStorage.OceanShared.WaveDebug","ModuleScript"),
 ("src/water/StormOceanConfig.luau","game.ReplicatedStorage.OceanShared.StormOceanConfig","ModuleScript"),
 ("src/water/StormOceanRenderer.luau","game.ReplicatedStorage.OceanShared.StormOceanRenderer","ModuleScript"),
 ("src/water/StormOceanVisualProfiles.luau","game.ReplicatedStorage.OceanShared.StormOceanVisualProfiles","ModuleScript"),
 ("src/water/StormOceanLookProfiles.luau","game.ReplicatedStorage.OceanShared.StormOceanLookProfiles","ModuleScript"),
 ("src/client/OceanLookComparisonController.luau","game.ReplicatedStorage.OceanShared.OceanLookComparisonController","ModuleScript"),
 ("src/water/StormWaveSet.luau","game.ReplicatedStorage.OceanShared.StormWaveSet","ModuleScript"),
 ("src/shared/StormRockFormationCatalog.luau","game.ReplicatedStorage.OceanShared.StormRockFormationCatalog","ModuleScript"),
 ("src/shared/EnvironmentAssetCatalog.luau","game.ReplicatedStorage.OceanShared.EnvironmentAssetCatalog","ModuleScript"),
 ("src/shared/SurfaceMotionMath.luau","game.ReplicatedStorage.OceanShared.SurfaceMotionMath","ModuleScript"),
 ("src/client/SurfaceLifeDirector.luau","game.ReplicatedStorage.OceanShared.SurfaceLifeDirector","ModuleScript"),
 ("src/water/TunnelEnvironment.luau","game.ReplicatedStorage.OceanShared.TunnelEnvironment","ModuleScript"),
 ("src/water/StormWaterfallVfx.luau","game.ReplicatedStorage.OceanShared.StormWaterfallVfx","ModuleScript"),
 ("src/storm/StormCloudDeck.luau","game.ReplicatedStorage.OceanShared.StormCloudDeck","ModuleScript"),
 ("src/storm/StormPresets.luau","game.ReplicatedStorage.OceanShared.StormPresets","ModuleScript"),
 ("src/storm/StormWeather.luau","game.ReplicatedStorage.OceanShared.StormWeather","ModuleScript"),
 ("src/storm/StormSkyConfig.luau","game.ReplicatedStorage.OceanShared.StormSkyConfig","ModuleScript"),
 ("src/storm/StormSkyMotion.luau","game.ReplicatedStorage.OceanShared.StormSkyMotion","ModuleScript"),
 ("src/storm/StormWeatherDirector.luau","game.ReplicatedStorage.OceanShared.StormWeatherDirector","ModuleScript"),
 ("src/storm/StormAudio.luau","game.ReplicatedStorage.OceanShared.StormAudio","ModuleScript"),
 ("src/audio/StormFoleyConfig.luau","game.ReplicatedStorage.OceanShared.StormFoleyConfig","ModuleScript"),
 ("src/audio/StormFoley.luau","game.ReplicatedStorage.OceanShared.StormFoley","ModuleScript"),
 ("src/shared/StormLightningData.luau","game.ReplicatedStorage.OceanShared.StormLightningData","ModuleScript"),
 ("src/shared/StormAudioAssetOverrides.luau","game.ReplicatedStorage.OceanShared.StormAudioAssetOverrides","ModuleScript"),
 ("src/shared/SeaStateProfiles.luau","game.ReplicatedStorage.OceanShared.SeaStateProfiles","ModuleScript"),
 ("src/shared/SeaStateController.luau","game.ReplicatedStorage.OceanShared.SeaStateController","ModuleScript"),
 ("src/shared/OceanHeroVfx.luau","game.ReplicatedStorage.OceanShared.OceanHeroVfx","ModuleScript"),
 ("src/client/BubbleVfx.luau","game.ReplicatedStorage.OceanShared.BubbleVfx","ModuleScript"),
 ("src/client/StormSpray.luau","game.ReplicatedStorage.OceanShared.StormSpray","ModuleScript"),
 ("src/client/StormBoatVfx.luau","game.ReplicatedStorage.OceanShared.StormBoatVfx","ModuleScript"),
 ("src/client/StormShoreVfx.luau","game.ReplicatedStorage.OceanShared.StormShoreVfx","ModuleScript"),
 ("src/client/StormFoamVfx.luau","game.ReplicatedStorage.OceanShared.StormFoamVfx","ModuleScript"),
 ("src/client/DecorativeVfxCuller.luau","game.ReplicatedStorage.OceanShared.DecorativeVfxCuller","ModuleScript"),
 ("src/client/WaterLensDroplets.luau","game.ReplicatedStorage.OceanShared.WaterLensDroplets","ModuleScript"),
 ("src/client/StormLightningClient.luau","game.StarterPlayer.StarterPlayerScripts.StormLightningClient","LocalScript"),
 ("src/client/StormOceanClient.luau","game.StarterPlayer.StarterPlayerScripts.StormOceanClient","LocalScript"),
 ("src/client/TunnelClientBoot.luau","game.StarterPlayer.StarterPlayerScripts.TunnelClientBoot","LocalScript"),
 ("src/client/WorldRevealClient.luau","game.StarterPlayer.StarterPlayerScripts.WorldRevealClient","LocalScript"),
 ("src/server/StormOceanServer.luau","game.ServerScriptService.StormOceanServer","Script"),
 ("src/server/StormLightningServer.luau","game.ServerScriptService.StormLightningServer","Script"),
 ("src/server/StormWeatherDirectorServer.luau","game.ServerScriptService.StormWeatherDirectorServer","Script"),
 ("src/server/TunnelEnvironmentServer.luau","game.ServerScriptService.TunnelEnvironmentServer","Script"),
 ("src/voyage/VoyageConfig.luau","game.ReplicatedStorage.VoyageShared.VoyageConfig","ModuleScript"),
 ("src/voyage/VoyageData.luau","game.ReplicatedStorage.VoyageShared.VoyageData","ModuleScript"),
 ("src/voyage/VoyageMenuServer.luau","game.ServerScriptService.VoyageMenuServer","Script"),
 ("src/voyage/VoyageLobbyServer.luau","game.ServerScriptService.VoyageLobbyServer","Script"),
 ("src/voyage/VoyageGameValidator.luau","game.ServerScriptService.VoyageGameValidator","Script"),
 ("src/menu/MenuTheme.luau","game.ReplicatedFirst.Menu.MenuTheme","ModuleScript"),
 ("src/menu/MenuBootLoader.luau","game.ReplicatedFirst.Menu.MenuBootLoader","ModuleScript"),
 ("src/menu/MenuAssets.luau","game.ReplicatedFirst.Menu.MenuAssets","ModuleScript"),
 ("src/boot/MenuBoot.client.luau","game.ReplicatedFirst.MenuBoot","LocalScript"),
 ("src/menu/MenuTheme.luau","game.ReplicatedStorage.Menu.MenuTheme","ModuleScript"),
 ("src/menu/MenuUI.luau","game.ReplicatedStorage.Menu.MenuUI","ModuleScript"),
 ("src/menu/MenuAudio.luau","game.ReplicatedStorage.Menu.MenuAudio","ModuleScript"),
 ("src/menu/MenuSceneConfig.luau","game.ReplicatedStorage.Menu.MenuSceneConfig","ModuleScript"),
 ("src/menu/MenuSceneBuilder.luau","game.ReplicatedStorage.Menu.MenuSceneBuilder","ModuleScript"),
 ("src/menu/MenuSceneController.luau","game.ReplicatedStorage.Menu.MenuSceneController","ModuleScript"),
 ("src/menu/MenuStormVfx.luau","game.ReplicatedStorage.Menu.MenuStormVfx","ModuleScript"),
 ("src/menu/MenuExperience.client.luau","game.StarterPlayer.StarterPlayerScripts.MenuExperience","LocalScript"),
]
# Ship shared modules (src/ship/*.luau)
for path in sorted(glob.glob("src/ship/*.luau")):
    name=os.path.splitext(os.path.basename(path))[0]
    items.append((path, "game.ReplicatedStorage.ShipShared."+name, "ModuleScript"))
if os.path.exists("src/server/ShipSystemServer.luau"):
    items.append(("src/server/ShipSystemServer.luau","game.ServerScriptService.ShipSystemServer","Script"))
if os.path.exists("src/client/ShipClient.luau"):
    items.append(("src/client/ShipClient.luau","game.StarterPlayer.StarterPlayerScripts.ShipClient","LocalScript"))
# Underwater shared modules + server/client scripts
for path in sorted(glob.glob("src/underwater/*.luau")):
    name=os.path.splitext(os.path.basename(path))[0]
    items.append((path, "game.ReplicatedStorage.UnderwaterShared."+name, "ModuleScript"))
if os.path.exists("src/server/UnderwaterServer.luau"):
    items.append(("src/server/UnderwaterServer.luau","game.ServerScriptService.UnderwaterServer","Script"))
if os.path.exists("src/client/UnderwaterClient.luau"):
    items.append(("src/client/UnderwaterClient.luau","game.StarterPlayer.StarterPlayerScripts.UnderwaterClient","LocalScript"))
# Fishing shared modules + server/client scripts
for path in sorted(glob.glob("src/fishing/*.luau")):
    name=os.path.splitext(os.path.basename(path))[0]
    items.append((path, "game.ReplicatedStorage.FishingShared."+name, "ModuleScript"))
if os.path.exists("src/server/FishingService.server.luau"):
    items.append(("src/server/FishingService.server.luau","game.ServerScriptService.FishingService","Script"))
if os.path.exists("src/client/FishingClient.client.luau"):
    items.append(("src/client/FishingClient.client.luau","game.StarterPlayer.StarterPlayerScripts.FishingClient","LocalScript"))
# Gameplay shared pure modules
for path in sorted(glob.glob("src/gameplay_shared/*.luau")):
    name=os.path.splitext(os.path.basename(path))[0]
    items.append((path, "game.ReplicatedStorage.GameplayShared."+name, "ModuleScript"))
# Gameplay client modules + single bootstrap LocalScript
for path in sorted(glob.glob("src/gameplay_client/*.luau")):
    base=os.path.basename(path)
    if base.endswith(".client.luau"):
        name=base[:-len(".client.luau")]
        items.append((path, "game.StarterPlayer.StarterPlayerScripts."+name, "LocalScript"))
    else:
        name=os.path.splitext(base)[0]
        items.append((path, "game.ReplicatedStorage.GameplayClient."+name, "ModuleScript"))
# Gameplay server folder modules + bootstrap Script
for path in sorted(glob.glob("src/gameplay_server/*.luau")):
    base=os.path.basename(path)
    if base.endswith(".server.luau"):
        name=base[:-len(".server.luau")]
        items.append((path, "game.ServerScriptService.GameplayServer."+name, "Script"))
    else:
        name=os.path.splitext(base)[0]
        items.append((path, "game.ServerScriptService.GameplayServer."+name, "ModuleScript"))
# V1.2 source map: only the central server Script creates the V12 remotes.
# All client-safe pure modules are separate from server authority.
for name in ("SubmarineConfig","SubmarineFlightMath","SubmarineInputProtocol","SubmarineCameraMath",
             "SubmarineCameraController","SubmarineClientController","SubmarineInteractionContext",
             "SubmarineRigManifest","SubmarineVisualRig","SubmarineRigClient","SubmarineAimPresentation","SubmarineModuleRigManifest","SubmarineModuleRig","SubmarineStatusPresentation","SubmarineHangarPreview","SubmarinePodPresentation"):
    items.append(("src/submarine/"+name+".luau","game.ReplicatedStorage.SubmarineShared."+name,"ModuleScript"))
for name in ("SubmarineSessionService","SubmarineWorldAdapter","SubmarineCosmeticGear"):
    path="src/submarine/"+name+".luau"
    if os.path.exists(path): items.append((path,"game.ServerScriptService.SubmarineServer."+name,"ModuleScript"))
items.extend([
 ("src/submarine/SubmarineBootstrap.server.luau","game.ServerScriptService.SubmarineServer.SubmarineBootstrap","Script"),
 ("src/submarine/SubmarineClient.client.luau","game.StarterPlayer.StarterPlayerScripts.SubmarineClient","LocalScript"),
 ("src/overhaul_world/WorldConfig.luau","game.ReplicatedStorage.OverhaulWorldShared.WorldConfig","ModuleScript"),
 ("src/overhaul_world/WorldBuilder.luau","game.ReplicatedStorage.OverhaulWorldShared.WorldBuilder","ModuleScript"),
 ("src/overhaul_world/VisitorAvatarFactory.luau","game.ServerScriptService.OverhaulWorldServer.VisitorAvatarFactory","ModuleScript"),
])
for name in ("WorldArtBounds","WorldVisualBudgetRules","WorldVisualLOD","VisitorRouteRules","VisitorPresentation","AquariumExhibitRules","AquariumExhibitPresentation","AquariumPresentation","WorldEventPresentation","WorldEventVisualRules","WorldSurfacePresentation","AmbientSchoolPresentation","WorldAmbience","WorldAudio","WorldOpticsRules"):
    path="src/overhaul_world/"+name+".luau"
    if os.path.exists(path): items.append((path,"game.ReplicatedStorage.OverhaulWorldShared."+name,"ModuleScript"))
for name in ("AquariumCatalog","AquariumProfile","AquariumRules","PlotRegistry","GearCatalog","LateAquariumGrowth"):
    items.append(("src/aquarium/"+name+".luau","game.ReplicatedStorage.AquariumShared."+name,"ModuleScript"))
for name in ("ProfileStore","AquariumService","LegacyMigration","ResearchProgressionService","EnvironmentalEventService","GameplayMetrics"):
    path="src/aquarium/"+name+".luau"
    if os.path.exists(path): items.append((path,"game.ServerScriptService.AquariumServer."+name,"ModuleScript"))
for name in ("CreatureCatalog","CaptureRules","CreatureRules","MiremawRules","ArcadeControlRules","SubCaptureClient","CreatureMotion","CreatureVfxTiming","CreatureVfxClient"):
    path="src/subcapture/"+name+".luau"
    if os.path.exists(path): items.append((path,"game.ReplicatedStorage.SubcaptureShared."+name,"ModuleScript"))
for name in ("CreatureEncounterService","SubCaptureService","ArcadeControlService"):
    items.append(("src/subcapture/"+name+".luau","game.ServerScriptService.SubcaptureServer."+name,"ModuleScript"))
for path in sorted(glob.glob("src/overhaul_ui/*.luau")):
    name=os.path.splitext(os.path.basename(path))[0]
    items.append((path,"game.ReplicatedStorage.OverhaulUI."+name,"ModuleScript"))
if os.environ.get("SKIP_SKY")=="1":
    items=[it for it in items if not (it[0].startswith("src/storm/") or it[0].startswith("src/audio/") or "StormLightning" in it[0])]
manifest=[]
for i,(src,path,cls) in enumerate(items):
    if not os.path.exists(src):
        print("missing", src); continue
    out="_push_%03d.json"%i
    args={"file_path":path,"datamodel_type":"Edit","studio_id":SID,"className":cls,
          "edits":[{"old_string":"","new_string":open(src,encoding='utf-8').read()}]}
    json.dump(args,open(out,'w',encoding='utf-8'),ensure_ascii=False)
    manifest.append(out)
open("_tmp_push_list.txt","w").write("\n".join(manifest)+"\n")
print("prepared",len(manifest),"pushes")
PY

deployment_failed=0
while IFS= read -r f; do
  f="${f%$'\r'}"
  if [ ! -f "$f" ]; then deployment_failed=1; continue; fi
  ok=0
  for t in 1 2 3 4; do
    if ! r=$(mcp__roblox_studio_multi_edit "@$f" 2>&1); then
      line="Studio bridge rejected edit"; sleep 1; continue
    fi
    line=$(echo "$r" | head -1)
    if echo "$line" | grep -qE 'Created|Modified'; then echo "$f: $line"; ok=1; break; fi
    sleep 1
  done
  if [ "$ok" != 1 ]; then echo "$f: FAILED ($line)"; deployment_failed=1; fi
done < _tmp_push_list.txt
while IFS= read -r f; do rm -f "$f"; done < _tmp_push_list.txt
rm -f _tmp_push_list.txt
if [ "$TT_EXPERIENCE" = SubmarineV12 ] && [ "$deployment_failed" != 0 ]; then
  echo "V1.2 deployment incomplete; Play will not start. Retry the private place sync."
  exit 1
fi

# 2b. Force Realistic LightingStyle / prioritised lighting in Edit datamodel.
lua_edit '
local L=game:GetService("Lighting")
pcall(function()
  L.LightingStyle=Enum.LightingStyle.Realistic
  L.PrioritizeLightingQuality=true
end)
return "lightingStyle="..tostring(L.LightingStyle)
'

# 3. Report hierarchy.
lua_edit '
local rs=game:GetService("ReplicatedStorage")
local sp=game:GetService("StarterPlayer").StarterPlayerScripts
local sss=game:GetService("ServerScriptService")
local out={}
for _,p in ipairs({rs:FindFirstChild("OceanShared"), rs:FindFirstChild("ShipShared"), sp, sss}) do
  if p then for _,c in ipairs(p:GetChildren()) do out[#out+1]=c.Name..":"..c.ClassName end end
end
return "gravity="..tostring(workspace.Gravity).." | "..table.concat(out,", ")
'

if [ "$MODE" = "play" ] || [ "$MODE" = "replay" ]; then
  mcp__roblox_studio_start_stop_play --studio-id "$SID" --is-start 2>&1 | head -2
fi
