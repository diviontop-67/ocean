#!/usr/bin/env python3
"""Make a clear labelled sheet from actual saved Blender render pixels, and
seal exact raw/model/source and proof bytes. No native import claim."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import hashlib,json,sys
ROOT=Path(__file__).resolve().parents[1]
rows=[('Pufferfish','Carinotetraodon travancoricus','Fish_PeaPuffer_A'),('Butterflyfish','Pantodon buchholzi','Fish_FreshwaterButterflyfish_A'),('Pencilfish','Nannostomus marginatus','Fish_DwarfPencilfish_A'),('Gudgeon','Tateurndina ocellicauda','Fish_PeacockGudgeon_A'),('Sparkling Gourami','Trichopsis pumila','Fish_SparklingGourami_A'),('Black Skirt Tetra','Gymnocorymbus ternetzi','Fish_BlackSkirtTetra_A')]
hashfile=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def make_contact():
 out=Image.new('RGB',(1440,1400),'#051b29');d=ImageDraw.Draw(out)
 fonts=Path('/usr/share/fonts/truetype/dejavu')
 bold=ImageFont.truetype(str(fonts/'DejaVuSans-Bold.ttf'),43);small=ImageFont.truetype(str(fonts/'DejaVuSans.ttf'),22);body=ImageFont.truetype(str(fonts/'DejaVuSans-Bold.ttf'),25);fine=ImageFont.truetype(str(fonts/'DejaVuSans-Oblique.ttf'),17)
 d.text((42,27),'FRESHWATER SPECIALTY COLLECTION',font=bold,fill='#f2fbfa');d.text((44,84),'Six distinctive freshwater species • original stylized 3D assets • offline Blender renders',font=small,fill='#b2e3e5')
 for i,(label,latin,key) in enumerate(rows):
  x=34+(i%2)*703;y=141+(i//2)*406;w=670;h=383
  d.rounded_rectangle((x,y,x+w,y+h),radius=18,fill='#093240',outline='#2e6570',width=2)
  p=ROOT/'models'/key/(key+'_Beauty.png');im=Image.open(p).convert('RGB');im.thumbnail((631,288),Image.Resampling.LANCZOS)
  out.paste(im,(x+(w-im.width)//2,y+10));d.text((x+21,y+308),label,font=body,fill='#f4fcfa');d.text((x+22,y+343),latin,font=fine,fill='#a6d4d9')
 d.text((42,1366),'SOURCE ART ONLY  •  3 skinned LODs each  •  no species/capture authority or Roblox native import',font=small,fill='#91bbc8')
 p=ROOT/'reports'/'Freshwater_Specialty_Collection.png';out.save(p);return p
def main():
 gate=read(ROOT/'reports'/'RAW_GLTF_GATE.json');fit=read(ROOT/'reports'/'GUPPY_VISUAL_GEOMETRY_SOURCE_PROOF.json')
 assert len(gate['rows'])==6 and len(fit['Rows'])==18 and gate['checks']>5000
 output=[];loops=poses=fallback=0;allMax=0;minClear=10
 for label,latin,key in rows:
  path=ROOT/'models'/key;vr=read(path/(key+'_AllLODs_Verified.json'));rna=next(g for g in gate['rows'] if g['key']==key)
  local=[]
  for r,b in zip(vr['variants'],rna['tiers']):
   stem=Path(r['file']).stem;g=path/(stem+'.glb');e=read(path/(stem+'_EyeTopology_Verified.json'));m=read(path/(stem+'_RuntimeMotion_Verified.json'));f=next(x for x in fit['Rows']if x['Model']==stem)
   actual=hashfile(g);assert actual==r['sha256']==e['sha256']==m['sha256']==b['sha256']==f['RawSHA256'];assert r['cleanBlenderReimport'] and r['largest_mesh']==b['maxMesh']<20000 and len(r['animations'])==7 and len(e['eyes'])==2 and m['poses']==320 and f['MeasuredExtraVisualClearance']>0
   loops+=len(r['animations']);poses+=sum(x['samples']for x in r['animations']);fallback+=m['poses'];allMax=max(allMax,b['maxMesh']);minClear=min(minClear,f['MeasuredExtraVisualClearance'])
   local.append({'key':stem,'file':str(g.relative_to(ROOT)),'sha256':actual,'triangles':r['triangles'],'maxMesh':r['largest_mesh'],'restX_Y_Z':r['rest_dims_Blender_X_Y_Z'],'bones':r['bone_count'],'maxInfluences':r['max_influences'],'eyeSharedPositions':e['sharedSkullEyePositions'],'sampledGuppyVisualClearance':f['MeasuredExtraVisualClearance'],'animations':len(r['animations']),'fallbackSamples':m['poses']})
  p=path/(key+'_Beauty.png');assert p.is_file();output.append({'label':label,'scientific':latin,'key':key,'editableBlend':str((path/(key+'.blend')).relative_to(ROOT)),'editableSHA256':hashfile(path/(key+'.blend')),'hero':str(p.relative_to(ROOT)),'heroSHA256':hashfile(p),'variants':local,'sourceOnly':True})
 contact=make_contact()
 files=[]
 for p in sorted(ROOT.rglob('*')):
  if p.is_file() and '__pycache__' not in p.parts and p.suffix not in ['.log','.blend1'] and p.name!='STARTER_SPECIALTY_ART_MANIFEST.json':
   # The first standalone raw gate was exact puffer but redundant; preserve
   # source proof, omit redundant baseline log and temporary verification.
   if p.name=='Fish_PeaPuffer_A_RAW_GATE.json':continue
   files.append({'path':str(p.relative_to(ROOT)),'bytes':p.stat().st_size,'sha256':hashfile(p)})
 doc={'scope':'6 original visual-only freshwater starter candidates with distinct anatomy; no registered species/stats/spawns/runtime or native import','species':output,'modelCount':6,'GLBCount':18,'maxIndividualMesh':allMax,'rawChecks':gate['checks'],'authoredClips':loops,'authoredPoseSamples':poses,'existingFallbackSamples':fallback,'guppyVisualChecks':fit['Checks'],'smallestSampledGuppyClearanceStuds':minClear,'nativeStudioVerified':False,'contact':str(contact.relative_to(ROOT)),'contactSHA256':hashfile(contact),'files':files}
 out=ROOT/'STARTER_SPECIALTY_ART_MANIFEST.json';out.write_text(json.dumps(doc,indent=2));print(json.dumps({k:doc[k] for k in ('modelCount','GLBCount','maxIndividualMesh','rawChecks','authoredClips','authoredPoseSamples','existingFallbackSamples','guppyVisualChecks','smallestSampledGuppyClearanceStuds')},indent=2));print('MANIFEST',hashfile(out),len(files))
if __name__=='__main__':main()
