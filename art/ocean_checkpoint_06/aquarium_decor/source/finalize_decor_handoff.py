"""Final source-only additive handoff. Hash actual binary reimports and rendered
previews, check all proofs, emit registry replacement proposal (never edit runtime)."""
from pathlib import Path
import hashlib,json,math,zipfile
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def rec(p):return {'Path':p.relative_to(ROOT).as_posix(),'Bytes':p.stat().st_size,'SHA256':sha(p)}
geo=ROOT/'ACTUAL_DECOR_REIMPORT_GEOMETRY.json';fit=ROOT/'ACTUAL_DECOR_FULL_SOCKET_FIT.json';layout=ROOT/'ACTUAL_DECOR_SOCKET_SOURCE_PROOF.json'
attach=ROOT/'ACTUAL_DECOR_ORGANIC_ATTACHMENT_PROOF.json'; ar=json.loads(attach.read_text()); assert len(ar['Rows'])==4 and all(not r['UnattachedIslands'] and r['Islands']==r['ReachableFromRealBase'] for r in ar['Rows'])
g=json.loads(geo.read_text());f=json.loads(fit.read_text());assert g['SourceOnly'] and f['ProposedSafeCases']==4608 and f['CurrentKnownConflictCases']==384
rows=[];keys=[];fragment=['-- Source-only proposal: actual binary/reimport bounds. Never activates assets.','-- Replace the four existing Decor bounds/stats and ADD the exact optional LOD1 rows after private native import verification.','-- Preserve existing Required near keys; LOD1 is optional until verified.']
for r in g['Rows']:
 key=r['Key'];near=key.removesuffix('_LOD1');folder=ROOT/'models'/near;binary=folder/(key+'.glb');p=folder/(key+'_Actual_Reimport_Proof.json');render=folder/(key+'_Actual_Render.png');a=folder/(key+'_ArtistStats.json')
 assert sha(binary)==r['SHA256'];proof=json.loads(p.read_text());assert proof['SHA256']==r['SHA256'] and proof['Triangles']==r['Triangles'] and proof['ActualRender']['SHA256']==sha(render)
 assert r['MaxLeafTriangles']<20000 and r['ZeroDegenerateTriangles'] and r['Radius']<1
 with Image.open(render) as im:assert list(im.size)==proof['ActualRender']['Resolution']
 row=dict(r);row.update({'Binary':rec(binary),'ArtistStats':rec(a),'FreshRenderProof':rec(p),'ActualRender':rec(render)})
 if key==near:
  row['Editable']=rec(folder/(near+'.blend'));keys.append(key)
 wb=folder/(key+'_Actual_GeometryPreview.png'); wp=folder/(key+'_Actual_GeometryPreview_Proof.json')
 if wb.exists() and wp.exists():
  wr=json.loads(wp.read_text());assert wr['BinarySHA256']==r['SHA256'] and wr['PreviewSHA256']==sha(wb)
  row['GeometryPreview']=rec(wb);row['GeometryPreviewProof']=rec(wp)
 rows.append(row);vec=lambda b:'Vector3.new('+','.join(f'{v:.7f}' for v in b)+')'
 lo,hi=r['BoundsRoblox'];fragment += [f'b.Bounds.{key}={{{vec(lo)},{vec(hi)}}}',f'b.Stats.{key}={{Triangles={r["Triangles"]},Meshes={r["MeshCount"]},Bytes={r["Bytes"]}}}']
assert len(rows)==8 and len(keys)==4
assert all(any(x['Key']==r['Key'] and x['SHA256']==r['SHA256'] for x in rows) for r in ar['Rows'])
frag=ROOT/'WorldArtBounds_replacement_fragment.luau';frag.write_text('\n'.join(fragment)+'\n')
# Contact is laid out from the actual four accepted near renderer PNGs, no
# synthetic drawing or image-generation of models.
W,H=2050,1840;im=Image.new('RGB',(W,H),'#142c32');d=ImageDraw.Draw(im)
regular='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
fnt=lambda n,b=False:ImageFont.truetype(bold if b else regular,n)
d.text((64,30),'AQUARIUM  •  COLLECTIBLE DECOR',font=fnt(46,True),fill='#fff5dc');d.text((66,88),'Four original models, rendered from clean GLB imports.  •  Near / LOD1 triangle counts',font=fnt(25),fill='#b3d7ca')
pretty={'Decor_GlowLamp':'GLOW LAMP','Decor_ReefCoral':'REEF CORAL','Decor_RiverPlant':'RIVER PLANT','Decor_ViewingBench':'VIEWING BENCH'}
for i,key in enumerate(keys):
 a=next(x for x in rows if x['Key']==key);b=next(x for x in rows if x['Key']==key+'_LOD1');bb=Image.open(ROOT/a['ActualRender']['Path']).convert('RGB');x=42+(i%2)*987;y=146+(i//2)*832
 bb.thumbnail((961,748),Image.Resampling.LANCZOS);d.rounded_rectangle((x,y,x+966,y+802),radius=20,fill='#dfe4d9');im.paste(bb,(x+(966-bb.width)//2,y+(748-bb.height)//2));d.rectangle((x,y+746,x+966,y+801),fill='#edf0df');d.text((x+22,y+757),pretty[key],font=fnt(31,True),fill='#123f41');metric=f"{a['Triangles']:,} / {b['Triangles']:,} tris";d.text((x+945-d.textlength(metric,font=fnt(26)),y+760),metric,font=fnt(26),fill='#37605e')
d.text((66,1801),'BLENDER REIMPORT PREVIEW  •  Source-only, not Roblox Studio or published content',font=fnt(23),fill='#b3d7ca');contact=ROOT/'AquariumDecor_Actual_Contact.jpg';im.save(contact,quality=94,subsampling=0)
scriptfiles=sorted((ROOT/'source').glob('*.py'))+[ROOT/'audit_actual_decor_socket_constraints.luau']
manifest={'SchemaVersion':1,'Title':'Four original aquarium decor model families','SourceOnly':True,'NativeVerified':False,'NativePublished':False,'FitStatus':'22 existing safe sockets; exact two same-ID relocations required before production activation, all proposed 24 safe. No changes to production.', 'ProposedSocketLocalRoomPoints':{'Decor_ReefWing_04':[-7.5,.12,0],'Decor_BrineGallery_03':[7.5,.12,0]},'Axis':'Blender +X right, +Y forward, +Z up; Roblox +X right, -Z forward, +Y up','FloorOrigin':{'ArtistY':-.02,'ActualSourceSocketRoomY':.12,'ActualNativeRoomFloorY':.10},'GeometryProof':rec(geo),'ActualSourceLayoutProof':rec(layout),'AllSocketFitProof':rec(fit),'OrganicAttachmentProof':rec(attach),'WorldArtBoundsProposal':rec(frag),'Contact':rec(contact),'Readme':rec(ROOT/'README.md'),'SourceFiles':[rec(p)for p in scriptfiles],'Families':keys,'Variants':rows,'Summaries':{k:f[k]for k in ['SourceChecks','SourceStates','ActualRoutes','ContinuousSourceSegments','RadialYawInvariantCases','CurrentSafeCases','CurrentKnownConflictCases','ProposedSafeCases','MinNativeSolidGap','MinProposedVisitorGap','MinPairGap']}}
mp=ROOT/'DECOR_ART_MANIFEST.json';mp.write_text(json.dumps(manifest,indent=2)+'\n')
print('FINAL SOURCE ART HANDOFF',len(keys),'families',len(rows),'variants',sha(mp),rec(contact),flush=True)
