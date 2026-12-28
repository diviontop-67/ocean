"""Source-only exact final preview and provenance pack. All actual binaries,
reimports, native-shaped bounds, support proofs and render hashes must match.
No placement or runtime registry edits are performed."""
from pathlib import Path
import json,hashlib,zipfile,math
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def rec(p):return {'Path':p.relative_to(ROOT).as_posix(),'SHA256':sha(p),'Bytes':p.stat().st_size}
geom=ROOT/'ACTUAL_HABITAT_BACKDROP_REIMPORT.json';support=ROOT/'ACTUAL_HABITAT_SUBSTRATE_CONTACT.json';g=json.loads(geom.read_text());s=json.loads(support.read_text());assert g['SourceOnly'] and s['SourceOnly'] and not g['NativeVerified'] and not s['NativeVerified']
site=ROOT/'PROSPECTIVE_HABITAT_SITE_SOURCE_PROOF.json';site_candidates=ROOT/'PROSPECTIVE_HABITAT_SITE_CANDIDATES.json';st=json.loads(site.read_text());assert st['SourceOnly'] and not st['NativeVerified'] and not st['WorldPlacementActivated'] and st['Checks']==7012 and len(st['Alternatives'])==8
for source,digest in st['SourceInputHashes'].items():assert sha(ROOT.parents[1]/source)==digest,(source,'source snapshot changed, rerun actual proof before packaging')
assert len(g['Rows'])==4 and len(s['Rows'])==4 and all(x['ActuallySupported']==x['ActualStructures'] for x in s['Rows'])and sum(x['ActualStructures']for x in s['Rows'])==52
rows=[];near=[];fragment=['-- Source-only addition proposal; optional visual models, NOT live placement.','-- Do not set Required or native verification until actual authorized import/placement gate.']
for r in g['Rows']:
 key=r['Key'];k=key.removesuffix('_LOD1');folder=ROOT/'models'/k;p=folder/(key+'.glb');a=folder/(key+'_ArtistStats.json');image=folder/(key+'_Actual_Render.png');rp=image.with_suffix('.json');proof=json.loads(rp.read_text());assert sha(p)==r['SHA256']==proof['InputBinarySHA256'] and sha(image)==proof['PreviewSHA256'] and proof['SourceOnly'] and not proof['NativeVerified'];assert r['ZeroDegenerateTriangles'] and r['MaxLeafTriangles']<20000
 assert any(x['SHA256']==r['SHA256'] and x['Key']==key for x in s['Rows'])
 with Image.open(image)as im:assert list(im.size)==proof['Resolution']
 row=dict(r);row.update({'Binary':rec(p),'ArtistStats':rec(a),'ActualRender':rec(image),'ActualRenderProof':rec(rp)})
 if k==key:row['Editable']=rec(folder/(key+'.blend'));near.append(key)
 # Optional current GeometryPreview only if its input binary hash still matches.
 wp=folder/(key+'_Actual_GeometryPreview.json');wi=wp.with_suffix('.png')
 if wp.exists()and wi.exists():
  q=json.loads(wp.read_text())
  if q.get('InputBinarySHA256')==r['SHA256'] and q.get('PreviewSHA256')==sha(wi):row['GeometryPreview']=rec(wi);row['GeometryPreviewProof']=rec(wp)
 rows.append(row);v=lambda q:'Vector3.new('+','.join(f'{x:.7f}'for x in q)+')';lo,hi=r['BoundsRoblox'];fragment +=[f'b.Bounds.{key}={{{v(lo)},{v(hi)}}}',f'b.Stats.{key}={{Triangles={r["Triangles"]},Meshes={r["MeshCount"]},Bytes={r["Bytes"]}}}']
