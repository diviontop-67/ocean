import bpy, math,json, hashlib
from pathlib import Path
from mathutils import Vector
BASE=Path(__file__).resolve().parent.parent
def snapshot():
    points=set(); meshrows=[]; total=0; min_area=float('inf')
    for ob in bpy.context.scene.objects:
        if ob.type!='MESH':continue
        m=ob.data;m.calc_loop_triangles(); points.update(tuple(round(float(i),5) for i in (ob.matrix_world@v.co)) for v in m.vertices)
        count=len(m.loop_triangles);total+=count; min_area=min(min_area,min((t.area for t in m.loop_triangles),default=0))
        meshrows.append({'name':ob.name,'tris':count,'vertex_count':len(m.vertices),'materials':sorted({m.materials[t.material_index].name for t in m.loop_triangles})})
    assert all(math.isfinite(c) for v in points for c in v)
    r=max(math.hypot(x,y) for x,y,z in points); minz=min(z for x,y,z in points);maxz=max(z for x,y,z in points)
    assert r<=16 and minz>=-.041 and maxz<=43
    assert all(row['tris']<20000 for row in meshrows) and min_area>1e-8
    return points,{'triangles':total,'max_mesh':max(row['tris'] for row in meshrows),'radius':r,'min_z':minz,'max_z':maxz,'min_triangle_area':min_area,'meshes':meshrows}
out={}
for tier in ['near','lod1']:
    base=BASE/'models'/('EastDeep_RuinedCavern_'+tier)
    bpy.ops.wm.open_mainfile(filepath=str(base.with_suffix('.blend')))
    orig,s=snapshot()
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    for mesh in list(bpy.data.meshes):
        if not mesh.users:bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        if not mat.users:bpy.data.materials.remove(mat)
    bpy.ops.import_scene.gltf(filepath=str(base.with_suffix('.glb')))
    exported,e=snapshot()
    # Exported glTF may split face-normal vertices, but all actual positions must remain exact to 3e-5.
    from mathutils.kdtree import KDTree
    kd=KDTree(len(orig))
    for i,p in enumerate(orig):kd.insert(Vector(p),i)
    kd.balance()
    d=max(kd.find(Vector(p))[2] for p in exported)
    kd2=KDTree(len(exported))
    for i,p in enumerate(exported):kd2.insert(Vector(p),i)
    kd2.balance(); d2=max(kd2.find(Vector(p))[2] for p in orig)
    assert max(d,d2)<3e-5,(d,d2)
    assert s['triangles']==e['triangles']
    a=set(x for row in s['meshes'] for x in row['materials']);b=set(x for row in e['meshes'] for x in row['materials'])
    assert a==b,(a,b)
    out[tier]={'original':s,'reimport':e,'max_position_delta':max(d,d2),'source_unique_positions':len(orig),'reimport_unique_positions':len(exported),'raw_sha256':hashlib.sha256(base.with_suffix('.glb').read_bytes()).hexdigest(),'blend_sha256':hashlib.sha256(base.with_suffix('.blend').read_bytes()).hexdigest()}
assert out['lod1']['reimport']['triangles']<out['near']['reimport']['triangles']*.7
out['actual_LOD_triangle_reduction']=1-out['lod1']['reimport']['triangles']/out['near']['reimport']['triangles']
out['source_only']=True
(BASE/'reports'/'EXACT_ACTUAL_GLBS_ROUNDTRIP.json').write_text(json.dumps(out,indent=2))
print('PASS actual reimport',out['actual_LOD_triangle_reduction'],out['near']['reimport']['triangles'],out['lod1']['reimport']['triangles'],out['near']['max_position_delta'],out['lod1']['max_position_delta'])
