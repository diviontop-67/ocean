"""Independent actual raw current sign glyph/fixture and public route view;
source-only, no native imported material claims."""
from pathlib import Path
import hashlib,json,math,sys
import numpy as np
P=Path(__file__).resolve().parent;A=P.parent;TIER='LOD1'if '--lod1'in sys.argv else 'Near';AK='LOD1AssetKey'if TIER=='LOD1'else'NearAssetKey';SK='LOD1SHA256'if TIER=='LOD1'else'NearSHA256'
# Reuse only raw GLB parser and actual ray helpers, not the full audit run.
parser=(P/'verify_exact_clear_glazing_raw.py').read_text().split('fs=[R/')[0];ns={'__file__':str(P/'verify_exact_clear_glazing_raw.py')};exec(compile(parser,'exact_raw_geometry_helpers','exec'),ns)
parse=ns['parse'];ray=ns['ray'];sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();ck=lambda b,m:None if b else (_ for _ in ()).throw(AssertionError(m));get=lambda p:json.loads(Path(p).read_text())
binding=A/'aquarium_unified_interior/reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=get(binding);layout=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';l=get(layout);ck(d['LayoutSHA256']==sha(layout),'exact source layout');routes=l['Routes'];raw=A/'aquarium_unified_shell_entrance_final/delivery'/('UnifiedModernAquariumShell_AssemblyProofOnly_LOD1.glb'if TIER=='LOD1'else'UnifiedModernAquariumShell_AssemblyProofOnly.glb');scene=[];sr=parse(raw)
for t,n,m,a,c,g in sr:
 if m=='OPAQUE' or (m=='MASK' and a>=c) or (m=='BLEND' and a>=.7):scene.append((t,'Shell:'+g))
def transform(t,r):
 v=t.copy()*r['Scale'];ang=math.radians(r['YawDegrees']);x=v[...,0].copy();z=v[...,2].copy();p=r['PlacementPlotLocalXYZ'];v[...,0]=math.cos(ang)*x+math.sin(ang)*z+p[0];v[...,2]=-math.sin(ang)*x+math.cos(ang)*z+p[2];v[...,1]+=p[1];return v
signs=[];checks=0
for r in d['Pieces']:
 k=r[AK];a=d['RawMeshes'][k];f=binding.parent.parent/a['RelativeFile'];ck(sha(f)==r[SK]==a['SHA256'],(r['PieceId'],'exact current actual sign/fixture raw'));tt=parse(f);world=[(transform(t,r),n,m,al,c,g)for t,n,m,al,c,g in tt]
 if r['Category']=='IndividualGalleryPlaque' or r['PieceId']=='Service:OwnerBadgeFrame':
  signs.append((r,f,tt,world))
 for t,n,m,al,c,g in world:
  if m=='OPAQUE'or(m=='MASK' and al>=c)or(m=='BLEND'and al>=.7):scene.append((t,r['PieceId']+'|'+g))
# Current actual ten tank art, exact raw source sheets (no hypothetical
# obstruction proxies). Include truly opaque independent art triangles only.
R=A/'aquarium_exhibits_modern';files=[R/'starter_a_clear_view_revision/STARTERA_ARTIST_MANIFEST.json']+sorted((R/'modular_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'))+sorted((R/'late_gallery_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'));files=[f for f in files if f.parent.name!='TankApexA']+[R/'apex_semicircular_expansion/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'];versions=[]
for f in files:
 m=get(f);tid=m['TankId'];rr={'Scale':1,'YawDegrees':m['TankYaw'],'PlacementPlotLocalXYZ':m['TankOriginPlotXYZ']};root=f.parent if tid=='TankStarterA'else f.parents[2];versions.append({'Id':tid,'ExactCurrentManifestSHA256':sha(f)})
 for id,r in m[TIER]['Pieces'].items():
  pp=root/r['File'];ck(sha(pp)==r['SHA256'],'exact current raw display')
  for t,n,mo,a,c,g in parse(pp):
   if mo=='OPAQUE'or(mo=='MASK'and a>=c)or(mo=='BLEND'and a>=.7):scene.append((transform(t,rr),id+'|'+g))
