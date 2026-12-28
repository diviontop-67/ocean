"""Actual reimport support test: each decorative vase/tube reaches mineral
substrate via real triangle contact or physically embedded base. Diagnostic,
no invented solid proxies. Also no source map placement is implied."""
from pathlib import Path
import sys,bpy,json,hashlib
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P))
from verify_habitat_backdrops import decompose
ROOT=P.parent
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def part(o):
 for pts,faces in decompose(o):
  vv=[Vector(q)for q in pts];b=BVHTree.FromPolygons(vv,faces,all_triangles=True,epsilon=.00001);lo=[min(v[i]for v in vv)for i in range(3)];hi=[max(v[i]for v in vv)for i in range(3)];yield {'Name':o.name,'Data':vv,'Tree':b,'Low':lo,'High':hi}
def touch(a,b):
 if not all(a['Low'][k]<=b['High'][k]+1e-5 and b['Low'][k]<=a['High'][k]+1e-5 for k in range(3)):return False
 return bool(a['Tree'].overlap(b['Tree']))
def rootpoint(p):
 vv=[v for v in p['Data']if v.z<=p['Low'][2]+.056];return (sum(v.x for v in vv)/len(vv),sum(v.y for v in vv)/len(vv),sum(v.z for v in vv)/len(vv))
def under(rocks,x,y,z):
 ztop=z+3;result=-999
 for r in rocks:
  if r['Low'][0]<=x<=r['High'][0] and r['Low'][1]<=y<=r['High'][1]:
   hit,*_=r['Tree'].ray_cast(Vector((x,y,ztop)),Vector((0,0,-1)),4)
   if hit:result=max(result,hit.z)
 return result
rows=[]
for p in sorted((ROOT/'models').glob('*/*.glb')):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));objects=[o for o in bpy.context.scene.objects if o.type=='MESH'];rocks=[j for o in objects if o.name.endswith('_slate')or o.name.endswith('_blueStone') or o.name.endswith('_Mineral')for j in part(o)];assert rocks
 sponge='GlassSponge'in p.stem
 stems=[j for o in objects if (o.name.endswith('_chalk')or o.name.endswith('_pearl'))if sponge for j in part(o)] if sponge else [j for o in objects if o.name.endswith('_IvoryTubes') or o.name.endswith('_SandTubes')for j in part(o)]
 roots=[j for o in objects if o.name.endswith('_Roots')for j in part(o)] if sponge else []
 details=[]
 for s in stems:
  c=rootpoint(s);r0=under(rocks,*c);direct=any(touch(s,r)for r in rocks)or r0>=c[2]-.02
  bridge=any(touch(s,q)and(any(touch(q,r)for r in rocks)or under(rocks,*rootpoint(q))>=rootpoint(q)[2]-.02)for q in roots)
  details.append({'RootXYZ':list(c),'SubstrateTopAtRoot':r0 if r0>-998 else None,'DirectTriangleOrEmbeddedContact':direct,'ActualRootSpiculeBridge':bridge,'Supported':bool(direct or bridge)})
 n=sum(q['Supported']for q in details);row={'Key':p.stem,'SHA256':sha(p),'ActualStructures':len(stems),'ActuallySupported':n,'Details':details};rows.append(row);print('SUBSTRATE SUPPORT',p.stem,n,'/',len(stems),'failures',[q for q in details if not q['Supported']],flush=True)
(ROOT/'ACTUAL_HABITAT_SUBSTRATE_CONTACT.json').write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'Rows':rows},indent=2)+'\n')
assert all(r['ActualStructures']==r['ActuallySupported']for r in rows), 'Visible roots require correction'
