"""Create source-grounded proposal for larger, diverse ocean landmarks.
Existing canonical terrain/floor/salinity routes, source habitat/capture,
spawn and boss placements unchanged. Only previous OPTIONAL art transforms
can be replaced/relocated. Exact new models require independent raw/native
admission; no active collision or encounters in this file."""
import json,math,hashlib,sys
from pathlib import Path
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent
ns={'__file__':str(P/'plan_architecture_clusters.py')};exec((P/'plan_architecture_clusters.py').read_text().split('sites=[')[0],ns)
N=json.load(open(P/'natural_clusters_final.json'));S=json.load(open(P/'scenic_composition_final.json'));T=ns['T'];W=ns['W'];F=ns['floor'];old=N['Placements']+S['Placements'];oldById={p['Id']:p for p in old};groups={p['Id']:g for g in N['Groups'] for p in g['Parts']}
meta={k:dict(v)for k,v in N['AssetMetadata'].items()}
for k,m in S['AssetMetadata'].items():
 if k not in meta:meta[k]=dict(m)
 else:
  a=meta[k];a['Radius']=max(a['Radius'],m['Radius']);a['Height']=max(a['Height'],m['Height']);a['MinY']=min(a['MinY'],m['MinY'])
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
sunlit_only='--sunlit-only' in sys.argv
A=json.load(open(WORK/'majestic_environment'/'reports'/'MajesticEnvironmentManifest.json'))['Assets'];bb={}
if not sunlit_only:
 for f in sorted((WORK/'majestic_landmarks'/'reports').glob('FRESH_GLTF_IMPORT_PROOF*.json')):
  for a in json.load(open(f))['models']:
   raw=WORK/'majestic_landmarks'/'models'/a['file']
   if raw.exists() and sha(raw)==a['sha256']:bb[a['file']]=a
 assert len(bb)==8,sorted(bb)
B=list(bb.values())
for a in A:
 k=a['Key'];
 if k.endswith('_LOD1'):continue
 b=next(x for x in A if x['Key']==k+'_LOD1');p=WORK/'majestic_environment'/a['Path'];q=WORK/'majestic_environment'/b['Path'];assert sha(p)==a['SHA256'] and sha(q)==b['SHA256']
 meta[k]={'Radius':max(a['HorizontalRadius'],b['HorizontalRadius']),'Height':max(a['MaxTop'],b['MaxTop']),'MinY':min(a['BoundsBlender'][0][2],b['BoundsBlender'][0][2]),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['SHA256'],'LOD1SHA256':b['SHA256']}
for a in B:
 k=a['file'].removesuffix('.glb')
 if k.endswith('_LOD1'):continue
 b=next(x for x in B if x['file']==k+'_LOD1.glb');p=WORK/'majestic_landmarks'/'models'/a['file'];q=p.with_name(b['file']);assert sha(p)==a['sha256'] and sha(q)==b['sha256']
 meta[k]={'Radius':max(a['actualHorizontalVertexRadius'],b['actualHorizontalVertexRadius']),'Height':max(a['actualBoundsBlender'][2][1],b['actualBoundsBlender'][2][1]),'MinY':min(a['actualBoundsBlender'][2][0],b['actualBoundsBlender'][2][0]),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['sha256'],'LOD1SHA256':b['sha256']}
# Exact independently authored huge grove, plate, wide ridge, hollow grotto,
# and additional source-backed distinct habitat backdrops. Consume current
# raw archive digest only; never stale render drafts.
G=WORK/'giant_grove_plate';Gproof=json.load(open(G/'reports'/'Actual_Source_Site_Candidate_Proof.json'))
for k in ('Habitat_GiantKelpHoldfastGrove_A','Habitat_PlateCoralShelf_A'):
 a=json.load(open(G/'reports'/(k+'.json')));b=json.load(open(G/'reports'/(k+'_LOD1.json')));p=G/'assets'/(k+'.glb');q=G/'assets'/(k+'_LOD1.glb');assert sha(p)==a['SHA256'] and sha(q)==b['SHA256'];meta[k]={'Radius':max(a['HorizontalRadius'],b['HorizontalRadius']),'Height':max(a['MaxY'],b['MaxY']),'MinY':min(a['GroundMin'],b['GroundMin']),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['SHA256'],'LOD1SHA256':b['SHA256']}