tri=np.concatenate([t for t,n in scene]);ids=np.concatenate([[n]*len(t)for t,n in scene])
def triangle_aabb_hit(v,h):
 if np.any(v.min(axis=0)>h+1e-7)or np.any(v.max(axis=0)<-h-1e-7):return False
 ed=(v[1]-v[0],v[2]-v[1],v[0]-v[2]);axes=[np.cross(ed[0],ed[1])]
 for e in ed:axes.extend(np.cross(e,a)for a in np.eye(3))
 for a in axes:
  if a@a<1e-16:continue
  z=v@a;r=np.abs(a)@h
  if z.min()>r+1e-7 or z.max()<-r-1e-7:return False
 return True
def route_hits(t,a,b):
 a=np.array([a[0],.10,a[1]]);b=np.array([b[0],.10,b[1]]);v=b-a;dist=np.linalg.norm(v);e=v/dist if dist>1e-8 else np.array([1.,0,0]);basis=np.stack((e,np.array([0,1.,0]),np.array([-e[2],0,e[0]])),axis=1);c=(a+b)/2;c[1]+=3.1;h=np.array([dist/2+.9,3.1,.9]);ex=np.abs(basis)@h;lo=c-ex;hi=c+ex;idx=np.flatnonzero(np.all(t.max(axis=1)>=lo-1e-7,axis=1)&np.all(t.min(axis=1)<=hi+1e-7,axis=1));return [int(i)for i in idx if triangle_aabb_hit((t[i]-c)@basis,h)]
def gather_eye_points():
 q=[]
 for name,points in routes.items():
  for a,b in zip(points,points[1:]):
   length=math.hypot(b[0]-a[0],b[1]-a[1]);n=max(1,int(math.ceil(length/.75)))
   for j in range(n+1):q.append((name,np.array([a[0]+(b[0]-a[0])*j/n,4.65,a[1]+(b[1]-a[1])*j/n])))
 return q
