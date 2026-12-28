"""Independent fresh GLB reimport, binary counts/material verification,
actual geometry convex footprint, real lattice topology / hollow tube proof.
Source only; no runtime/admission/native activity."""
import bpy,numpy as np,math,struct,json,hashlib,sys,os
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def decompose(o):
 # Exact float-render geometry, account for glTF per-normal seam vertices.
 o.data.calc_loop_triangles();vs=[];ids={};mp={}
 for v in o.data.vertices:
  p=tuple(o.matrix_world@v.co);k=tuple(round(c,5)for c in p)
  if k not in ids:ids[k]=len(vs);vs.append(p)
  mp[v.index]=ids[k]
 tris=[tuple(mp[j]for j in f.vertices)for f in o.data.loop_triangles];parent=list(range(len(vs)))
 def find(i):
  while i!=parent[i]:parent[i]=parent[parent[i]];i=parent[i]
  return i
 for a,b,c in tris:parent[find(b)]=find(a);parent[find(c)]=find(a)
 gs={}
 for t in tris:gs.setdefault(find(t[0]),[]).append(t)
 out=[]
 for ts in gs.values():
  keys=sorted({v for t in ts for v in t});mp={k:i for i,k in enumerate(keys)};points=[vs[k]for k in keys];faces=[tuple(mp[k]for k in t)for t in ts];out.append((points,faces))
 return out

def hull(points):
 pts=sorted(set((round(float(p[0]),6),round(float(-p[1]),6))for p in points));assert len(pts)>3
 def cross(o,a,b):return (a[0]-o[0])*(b[1]-o[1])-(a[1]-o[1])*(b[0]-o[0])
 lower=[];upper=[]
 for p in pts:
  while len(lower)>=2 and cross(lower[-2],lower[-1],p)<=0:lower.pop()
  lower.append(p)
 for p in reversed(pts):
  while len(upper)>=2 and cross(upper[-2],upper[-1],p)<=0:upper.pop()
  upper.append(p)
 return lower[:-1]+upper[:-1]

def verify_lattice(meshes,artist):
 # Shell material groups only; real topology after clean import. A
 # double-wall open-ended annular cylinder is genus 1, every real new
 # aperture adds a handle to that shell. All edges must have incidence 2.
 comps=[]
 for o in meshes:
  if o.name.endswith('_chalk')or o.name.endswith('_pearl'):
   for v,t in decompose(o):
    edges={}
    for a,b,c in t:
     assert len({a,b,c})==3
     for p,q in [(a,b),(b,c),(c,a)]:k=tuple(sorted((p,q)));edges[k]=edges.get(k,0)+1
    bad=sum(n!=2 for n in edges.values());chi=len(v)-len(edges)+len(t);genus=(2-chi)/2
    comps.append({'Mesh':o.name,'VerticesWelded':len(v),'Edges':len(edges),'Triangles':len(t),'NonManifoldEdges':bad,'EulerCharacteristic':chi,'ClosedShellGenus':genus,'ActualThroughApertures':int(genus-1) if genus>=1 and genus==int(genus) else None})
 assert len(comps)==artist['Vases'],comps
 assert all(c['NonManifoldEdges']==0 and c['ActualThroughApertures'] is not None for c in comps),comps
 actual=sum(c['ActualThroughApertures']for c in comps);assert actual==artist['RealOpenApertures'],(actual,artist)
 return {'ActualVaseShells':len(comps),'ThroughApertures':actual,'PerVaseClosedTopologicalProof':comps,'AlphaTextureNotUsed':True}

def verify_tubes(meshes,artist):
 # Reimport actual geometry and ray through each top ring center into
 # the real recessed inner wall/cap. No texture holes or fake geometry.
 comps=[]
 for o in meshes:
  if o.name.endswith('_IvoryTubes')or o.name.endswith('_SandTubes'):
   for v,t in decompose(o):
    zmax=max(p[2]for p in v);ring=[p for p in v if p[2]>=zmax-.057];assert len(ring)>=10
    c=(sum(p[0]for p in ring)/len(ring),sum(p[1]for p in ring)/len(ring),zmax)
    b=BVHTree.FromPolygons([Vector(x)for x in v],t,all_triangles=True);hit,normal,idx,dist=b.ray_cast(Vector((c[0],c[1],zmax+.30)),Vector((0,0,-1)),3.0)
    assert hit is not None,(o.name,c)
    depth=zmax-hit.z;assert depth>.18,(o.name,c,depth)
    comps.append({'Mesh':o.name,'CenterAboveMouthBlender':list(c),'ActualRecessDepth':depth,'WeldedVertices':len(v),'Triangles':len(t)})
 assert len(comps)==artist['Tubeworms'],(len(comps),artist)
 # Count actual gill core and feather islands (actual material separated
 # meshes, no inferred picture/model). Check actual physical attachment
 # of each frond to a real rise/fan component via triangle overlap.
 core=[];feathers=[]
 for o in meshes:
  if o.name.endswith('_CoreGills') or o.name.endswith('_RedFeathers')or o.name.endswith('_WineFeathers'):
   group=core if o.name.endswith('_CoreGills')else feathers
   for v,t in decompose(o):
    q=[Vector(p)for p in v];lo=[min(p[i]for p in q)for i in range(3)];hi=[max(p[i]for p in q)for i in range(3)];group.append((lo,hi,BVHTree.FromPolygons(q,t,all_triangles=True,epsilon=1e-5)))
 assert len(core)==artist['ExposedPlumes'] and len(feathers)==artist['IndividualPlumules'],(len(core),len(feathers),artist)
 attached=0
 for lo,hi,b in feathers:
  if any(all(lo[i]<=C[1][i]+1e-5 and C[0][i]<=hi[i]+1e-5 for i in range(3))and bool(b.overlap(C[2]))for C in core):attached+=1
 assert attached==len(feathers),(attached,len(feathers))
 return {'ActualHollowTubeMouths':len(comps),'EachMouthRecessDepth':comps,'MinimumActualRecessDepth':min(c['ActualRecessDepth']for c in comps),'ActualCoreCrownIslands':len(core),'ActualAttachedFeatherIslands':attached,'ActualFeatherIslands':len(feathers)}

