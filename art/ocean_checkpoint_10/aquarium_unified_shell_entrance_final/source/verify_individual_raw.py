"""Fresh actual Blender GLB reimports, one separately purchasable mesh per
piece and exact local origin; strict per-mesh cap and material proof."""
import bpy,sys,json,struct,hashlib,math
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
T=sys.argv[sys.argv.index('--')+1];ledger=json.loads((ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json')).read_text());assert ledger['RawPiecesExported']
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
proof={};checks=0;alltri=0;maxtri=0;rawprim=0
for i,(pid,r)in enumerate(sorted(ledger['Rows'].items())):
 p=ROOT/r['RelativeRawPath'];assert sha(p)==r['RawSHA256'];raw=p.read_bytes();assert raw[:4]==b'glTF' and struct.unpack_from('<I',raw,8)[0]==len(raw)
 n,k=struct.unpack_from('<II',raw,12);j=json.loads(raw[20:20+n]);assert len(j['meshes'])==1,(pid,'raw paid physical piece expected one mesh')
 pr=j['meshes'][0]['primitives'];t=sum(j['accessors'][a['indices']]['count']//3 if 'indices'in a else j['accessors'][a['attributes']['POSITION']]['count']//3 for a in pr);assert t==r['SourceTriangles'] and t<20000
 rawprim+=len(pr);checks+=3
 bpy.ops.import_scene.gltf(filepath=str(p));obs=list(sc.objects);ms=[o for o in obs if o.type=='MESH'];assert len(ms)==1,(pid,len(ms));o=ms[0]
 o.data.calc_loop_triangles();assert len(o.data.loop_triangles)==t,(pid,t,len(o.data.loop_triangles))
 v=[o.matrix_world@a.co for a in o.data.vertices];pp=[(a.x,a.z,-a.y)for a in v];lo=[min(a[i]for a in pp)for i in range(3)];hi=[max(a[i]for a in pp)for i in range(3)]
 bounds=[[lo[i]+r['PlotOriginXYZ'][i]for i in range(3)],[hi[i]+r['PlotOriginXYZ'][i]for i in range(3)]]
 error=max(abs(a-b)for aa,bb in zip(bounds,r['ActualPlotBoundsXYZ'])for a,b in zip(aa,bb));assert error<.00004,(pid,error,bounds,r['ActualPlotBoundsXYZ'])
 actual={o.data.materials[a.material_index].name.split('.')[0]for a in o.data.polygons};expect=set(r['ActualMaterials']);assert actual==expect,(pid,actual,expect)
 names={a.get('name',''):a for a in j.get('materials',[])}
 for a in expect:
  assert a in names
  if a in ('MuseumPanoramaGlass','MuseumSkylightBlueGlass','MuseumPortalGlass'):
   assert names[a].get('alphaMode')=='BLEND' and names[a]['pbrMetallicRoughness']['baseColorFactor'][3]<.5,(pid,a,names[a])
 checks+=4+len(expect);alltri+=t;maxtri=max(maxtri,t)
 proof[pid]={'ActualRawSHA256':sha(p),'FreshImportedTriangles':t,'ActualImportedPlotBoundsXYZ':bounds,'MaxBoundsDifference':error,'ActualMaterials':sorted(actual),'ActualGLTFPrimitives':len(pr),'ActualFreshImportedMeshes':1}
 for a in obs:bpy.data.objects.remove(a,do_unlink=True)
 for a in list(bpy.data.meshes):
  if a.users==0:bpy.data.meshes.remove(a)
 for a in list(bpy.data.materials):
  if a.users==0:bpy.data.materials.remove(a)
 if (i+1)%50==0:print('Fresh architecture reimports',T,i+1,flush=True)
assert set(proof)==set(OWN)
p={'Tier':T,'FreshActualGLBImports':len(proof),'ActualChecks':checks,'ActualTriangles':alltri,'ActualMaximumMeshTriangles':maxtri,'ActualGLTFPrimitiveCount':rawprim,'ActualRows':proof,'NativePublished':False,'NativeVerified':False}
(ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_RAW_REIMPORT_PROOF.json')).write_text(json.dumps(p,indent=2)+'\n')
print('ACTUAL SHELL INDIVIDUAL RAW PROOF',T,len(proof),checks,alltri,maxtri,rawprim,flush=True)
