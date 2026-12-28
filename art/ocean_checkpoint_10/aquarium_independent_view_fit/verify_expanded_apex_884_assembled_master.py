"""Actual Blender assembled artist master audit (one plot only). This
reads every actual paid mesh group and compares the exact individual raw
source geometry transformed to its intended plot pose. Independent body
sweeps and partial paid floor-layer visibility; no source/native activation."""
from pathlib import Path
import sys,json,math,hashlib,bpy,itertools
import numpy as np
from mathutils import Vector
P=Path(__file__).resolve().parent;A=P.parent;sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();get=lambda p:json.loads(Path(p).read_text());A0=sys.argv[sys.argv.index('--')+1:];master=Path(A0[0]);expected=A0[1];assert sha(master)==expected
E=P/'EXPECTED_EXPANDED_APEX_884_ARTIST_SOURCE_PLACEMENTS.json';e=get(E);rows=e['ExpectedRows'];assert len(rows)==884
# Pure raw decoding independent of Blender import state and assembly author.
parser=(P/'verify_exact_clear_glazing_raw.py').read_text().split('fs=[R/')[0];ns={'__file__':str(P/'verify_exact_clear_glazing_raw.py')};exec(compile(parser,'raw_GLTF_exact_read_only_helpers','exec'),ns);parse=ns['parse']
B=A/'island_village_refit';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import bvh_from_tris,yhit,tri_aabb_hit
layout=get(A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json');assert sha(A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json')==e['ExactSourceLayoutSHA256'];bpy.ops.wm.open_mainfile(filepath=str(master));scene=bpy.context.scene;bpy.context.view_layer.update()
C=0
def ck(v,msg):
 global C;C+=1
 if not bool(v):raise AssertionError(msg)
def id_for(o):
 for k in ('PieceId','TT_ConstructionPieceId','TT_PieceId','PaidPieceId','ConstructionPieceId'):
  a=o.get(k)
  if isinstance(a,str)and a in rows:return a
 return None
def ancestors(o):
 while o:
  yield o;o=o.parent
def raw_matrix(r):
 return np.array(r['ExactPlotLocalNativeXYZMatrix'],dtype=float)
def point_cloud_compare(x,y,tol=.00075):
 # Same actual raw point soup after Blender reimport. Deduplicate normal
 # seams. Fast exact quantised matching, with true neighbourhood check for
 # boundary rounding cases instead of forgiving unmatched coordinates.
 a=np.unique(np.round(x,5),axis=0);b=np.unique(np.round(y,5),axis=0)
 def one(a,b):
  bucket={}
  for q in b:bucket.setdefault(tuple(np.floor(q/tol).astype(int)),[]).append(q)
  worst=0
  for q in a:
   key=np.floor(q/tol).astype(int);best=10000.
   for off in itertools.product((-1,0,1),repeat=3):
    for v in bucket.get(tuple(key+off),[]):best=min(best,float(np.max(np.abs(q-v))))
   if best>tol:return best
   worst=max(worst,best)
  return worst
 # Sorting duplicates at 4dp is fast and still guarantees <=.0001 per axis.
 aa=np.unique(np.round(a,4),axis=0);bb=np.unique(np.round(b,4),axis=0)
 if aa.shape==bb.shape and np.array_equal(aa,bb):return .0001
 return max(one(a,b),one(b,a))
def mesh_tri(o):
 o.data.calc_loop_triangles();a=np.array([tuple(o.matrix_world@v.co)for v in o.data.vertices],float);p=a[:,[0,2,1]].copy();p[:,2]*=-1;indices=np.array([list(t.vertices)for t in o.data.loop_triangles]);return p[indices]
groups={};roots={};other=[]
for o in scene.objects:
 if o.type!='MESH':continue
 anc=[(a,id_for(a))for a in ancestors(o) if id_for(a)]
 if not anc:other.append(o);continue
 id=anc[-1][1];ck(all(k==id for a,k in anc),(o.name,'actual paid identity ancestry conflicting'));root=anc[-1][0];ck(id not in roots or roots[id]==root,(id,'actual duplicate paid root ancestor'));roots[id]=root;groups.setdefault(id,[]).append(o)
