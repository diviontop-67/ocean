"""Actual imported roof-height cross sections, not conceptual silhouettes."""
from pathlib import Path
import bpy,json
from mathutils import Vector
from mathutils.bvhtree import BVHTree
R=Path(__file__).resolve().parents[1]
def profile(path):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update();vs=[];fs=[]
 for o in bpy.context.scene.objects:
  if o.type=='MESH':
   n=len(vs);vs.extend(o.matrix_world@v.co for v in o.data.vertices)
   fs.extend(tuple(n+i for i in p.vertices)for p in o.data.polygons)
 b=BVHTree.FromPolygons(vs,fs,all_triangles=False)
 xs=[i*.5 for i in range(-15,16)];rows={}
 for y in (-3,0,4,5.2):
  heights=[]
  for x in xs:
   hit=b.ray_cast(Vector((x,y,10)),Vector((0,0,-1)),5.0)
   assert hit[0] is not None
   heights.append(round(hit[0].z,4))
  rows[str(y)]={'Heights':heights,'Range':round(max(heights)-min(heights),4),'MiddleHeight':heights[15],'EdgeMean':round((heights[0]+heights[-1])/2,4)}
 return {'XSamples':xs,'Rows':rows}
out={}
for key in ('IslandResearchKiosk','IslandServiceKiosk'):
 out[key]={}
 for stage,folder in [('Original','baseline'),('Revised','assets')]:
  out[key][stage]=profile(R/folder/(key+'.glb'))
r=out['IslandResearchKiosk']['Revised']['Rows']['5.2'];s=out['IslandServiceKiosk']['Revised']['Rows']['5.2']
assert r['MiddleHeight']-r['EdgeMean']>1.4 and s['Range']<.20
# Front profile was essentially uniform over X before (roof ridge
# parallel facade). Actual revised Research front ridge rises at center
# and actual Services verandah stays broad, low, horizontal.
(R/'reports/actual_roof_profile_proof.json').write_text(json.dumps(out,indent=2)+'\n')
print('ACTUAL FRONT CROSS SECTION',r,s)
