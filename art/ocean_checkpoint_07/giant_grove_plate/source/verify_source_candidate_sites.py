"""Source-only conservative candidate site proof. Uses exact frozen existing
WorldConfig-derived terrain and actual authored art metadata. No location is
installed into game, and optional draft substitutions are clearly named.
"""
from pathlib import Path
import math,json,hashlib
ROOT=Path(__file__).resolve().parent.parent;P=ROOT.parent/'terrain'/'source';ns={'__file__':str(P/'plan_architecture_clusters.py')};exec((P/'plan_architecture_clusters.py').read_text().split('sites=[')[0],ns)
F=ns['floor'];T=ns['T'];W=ns['W'];shape=ns['shape_clear'];distseg=ns['distseg']
N=json.load(open(P/'natural_clusters_final.json'));S=json.load(open(P/'scenic_composition_final.json'));M=json.load(open(P/'majestic_layout_proposal.json'));MS=json.load(open(P/'sunlit_majestic_preview_proposal.json'));school=M['ActualProtectedSchoolEnvelopes'];deco={a['Id']:a for a in W['HabitatSites']if a.get('Decorative')};fish={a['Id']for a in W['SpawnSites']};meta=N['AssetMetadata'];proof=json.load(open(ROOT/'reports'/'Actual_Grove_Plate_Binary_Reimport_Proof.json'))['Assets'];checks=0

def ck(v,why):
 global checks;checks+=1;assert v,why

rows=[('GroveSunlit','SunlitShelf','Habitat_GiantKelpHoldfastGrove_A',(167,-26.96,95),23,1.0,[]),('PlateSalt','SaltglassReach','Habitat_PlateCoralShelf_A',(322,-47.96,-256),-38,1.20,[('MajesticNature_17','Habitat_ReefGarden_A')]),('GroveSaltOptional','SaltglassReach','Habitat_GiantKelpHoldfastGrove_A',(305,-47.96,-253),71,1.15,[('MajesticNature_20','Habitat_SpongeChimneys_A')])]
verified=[]
for id,zone,key,(x,y,z),yaw,sc,expected in rows:
 a,b=proof[key],proof[key+'_LOD1'];r=max(a['HorizontalRadius'],b['HorizontalRadius'])*sc+.12;h=max(a['MaxY'],b['MaxY'])*sc;mi=min(a['BoundsRobloxYUp'][0][1],b['BoundsRobloxYUp'][0][1])*sc
 floor=F(x,z);ck(floor is not None and abs(floor+.04-y)<.001,id+' exact floor anchor');ck(shape(zone,x,z)>=r+.15,id+' whole true analytic zone disc')
 for q in ns['points']:
  distance=math.hypot(x-q['X'],z-q['Z']);old=deco.get(q['Name'])
  if old:
   a0=meta.get(old['Template']);reserve=a0['Radius']*old['Scale']+.4 if a0 else q['Radius'];padding=.10
  elif q['Name']in fish or q['Name'].startswith('JellyReef'):
   if y+h+2<q['Y']-10.5:ck(True,id+' actual vertically separated fish/jelly envelope '+q['Name']);continue
   reserve=q['Radius'];padding=.55
  else:reserve=q['Radius'];padding=.55
  ck(distance>=r+reserve+padding-.001,id+' full protected point '+q['Name'])
 route=[]
 for q in T['ProtectedCorridors']:
  for v,w in zip(q['Points'],q['Points'][1:]):
   gap=distseg((x,z),v,w)-r-q['HalfWidth'];ck(gap>=.60-.001,id+' full actual route '+q['Name']);route.append(gap)
 for q in ns['F']:
  ck(math.hypot(x-q['Position'][0],z-q['Position'][2])>=r+q['ClearanceRadius']+.40-.001,id+' conservative formation clearance '+q['Name'])
 heights=[F(x+r*math.cos(j*math.tau/32),z+r*math.sin(j*math.tau/32))for j in range(32)]
 for v in heights:ck(v is not None,id+' actual whole supported floor')
 ck(max(heights+[floor])-min(heights+[floor])<=.72,id+' flat source support')
 for e in school:
  hx,hy,hz=e['Home'];ex,ey,ez=e['Half'];dx=max(0,abs(x-hx)-ex);dz=max(0,abs(z-hz)-ez);ck(not(math.hypot(dx,dz)<r+.85 and y+h>e['MinY']-.65 and y+mi<e['MaxY']+.65),id+' full actual background school '+e['Id'])
 newest=MS if zone=='SunlitShelf'else M;retain=set(newest['RetainedPriorOptionalArtIds']);optional=[q for q in N['Placements']+S['Placements'] if q['Id']in retain]+newest['NewMajesticPlacements'];conflicts=[]
 for q in optional:
  aa,bb,cc=q['Position'];rr=q.get('Radius',q.get('ModelRadius'));hh=q.get('Height',q.get('HeightAboveBed'));mm=q.get('MinY',-.2*q.get('Scale',1));has=math.hypot(x-aa,z-cc)<r+rr+.55 and y+h>bb+mm-.30 and y+mi<bb+hh+.30
  if has:conflicts.append((q['Id'],q['Template']))
  else:ck(True,id+' separate optional candidate '+q['Id'])
 ck(sorted(conflicts)==sorted(expected),id+' exact optional conflicts '+str(conflicts));ck(y+h<-3,id+' remains fully below water surface')
 verified.append({'Id':id,'Template':key,'Zone':zone,'PositionRoblox':[x,y,z],'YawDegrees':yaw,'Scale':sc,'MeasuredCombinedRadiusWithMargin':r,'MeasuredMaxTopAboveOrigin':h,'MeasuredMinYRelative':mi,'SourceFloorDiskSpan':max(heights+[floor])-min(heights+[floor]),'AdditionalProtectedRouteClearance':min(route),'WholeSourceRegionDiskClear':True,'ActualSchoolEnvelopeCount':len(school),'OptionalDraftSubstitutionOnly':[{'Id':a,'Template':b}for a,b in conflicts],'GLB_SHA256':a['SHA256'],'LOD1_GLBSHA256':b['SHA256'],'AuthorityPolicy':'Art-only proposed; no collision/target/loot/active species, no live geometry edits. Exact convex/native fit separately required.'})
for i,p in enumerate(verified):
 for q in verified[:i]:
  if p['Zone']!=q['Zone']:continue
  a=p['PositionRoblox'];b=q['PositionRoblox'];ck(math.hypot(a[0]-b[0],a[2]-b[2])>=p['MeasuredCombinedRadiusWithMargin']+q['MeasuredCombinedRadiusWithMargin']+.55,'candidate pair disjoint')
files=['canonical_world.json','terrain_plan.json','natural_clusters_final.json','scenic_composition_final.json','majestic_layout_proposal.json','sunlit_majestic_preview_proposal.json','plan_architecture_clusters.py']
D={'Status':'Conservative real current source/art candidate site proof only. No game/scene updates; actual convex/source adoption and native test later.','CanonicalSourceCommit':T['SourceCommit'],'SourceFilesHashes':{q:hashlib.sha256((P/q).read_bytes()).hexdigest()for q in files},'Checks':checks,'Candidates':verified}
(ROOT/'reports'/'Actual_Source_Site_Candidate_Proof.json').write_text(json.dumps(D,indent=2));print('SOURCE_SITE_CHECKS',checks,'PASS',len(verified),'candidates')