RR=WORK/'majestic_landmarks'/'reports'/'SEA_STACK_SEAMOUNT_ART_MANIFEST.json';AA=json.load(open(RR))['Rows']
for k in ('Habitat_SeaStackRidge_A','Habitat_SeamountGrotto_A'):
 a=next(q for q in AA if q['Key']==k and q['Tier']=='Near');b=next(q for q in AA if q['Key']==k and q['Tier']=='LOD1');p=WORK/'majestic_landmarks'/'models'/a['File'];q=WORK/'majestic_landmarks'/'models'/b['File'];assert sha(p)==a['SHA256'] and sha(q)==b['SHA256'];meta[k]={'Radius':max(a['RadiusXZ'],b['RadiusXZ']),'Height':max(a['Height'],b['Height']),'MinY':min(a['Bounds'][0][1],b['Bounds'][0][1]),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['SHA256'],'LOD1SHA256':b['SHA256']}
if not sunlit_only:
 FBD=WORK/'habitat_backdrops';ff=json.load(open(FBD/'ACTUAL_HABITAT_BACKDROP_REIMPORT.json'))['Rows']
 for k in ('Habitat_GlassSpongeBasketColony','Habitat_DeepTubewormField'):
  a=next(q for q in ff if q['Key']==k);b=next(q for q in ff if q['Key']==k+'_LOD1');p=FBD/'models'/k/(k+'.glb');q=FBD/'models'/k/(k+'_LOD1.glb');assert sha(p)==a['SHA256'] and sha(q)==b['SHA256'];meta[k]={'Radius':max(a['HorizontalVertexRadius'],b['HorizontalVertexRadius']),'Height':max(a['BoundsRoblox'][1][1],b['BoundsRoblox'][1][1]),'MinY':min(a['BoundsRoblox'][0][1],b['BoundsRoblox'][0][1]),'Path':str(p.relative_to(WORK)),'LOD1Path':str(q.relative_to(WORK)),'SHA256':a['SHA256'],'LOD1SHA256':b['SHA256']}
# School safety is checked on actual accepted current source plus separately
# certified optional source sites; all retain exact original visual size.
A=json.load(open(P/'actual_ambient_school_snapshots.json'))['ActualSiteEnvelopes'];schools=[{'Id':k,**v}for k,v in A.items()]
for b in json.load(open(P/'OptionalNewAmbientSchoolSites.json'))['Proposals']+json.load(open(WORK/'ambient_school_review'/'IndependentOptionalAmbientSchools.json'))['Proposals']:
 schools.append({'Id':b['Id'],'Home':b['Home'],'Half':b['ActualEnvelopeHalf'],'MinY':b['MinY'],'MaxY':b['MaxY']})

def schoolclear(x,y,z,r,h,mi):
 for e in schools:
  hx,hy,hz=e['Home'];ex,ey,ez=e['Half'];dx=max(0,abs(x-hx)-ex);dz=max(0,abs(z-hz)-ez)
  if math.hypot(dx,dz)<r+.85 and y+h>e['MinY']-.65 and y+mi<e['MaxY']+.65:return False
 return True
# Precompute conservative actual canonical source clearance, then exact
# flat bed disk. Existing true source objects and routes never moved.
cache={};placed=[];removed=set();removedReasons={};oriented=[]
deco={q['Id']:q for q in W['HabitatSites'] if q.get('Decorative')==True};fish={q['Id'] for q in W['SpawnSites']}
originalmeta=N['AssetMetadata']

