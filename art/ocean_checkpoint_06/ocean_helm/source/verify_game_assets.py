"""Exact binary and fresh Blender importer proof, no native claim."""
import bpy,json,struct,hashlib,math
from pathlib import Path
P=Path(__file__).resolve().parents[1];R=P/'reports';M=P/'models';d=json.load(open(R/'MajesticEnvironmentManifest.json'));out=[];checks=0
for q in sorted(d['Assets'],key=lambda a:a['Key']):
 p=P/q['Path'];raw=p.read_bytes();assert hashlib.sha256(raw).hexdigest()==q['SHA256'];checks+=1
 magic,version,total=struct.unpack_from('<4sII',raw,0);assert magic==b'glTF' and version==2 and total==len(raw);checks+=1
 sz,tag=struct.unpack_from('<I4s',raw,12);assert tag==b'JSON';j=json.loads(raw[20:20+sz]);assert len(j['meshes'])==1;checks+=1
 tris=0
 for prim in j['meshes'][0]['primitives']:
  assert prim.get('mode',4)==4 and 'indices'in prim and 'POSITION' in prim['attributes'] and 'TEXCOORD_0' in prim['attributes'] and 'NORMAL'in prim['attributes'];n=j['accessors'][prim['indices']]['count'];assert n%3==0;tris+=n//3;checks+=2
 assert tris==q['FacesTriangles'] and tris<20000;checks+=1
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert len(obs)==1 and len(obs[0].data.uv_layers)>0;checks+=2
 o=obs[0];o.data.calc_loop_triangles();assert len(o.data.loop_triangles)==tris;checks+=1
 vv=[o.matrix_world@v.co for v in o.data.vertices];lo=[min(v[i] for v in vv) for i in range(3)];hi=[max(v[i] for v in vv) for i in range(3)];rr=max(math.hypot(v.x,v.y)for v in vv);assert max(abs(a-b)for a,b in zip(lo+hi,q['BoundsBlender'][0]+q['BoundsBlender'][1]))<.002 and abs(rr-q['HorizontalRadius'])<.002;checks+=2
 out.append({'Key':q['Key'],'SHA256':q['SHA256'],'Triangles':tris,'MaxIndividualMeshTriangles':tris,'PrimitiveCount':len(j['meshes'][0]['primitives']),'ActualReimportBoundsBlender':[lo,hi],'ActualHorizontalRadius':rr,'ActualMaterials':len(o.data.materials),'UVLayerCount':len(o.data.uv_layers),'ActualMeshCount':1,'Status':'PASS'})
 assert all(math.isfinite(x)for v in vv for x in v);checks+=1
 print('FRESH EXACT',q['Key'],tris,'bounds',lo,hi,'radius',rr,flush=True)
assert len(out)==8;checks+=1
for key in {x['Key'].removesuffix('_LOD1')for x in out}:
 n=next(x for x in out if x['Key']==key);f=next(x for x in out if x['Key']==key+'_LOD1');assert f['Triangles']<n['Triangles'] and abs(f['ActualReimportBoundsBlender'][1][2]-n['ActualReimportBoundsBlender'][1][2])<1.2;checks+=2
(R/'MajesticGameAssetsFreshVerification.json').write_text(json.dumps({'Checks':checks,'Assets':out,'Authority':'Actual binary/reimport only, no native physics/placement approval.'},indent=2));print('PASS',checks,len(out),flush=True)
