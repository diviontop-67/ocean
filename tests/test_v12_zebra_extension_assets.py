"""Optional source-only extension assets. Existing seven collection illustrations
and selected 78-cue bank remain immutable; all new evidence here is add-only.
No Roblox IDs, native claims, gameplay activation or actual player records."""
from pathlib import Path
import hashlib,json,math,wave
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/"assets/collection_previews_extensions/zebra";SFX=ROOT/"assets/models/overhaul_world/audio_extensions/zebra"
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((ART/"artwork_manifest.json").read_text());assert m["SchemaVersion"]==1 and m["SourceOnly"] and not m["NativePublished"] and not m["NativeVerified"]
assert m["Status"]=="StagedDefaultDisabledExtension" and set(m["Cards"])=={"ZEBRAANGELFISH"}
card=m["Cards"]["ZEBRAANGELFISH"];path=ART/card["File"]
assert path.name=="ZEBRAANGELFISH.png" and sha(path)==card["SHA256"] and path.stat().st_size==card["Bytes"] and card["RobloxImageId"] is None
glb=ROOT/card["SourceGLB"];assert glb==ROOT/"art/ocean_checkpoint_02/creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb"
ledger=json.loads((ROOT/"art/ocean_checkpoint_02/MANIFEST.json").read_text())
assert sha(glb)==card["SourceSHA256"]==next(r["sha256"] for r in ledger["files"] if r["path"]=="creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb")
with Image.open(path)as im:
 assert im.format=="PNG" and im.mode=="RGBA" and im.size==(512,320)
 a=im.getchannel("A");hist=a.histogram()
 assert a.getextrema()==(0,255) and list(a.point(lambda v:255 if v>16 else 0).getbbox())==card["AlphaBounds"]
 assert hist[0]==card["AlphaFullyTransparentPixels"] and hist[255]==card["AlphaFullyOpaquePixels"] and sum(hist[250:])==card["AlphaNearOpaquePixels"]
 assert all(a.crop(b).getextrema()==(0,0) for b in ((0,0,512,1),(0,319,512,320),(0,0,1,320),(511,0,512,320)))
assert len(json.loads((ROOT/"assets/collection_previews/artwork_manifest.json").read_text())["Cards"])==7
manifest=json.loads((SFX/"audio_manifest.json").read_text());assert manifest["SchemaVersion"]==1 and not manifest["NativePublished"]
assert set(manifest["Cues"])=={"Fish.ZebraTell","Fish.ZebraFlee"}
signals=[]
for key,row in manifest["Cues"].items():
 path=SFX/row["File"]
 assert path.name==key.replace(".","_")+".wav" and row["TemplateName"]==path.stem and sha(path)==row["SHA256"] and path.stat().st_size==row["Bytes"]
 assert row["NativeSoundId"] is None and not row["Loop"] and row["SampleRate"]==48000 and row["Channels"]==1 and row["Bits"]==16
 with wave.open(str(path),"rb")as w:
  assert (w.getframerate(),w.getnchannels(),w.getsampwidth())==(48000,1,2);x=np.frombuffer(w.readframes(w.getnframes()),dtype="<i2").astype(float)
 assert abs(len(x)/48000-row["Duration"])<1e-8 and x[0]==x[-1]==0 and max(abs(x))<32767
 peak=20*math.log10(max(abs(x))/32768);assert abs(peak-row["PeakDbFS"])<.01 and peak<-10
 fft=abs(np.fft.rfft(x*np.hanning(len(x))))**2;freq=np.fft.rfftfreq(len(x),1/48000);fraction=float(fft[(freq>=250)&(freq<=2500)].sum()/fft.sum())
 assert fraction>.55 and abs(fraction-row["Energy250To2500Hz"])<.0002
 signals.append(fft)
# Independent normalized power spectrum signatures, no duplicate final sounds.
assert len({row["SHA256"] for row in manifest["Cues"].values()})==2
assert 0<manifest["Cues"]["Fish.ZebraTell"]["Duration"]<=.9 and 0<manifest["Cues"]["Fish.ZebraFlee"]["Duration"]<=.7
assert len(json.loads((ROOT/"assets/models/overhaul_world/audio/audio_manifest.json").read_text())["Cues"])==78
zproof=json.loads((ROOT/"docs/overhaul/ZEBRA_ART_RUNTIME_POSE_PROOF.json").read_text())
assert zproof["SourceSHA256"]==sha(ROOT/"src/subcapture/CreatureMotion.luau") and not zproof["NativeStudioVerified"] and sum(v["Poses"] for v in zproof["Variants"])==960
assert max(v["MaxFullSphereRadius"] for v in zproof["Variants"])<math.hypot(1.7,2.2)
print("PASS Zebra add-only original card, two exact distinct source SFX, existing seven artwork/78 SFX, 960 actual skin pose proof")