def clear(zone,key,x,z,r,h,mi):
 q=(zone,x,z);y=F(x,z)
 if y is None:return False
 # For inert nature use the exact measured source decorative asset bound
 # and actual capture/decor full vertical exclusions, identical to the prior
 # validated source natural cluster policy. Never shrink physical reserves.
 natural=key.startswith('Habitat_') and key not in ('Habitat_ThermalChimneyGarden_A','Habitat_SeamountGrotto_A','Habitat_SeaStackRidge_A')
 if not natural:
  if q not in cache:cache[q]=ns['space'](zone,x,z,[],0,False)
  if cache[q]<r+.15:return False
 else:
  if ns['shape_clear'](zone,x,z)<r+.15:return False
  for a in ns['points']:
   d=math.hypot(x-a['X'],z-a['Z'])
   if a['Name'] in deco:
    old=deco[a['Name']];m=originalmeta.get(old['Template']);limit=m['Radius']*old['Scale']+.4 if m else a['Radius'];
    if d<r+limit+.1:return False
   elif a['Name'] in fish or a['Name'].startswith('JellyReef'):
    if y+.04+h+2<a['Y']-10.5:continue
    if d<r+a['Radius']+.55:return False
   elif d<r+a['Radius']+.55:return False
  for a in T['ProtectedCorridors']:
   if any(ns['distseg']((x,z),b,c)<r+a['HalfWidth']+.6 for b,c in zip(a['Points'],a['Points'][1:])):return False
  if any(math.hypot(x-a['Position'][0],z-a['Position'][2])<r+a['ClearanceRadius']+.40 for a in ns['F']):return False
 vals=[F(x+r*math.cos(j*math.tau/32),z+r*math.sin(j*math.tau/32)) for j in range(32)]
 if any(v is None for v in vals) or max(vals+[y])-min(vals+[y])>.72:return False
 if not schoolclear(x,y+.04,z,r,h,mi):return False
 return True

def overlap(p,q,margin=.55):
 a=p['Position'];b=q['Position'];rr=q.get('Radius',q.get('ModelRadius'));hh=q.get('Height',q.get('HeightAboveBed'));return math.hypot(a[0]-b[0],a[2]-b[2])<p['Radius']+rr+margin and a[1]+p['Height']>b[1]-.3 and a[1]<b[1]+hh+.3

def ptest(zone,key,x,z,scale,yaw):
 m=meta[key];r=m['Radius']*scale+.12;h=m['Height']*scale;mi=m['MinY']*scale;y=F(x,z)
 if not clear(zone,key,x,z,r,h,mi):return None
 p={'Template':key,'Position':[round(x,4),round(y+.04,4),round(z,4)],'Scale':scale,'YawDeg':yaw,'Radius':r,'Height':h,'MinY':mi,'Zone':zone}
 if any(overlap(p,a)for a in placed+oriented):return None
 conflicts=[q['Id'] for q in old if q['Id'] not in removed and overlap(p,q)]
 return p,conflicts

# Independently proven actual full oriented ridge; cannot replace its
# elongated rectangular proof with a fictitious giant circular obstacle.
rp=WORK.parent/'ocean_import_readiness'/'SeaStackSeamountIndependentOrientedSourceProof.json';raw=json.load(open(rp));assert raw['Passed'] and not raw['Findings'];q=next(x for x in raw['Candidates']if x['Id']=='Habitat_SeaStackRidge_A');m=meta[q['Id']]
row={'Id':'MajesticOriented_Ridge','Template':q['Id'],'Position':q['ExactPosition'],'Scale':q['Scale'],'YawDeg':q['ExactYawDeg'],'Radius':m['Radius']*q['Scale']+.12,'Height':m['Height']*q['Scale'],'MinY':m['MinY']*q['Scale'],'Zone':'SunlitShelf','Role':'OrientedHeroSolidScenicCandidate','FootprintMode':'Separate actual oriented full raw source independent proof; no point-disk substitution. Broad disk used only for adding conservatively separated new neighbor candidates.','ExactIndependentSourceProof':str(rp.relative_to(WORK.parent)),'IndependentProofSHA256':sha(rp),'PreviousOptionalArtReplaced':['Court_07_Part1'],'AuthorityPolicy':'Art-only exact oriented candidate; no active physics, route or gameplay.'};oriented.append(row);removed.add('Court_07_Part1');removedReasons['Court_07_Part1']=row['Id'];print('ORIENTED TRUE PROOF',row['Template'],row['Position'],row['YawDeg'],row['Height'])
# Independently exact current grove/plate source transforms. They replace
# only other optional provisional choices if any, not original gameplay.
fixed=[]
for a in Gproof['Candidates']:
 if sunlit_only and a['Zone']!='SunlitShelf':continue
 fixed.append((a['Template'],a['Zone'],a['PositionRoblox'],a['Scale'],a['YawDegrees'],a['Id']))
if not sunlit_only:
 q=next(x for x in raw['Candidates']if x['Id']=='Habitat_SeamountGrotto_A');fixed.append((q['Id'],'DeepGrotto',q['ExactPosition'],q['Scale'],q['ExactYawDeg'],'Independent deep oriented grotto'))
