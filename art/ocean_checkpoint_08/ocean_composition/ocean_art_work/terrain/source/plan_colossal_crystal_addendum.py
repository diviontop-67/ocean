"""Source-only explicit colossal crystal art revision on the previously
independently certified full majestic layout. Keep canonical source fixed.
Increase *actual* original crystal scale or relocate named optional crystal
rows, add one genuinely giant new raw crystal landmark; all true source
routes, captures/arenas, canonical art and school envelopes remain safe."""
import json,math,hashlib
from pathlib import Path
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;ns={'__file__':str(P/'plan_architecture_clusters.py')};exec((P/'plan_architecture_clusters.py').read_text().split('sites=[')[0],ns)
F=ns['floor'];T=ns['T'];W=ns['W'];N=json.load(open(P/'natural_clusters_final.json'));S=json.load(open(P/'scenic_composition_final.json'));source=P/'MajesticLayout_PreColossalCrystalRevision.json';M=json.load(open(source if source.exists()else P/'majestic_layout_proposal.json'))
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
if not source.exists():source.write_text((P/'majestic_layout_proposal.json').read_text())
assert sha(source)==M.get('ColossalCrystalRevision',{}).get('PriorLayoutSHA256',sha(source))
new=M['NewMajesticPlacements'];iented=M['NewOrientedPlacements'];old=[q for q in N['Placements']+S['Placements'] if q['Id']in set(M['RetainedPriorOptionalArtIds'])];meta=M['Assets'];file=WORK/'majestic_crystals'/'reports'/'ColossalCrystalCrownManifest.json';A=json.load(open(file))['Assets'];a=next(x for x in A if x['Key']=='Habitat_ColossalCrystalCrown_A');b=next(x for x in A if x['Key'].endswith('_LOD1'));p=WORK/'majestic_crystals'/a['Path'];q=WORK/'majestic_crystals'/b['Path'];assert sha(p)==a['SHA256']and sha(q)==b['SHA256']and a['FreshReimportPASS']and b['FreshReimportPASS'];meta[a['Key']]={'Radius':max(a['HorizontalRadius'],b['HorizontalRadius']),'Height':max(a['Height'],b['Height']),'MinY':min(a['MinY'],b['MinY']),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['SHA256'],'LOD1SHA256':b['SHA256']}
schools=M['ActualProtectedSchoolEnvelopes'];cache={};changes=[]
def near(p,q,margin=.57):
 a=p['Position'];b=q['Position'];rr=q.get('Radius',q.get('ModelRadius'));hh=q.get('Height',q.get('HeightAboveBed'));return math.hypot(a[0]-b[0],a[2]-b[2])<p['Radius']+rr+margin and a[1]+p['Height']>b[1]-.31 and a[1]<b[1]+hh+.31

def test(zone,key,x,z,sc,yaw,exclude=None):
 m=meta[key];r=m['Radius']*sc+.12;h=m['Height']*sc;mi=m['MinY']*sc;y=F(x,z);k=(zone,x,z)
 if y is None or y+.04+h>-3.2:return None
 if k not in cache:cache[k]=ns['space'](zone,x,z,[],0,False)
 if cache[k]<r+.24:return None
 vals=[F(x+r*math.cos(j*math.tau/32),z+r*math.sin(j*math.tau/32))for j in range(32)]
 if any(v is None for v in vals) or max(vals+[y])-min(vals+[y])>.72:return None
 for e in schools:
  hx,hy,hz=e['Home'];ex,ey,ez=e['Half'];dx=max(0,abs(x-hx)-ex);dz=max(0,abs(z-hz)-ez)
  if math.hypot(dx,dz)<r+.9 and y+h>e['MinY']-.65 and y+mi<e['MaxY']+.65:return None
 p={'Template':key,'Position':[round(x,4),round(y+.04,4),round(z,4)],'Scale':sc,'YawDeg':yaw,'Radius':r,'Height':h,'MinY':mi,'Zone':zone}
 if any(near(p,q) for q in new+iented+old if q['Id']!=exclude):return None
 route=min(ns['distseg']((x,z),a,b)for q in T['ProtectedCorridors']for a,b in zip(q['Points'],q['Points'][1:]));p['DistanceToActualRoute']=route
 return p

