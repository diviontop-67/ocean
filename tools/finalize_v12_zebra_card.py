#!/usr/bin/env python3
"""Normalize the actual transparent model render into the optional original
card source, preserving the existing seven immutable artwork files."""
from pathlib import Path
from PIL import Image
import argparse,hashlib,json
ROOT=Path(__file__).resolve().parents[1]
TARGET=ROOT/"assets/collection_previews_extensions/zebra"
GLB=ROOT/"art/ocean_checkpoint_02/creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb"
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def main():
    p=argparse.ArgumentParser();p.add_argument("render",type=Path);a=p.parse_args()
    im=Image.open(a.render).convert("RGBA");assert im.size==(1024,640)
    x0,y0,x1,y1=im.getchannel("A").point(lambda q:255 if q>16 else 0).getbbox()
    crop=(max(0,x0-6),max(0,y0-6),min(im.width,x1+6),min(im.height,y1+6))
    trim=im.crop(crop);trim.thumbnail((476,276),Image.Resampling.LANCZOS)
    result=Image.new("RGBA",(512,320));result.paste(trim,((512-trim.width)//2,(320-trim.height)//2))
    TARGET.mkdir(parents=True,exist_ok=True);out=TARGET/"ZEBRAANGELFISH.png";result.save(out,optimize=True)
    alpha=result.getchannel("A");hist=alpha.histogram();bounds=alpha.point(lambda q:255 if q>16 else 0).getbbox()
    assert alpha.getextrema()==(0,255) and all(alpha.crop(b).getextrema()==(0,0) for b in ((0,0,512,1),(0,319,512,320),(0,0,1,320),(511,0,512,320)))
    card={"File":out.name,"SHA256":sha(out),"Bytes":out.stat().st_size,"Width":512,"Height":320,"RobloxImageId":None,"SourceSHA256":sha(GLB),"OriginalRenderSHA256":sha(a.render),"SourceGLB":str(GLB.relative_to(ROOT)),"SourceRenderSize":list(im.size),"SourceCrop":list(crop),"AlphaBounds":list(bounds),"AlphaMin":0,"AlphaMax":255,"AlphaFullyTransparentPixels":hist[0],"AlphaFullyOpaquePixels":hist[255],"AlphaNearOpaquePixels":sum(hist[250:]),"SpeciesName":"Zebra Angelfish","Rarity":"Uncommon","WaterType":"Freshwater","Description":"Original tall diamond-shaped ivory and black zebra striped fish with trailing pelvic fins; source model actual cutout."}
    manifest={"SchemaVersion":1,"SourceOnly":True,"NativePublished":False,"NativeVerified":False,"Status":"StagedDefaultDisabledExtension","AuthoringMethod":"Actual clean Blender reimport of the approved original exact low-poly Zebra Angelfish skin, neutral source pose, transparent soft studio lighting; no new geometry or copied illustration.","RuntimeContract":"Optional Templates.CollectionPreviews/ZEBRAANGELFISH verified ImageLabel after authorized import; no ID or disclosure on undiscovered cards.","Cards":{"ZEBRAANGELFISH":card}}
    (TARGET/"artwork_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(out,sha(out),bounds)
if __name__=="__main__":main()