print('ACTUAL_GROUP_DISCOVERY',len(groups),sum(len(v)for v in groups.values()),len(other),'Other',[(o.name,list(o.keys()))for o in other[:20]],flush=True)
ck(set(groups)==set(rows),('actual paid group coverage',list(sorted(set(rows)-set(groups)))[:20],list(sorted(set(groups)-set(rows)))[:20]))
BASIS=np.array([[1.,0,0,0],[0,0,1.,0],[0,-1.,0,0],[0,0,0,1.]])
def actual_native_root_matrix(o):return BASIS@np.array(o.matrix_world,dtype=float)@BASIS.T
actual={};meta=[];total=0
for id,r in rows.items():
 f=A/r['ExactRawSourcePath'];ck(sha(f)==r['ExactRawSHA256'],(id,'exact expected current raw'));ck(roots[id].get('RawSHA256')==r['ExactRawSHA256'] and roots[id].get('RawSourceRelativePath')==r['ExactRawSourcePath']and roots[id].get('PaidVisualGroup')==True,(id,'actual paid source identity marker'));raw=parse(f);m=raw_matrix(r);md=float(np.max(abs(actual_native_root_matrix(roots[id])-m)));ck(md<.00015,(id,'actual root matrix differs exact intended source',md));tg=np.concatenate([t@m[:3,:3].T+m[:3,3]for t,n,mo,a,c,g in raw]);ts=[mesh_tri(o)for o in groups[id]];ck(all(0<len(t)<20000 for t in ts),(id,'actual every imported master mesh under20k'));tt=np.concatenate(ts)
 ck(len(tg)==len(tt),(id,'actual master triangle-count mismatch',len(tg),len(tt)));ck(len(tt)==r['SourceRawTriangles'],(id,'actual master exact raw triangles'))
 lo=tt.min(axis=(0,1));hi=tt.max(axis=(0,1));delta=float(np.max(abs(np.array([lo,hi])-np.array([tg.min(axis=(0,1)),tg.max(axis=(0,1))]))));ck(delta<.001,(id,'actual master vs exact raw pose bound',delta));px=point_cloud_compare(tg.reshape(-1,3),tt.reshape(-1,3));ck(px<=.00075,(id,'actual master raw vertex positioning',px))
 actual[id]=tt;total+=len(tt);meta.append({'PieceId':id,'ActualArtistRootObject':roots[id].name,'ActualMeshLeaves':len(groups[id]),'ActualMaximumIndividualImportedMeshTriangles':max(len(x)for x in ts),'ExactRawSHA256':r['ExactRawSHA256'],'ActualTriangleCount':len(tt),'ActualGroupRootMatrixMaxDelta':md,'ActualRawTransformMaxBoundsDelta':delta,'ActualPointCloudMaxConservativeDelta':px,'ActualPlotBoundsXYZ':[lo.tolist(),hi.tolist()]})
# Every untagged mesh is explicitly separate optional decor/fish preview,
# not permissible as a second actual paid source group or floor grant.
extras=[];optRoots={};fishRoots={};fishActualTri=[]
for o in other:
 fish=next((a for a in ancestors(o)if a.get('ConditionalSpecimenExampleId')),None)
 if fish:
  fid=fish.get('ConditionalSpecimenExampleId');ck(fish.get('PreviewOnlyNeverOwnedSpawnOrPaidGeometry')==True and fish.get('PieceId')is None,(fid,'actual specimen example incorrectly owned'))
  dg=bpy.context.evaluated_depsgraph_get();ev=o.evaluated_get(dg);mesh=ev.to_mesh();mesh.calc_loop_triangles();p=np.array([tuple(ev.matrix_world@v.co)for v in mesh.vertices],float);p=p[:,[0,2,1]];p[:,2]*=-1;tr=p[np.array([list(t.vertices)for t in mesh.loop_triangles])];ev.to_mesh_clear();ck(0<len(tr)<20000,(fid,'actual conditional skinned mesh under20k'));fishRoots.setdefault(fid,{'Root':fish,'Pts':[]})['Pts'].append(p);fishActualTri.append((fid,tr));continue
 tr=mesh_tri(o);ck(0<len(tr)<20000,(o.name,'actual optional mesh under20k'));ifn=[c.name for c in o.users_collection];root=next((a for a in ancestors(o)if a.get('OptionalSocketId')),None);ck(root is not None,(o.name,'actual untagged nonpaid mesh without explicit optional or specimen artist identity'));sid=root.get('OptionalSocketId');ck(root.get('OptionalPaidExample')==True and root.get('NotIncludedIn884PermanentKit')==True and not root.get('PaidVisualGroup'),(sid,'actual optional art incorrectly treated as permanent paid kit'));optRoots.setdefault(sid,{'Root':root,'Pieces':[]})['Pieces'].append(tr);extras.append({'Object':o.name,'Collections':ifn,'ActualTriangles':len(tr),'ActualBoundsXYZ':[tr.min(axis=(0,1)).tolist(),tr.max(axis=(0,1)).tolist()]})