for key,zone,pos,sc,yaw,note in fixed:
 assert meta[key]['SHA256'];r=ptest(zone,key,pos[0],pos[2],sc,yaw);assert r,(key,pos,sc,'exact independently verified fixed candidate unexpectedly fails conservative neighbor plan')
 p,c=r;pid=f'MajesticFixed_{len(placed)+1:02d}';p.update(Id=pid,Role='FixedLargeVisualCandidate',AuthorIntent=note,PreviousOptionalArtReplaced=c,AuthorityPolicy='Source art-only candidate; no native collider, encounter or resource.');placed.append(p)
 for q in c:removed.add(q);removedReasons[q]=pid
 print(pid,key,p['Position'],p['Scale'],'h',round(p['Height'],1),'r',round(p['Radius'],1),'replace',c,flush=True)
# True new large focal points; target approach close to genuine route not
# arbitrary scene. If the draft old art overlaps, only optional art is removed.
heroes=[('SunlitShelf','Landmark_SunkenCrownTower_A',(-26,192),(1.3,1.22,1.15,1.0),32,3,'Crown shrine visible along southern center descent'),('Rootmaze','Landmark_PetrifiedRootSpire_A',(282,200),(1.45,1.3,1.2,1.0),43,3,'Giant eastern petrified root spire'),('DeepGrotto','Landmark_LeviathanFossilVault_A',(339,440),(1.12,1.05,1.0),42,4,'Deep giant fossil vault'),('DeepGrotto','Habitat_ThermalChimneyGarden_A',(535,152),(1.25,1.15,1.05,1.0),45,4,'Deep chimney field giant silhouette'),('SaltglassReach','Landmark_AncientWreckBow_A',(334,-301),(1.10,1.05,1.0),32,2,'Large raised wreck bow and ribs'),('SaltglassReach','Habitat_BrineRimPool_A',(304,-211),(1.12,1.05,1.0),28,2,'Large unusual Saltglass brine rim visual, no hazard'),('DeepGrotto','Terrain_PillowBasaltDome_A',(331,304),(1.35,1.2,1.0),42,3,'Layered dark pillow basalt dome'),('SunlitShelf','Habitat_GiantFanGrove_A',(175,75),(1.7,1.55,1.4,1.25),18,2,'Giant Sunlit LivingShelf fan canopy'),('SunlitShelf','Habitat_GiantFanGrove_A',(-41,182),(1.55,1.38,1.2,1.0),32,2,'Crown shrine giant living garden'),('Rootmaze','Habitat_GiantFanGrove_A',(270,180),(1.45,1.25,1.1,1.0),33,3,'Rootspire taller green/lilac canopy')]
if sunlit_only:heroes=[x for x in heroes if x[0]=='SunlitShelf']
for zone,key,target,scales,limit,step,note in heroes:
 xx,zz=target;options=[]
 for sc in scales:
  for x in range(xx-limit,xx+limit+1,step):
   for z in range(zz-limit,zz+limit+1,step):
    dist=math.hypot(x-xx,z-zz)
    if dist>limit:continue
    yaw=round((math.degrees(math.atan2(z-zz if z!=zz else 1,x-xx if x!=xx else 1))+22)%360,1)
    r=ptest(zone,key,x,z,sc,yaw)
    if not r:continue
    p,c=r;route=min(ns['distseg']((x,z),a,b)for co in T['ProtectedCorridors']for a,b in zip(co['Points'],co['Points'][1:]));p['DistanceToActualRoute']=route
    # Prefer larger scale with genuine practical route view; title-worthy
    # focal area, small number of superseded optional draft placements.
    score=dist+len(c)*2.8+max(0,route-56)*.30-(sc-1)*12
    options.append((score,p,c))
  if options:break
 if not options: print('NO SAFE HERO',key,note,flush=True);continue
 _,p,c=min(options,key=lambda x:x[0]);pid=f'MajesticHero_{len(placed)+1:02d}';p.update(Id=pid,Role='HeroSolidScenicCandidate' if key.startswith('Landmark_') else 'LargeVisualNatureCandidate',AuthorIntent=note,PreviousOptionalArtReplaced=c,AuthorityPolicy='Visual/physical candidate only; no active native collider or gameplay. Exact geometry admission required for any solid.');placed.append(p)
 for a in c:removed.add(a);removedReasons[a]=pid
 print(pid,key,p['Position'],p['Scale'],'h',round(p['Height'],1),'r',round(p['Radius'],1),'replace',c,flush=True)
