#!/usr/bin/env python3
"""Verify source-only V1.2 commit's exact rig interfaces and retained title inputs.
Full authored GLBs/WAVs/new textures live in the authorized local art workspace;
their absence from a scripting branch is not Studio readiness."""
import json, math, shutil, subprocess, sys, tempfile
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
def load(p):return json.loads(p.read_text(encoding="utf-8"))
frames={"GUPPY_01":"GUPPY-01","MANTA_02":"MANTA-02","TORTOISE_03":"TORTOISE-03","KRAKEN_04":"KRAKEN-04"}
mods=("BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance")
base=ROOT/"assets/models/submarine"
verified=0
for stem,fid in frames.items():
 rig=load(base/f"{stem}_rig.json");proof=load(base/f"{stem}_verification.json")
 assert rig["frameId"]==fid and proof["status"]=="PASS" and proof["frame"]==fid
 assert 0<proof["maxMeshTriangles"]<=20000 and proof["meshObjects"]>0
 assert len(rig["rigNodes"])==rig["nodeCount"]
 assert all(math.isfinite(x) and abs(x)<.01 for x in proof["markerErrorsStuds"].values())
 for name in ("SubRoot","CaptureMount","CaptureContact","Hardpoint_L","Hardpoint_R"):
  assert name in rig["rigNodes"]
 verified+=1
for id in mods:
 rig=load(base/"modules"/f"{id}_manifest.json");proof=load(base/"modules"/f"{id}_verification.json")
 assert rig["itemId"]==proof["itemId"]==id and rig["cosmeticOnly"] is True and proof["status"]=="PASS"
 assert 0<proof["maxSingleMeshTriangles"]<=20000 and proof["triangles"]==rig["triangleCount"]
 assert "ModuleRoot" in rig["rigNodes"] and "EffectOrigin" in rig["rigNodes"]
 verified+=1
# Rebuild generated source interfaces in a TEMP directory, never mutate checkout.
with tempfile.TemporaryDirectory() as d:
 temp=Path(d);shutil.copytree(base,temp/"assets/models/submarine")
 (temp/"src/submarine").mkdir(parents=True)
 for tool,out,args in (
  ("generate_submarine_rig_manifest.py","SubmarineRigManifest.luau",["--require-all"]),
  ("generate_submarine_module_rig_manifest.py","SubmarineModuleRigManifest.luau",[]),
 ):
  subprocess.run([sys.executable,str(ROOT/"tools"/tool),"--root",str(temp),*args],check=True,capture_output=True)
  assert (temp/"src/submarine"/out).read_bytes()==(ROOT/"src/submarine"/out).read_bytes(),f"stale generated native source {out}"
# Title authoring provenance must remain: original frame/pier, visible title
# water, sky, rain/lightning and the three actual used title thunder files.
paths=[
 "frame.glb","titlemenuwoodenpier.zip",
 "tools/gen_storm_water_pbr.py","tools/gen_storm_foam.py","assets/textures/Storm_FoamOverlay.png","assets/textures/Storm_FoamOverlay_preview.png",
 "assets/models/title_pier/titlemenuwoodenpier.glb",
 "assets/storm_grey/sky_side.png","assets/storm_grey/sky_up.png","assets/storm_grey/sky_down.png",
 "assets/storm/rain_streak.png","assets/storm/rain_sheet.png","assets/storm/lightning_core.png","assets/storm/lightning_glow.png",
 "assets/sky_moon/StormMoon_1024.png",
 "assets/textures/Storm_WaterOverlay.png","assets/textures/Water_Caustics_A.png","assets/textures/Water_Caustics_B.png","assets/textures/Storm_WaterDetail.png",
 "assets/audio/final/thunder_close_1.wav","assets/audio/final/thunder_mid_1.wav","assets/audio/final/thunder_far_1.wav",
 "records/asset_ids/_asset_ids_menu.json","records/asset_ids/_asset_ids_menu_audio.json","records/asset_ids/_asset_ids_menu_ui.json",
 "records/asset_ids/_asset_ids_menu_frame.json","records/asset_ids/_asset_ids_title_pier.json",
]
for rel in paths: assert (ROOT/rel).is_file(),f"missing retained title source {rel}"
ledgers=list((ROOT/"records/asset_ids").glob("*.json"))
for p in ledgers: load(p)
print(f"PASS source-only V1.2: {verified} exact artist rig interfaces, generated Luau byte-identical, {len(paths)} protected title inputs, {len(ledgers)} valid local ledgers; Studio import/published content remains unproven")