optionalFacts=[];optionalExpected=get(A/'aquarium_full_paid_assembly/reports/EXPECTED_EXACT_884_BINDING_PLAN_PREASSEMBLY.json')['OptionalPaidExampleRows'];ck(not optRoots or set(optRoots)==set(optionalExpected),(list(optRoots),'actual optional showroom roots differ explicit approved separate set'))
for sid,v in optRoots.items():
 root=v['Root'];f=A/root.get('RawSourceRelativePath');h=root.get('RawSHA256');ar=optionalExpected[sid];ck(sha(f)==h==ar['RawSHA256']and root.get('RawSourceRelativePath')==ar['SourcePath'],(sid,'exact optional raw SHA'));m=actual_native_root_matrix(root);p0=ar['PlotOriginXYZ'];theta=math.radians(ar['YawDegrees']);expectedOpt=np.array([[math.cos(theta),0,math.sin(theta),p0[0]],[0,1,0,p0[1]],[-math.sin(theta),0,math.cos(theta),p0[2]],[0,0,0,1.]]);ck(np.max(abs(m-expectedOpt))<.00015,(sid,'actual optional source socket pose'));raw=parse(f);tg=np.concatenate([t@m[:3,:3].T+m[:3,3]for t,n,mo,a,c,g in raw]);tt=np.concatenate(v['Pieces']);ck(len(tg)==len(tt),(sid,'actual optional raw triangles'));px=point_cloud_compare(tg.reshape(-1,3),tt.reshape(-1,3));ck(px<=.00075,(sid,'actual optional artist raw vertex mismatch',px));optionalFacts.append({'ExactOptionalSocketId':sid,'RawSHA256':h,'ActualOptionalTriangles':len(tt),'ActualOptionalArtNotPartOf884':True})
