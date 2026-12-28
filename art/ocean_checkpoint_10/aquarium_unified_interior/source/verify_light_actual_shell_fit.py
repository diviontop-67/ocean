"""Independent actual authored shell triangle/paid light geometry fit.
No native/game authority. Re-run against exact frozen shell bytes on demand."""
import bpy,json,hashlib,sys,math
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];A=P.parent
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
S=Path(args[0])if args else A/'aquarium_unified_shell/delivery/UnifiedModernAquariumShell.blend'
F=P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json'
data=json.loads(F.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();H=sha(S)
bpy.ops.wm.open_mainfile(filepath=str(S));bpy.context.view_layer.update()
vs=[];fs=[];roofids=[]
for o in bpy.context.scene.objects:
 if o.type!='MESH':continue
 pid=o.get('PieceId','')
 if not any(pid.endswith(x)for x in(':RoofSection',':RoofFrame')):continue
 roofids.append(pid);m=o.data;m.calc_loop_triangles();st=len(vs);vs.extend(o.matrix_world@v.co for v in m.vertices);fs.extend(tuple(st+i for i in t.vertices)for t in m.loop_triangles)
assert len(set(roofids))==64 and fs
tree=BVHTree.FromPolygons(vs,fs,all_triangles=True)
def roof(x,z):
 p,n,i,d=tree.ray_cast(Vector((x,-z,0)),Vector((0,0,1)),70)
 assert p is not None,('missing actual roof triangle',x,z)
 return p.z
geo={};checks=0;res=[]
for r in data['Pieces']:
 if not r['PieceId'].endswith(':LightFixture'):continue
 for lod in(False,True):
    key=r['LOD1AssetKey']if lod else r['NearAssetKey']
    if key not in geo:
       row=data['RawMeshes'][key];p=P/row['RelativeFile'];assert sha(p)==row['SHA256']
       bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update()
       leaves=[]
       for o in bpy.context.scene.objects:
         if o.type!='MESH':continue
         m=o.data;m.calc_loop_triangles();leaves.append((o.name,[o.matrix_world@v.co for v in m.vertices],[tuple(t.vertices)for t in m.loop_triangles]))
       geo[key]=leaves
    x,y,z=r['PlacementPlotLocalXYZ'];worst=100;contact=0;num=0
    assert abs(roof(x,z)-(y+.10))<.004,('actual midpoint vs fixture contact',r['PieceId'],roof(x,z),y+.10)
    for name,v,fs2 in geo[key]:
      for a,b,c in fs2:
        aa,bb,cc=v[a],v[b],v[c]
        for i in range(4):
          for j in range(4-i):
            p=aa+(bb-aa)*i/3+(cc-aa)*j/3;h=roof(x+p.x,z-p.y);gap=h-(y+p.z);num+=1;checks+=1
            if name=='MountContactTaper':
              contact=max(contact,-gap);assert gap>=-.02,(r['PieceId'],name,gap)
            else:
              worst=min(worst,gap);assert gap>=.001,(r['PieceId'],name,gap,'actual roof mesh collision')
    res.append({'PieceId':r['PieceId'],'Tier':'LOD1'if lod else'Near','ActualTriangleSamples':num,'ActualNonContactRoofGap':worst,'IntentionalTinyMountContactMax':contact,'RoofAtCenter':roof(x,z)})
assert len(res)==64 and sha(S)==H
result={'SourceOnly':True,'NativeStudioVerified':False,'ActualShellSourceSHA256':H,'FixtureBindingSHA256':sha(F),'RoofAndOverheadFrameMeshPieces':len(set(roofids)),'ActualRoofFrameTriangles':len(fs),'ActualFixtureTriangleSamples':checks,'Rows':res}
(P/'reports'/'UNIFIED_LIGHT_ACTUAL_SHELL_FIT.json').write_text(json.dumps(result,indent=2)+'\n')
print('ACTUAL SHELL LIGHT FIT',checks,'samples',len(res),'tiers',min(x['ActualNonContactRoofGap']for x in res),max(x['IntentionalTinyMountContactMax']for x in res),H,flush=True)
