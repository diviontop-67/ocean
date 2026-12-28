"""Actual GLB fresh reimport and physical-connected decor proof. All original
paid catalog identities retained. Exact independent 1.08-stud disk source
proof covers candidate revised same-ID sockets; current legacy route-conflict
sockets are explicitly NOT claimed fixed/activated."""
import bpy,sys,json,hashlib,math,struct,collections,itertools
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
R=Path(__file__).resolve().parents[1];W=R.parent.parent
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
K=['Decor_RiverPlant','Decor_ReefCoral','Decor_ViewingBench','Decor_GlowLamp']
roots={'Decor_RiverPlant':'RiverSculptedSagePlanter','Decor_ReefCoral':'ReefSculpturalLayeredStoneBase','Decor_ViewingBench':'BenchMarineCantileverFoot_0','Decor_GlowLamp':'GlowLampFacetedMarinePlinth'}
def outside_gap(a,b):
 return math.sqrt(sum(max(a[0][i]-b[1][i],b[0][i]-a[1][i],0)**2 for i in range(3)))
def inside(v,tree):
 d=Vector((.722,.319,.613)).normalized();p=Vector(v);count=0
 for _ in range(150):
  hit=tree.ray_cast(p,d,20)
  if hit[0]is None:break
  count+=1;p=hit[0]+d*.00006
 return count%2==1
def geom(o):
 v=[o.matrix_world@q.co for q in o.data.vertices];o.data.calc_loop_triangles();f=[tuple(t.vertices)for t in o.data.loop_triangles]
 bb=[[min(a[i]for a in v)for i in range(3)],[max(a[i]for a in v)for i in range(3)]]
 return v,f,bb,BVHTree.FromPolygons(v,f,all_triangles=True,epsilon=.00001)