# Root-approved separate illustrative actual specimens, never an owned
# profile or paid source part. Independently inspect evaluated skin pose in
# exact same actual certified wet geometry, current compatible species/size.
fishFacts=[];compat=get(A/'aquarium_planning/horizontal_exhibit_audit/UNIFIED_EXHIBIT_PLAN_SOURCE_DATA.json');compatible={r['Id']:r for r in compat['Tanks']};cm=get(A/'creatures/CREATURE_ART_MANIFEST.json');creatures={r['species']:r for r in cm['art']};tankfiles=[A/'aquarium_exhibits_modern/starter_a_clear_view_revision/STARTERA_ARTIST_MANIFEST.json']+list((A/'aquarium_exhibits_modern/modular_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'))+list((A/'aquarium_exhibits_modern/late_gallery_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'));tankfiles=[f for f in tankfiles if f.parent.name!='TankApexA']+[A/'aquarium_exhibits_modern/apex_semicircular_expansion/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'];tanks={get(f)['TankId']:get(f)for f in tankfiles};seenTank=set()
for fid,v in fishRoots.items():
 root=v['Root'];tid=root.get('TankId');sp=root.get('SpeciesId');sz=root.get('SizeClass');water=root.get('ConditionalWaterType');ck(tid not in seenTank and tid in compatible,(fid,'duplicate or unknown actual tank capacity-one'));seenTank.add(tid);co=compatible[tid];ck(co['Capacity']==1 and any(q['SpeciesId']==sp and q['CaptureEnabledByCurrentDefault'] and sz in q['SizeClasses']for q in co['ActualCompatibleSpeciesByWater'][water]),(fid,'actual example is not legitimate accepted source species/size/water'))
 cv=creatures[sp];va=next(q for q in cv['variants']if q['assetName']==cv['key']+'_LOD1');raw=A/'creatures'/va['path'];ck(root.get('RawSHA256')==va['sha256']==sha(raw),(fid,'exact actual fish raw source'))
 d=tanks[tid];p=d['TankOriginPlotXYZ'];theta=math.radians(d['TankYaw']);M=np.array([[math.cos(theta),0,math.sin(theta)],[0,1,0],[-math.sin(theta),0,math.cos(theta)]]);pts=np.concatenate(v['Pts']);local=(pts-np.array(p))@M
 if 'CertifiedWetBoxRoblox'in d:c=np.array(d['CertifiedWetBoxRoblox']['Center']);h=np.array(d['CertifiedWetBoxRoblox']['Size'])/2;lo=c-h;hi=c+h
 else:a=np.array(d['WetBoundsBlenderLo']);b=np.array(d['WetBoundsBlenderHi']);lo=np.array([a[0],a[2],-b[1]]);hi=np.array([b[0],b[2],-a[1]])
 margin=float(min(np.min(local-lo),np.min(hi-local)));ck(margin>.045,(fid,'actual evaluated mesh skin outside certified tank wet envelope',margin));expanded=None
 if tid=='TankApexA':
  ck(d['PriorCanonicalWetUnchanged'] is True and d['ExpandedMarkerSourceOnlyUnapprovedRuntime'] is True,'expanded artist marker must be source-only')
  aa=np.array(d['PhysicalExpandedWetBoundsBlenderLo']);bb=np.array(d['PhysicalExpandedWetBoundsBlenderHi']);elo=np.array([aa[0],aa[2],-bb[1]]);ehi=np.array([bb[0],bb[2],-aa[1]])
  expanded=float(min(np.min(local-elo),np.min(ehi-local)));ck(expanded>.045,(fid,'actual expanded source wet containment',expanded));ck(expanded>margin,'actual expanded physical wet margin did not improve')
 fishFacts.append({'ConditionalSpecimenExampleId':fid,'ExactTankId':tid,'SpeciesId':sp,'SizeClass':sz,'ExactActualCreatureRawSHA256':va['sha256'],'ActualEvaluatedSkinVertices':len(local),'MinimumActualEvaluatedWetClearance':margin,'OptionalExpandedArtistWetClearanceNotRuntime':expanded,'ActualEvaluatedWetLocalBoundsXYZ':[local.min(axis=0).tolist(),local.max(axis=0).tolist()],'PreviewOnlyNeverOwnedOrNativeSpawn':True})
ck(not fishFacts or len(fishFacts)==10,(len(fishFacts),'root-approved illustrative one per ten actual tanks count'))
# Actual paid partial source visibility: use exact corrected neutral raw
# substrate (root shared island unchanged) and each actual assembled floor
# piece independently. No fake complete-profile inference.
neutral=A/'aquarium_neutral_safety_apron/models/AquariumNeutralSafetyApron.glb';npf=get(A/'aquarium_neutral_safety_apron/NEUTRAL_SAFETY_APRON_MODEL_MANIFEST.json');ck(sha(neutral)==npf['Variants'][0]['ExactActualModelFiles'][1]['SHA256'],'exact corrected neutral substrate raw');ntri=np.concatenate([t for t,n,mo,a,c,g in parse(neutral)]);ntree=bvh_from_tris(ntri);floorRows=[];fcount=0;minrise=90
for id,r in rows.items():
 if r['Kind']!='ActualIndividuallyPaidFloor':continue
 t=actual[id];tree=bvh_from_tris(t);x0,z0,x1,z1=r['RectXZ'];expected=.04 if r['FloorCategory']!='IndividualFloorTile'else .10;gap=90;n=0
 for k in (.12,.29,.5,.71,.88):
  for l in(.12,.29,.5,.71,.88):
   x=x0+(x1-x0)*k;z=z0+(z1-z0)*l;h=yhit(tree,x,z,.16,-1);nh=yhit(ntree,x,z,.16,-1);ck(h is not None and nh is not None and abs(h-expected)<.003 and h>nh+.012,(id,'actual assembled paid piece must individually rise above unowned neutral',x,z,h,nh));gap=min(gap,h-nh);n+=1
 minrise=min(gap,minrise);fcount+=n;floorRows.append({'PieceId':id,'ActualIndividualPartialVisibilitySamples':n,'MinimumActualVisibleRiseAboveUnownedSubstrate':gap,'ExpectedActualPaidTopY':expected})