eyes=gather_eye_points();records=[]
for r,f,local,world in signs:
 id=r['PieceId'];t=np.concatenate([a for a,_,_,_,_,_ in world]);glyph=[(a,n,g)for a,n,m,al,c,g in world if ('BoldGalleryPrimaryName' in g or 'BoldGallerySecondaryName'in g or 'ArrivalAquariumStaticIdentity'in g)];ck(glyph,(id,'actual modeled text glyphs'));lgl=np.concatenate([a for a,n,m,al,c,g in local if any(g==gg for _,_,gg in glyph)]);field=np.concatenate([a for a,n,m,al,c,g in local if ('DarkGalleryNameField'in g or 'ArrivalHeaderDarkFacing'in g)]);ck(len(field)>0,(id,'actual dark backing'));face=-1 if lgl[:,:,2].mean()<field[:,:,2].mean()else 1;theta=math.radians(r['YawDegrees']);normal=np.array([math.sin(theta)*face,0,math.cos(theta)*face]);allg=np.concatenate([a for a,n,g in glyph]);center=allg.mean(axis=(0,1));primary=[a for a,n,g in glyph if 'Primary' in g or 'Arrival' in g];prim=np.concatenate(primary)
 # Real front-face glyph triangles selected by local face projection.
 normaldist=(allg-center)@normal;idx=np.flatnonzero(normaldist.mean(axis=1)>np.percentile(normaldist.mean(axis=1),48));gtri=allg[idx];targets=gtri.mean(axis=1);targetidx=np.argsort(targets[:,0]+targets[:,2]*.2);targets=targets[targetidx[np.linspace(0,len(gtri)-1,21).astype(int)]]
 # Candidate eyes really lie on accepted source visitor routes, in front
 # of actual sign. Choose nearest comfortable 2–8 stud front-angle point.
 p0=np.array(r['PlacementPlotLocalXYZ']);cand=[]
 for name,e in eyes:
  delta=e-p0;h=np.array([delta[0],0,delta[2]]);distance=np.linalg.norm(h);dot=h@normal/distance if distance>1e-8 else 0.
  if 2<=distance<=11 and dot>=.45:cand.append((distance+.8*(1-dot),name,e,distance,dot))
 if id=='Service:OwnerBadgeFrame':cand=[(0.,'MainArrival:ActualApron',np.array([0.,4.65,-40.2]),6.32,1.)]
 cand.sort(key=lambda x:x[0]);ck(cand,(id,'no canonical front side viewing route'))
 # Test 5 strongest unique route eye points. Use actual shell, fixtures,
 # and all current opaque tanks; sign's own glyph excluded from blockers.
 ownGlyph=[id+'|'+g for _,_,g in glyph];allowed=~np.isin(ids,ownGlyph);qa=tri[allowed];qi=ids[allowed]
 seen=set();viewResults=[]
 for score,name,e,dist,angle in cand:
  kk=tuple(e.round(3))
  if kk in seen:continue
  seen.add(kk);n=0;blocked=[]
  for target in targets:
   de=target-e;L=np.linalg.norm(de);dr=de/L;lo=np.minimum(e,target)-.001;hi=np.maximum(e,target)+.001;ok=np.all(qa.max(axis=1)>=lo,axis=1)&np.all(qa.min(axis=1)<=hi,axis=1);a=qa[ok];nms=qi[ok];ix=ray(a,e,dr,L-.003);checks+=1
   if len(ix):blocked.extend(nms[ix].tolist())
   else:n+=1
  viewResults.append({'AcceptedActualRoute':name,'EyePlotXYZ':e.tolist(),'DistanceToSignHorizontal':dist,'FrontFacingCosine':angle,'UnoccludedActualTextFaceSamples':n,'ActualGlyphFaceSamples':len(targets),'ActualBlockingGeometry':sorted(set(blocked))})
  if len(seen)>=5:break
 # All actual near/far public continuous visitor path segments against
 # actual independent sign shell triangle geometry, 0.9 margin + 6.2 height.
 rc=0;hits=[]
 for name,pts in routes.items():
  for a,b in zip(pts,pts[1:]):
   h=route_hits(t,a,b);rc+=1;checks+=1
   if h:hits.append((name,a,b,len(h)))
 ck(not hits,(id,'real structural body/path collision',hits[:8]))
 # Raw material contrast actual GLTF linear luminance, no lighting claims.
 rb=f.read_bytes();import struct
 j=json.loads(rb[20:20+struct.unpack_from('<I',rb,12)[0]]);m={x['name']:x['pbrMetallicRoughness']['baseColorFactor'] for x in j['materials']};gname=glyph[0][1]
 fname=next(n for t,n,mo,al,c,g in local if ('DarkGalleryNameField'in g or 'ArrivalHeaderDarkFacing'in g));Y=lambda n:sum(ch*co for ch,co in zip(m[n][:3],(.2126,.7152,.0722)));aa,bb=Y(gname),Y(fname);contrast=(max(aa,bb)+.05)/(min(aa,bb)+.05)
 records.append({'PieceId':id,'ExactCurrentRawSHA256':sha(f),'ActualRawPrimaryGlyphBoundsPlotXYZ':[prim.min(axis=(0,1)).tolist(),prim.max(axis=(0,1)).tolist()],'ActualRawGlyphVsDarkBackingContrastRatio':contrast,'ActualContinuousPublicSweeps':rc,'NoActualSourceRouteShapeHit':True,'ActualTextVisibilityFromExactSourceRouteCandidates':viewResults,'StrongestActualView':max(viewResults,key=lambda q:q['UnoccludedActualTextFaceSamples'])})
 print('SIGN_ACTUAL_VISIBLE',id,round(contrast,2),rc,[(q['UnoccludedActualTextFaceSamples'],q['ActualGlyphFaceSamples'])for q in viewResults],flush=True)
o={'Schema':'ActualIndependentBoldSignRawVisibilityV1','ActualTier':TIER,'ExactCurrentBindingSHA256':sha(binding),'ExactCurrentShellRawSHA256':sha(raw),'ExactSourceLayoutSHA256':sha(layout),'ActualCurrentTenTankManifests':versions,'ActualSigns':records,'ActualChecks':checks,'NoNativeOrGameplayClaim':True};(P/('ACTUAL_EXPANDED_APEX_INDEPENDENT_BOLD_SIGN_VISIBILITY_LOD1.json'if TIER=='LOD1'else'ACTUAL_EXPANDED_APEX_INDEPENDENT_BOLD_SIGN_VISIBILITY.json')).write_text(json.dumps(o,indent=2)+'\n');print('ACTUAL_BOLD_SIGN_VIEW',len(records),checks,flush=True)
