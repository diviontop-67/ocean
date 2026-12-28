import json,hashlib
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parent.parent;PROOF=ROOT/'reports'/'Actual_Grove_Plate_Binary_Reimport_Proof.json';SITE=ROOT/'reports'/'Actual_Source_Site_Candidate_Proof.json';SHAPE=ROOT/'reports'/'ActualDistinctSilhouetteAudit.json';d=json.loads(PROOF.read_text());assert d['Checks']==94 and json.loads(SITE.read_text())['Checks']==1588

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inf(p):return {'Path':str(p.relative_to(ROOT)),'SHA256':sha(p),'Bytes':p.stat().st_size}
keys=['Habitat_GiantKelpHoldfastGrove_A','Habitat_PlateCoralShelf_A'];heroes=[keys[0]+'_Hero.png',keys[1]+'_AnatomicalFinal_Hero.png'];a=Image.new('RGB',(1840,1260),'#102b36');draw=ImageDraw.Draw(a);font='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';big=ImageFont.truetype(font,40);med=ImageFont.truetype(font,27);small=ImageFont.truetype(font,19)
draw.text((34,20),'GIANT UNDERWATER HABITAT FAMILIES',font=big,fill='#f0e6d1');draw.text((36,72),'Actual fresh GLB renders • independently framed • true authored dimensions',font=small,fill='#9ed7bf')
for i,p in enumerate(heroes):
 im=Image.open(ROOT/'previews'/p).convert('RGB');im.thumbnail((880,1000));x=26+i*916;y=114;a.paste(im,(x+(880-im.width)//2,y+(1000-im.height)//2));draw.text((x+10,y+1014),'GIANT KELP HOLDFAST GROVE'if i==0 else 'PLATE CORAL SHELF',font=med,fill='#f0e6d1');draw.text((x+10,y+1054),'15.55 studs tall • 8,632 LOD tris'if i==0 else '7.12 studs tall • 5,300 LOD tris',font=small,fill='#9ed7bf')
contact=ROOT/'previews'/'Giant_Grove_Plate_Actual_Contact.jpg';a.save(contact,quality=92,subsampling=0)
manifest={'Schema':'TT_GIANT_GROVE_PLATE_ART_V1','Status':'Verified original actual art-only assets; native publication/admission not performed.','Proof':inf(PROOF),'SourceCandidateProof':inf(SITE),'DistinctShapeProof':inf(SHAPE),'OriginalSharedTextureDependency':[inf(p)for p in sorted((ROOT/'texture_dependency').glob('*'))],'SourceFiles':[inf(p)for p in sorted((ROOT/'source').glob('*.py'))],'Models':{},'ActualContact':inf(contact),'NoPublishedAssetId':True}
for k,hero in zip(keys,heroes):
 row={'Key':k,'PublishedAssetId':None,'ActualHero':inf(ROOT/'previews'/hero),'VisualOnly':True,'Variants':{}}
 for z in (k,k+'_LOD1'):
  f=ROOT/'assets'/(z+'.glb');blend=ROOT/'assets'/(z+'.blend');p=ROOT/'reports'/(z+'.json');e=d['Assets'][z];assert e['SHA256']==sha(f);row['Variants'][z]={'GLB':inf(f),'EditableBlend':inf(blend),'AuthorReport':inf(p),'ActualBinaryProof':e,'Destination':'ReplicatedStorage.TempestTide.V12.Templates.World.'+z,'PublishedAssetId':None}
 manifest['Models'][k]=row
p=ROOT/'GIANT_GROVE_PLATE_MANIFEST.json';p.write_text(json.dumps(manifest,indent=2)+'\n');files=[ROOT/'README.md',p,PROOF,SITE,SHAPE,contact]+[ROOT/'previews'/h for h in heroes]+list((ROOT/'source').glob('*.py'))+list((ROOT/'texture_dependency').glob('*'))
for k,row in manifest['Models'].items():
 for v,a in row['Variants'].items():files.extend(ROOT/a[t]['Path'] for t in ('GLB','EditableBlend','AuthorReport'))
files=sorted(set(files));l=ROOT/'CANONICAL_FILES.txt';l.write_text(''.join(str(p.relative_to(ROOT))+'\n'for p in files));files.append(l);s=ROOT/'SHA256SUMS.txt';s.write_text(''.join(sha(p)+'  '+str(p.relative_to(ROOT))+'\n'for p in files));print('SEALED',len(files),'files',sum(p.stat().st_size for p in files),'bytes',sha(s),sha(p))