def pick(zone,key,targets,scales,maxdist,step,exclude=None):
 best=[]
 for sc in scales:
  for xx,zz in targets:
   for x in range(xx-maxdist,xx+maxdist+1,step):
    for z in range(zz-maxdist,zz+maxdist+1,step):
     di=math.hypot(x-xx,z-zz)
     if di>maxdist:continue
     yaw=round((math.degrees(math.atan2(z-zz if z!=zz else 1,x-xx if x!=xx else 1))+37)%360,1);p=test(zone,key,x,z,sc,yaw,exclude)
     if p:
      score=di+max(0,p['DistanceToActualRoute']-70)*.24-(sc-1)*10;best.append((score,p))
  if best:break
 return min(best,key=lambda a:a[0])[1] if best else None

# A huge source-world western Deep crystal landmark, distinct from existing
# mineral geode, huge parent fossil/vent/pillow, and actual RiftSeamount.
c=pick('DeepGrotto','Habitat_ColossalCrystalCrown_A',[(-205,470),(-144,473),(-260,450)],(1.50,1.4,1.3,1.18,1.0),80,3)
assert c,'No giant crystal broad source real clear site';c.update(Id='MajesticCrystal_Crown',Role='HeroSolidScenicCandidate',AuthorIntent='Colossal luminous crystal crown original geometry: gigantic sapphire/cyan/amber-violet monoliths, no extractable marker.',PreviousOptionalArtReplaced=[],AuthorityPolicy='Art-only giant solid scenic candidate; no active collider or resource. Native/source parity required before installation.');new.append(c);changes.append({'Action':'AddOriginalColossalLandmark','After':c});print('COLOSSAL SOURCE',c,flush=True)
# Actually enlarge exact original crystal model rows. Existing small canonical
# creature/habitat placements untouched; only these optional art IDs revised.
requests=[('MajesticNature_24',(5.6,5.2,4.8,4.4),55,3),('MajesticNature_27',(5.2,4.8,4.4,4.0),65,3),('MajesticNature_22',(3.85,3.5,3.2,2.9),53,3),('MajesticNature_19',(2.85,2.65,2.45,2.25),45,2)]
for id,scales,limit,step in requests:
 q=next(p for p in new if p['Id']==id);assert q['Template']=='Habitat_GrottoGlow_A';before=dict(q);xx,zz=(round(q['Position'][0]),round(q['Position'][2]));p=pick(q['Zone'],q['Template'],[(xx,zz)],scales,limit,step,id)
 if not p:print('No larger source-safe original cluster for',id,'retain old',flush=True);continue
 q.update(p,AuthorIntent='User requested substantially larger actual original embedded luminous crystal cluster. Explicit optional visual scale and site revision.');q['CrystalScaleRevision']={'PreviousPosition':before['Position'],'PreviousScale':before['Scale'],'PreviousActualHeight':before['Height']};changes.append({'Action':'EnlargeActualOriginalCrystal','Before':before,'After':dict(q)});print('CRYSTAL ENLARGE',id,before['Position'],before['Scale'],'→',q['Position'],q['Scale'],'height',q['Height'],flush=True)
# Complete Deep district supporting giant existing source clusters as a
# layered coherent actual neighboring formation, not a repeat grid.
x,z=round(c['Position'][0]),round(c['Position'][2]);targets=[(x-27,z+16),(x+27,z-16),(x+16,z+28)]
p=pick('DeepGrotto','Habitat_GrottoGlow_A',targets,(5.6,5.1,4.6,4.2),38,3)
if p:p.update(Id='MajesticCrystal_LargeOriginalCluster',Role='HeroSolidScenicCandidate',AuthorIntent='Giant actual original blue crystal companion in true Deep terrain shoulder.',PreviousOptionalArtReplaced=[],AuthorityPolicy='Art-only exact original model enlargement; no active collider or resource.');new.append(p);changes.append({'Action':'AddGiantOriginalCrystalCompanion','After':p});print('CRYSTAL GIANT COMPANION',p,flush=True)
M['ColossalCrystalRevision']={'PriorLayoutSHA256':sha(source),'ActualNewOriginalCrystalAssetManifestSHA256':sha(file),'LatestUserStyle':'Dramatically larger actual crystal clusters/monoliths, no fake resource, exact protected source retained.','Changes':changes};dest=P/'majestic_layout_proposal.json';dest.write_text(json.dumps(M,indent=2));print('COLOSSAL exact layout',sha(dest),len(new)+len(iented),'new proposals',len(changes),'crystal scale/asset changes',flush=True)