# Exact independently verified larger backdrop choices. Candidate 1 for
# each family, actual proof source previously tested strict canonical+arena
# and all accepted old/new source art. Recheck complete new composition.
if not sunlit_only:
 hp=WORK/'habitat_backdrops'/'PROSPECTIVE_HABITAT_SITE_SOURCE_PROOF.json';hh=json.load(open(hp));assert hh['Checks']>=7000
 want=[('Habitat_GlassSpongeBasketColony',(263,470),1.6,35),('Habitat_DeepTubewormField',(510,147),1.45,145)]
 for key,(x,z),sc,yaw in want:
  a=next(q for q in hh['Alternatives'] if q['Key']==key and q['Position'][0]==x and q['Position'][2]==z and q['Scale']==sc);assert a['NearSHA256']==meta[key]['SHA256'] and a['LOD1SHA256']==meta[key]['LOD1SHA256']
  r=ptest('DeepGrotto',key,x,z,sc,yaw);assert r,(key,x,z,'independent backdrop no fit against latest true scene');p,c=r;assert not c,(key,c)
  p.update(Id=f'MajesticBackdrop_{len(placed)+1:02d}',Role='LargeVisualNatureCandidate',AuthorIntent='Independent source-certified distinct giant deep backdrop, exact source alternative.',PreviousOptionalArtReplaced=[],IndependentSourceProof=str(hp.relative_to(WORK.parent)),IndependentProofSHA256=sha(hp),AuthorityPolicy='Art-only, no active encounter/collider/reward.');placed.append(p);print(p['Id'],key,p['Position'],p['Scale'],'h',round(p['Height'],1),'r',round(p['Radius'],1),flush=True)
# Complementary large genuine nature groups around new major hero landmarks,
# existing reef/rocks, and actual route review. Choose only meaningful
# 1.45x+ absolute scales, distinct species, no scattering repeated grid.
requests=[('SunlitShelf','Habitat_ReefGarden_A',(165,95),(2.1,1.85,1.6),20,2,'Bright sculpted freshwater scenic reef accent near LivingShelf'),('SunlitShelf','Habitat_SpongeChimneys_A',(185,69),(2.2,1.85,1.55),21,2,'Distinct sponge column mass near route'),('SunlitShelf','Habitat_FreshReeds_A',(235,83),(2.7,2.25,1.9),22,2,'High seagrass bank on opposite LivingShelf shoulder'),('SunlitShelf','Habitat_ShelfGarden_B',(-43,194),(2.25,1.9,1.5),36,3,'Giant warm submerged driftwood bank around Crown'),('SunlitShelf','Habitat_GrottoGlow_A',(-38,213),(1.95,1.7,1.45),32,3,'Blue mineral cliff accent around Crown'),('Rootmaze','Habitat_RootBed_A',(276,192),(2.8,2.35,1.85),55,3,'Giant gnarled living root cluster'),('Rootmaze','Habitat_FreshReeds_A',(266,230),(3,2.5,2.0),52,3,'Tall aquatic understory around Rootspire'),('Rootmaze','Habitat_GrottoGlow_A',(258,207),(2.3,2,1.65),50,3,'Distinct luminous Root mineral shoulder'),('SaltglassReach','Habitat_ReefGarden_A',(329,-285),(2.4,2.0,1.6),35,2,'Vivid towering reef mass beside wreck'),('SaltglassReach','Habitat_ReefGarden_B',(310,-306),(2.4,2.0,1.6),35,2,'Large brain and table coral fan bank'),('SaltglassReach','Habitat_SeaKelp_A',(345,-278),(2.8,2.35,1.85),34,2,'Large kelp canopy behind wreck'),('SaltglassReach','Habitat_SpongeChimneys_A',(312,-274),(2.25,1.85,1.55),32,2,'Distinct tall sponge field'),('DeepGrotto','Habitat_GrottoGlow_A',(327,458),(3.2,2.75,2.2),50,3,'Giant blue crystal crown around fossil vault'),('DeepGrotto','Habitat_GrottoGarden_A',(362,442),(3.05,2.5,2.1),45,3,'Large luminous mineral garden behind rib canopy'),('DeepGrotto','Habitat_GrottoGarden_A',(514,166),(3.0,2.5,2.0),46,3,'Unique floating mushroom-like lower vent ecology'),('DeepGrotto','Habitat_GrottoGlow_A',(544,170),(3.2,2.65,2.15),45,3,'Deep vent crystal mineral skirt')]
# Salt grove and plate new distinct independently authored models supersede generic huge repeat requests.
requests=[q for q in requests if not(q[0]=='SaltglassReach' and q[1] in ('Habitat_ReefGarden_A','Habitat_SeaKelp_A','Habitat_SpongeChimneys_A'))]

