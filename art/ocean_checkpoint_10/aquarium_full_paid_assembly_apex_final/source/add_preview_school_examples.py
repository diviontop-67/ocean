"""Transient root-approved multiple-fish illustration for final artist view.
No changes to saved paid source master, real banked ownership, physics,
capture, native specimen capacity, or spawn. Small actual existing compatible
same-species source examples only when conservative measured wet and actual
AABB separation pass. One existing giant Apex example remains unchanged."""
import bpy,math,json,hashlib,itertools
from pathlib import Path
from mathutils import Matrix,Vector
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def add_extra_examples(sc,A,L):
 comp0=json.loads((A/'aquarium_planning/horizontal_exhibit_audit/UNIFIED_EXHIBIT_PLAN_SOURCE_DATA.json').read_text());comp={r['Id']:r for r in comp0['Tanks']}
 J=json.loads((A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json').read_text())
 source=L['ConditionalSpecimenExamplesSeparate'];initial=source['ActualExamples'];assert len(initial)==10
 col=bpy.data.collections.new('TransientConditionalMultipleFishArtistPreview_NotOwned');sc.collection.children.link(col)
 rows=[];counts={z['TankId']:1 for z in initial};tankboxes={z['TankId']:[z['ActualEvaluatedWetLocalBoundsBlender']]for z in initial};worldboxes=[(z['TankId'],z['ActualWorldBoundsBlender'])for z in initial]
 targets={'TankStarterA':2,'TankStarterB':2,'TankStarterC':2,'TankReefA':2,'TankReefB':3,'TankBrineA':2,'TankBrineB':2,'TankRiverA':3,'TankDeepA':3,'TankApexA':1}
 def geom(objs):
  bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();pts=[]
  for o in objs:
   if o.type!='MESH':continue
   ev=o.evaluated_get(dg);m=ev.to_mesh();pts.extend(ev.matrix_world@v.co for v in m.vertices);ev.to_mesh_clear()
  return pts
 def bb(v):return [[min(q[k]for q in v)for k in range(3)],[max(q[k]for q in v)for k in range(3)]]
 def gap(a,b):return max(max(a[0][i]-b[1][i],b[0][i]-a[1][i])for i in range(3))
 for old in initial:
  tid=old['TankId'];species=old['SpeciesId'];water=old['ConditionalWaterType']
  if targets[tid]<=1:continue
  c=comp[tid];assert any(x['SpeciesId']==species and 'Small'in x['SizeClasses']and x['CaptureEnabledByCurrentDefault']for x in c['ActualCompatibleSpeciesByWater'][water])
  lo,hi=old['ExactWetLocalVolumeBlender'];tx=hi[0]-lo[0];tz=hi[1]-lo[1];ty=hi[2]-lo[2];tp=J['TankPlans'][tid];x,z=tp['Center'];T=Matrix.Translation((x,-z,.12))@Matrix.Rotation(math.radians(tp['Yaw']),4,'Z')
  path=A/old['ExactExistingCreatureRawPath'];assert sha(path)==old['ActualSourceRawSHA256']
  for n in range(2,targets[tid]+1):
   before=set(sc.objects);sc.frame_set(1);bpy.ops.import_scene.gltf(filepath=str(path));objs=set(sc.objects)-before;sc.frame_set(1);points=geom(objs);assert points
   base=bb(points);center=Vector(tuple((a+b)*.5 for a,b in zip(*base)));Lx,Wz,Hy=[base[1][i]-base[0][i]for i in range(3)]
   # Existing actual AquariumExhibitRules.Fit for ordinary Small.
   scale=min(min(tx*.44,tz*.60)*.78/Lx,tz*.64/Lx,ty*.47/Hy,min(tx,tz)*.42/Wz)
   margin=.18;best=None
   for yaw in(0,180,30,-30,60,-60,90,-90,120,-120,150,-150):
    rot=Matrix.Rotation(math.radians(yaw),3,'Z');vv=[rot@((p-center)*scale)for p in points];rlo,rhi=bb(vv)
    cl=[lo[i]-rlo[i]+margin for i in range(3)];ch=[hi[i]-rhi[i]-margin for i in range(3)]
    if any(cl[i]>ch[i]for i in range(3)):continue
    samples=[[a+(b-a)*f for f in(0,.15,.33,.5,.67,.85,1)]for a,b in zip(cl,ch)]
    for u in itertools.product(*samples):
     bbox=[[rlo[i]+u[i]for i in range(3)],[rhi[i]+u[i]for i in range(3)]]
     sep=min(gap(bbox,x)for x in tankboxes[tid])
     if sep<.16:continue
     wet=min(min(bbox[0][i]-lo[i],hi[i]-bbox[1][i])for i in range(3))
     # Maximize verified clearances and avoid piling all example fish on
     # sponge substrate or near wall. Friendly visually separated positions.
     score=min(sep,wet)+.13*sep+.03*wet
     if best is None or score>best[0]:best=(score,yaw,u,wet,sep)
   if best is None:
    for o in objs:bpy.data.objects.remove(o,do_unlink=True)
    continue
   _,yaw,u,_,_=best;g=bpy.data.objects.new(f'ConditionalPreviewSchool_{tid}_{species}_{n}',None);col.objects.link(g)
   g.matrix_world=T@Matrix.Translation(Vector(u))@Matrix.Rotation(math.radians(yaw),4,'Z')@Matrix.Scale(scale,4)@Matrix.Translation(-center)
   g['ConditionalSpecimenExampleId']=tid+'_'+species+'_ExtraPreview'+str(n);g['PreviewOnlyMultipleCompatibleSpecimenIllustration']=True;g['NoOwnedFishSpawnCapacityEntitlement']=True;g['TankId']=tid;g['SpeciesId']=species;g['SizeClass']='Small';g['RawSHA256']=old['ActualSourceRawSHA256']
   top=[o for o in objs if o.parent not in objs];mw={o:o.matrix_world.copy()for o in top}
   for o in objs:
    if col not in o.users_collection:col.objects.link(o)
    for c0 in list(o.users_collection):
     if c0!=col:c0.objects.unlink(o)
    o['ParentConditionalSpecimenId']=g['ConditionalSpecimenExampleId']
    if 'PieceId'in o:del o['PieceId']
   for o in top:o.parent=g;o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=mw[o]
   sc.frame_set(1);pts=geom(objs);local=[T.inverted()@p for p in pts];b=bb(local)
   wet=min(min(b[0][i]-lo[i],hi[i]-b[1][i])for i in range(3));sep=min(gap(b,x)for x in tankboxes[tid])
   assert wet>=.14 and sep>=.15,(tid,n,wet,sep,b)
   w=bb(pts)
   assert all(gap(w,q)>0 for t,q in worldboxes if t!=tid),(tid,'other tank overlap')
   tankboxes[tid].append(b);worldboxes.append((tid,w));counts[tid]+=1
   rows.append({'ConditionalSpecimenExampleId':g['ConditionalSpecimenExampleId'],'TankId':tid,'SpeciesId':species,'SizeClass':'Small','ExactApprovedRawSourcePath':old['ExactExistingCreatureRawPath'],'ActualRawSHA256':old['ActualSourceRawSHA256'],'ActualEvaluatedWetLocalBoundsBlender':b,'ExactWetLocalVolumeBlender':[lo,hi],'ActualMinimumWetClearance':wet,'ActualConservativeAABBSeparationFromExistingSpecimen':sep,'CanonicalExhibitFitSmallScale':scale,'ActualConditionalExampleGroupMatrix':[float(a)for row in g.matrix_world for a in row],'ActualEvaluatedVertexCount':len(pts),'PreviewOnlyNoOwnedOrNativeSpawn':True})
 assert counts['TankApexA']==1 and any(n>=3 for n in counts.values()) and sum(counts.values())>10
 print('Actual source preview compatible multiple fish',counts,'extras',len(rows),'wet reserve',min(x['ActualMinimumWetClearance']for x in rows),'separation',min(x['ActualConservativeAABBSeparationFromExistingSpecimen']for x in rows),flush=True)
 return {'PreviewOnlyNoPaidMasterOrAuthorityMutation':True,'CountsByTankIllustrativeNotOwnership':counts,'AdditionalActualCompatibleExamples':rows,'MinimumAdditionalActualWetClearance':min(x['ActualMinimumWetClearance']for x in rows),'MinimumAdditionalActualConservativeAABBSeparation':min(x['ActualConservativeAABBSeparationFromExistingSpecimen']for x in rows),'OriginalPaidMasterSHA256':L['ExactMasterBlendSHA256']}