assert len(near)==2 and len(rows)==4
frag=ROOT/'WorldArtBounds_additions_fragment.luau';frag.write_text('\n'.join(fragment)+'\n')
# The actual near imports side-by-side; no synthetic drawing of organisms.
W,H=2250,1160;im=Image.new('RGB',(W,H),'#0c2734');draw=ImageDraw.Draw(im);reg='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=lambda n,b=False:ImageFont.truetype(bold if b else reg,n)
draw.text((54,24),'DEEP OCEAN  •  LIVING HABITAT BACKDROPS',font=f(44,True),fill='#fff2dd');draw.text((58,82),'Two distinct original model families, rendered from their actual exported GLBs.',font=f(27),fill='#a3d1d3')
order=['Habitat_GlassSpongeBasketColony','Habitat_DeepTubewormField'];names=['GLASS SPONGE BASKET COLONY','DEEP TUBEWORM FIELD'];descs=['Five hollow silica-like baskets  •  510 actual apertures','21 pale hollow tubes  •  18 red plume crowns']
for i,k in enumerate(order):
 r=next(q for q in rows if q['Key']==k);l=next(q for q in rows if q['Key']==k+'_LOD1');p=ROOT/r['ActualRender']['Path'];img=Image.open(p).convert('RGB');img.thumbnail((1053,842),Image.Resampling.LANCZOS);x=40+i*1090;y=136;draw.rounded_rectangle((x,y,x+1075,y+956),radius=20,fill='#23454b');im.paste(img,(x+(1075-img.width)//2,y+(842-img.height)//2));draw.text((x+22,y+849),names[i],font=f(32,True),fill='#fff3dd');draw.text((x+22,y+893),descs[i],font=f(24),fill='#c6dedd');metric=f"{r['Triangles']:,} / {l['Triangles']:,} tris  •  Near / LOD1";draw.text((x+22,y+929),metric,font=f(22),fill='#c6dedd')
draw.text((55,1121),'ACTUAL BLENDER REIMPORT PREVIEWS  •  Source-only backdrop art; not native Roblox Studio, world placement or live gameplay',font=f(22),fill='#a3d1d3');contact=ROOT/'DeepHabitatBackdrops_Actual_Contact.jpg';im.save(contact,quality=94,subsampling=0)
manifest={'SchemaVersion':1,'Title':'Two distinct original deep ocean habitat backdrop models','SourceOnly':True,'NativeVerified':False,'NativePublished':False,'WorldPlacementActivated':False,'Scope':'Optional decorative benthic source assets only. No capture species, rewards, environmental damage, navigation, collision, audio or placement authority changes. Prospective sites must be validated against exact accepted source and art composition before integration.','BiologicalReferenceLinks':['https://oceanexplorer.noaa.gov/ocean-fact/glass-sponges/','https://www.mbari.org/animal/giant-tubeworm/'],'Axis':'Blender +X,+Y forward,+Z up; Roblox +X,-Z forward,+Y up','Origin':'Seabed-relative base, actual minY=-.06. Use exact source floor datum and full geometry clearance before deployment.','IndependentGeometryProof':rec(geom),'IndependentSubstrateContact':rec(support),'ProspectiveSourceFitProof':rec(site),'ProspectiveSiteCandidateInput':rec(site_candidates),'WorldArtBoundsOptionalProposal':rec(frag),'Contact':rec(contact),'Design':rec(ROOT/'DESIGN.md'),'Readme':rec(ROOT/'README.md'),'SourceFiles':[rec(p)for p in sorted([*(ROOT/'source').glob('*.py'),*(ROOT/'source').glob('*.luau')])],'ProspectiveUnactivatedSites':{'AllMutuallyExclusivePerFamilyAlternatives':st['Alternatives'],'RecommendedGlass':{'Position':[263,-124.96,470],'Scale':1.6,'MinimumConservativeSourceGap':6.184420944096134},'RecommendedTubeworm':{'Position':[510,-124.96,147],'Scale':1.45,'MinimumConservativeSourceGap':2.215993583107604},'Certification':'Actual conservative canonical source + 88 retained prior and 24 proposed art footprints, 12 school envelopes and 34 spawn rows. No future whole-scene mesh/native activation; terrain owner must rerun after any source changes.'},'VariantRows':rows}
me=ROOT/'HABITAT_BACKDROP_ART_MANIFEST.json';me.write_text(json.dumps(manifest,indent=2)+'\n')
# Strict explicit packaging, no old drafts/cache/unverified paths.
files={}
def walk(q):
 if isinstance(q,dict):
  if all(k in q for k in ('Path','Bytes','SHA256')):
   p=ROOT/q['Path'];assert p.resolve().is_relative_to(ROOT.resolve())and p.is_file()and p.stat().st_size==q['Bytes']and sha(p)==q['SHA256'];files[q['Path']]=p
  for x in q.values():walk(x)
 elif isinstance(q,list):
  for x in q:walk(x)
walk(manifest);files[me.name]=me;assert sum(p.suffix=='.glb'for p in files.values())==4 and sum(p.suffix=='.blend'for p in files.values())==2
out=ROOT.parent/'DeepHabitatBackdrops_ActualVerified_SourceOnly.zip'
with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6)as z:
 for k,p in sorted(files.items()):z.write(p,'habitat_backdrops/'+k)
with zipfile.ZipFile(out)as z:assert len(z.namelist())==len(files)and z.testzip() is None
print('FINAL BACKDROP HANDOFF',rec(me),rec(contact),'ZIP',out.stat().st_size,sha(out),len(files),'files')