requests.extend([('SunlitShelf','Habitat_ReefGarden_B',(231,65),(2.1,1.85,1.55,1.3),30,2,'Large table-like coral scenic flora on opposite LivingShelf shoulder'),('SunlitShelf','Habitat_SpongeChimneys_A',(166,61),(2.05,1.75,1.55,1.3),25,2,'Distinct warm tall sponge patch near living shelf'),('SunlitShelf','Habitat_ShelfGarden_A',(-45,204),(2.25,1.9,1.6,1.35),26,2,'Broader giant leaf rosette near crown foreground'),('SunlitShelf','Habitat_FreshReeds_A',(-25,211),(2.7,2.35,2.0,1.6),24,2,'Tall layered green reeds framing actual Crown approach'),('SunlitShelf','Habitat_SpongeChimneys_A',(-46,187),(2.15,1.85,1.55,1.3),30,2,'Warm distinct sponge and strata shoulder around Crown')])
if sunlit_only:requests=[x for x in requests if x[0]=='SunlitShelf']
for zone,key,target,scales,limit,step,note in requests:
 xx,zz=target;options=[]
 for sc in scales:
  for x in range(xx-limit,xx+limit+1,step):
   for z in range(zz-limit,zz+limit+1,step):
    dist=math.hypot(x-xx,z-zz)
    if dist>limit:continue
    r=ptest(zone,key,x,z,sc,round((x*13+z*7)%360,1))
    if not r:continue
    p,c=r;route=min(ns['distseg']((x,z),a,b)for co in T['ProtectedCorridors']for a,b in zip(co['Points'],co['Points'][1:]));p['DistanceToActualRoute']=route
    score=dist+len(c)*2.1+max(0,route-70)*.2-(sc-1)*9;options.append((score,p,c))
  if options:break
 if not options:print('NO SAFE LARGE NATURE',key,note,flush=True);continue
 _,p,c=min(options,key=lambda x:x[0]);pid=f'MajesticNature_{len(placed)+1:02d}';p.update(Id=pid,Role='LargeVisualNatureCandidate',AuthorIntent=note,PreviousOptionalArtReplaced=c,AuthorityPolicy='Visual-only candidate, no new active resources/collider/creature.');placed.append(p)
 for a in c:removed.add(a);removedReasons[a]=pid
 print(pid,key,p['Position'],p['Scale'],'h',round(p['Height'],1),'r',round(p['Radius'],1),'replace',c,flush=True)
# Retain uncertain prior draft only as data; every replaced transform named.
report={'CanonicalSourceCommit':T['SourceCommit'],'PriorNaturalSHA256':sha(P/'natural_clusters_final.json'),'PriorScenicSHA256':sha(P/'scenic_composition_final.json'),'Assets':{k:meta[k]for k in sorted({p['Template']for p in placed+oriented})},'NewMajesticPlacements':placed,'NewOrientedPlacements':oriented,'ReplacedPriorOptionalArt':[{**oldById[k],'ReplacementReason':removedReasons[k]}for k in sorted(removed)],'RetainedPriorOptionalArtIds':[p['Id']for p in old if p['Id']not in removed],'ActualProtectedSchoolEnvelopes':schools,'Status':'Conservative true source proposal; exact raw GLB poly/physics source and native admission, terrain ray actual fit and actual player views still required.'};f=P/('sunlit_majestic_preview_proposal.json' if sunlit_only else 'majestic_layout_proposal.json');f.write_text(json.dumps(report,indent=2));print('MAJESTIC PROPOSAL',len(placed),'disk +',len(oriented),'oriented new',len(removed),'old OPTIONAL replacements',sha(f),flush=True)
