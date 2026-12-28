"""Exact actual final shell + paid service/sign geometry compatibility.
Physical source attachment of static arrival identity, visible exterior letters
and blank dynamic name plate; no native selection, physics or game claims."""
import bpy,json,hashlib,sys,math
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];A=P.parent
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
S=Path(args[0])if args else A/'aquarium_unified_shell_entrance_final/delivery/UnifiedModernAquariumShell.blend'
F=P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=json.loads(F.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();H=sha(S)
bpy.ops.wm.open_mainfile(filepath=str(S));bpy.context.view_layer.update()
def shell_bvh(only=None):
 v=[];f=[];ids=[]
 for o in bpy.context.scene.objects:
    if o.type!='MESH' or 'PieceId'not in o:continue
    pid=o['PieceId']
    if only is not None and pid!=only:continue
    ids.append(pid);m=o.data;m.calc_loop_triangles();st=len(v);v.extend(o.matrix_world@q.co for q in m.vertices);f.extend(tuple(st+i for i in t.vertices)for t in m.loop_triangles)
 assert f
 return BVHTree.FromPolygons(v,f,all_triangles=True),len(ids),len(f)
shell,ns,nt=shell_bvh();portal,np,npt=shell_bvh('Portal:Entry:Frame')
geo={};rows=[];checks=0
for row in d['Pieces']:
 if row['PieceId'].endswith(':LightFixture'):continue
 for lod in(False,True):
    key=row['LOD1AssetKey']if lod else row['NearAssetKey'];rr=d['RawMeshes'][key]
    if key not in geo:
       f=P/rr['RelativeFile'];assert sha(f)==rr['SHA256'];bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update();leaves=[]
       for o in bpy.context.scene.objects:
         if o.type!='MESH':continue
         m=o.data;m.calc_loop_triangles();leaves.append((o.name,[o.matrix_world@q.co for q in m.vertices],[tuple(t.vertices)for t in m.loop_triangles]))
       geo[key]=leaves
    x,y,z=row['PlacementPlotLocalXYZ'];t=math.radians(row['YawDegrees']);co,si=math.cos(t),math.sin(t)
    def trans(q):return Vector((x+q.x*co-q.y*si,-z+q.x*si+q.y*co,y+q.z))
    v=[];f=[];front=[]
    for name,vs,fs in geo[key]:
       st=len(v);vv=[trans(q)for q in vs];v.extend(vv);f.extend(tuple(st+i for i in t)for t in fs)
       if name in ('ArrivalAquariumStaticIdentity','OwnerBadgeBlankDynamicTextPlate'):
         ymax=max(q.y for q in vv);front.extend(q for q in vv if q.y>ymax-.022)
    tr=BVHTree.FromPolygons(v,f,all_triangles=True);hits=shell.overlap(tr);report={'PieceId':row['PieceId'],'Tier':'LOD1'if lod else'Near','ActualShellIntersectionPairs':len(hits),'ActualTriangles':len(f)}
    if 'OwnerBadge'not in row['PieceId']:
       checks+=1;assert not hits,(row['PieceId'],len(hits),'actual wall/portal furniture intersection')
    else:
       checks+=1;assert min(q.z for q in v)>=8.29999
       if row['PieceId']=='Service:OwnerBadgeFrame':
         phits=portal.overlap(tr);assert phits,('actual paid Portal Entry frame cannot float from fascia',len(phits));report['ActualPaidPortalFrameIntersectionPairs']=len(phits);checks+=1
       # Exterior rays point inward from actual -Z outside. The sign face
       # must be forward of actual shell at every outward letter/plate vertex.
       mingap=100.;num=0
       for q in front:
         hit,n,i,dist=shell.ray_cast(Vector((q.x,52,q.z)),Vector((0,-1,0)),80)
         if hit is None:continue
         gap=q.y-hit.y;mingap=min(mingap,gap);assert gap>=.015,(row['PieceId'],'actual shell hides header',gap,q);num+=1;checks+=1
       assert num>0
       report['ActualExteriorReadabilityRays']=num;report['MinActualFrontSurfaceProjectionGap']=mingap
    rows.append(report)
assert len(rows)==30 and sha(S)==H
out={'SourceOnly':True,'NativeVerified':False,'ActualShellSHA256':H,'FixtureBindingSHA256':sha(F),'ActualShellPieceCount':ns,'ActualShellTriangles':nt,'PaidPortalFrameMeshCount':np,'PaidPortalFrameTriangles':npt,'ActualAssertions':checks,'Rows':rows}
(P/'reports'/'UNIFIED_FINAL_SHELL_SERVICE_ATTACHMENT_PROOF.json').write_text(json.dumps(out,indent=2)+'\n')
print('FINAL SHELL SERVICES',checks,'checks',len(rows),'actual tiers',H,[(r['PieceId'],r.get('ActualPaidPortalFrameIntersectionPairs'),r.get('MinActualFrontSurfaceProjectionGap'))for r in rows if 'OwnerBadge'in r['PieceId']],flush=True)