rows=[]
for key in K:
 for T in ('Near','LOD1'):
  suf='_LOD1'if T=='LOD1'else '';s=R/'models'/key/(key+suf+'_ArtistProof.json');p=json.loads(s.read_text());rawp=R/p['RawGLB'];assert sha(rawp)==p['RawSHA256']
  raw=rawp.read_bytes();n=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+n])
  tc=[sum(j['accessors'][a['indices']]['count']//3 if 'indices'in a else j['accessors'][a['attributes']['POSITION']]['count']//3 for a in m['primitives'])for m in j['meshes']];assert sum(tc)==p['SourceTriangles'] and max(tc)<20000
  if key=='Decor_GlowLamp':
   mats=[m for m in j['materials']if m.get('name')in ('LampOpal','LampGlowBlue')];assert any(max(m.get('emissiveFactor',[0]))>0 for m in mats)
   assert 'KHR_lights_punctual' not in j.get('extensionsUsed',[])
  bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;bpy.ops.import_scene.gltf(filepath=str(rawp));obs={o.name:o for o in sc.objects if o.type=='MESH'}
  assert obs and all(o.type not in ('LIGHT','CAMERA')for o in sc.objects)
  g={name:geom(o)for name,o in obs.items()};counts={k:len(v[1])for k,v in g.items()};assert sum(counts.values())==sum(tc) and max(counts.values())<20000
  pts=[v for x in g.values()for v in x[0]];lo=[min(v[i]for v in pts)for i in range(3)];hi=[max(v[i]for v in pts)for i in range(3)];rad=max(math.hypot(v.x,v.y)for v in pts);assert rad<=1.00 and abs(lo[2]+.02)<.00002
  assert max(abs(a-b)for x,y in zip([lo,hi],p['ArtistBoundsXYZ'])for a,b in zip(x,y))<.00003
  # Exact closed geometric edges independent from importer seam-duplicated
  # vertex indices. Model surfaces deliberately have no floating islands.
  manifold=0
  for name,(v,f,bb,bv)in g.items():
   e=collections.Counter()
   for a in f:
    for k in range(3):
     x=tuple(round(float(q),5)for q in v[a[k]]);y=tuple(round(float(q),5)for q in v[a[(k+1)%3]])
     if x!=y:e[tuple(sorted((x,y)))]+=1
   openedges=[a for a,b in e.items()if b!=2]
   assert not openedges,(key,T,name,len(openedges));manifold+=len(e)
  graph=collections.defaultdict(set);contact=[];tested=0
  names=sorted(obs)
  for i,a in enumerate(names):
   va,fa,ba,ta=g[a]
   for b in names[i+1:]:
    vb,fb,bb,tb=g[b];gap=outside_gap(ba,bb)
    if gap>.004:continue
    tested+=1;hits=len(ta.overlap(tb));kind='ActualSurfaceOverlap'if hits else None
    if not kind:
     delta=min(min(tb.find_nearest(q)[3]for q in va),min(ta.find_nearest(q)[3]for q in vb))
     if delta<.0018:kind='TrueTouch'
     else:
      # Full containment is still real material seating; only run when
      # closed geometry contains an actual vertex strictly.
      if any(inside(q,tb)for q in va[:min(20,len(va))])or any(inside(q,ta)for q in vb[:min(20,len(vb))]):kind='ActualSolidContainment'
    if kind:
     graph[a].add(b);graph[b].add(a);contact.append([a,b,kind,hits])
  root=next((k for k in names if k.startswith(roots[key])),None);assert root, (key,names)
  seen={root};todo=[root]
  while todo:
   z=todo.pop()
   for a in graph[z]-seen:seen.add(a);todo.append(a)
  assert seen==set(names),(key,T,'Actual unseated model leaves',sorted(set(names)-seen),contact)
  rows.append({'ModelKey':key,'Tier':T,'ActualRawSHA256':sha(rawp),'ActualFreshImportedMeshes':len(obs),'ActualImportedTriangles':sum(counts.values()),'ActualMaximumMeshTriangles':max(counts.values()),'MaximumRawMeshTriangles':max(tc),'ActualMaterialPrimitiveCount':sum(len(m['primitives'])for m in j['meshes']),'ActualWorldArtistBoundsXYZ':[lo,hi],'ActualRobloxBoundsXYZ':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'ActualMaxHorizontalRadius':rad,'ActualConnectedAllVisibleLeaves':len(seen),'ActualContactPairs':contact,'ActualCandidatePairChecks':tested,'ActualClosedGeometricTriangleEdges':manifold,'TrueGlowEmissionNoNativeLightClaim':key=='Decor_GlowLamp','NativeVerified':False})
  print('MODERN DECOR RAW PASS',key,T,sum(counts.values()),max(counts.values()),rad,len(seen),len(contact),flush=True)
# Same IDs as exact current source, purchase cost and theme preserved.
catalog=W/'ocean_v12_construction_candidate/src/aquarium/AquariumCatalog.luau'
cfg=W/'ocean_v12_construction_candidate/src/overhaul_world/WorldConfig.luau'
txt=catalog.read_text()
for phrase in("RiverPlant = { Name = 'River plant', Price = 80, Theme = 'Freshwater' }","ReefCoral = { Name = 'Coral sculpture', Price = 120, Theme = 'Saltwater' }","ViewingBench = { Name = 'Viewing bench', Price = 100 }","GlowLamp = { Name = 'Glow lamp', Price = 140, Theme = 'Deep' }"):assert phrase in txt
q=W/'ocean_import_readiness/RevisedUnified68x70IndependentVisitorConditionalProof.json';raw=json.loads(q.read_text());assert raw['Passed'] and raw['ExactCandidateSHA256'].startswith('76acccfe')
assert raw['ProposedAnalyticSameIdDecorCount']==24
sockets=[z for l in raw['AdvisoryDecor'].values()for z in l];assert len(sockets)==24 and len({z['Id']for z in sockets})==24
allChecks=0;mingap=20;mroute=20
for p in rows:
 for s in sockets:
  for plot in range(6):
   for yaw in(0,90,180,270):
    # Radius independent of all four rotations and identical six plot
    # transforms. Prior actual independent analytic sphere proof contains
    # each actual fresh GLB vertex, conservative continuous route residual.
    r=p['ActualMaxHorizontalRadius'];assert r<=s['Radius']==1.08;allChecks+=1
    a=s['StaticExtra']+s['Radius']-r;b=s['RouteExtra']+s['Radius']-r
    assert a>.05 and b>.05
    mingap=min(mingap,a);mroute=min(mroute,b)
near={r['ModelKey']:r for r in rows if r['Tier']=='Near'};far={r['ModelKey']:r for r in rows if r['Tier']=='LOD1'}
for k in K:assert far[k]['ActualImportedTriangles']<near[k]['ActualImportedTriangles']*.8
out={'SourceOnly':True,'NativeVerified':False,'NoRuntimeActivation':True,'ExistingPaidCatalogSHA256':sha(catalog),'ExistingSocketWorldConfigSHA256':sha(cfg),'ExactRevisedCandidateSocketProofSHA256':sha(q),'ExactPriorSourceDecorAdvisoryLocationsUsed':sockets,'ActualFreshGLBImports':len(rows),'ActualNearAndLODFamilies':len(K),'Rows':rows,'ActualCandidateSocketFitChecks':allChecks,'MinimumActualGeometryStaticReserveBeyondConservativeBody':mingap,'MinimumActualRouteAndGateReserveBeyondConservativeBody':mroute,'LegacyUnsafeSocketIDsRequireActualSameIDRelocationBeforeActivation':[a['Id']for a in raw['UnsafeRegeneratedLegacyCornerDecorSockets']],'PreservedOptionalPaidCatalogIDs':{'RiverPlant':80,'ReefCoral':120,'ViewingBench':100,'GlowLamp':140},'ViewingBenchVisualOnlyNoSeatBehavior':True,'NoInventedNativeAssetIdsOrPointLight':True}
(R/'reports/MODERN_DECOR_ACTUAL_RAW_AND_SOCKET_PROOF.json').write_text(json.dumps(out,indent=2)+'\n')
print('FULL MODERN DECOR SOURCE GATE',len(rows),allChecks,mingap,mroute,'all visible components connected',flush=True)
