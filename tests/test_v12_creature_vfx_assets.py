"""Original creature effect atlases: source reproducibility and safe import metadata."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/"assets/models/overhaul_world/creature_vfx_textures"
GEN=BASE.parent/"source/build_creature_vfx_atlas.py"
m=json.loads((BASE/"creature_vfx_manifest.json").read_text())
assert len(m["Files"])==6
assert m["TotalDecodedRGBABytes"]==3*(512**2+128**2)*4==3342336
assert m["Preview"]["SHA256"]==hashlib.sha256((BASE/m["Preview"]["File"]).read_bytes()).hexdigest()
checks=3
def check(ok,message):
    global checks
    checks+=1
    assert ok,message
for key,row in m["Files"].items():
    p=BASE/row["File"]
    check(p.is_file() and p.stat().st_size==row["Bytes"],key+" exact raw file")
    check(hashlib.sha256(p.read_bytes()).hexdigest()==row["SHA256"],key+" exact hash")
    check(row["RobloxAssetId"] is None and row["TemplatePath"]=="TempestTide.V12.Templates.VFX."+key,"no fabricated ID / canonical template")
    im=Image.open(p);arr=np.asarray(im)
    check(im.mode=="RGBA" and list(im.size)==row["Size"] and row["CellPx"]==128 and row["GutterPx"]==7,key+" texture contract")
    if key.endswith("_4x4"):
        check(im.size==(512,512) and row["Grid"]==[4,4] and row["FrameCount"]==16,"grid 16 frames")
        masks=[]
        for i in range(16):
            y=i//4*128;x=i%4*128
            alpha=arr[y:y+128,x:x+128,3];masks.append(alpha)
            check(not any(np.any(v) for v in (alpha[:7],alpha[-7:],alpha[:,:7],alpha[:,-7:])),key+" clear mip gutter")
            check(int(alpha.max())<=245,key+" controlled opacity")
        check(not np.any(masks[0]) and not np.any(masks[-1]),key+" exact clear endpoints")
        check(max(int(a.max()) for a in masks[2:-2])>=80,key+" visible content")
        check(len({a.tobytes() for a in masks[1:-1]})>=13,key+" authored temporal variation")
        if "Silt" in key:check(np.max(arr[:,:,3])<=147,"silt does not become opaque")
    else:
        static=row["StaticFrom"];atlas=Image.open(BASE/m["Files"][static["Atlas"]]["File"]);i=static["Frame"]
        crop=atlas.crop((i%4*128,i//4*128,i%4*128+128,i//4*128+128))
        check(crop.tobytes()==im.tobytes() and im.size==(128,128),"static exact authored frame")
        check(row["Grid"]==[1,1] and np.max(arr[:,:,3])>60,"mobile readable fallback")
with tempfile.TemporaryDirectory() as d:
    dest=Path(d)
    subprocess.run([sys.executable,str(GEN),"--out",d],check=True,capture_output=True)
    for name in [r["File"] for r in m["Files"].values()]+[m["Preview"]["File"],"creature_vfx_manifest.json"]:
        check((BASE/name).read_bytes()==(dest/name).read_bytes(),"deterministic source generation "+name)
print("V12 original creature flipbook asset checks:",checks)