def import_and_verify(p):
 b=p.read_bytes();assert b[:4]==b'glTF'and struct.unpack_from('<I',b,8)[0]==len(b);n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);assert all('uri'not in x for x in g.get('buffers',[]))and all('uri'not in x for x in g.get('images',[]))
 glb=[]
 for node in g['nodes']:
  if 'mesh'not in node:continue
  prim=g['meshes'][node['mesh']]['primitives'];assert len(prim)==1 and prim[0].get('mode',4)==4
  count=sum(g['accessors'][x['indices']]['count']//3 for x in prim);assert 0<count<20000;glb.append({'Name':node['name'],'Triangles':count})
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));objects=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert len(objects)==len(glb)
 pts=[];le=[]
 for o in objects:
  v=np.array([tuple(o.matrix_world@x.co)for x in o.data.vertices],dtype=np.float64);assert len(v)>2 and np.isfinite(v).all();pts.extend(v);o.data.calc_loop_triangles();n=len(o.data.loop_triangles);assert 0<n<20000
  tris=np.array([tuple(t.vertices)for t in o.data.loop_triangles],dtype=np.int32);areas=np.linalg.norm(np.cross(v[tris[:,1]]-v[tris[:,0]],v[tris[:,2]]-v[tris[:,0]]),axis=1)
  bad=int(np.sum(areas<1e-10));assert bad==0,(p,o.name,bad,float(areas.min()))
  assert len(o.data.materials)==1 and o.data.materials[0];m=o.data.materials[0];q=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED');assert not q.inputs['Base Color'].is_linked
  le.append({'Name':o.name,'Triangles':n,'VertexCount':len(v),'Material':m.name,'PBRBase':list(q.inputs['Base Color'].default_value),'Roughness':q.inputs['Roughness'].default_value,'Emission':list(q.inputs['Emission Color'].default_value),'EmissionStrength':q.inputs['Emission Strength'].default_value})
 v=np.array(pts);lo=v.min(axis=0);hi=v.max(axis=0);R=float(np.hypot(v[:,0],v[:,1]).max());a=json.loads(p.with_name(p.stem+'_ArtistStats.json').read_text());assert sha(p)==a['SHA256'];assert sum(x['Triangles']for x in glb)==sum(x['Triangles']for x in le)==a['TotalTriangles'];assert max(abs(lo-np.array(a['BoundsBlender'][0])).max(),abs(hi-np.array(a['BoundsBlender'][1])).max())<.001;assert R<=a['MaxAllowedRadius'] and hi[2]<=a['MaxAllowedHeight'] and -.18<=lo[2]<=.02
 feature=verify_lattice(objects,a['ArtistDesign']) if 'GlassSponge' in p.stem else verify_tubes(objects,a['ArtistDesign'])
 return {'Key':p.stem,'SHA256':sha(p),'Bytes':len(b),'BoundsBlender':[list(lo),list(hi)],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'HorizontalVertexRadius':R,'FootprintConvexHullRobloxXZ':hull(v),'Triangles':sum(x['Triangles']for x in le),'MaxLeafTriangles':max(x['Triangles']for x in le),'MeshCount':len(le),'ZeroDegenerateTriangles':True,'ActualBinaryLeaves':glb,'ActualReimportLeaves':le,'FeatureProof':feature,'SourceOnly':True,'NativeVerified':False},objects

if __name__=='__main__':
 rows=[]
 for p in sorted((ROOT/'models').glob('*/*.glb')):
  r,_=import_and_verify(p);rows.append(r);print('ACTUAL VERIFIED',r['Key'],r['Triangles'],r['MaxLeafTriangles'],r['HorizontalVertexRadius'],list(r['FeatureProof']),flush=True)
 assert len(rows)==4
 (ROOT/'ACTUAL_HABITAT_BACKDROP_REIMPORT.json').write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'Rows':rows},indent=2)+'\n')
