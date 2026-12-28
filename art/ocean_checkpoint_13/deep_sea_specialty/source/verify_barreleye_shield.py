"""Actual transparent head shield on the actual skinned skull. No assumption
that transparent GLTF auto-imports correctly into Roblox; native pending."""
import bpy,sys,hashlib,json,collections,math
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
R=Path(__file__).resolve().parents[1];D=R/'models/Fish_Barreleye_A';rows=[]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
for l in (0,1,2):
 stem='Fish_Barreleye_A'+(''if not l else'_LOD'+str(l));p=D/(stem+'.glb');bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
 arm.animation_data.action=None
 for t in arm.animation_data.nla_tracks:t.mute=True
 for q in arm.pose.bones:q.matrix_basis.identity()
 bpy.context.view_layer.update()
 body=next(o for o in bpy.context.scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)and not any(m and 'Transparent_Organic_Dome'in m.name for m in o.data.materials));sh=next(o for o in bpy.context.scene.objects if o.type=='MESH'and any(m and 'Transparent_Organic_Dome'in m.name for m in o.data.materials))
 def data(o):
  o.data.calc_loop_triangles();v=[o.matrix_world@q.co for q in o.data.vertices];f=[tuple(t.vertices)for t in o.data.loop_triangles];return v,f
 v,f=data(body);w,g=data(sh);sk=BVHTree.FromPolygons(v,f,all_triangles=True);shield=BVHTree.FromPolygons(w,g,all_triangles=True)
 # Weld raw position seam duplicates, then every actual open boundary edge
 # must meet actual skull within quantified source tessellation tolerance.
 def key(q):return tuple(round(float(x),5)for x in q)
 e=collections.Counter()
 for tri in g:
  for a,b in zip(tri,tri[1:]+tri[:1]):
   e[tuple(sorted((key(w[a]),key(w[b]))))]+=1
 rim={p for k,c in e.items()if c==1 for p in k};assert len(rim)>15
 ds=[sk.find_nearest(Vector(q))[3]for q in rim];assert max(ds)<.15,(p,l,'seating',max(ds))
 stats=json.loads((D/(stem+'_stats.json')).read_text());marks=stats['integratedEyeApertures'];lens=[]
 for m in marks:
  c=Vector(m['surfacePoint']);q,n,k,dist=shield.ray_cast(c,Vector((0,0,1)),3.)
  assert q is not None and dist>.015,(p,l,'actual clear dome must enclose eye lens',m,dist)
  lens.append({'ActualUpwardEyeToTransparentShieldDistance':dist,'ActualEyeCenter':list(c)})
 row={'ExactRawSHA256':sha(p),'ActualShieldBoundaryPositions':len(rim),'MaximumActualSkullRimNearestGapStuds':max(ds),'ActualShieldTriangleCount':len(g),'ObservedActualTwoLensShieldDistances':lens,'SourceOnly':True,'NativeTransparencyPending':True}
 rows.append(row);print('ACTUAL BARRELEYE SHIELD',stem,len(rim),round(max(ds),6),[round(x['ActualUpwardEyeToTransparentShieldDistance'],4)for x in lens],flush=True)
(R/'reports/ACTUAL_BARRELEYE_SHIELD_SEATING.json').write_text(json.dumps({'Rows':rows,'NativeVerified':False},indent=2)+'\n')