ck(len(floorRows)==160,('actual purchase visibility coverage',len(floorRows)))
# Physically exact currently source-established body band .159..3.86. The
# conservative route width from prior canonical source uses .9 half square
# and 1.2728 circumradius. All raw transparent triangles participate;
# only actual grounded floor surfaces below band are outside envelope.
def sweep(t,a,b,y0,y1):
 d=np.array([b[0]-a[0],0,b[1]-a[1]]);L=np.linalg.norm(d);v=d/L if L>1e-9 else np.array([1.,0,0]);basis=np.stack((v,np.array([0.,1.,0]),np.array([-v[2],0,v[0]])),axis=1);c=np.array([(a[0]+b[0])/2,(y0+y1)/2,(a[1]+b[1])/2]);h=np.array([L/2+.90,(y1-y0)/2,.90]);ext=np.abs(basis)@h;lo=c-ext;hi=c+ext;idx=np.flatnonzero(np.all(tlo<=hi+1e-7,axis=1)&np.all(thi>=lo-1e-7,axis=1));return [int(i)for i in idx if tri_aabb_hit((t[i]-c)@basis,h)]
allids=[];parts=[]
for id,t in actual.items():parts.append(t);allids.extend([id]*len(t))
# Optional inspect-only showroom art may be present; actual route must clear
# those meshes too, except explicitly separate actual fish preview (which
# resides entirely within verified wet volume).
for o in other:
 if any(a.get('ConditionalSpecimenExampleId')for a in ancestors(o)):continue
 names=' '.join(c.name for c in o.users_collection)
 if 'camera' in names.lower():continue
 parts.append(mesh_tri(o));allids.extend(['Optional:'+o.name]*len(parts[-1]))
for fid,tr in fishActualTri:parts.append(tr);allids.extend(['ConditionalSpecimenPreview:'+fid]*len(tr))
t=np.concatenate(parts);tlo=t.min(axis=1);thi=t.max(axis=1);allids=np.array(allids);routefacts=[];routecount=0
for name,pts in layout['Routes'].items():
 hit=[]
 for a,b in zip(pts,pts[1:]):
  h=sweep(t,a,b,.159,3.86);routecount+=1
  if h:hit.append({'From':a,'To':b,'Pieces':sorted(set(allids[h].tolist()))})
 ck(not hit,(name,'actual assembled source body route intersected',hit[:4]));routefacts.append({'AcceptedCanonicalRoute':name,'ActualContinuousBodySweeps':len(pts)-1,'ActualAllPaidAndOptionalArtClear':True})
out={'Schema':'Actual884FullyPurchasedArtistMasterIndependentGeometryAndRouteProofV1','ExactMasterBlendSHA256':sha(master),'ExactExpectedSourceTransformWitnessSHA256':sha(E),'ExactCatalogSHA256':e['ExactSourceCatalogSHA256'],'ExactCurrentLayoutSHA256':e['ExactSourceLayoutSHA256'],'ActualIndividuallyPaidPieceGroups':len(groups),'ActualIndependentPaidMeshLeafCount':sum(len(g)for g in groups.values()),'ActualPaidTriangleCount':total,'ActualMaximumIndividualPaidMeshTriangles':max(r['ActualMaximumIndividualImportedMeshTriangles']for r in meta),'ActualConditionalSeparateSpecimenExamples':fishFacts,'NoConditionalSpecimenOwnedProfileGrant':True,'ActualOptionalSeparateGroups':optionalFacts,'ActualNonpaidOptionalOrPreviewArt':extras,'ActualPointCloudExactRawGeometryComparisons':len(meta),'ActualPaidFloorPartialVisibilitySamples':fcount,'MinimumActualPaidLayerRiseAboveUnpaidSubstrate':minrise,'ActualContinuousPublicBodyRouteSweeps':routecount,'Checks':C,'NoNativeOrPlaytestClaim':True,'NoExpandedArtistWetRuntimeMarkerOrGameplayActivation':True,'NoPaidProfileOrEconomyAction':True,'ActualPaidGroupRows':meta,'ActualPartialPaidFloorRows':floorRows,'ActualRouteChecks':routefacts};f=P/'ACTUAL_EXPANDED_APEX_884_ASSEMBLED_MASTER_INDEPENDENT_PROOF.json';f.write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_FULL_884_MASTER_PASS',C,total,fcount,routecount,sha(f),flush=True)
