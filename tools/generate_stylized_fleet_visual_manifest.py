#!/usr/bin/env python3
"""Generate optional selected rigid stylized fleet near visual manifests.
No substitutions, fabricated IDs, authority, native import or upload.
Independent GLB BIN per-mesh dimensions/triangle proof and exact artist poses.
"""
import argparse,hashlib,json,math,pathlib,struct
p=argparse.ArgumentParser();p.add_argument('--root',type=pathlib.Path,default=pathlib.Path(__file__).resolve().parents[1]);p.add_argument('--art-root',type=pathlib.Path);p.add_argument('--check',action='store_true');a=p.parse_args()
root=a.root;art=a.art_root or root/'art/ocean_checkpoint_02';out=root/'src/submarine/SubmarineStylizedRigManifest.luau'
sources={
 'MANTA_02':('f054c5ca1fec687f24a8ee807b250711454a8314e005ece8aa0450934d00795a','9f136a3057b1d8121a566cff4b0533cd575ac1f0a1950b87c81886ac8b4cf681',106,31,16852,1504),
 'TORTOISE_03':('1f75f8ba5f9d5e9251d5178c208ba14a56317f1418e5f59f49878039eb940ab5','ba5434260e8e0174367ff28593d1042bc569860b22a1d32328657311431f21fc',143,12,29984,4000),
 'KRAKEN_04':('6983404a9d0f19e0e7cee396d4e531f260e55d0abf4ee353a44e9b4763e68aa9','cb9df75ab4944f18ecd08c5d7dfbbccee0a331d87be7f0c96f79805fd7320e44',127,22,23014,1504),
}
sha=lambda b:hashlib.sha256(b).hexdigest()
def glb(path):
 b=path.read_bytes();magic,v,length=struct.unpack_from('<4sII',b,0);assert magic==b'glTF' and v==2 and length==len(b)
 j,kind=struct.unpack_from('<II',b,12);assert kind==0x4e4f534a
 h=20+j;n,t=struct.unpack_from('<II',b,h);assert t==0x004e4942 and h+8+n==len(b)
 return b,json.loads(b[20:h]),b[h+8:]
def access(g,blob,i,fmt,typ,ctype):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];assert a['type']==typ and a['componentType']==ctype and v['buffer']==0 and not a.get('sparse') and not a.get('normalized')
 r=struct.Struct(fmt);stride=v.get('byteStride',r.size);off=a.get('byteOffset',0)
 assert stride>=r.size and a['count']>0 and off+(a['count']-1)*stride+r.size<=v['byteLength']
 start=v.get('byteOffset',0)+off
 return [r.unpack_from(blob,start+j*stride)for j in range(a['count'])]
def serial(x):
 if x is None:return 'nil'
 if isinstance(x,bool):return str(x).lower()
 if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
 if isinstance(x,(int,float)):
  assert math.isfinite(x);return ('%.7f'%x).rstrip('0').rstrip('.') if x%1 and abs(x)>5e-8 else str(int(round(x)))
 if isinstance(x,list):return '{'+','.join(serial(v)for v in x)+'}'
 if isinstance(x,dict):return '{'+','.join('['+serial(k)+']='+serial(v)for k,v in sorted(x.items())if v is not None)+'}'
 raise TypeError(type(x))
def finite_cf(a):return len(a)==12 and all(math.isfinite(x)for x in a)
result={}
for folder,(expected_sha,rig_sha,mesh_count,moving_count,tri_count,max_leaf) in sorted(sources.items()):
 frame=folder.replace('_','-');modelfile=art/'submarines'/folder/(folder+'.glb');rigfile=art/'proof/submarines'/folder/(folder+'_rig.json')
 b,g,blob=glb(modelfile);rigbytes=rigfile.read_bytes();d=json.loads(rigbytes)
 assert sha(b)==expected_sha and sha(rigbytes)==rig_sha and d['frameId']==frame and d['sourceAsset']==modelfile.name
 assert d['runtimeBasis']=='+X starboard,+Y up,-Z forward' and not g.get('skins') and not d.get('nativeAdapterRequired')
 states={'Idle':1,'AimOpen':45,'Closed':54,'Retrieve':83};assert d['stateFrames']==states
 nodes=d['rigNodes'];anim=set(d['animatedLocalJoints']);gn={n['name']:n for n in g['nodes']};gparent={g['nodes'][child]['name']:n['name']for n in g['nodes']for child in n.get('children',[])}
 assert len(gn)==len(g['nodes'])==len(nodes) and set(gn)==set(nodes)
 def affected(name):
  seen=set()
  while name:
   assert name not in seen;seen.add(name)
   if name in anim:return True
   name=nodes[name]['parent']
  return False
 moving={k for k,n in nodes.items()if n['kind']=='MESH'and affected(k)}
 required=set(moving)|{k for k,n in nodes.items()if n['kind']=='EMPTY'}
 for k in list(required):
  while nodes[k]['parent']:
   k=nodes[k]['parent'];required.add(k)
 assert 'SubRoot'in required and 'CaptureContact'in required and 'CaptureBase'in required and len(moving)==moving_count
 data={'Schema':'VerifiedStylizedRigidV1','FrameId':frame,'AssetSHA256':expected_sha,'RigSHA256':rig_sha,'TemplateName':frame+'_Stylized','Source':rigfile.name,'StateFrames':states,'Nodes':{},'Meshes':{},'LeafCount':len(moving),'TotalTriangles':tri_count,'MaxLeafTriangles':max_leaf}
 for name,n in sorted(nodes.items()):
  assert n['actualGltfNode']==name and gparent.get(name)==n['parent']
  for pose in states:
   q=n['poses'][pose]
   assert finite_cf(q['rootCFrame'])and finite_cf(q['parentLocalCFrame'])
   assert all(abs(v-1)<1e-4 for prop in ['rootScale','parentLocalScale']for v in q[prop]),(frame,name,pose)
  if n['kind']=='MESH':
   prim=g['meshes'][gn[name]['mesh']]['primitives'];assert len(prim)==1 and prim[0].get('mode',4)==4
   p=prim[0];rows=access(g,blob,p['attributes']['POSITION'],'<fff','VEC3',5126)
   lo=[min(v[k]for v in rows)for k in range(3)];hi=[max(v[k]for v in rows)for k in range(3)]
   bounds=n['meshBoundsLocalRuntime'];runtime_lo=[lo[2],lo[1],-hi[0]];runtime_hi=[hi[2],hi[1],-lo[0]]
   assert max(abs(a-b)for a,b in zip(bounds['min']+bounds['max'],runtime_lo+runtime_hi))<1e-5
   ia=g['accessors'][p['indices']];fmt={5121:'<B',5123:'<H',5125:'<I'}[ia['componentType']]
   indices=access(g,blob,p['indices'],fmt,'SCALAR',ia['componentType'])
   assert len(indices)%3==0 and 0<len(indices)//3<20000 and max(x[0]for x in indices)<len(rows)
   data['Meshes'][name]={'IdleRoot':n['poses']['Idle']['rootCFrame'],'Bounds':bounds,'Triangles':len(indices)//3}
  else:assert n['kind']=='EMPTY' and 'mesh'not in gn[name]
  if name in required:
   data['Nodes'][name]={'Parent':n['parent'],'Animated':name in anim,'Leaf':name in moving,'IdleRoot':n['poses']['Idle']['rootCFrame'],
    'Poses':{k:n['poses'][k]['parentLocalCFrame']for k in states},'Bounds':n['meshBoundsLocalRuntime']if name in moving else None}
 assert len(data['Meshes'])==mesh_count and sum(n['Triangles']for n in data['Meshes'].values())==tri_count and max(n['Triangles']for n in data['Meshes'].values())==max_leaf
 # Existing presentation marker contract, no gameplay reinterpretation.
 status={'MANTA-02':['MantaStatusLamp','SnapperReady_L','SnapperReady_R'],'TORTOISE-03':['TortoiseStatusLamp','ScoopPivot_RigidArt_Aqua'],'KRAKEN-04':['Kraken_StatusLamp','Kraken_TetherFictionalGlowPad']}[frame]
 for name in status+['Hardpoint_L_ProtectiveCap','Hardpoint_R_ProtectiveCap']:assert name in data['Meshes']
 for name in ['SubRoot','CaptureContact','CaptureMount','CaptureBase','SonarPivot','HullStatus','Searchlight_L','Searchlight_R','Hardpoint_L','Hardpoint_R']:assert name in data['Nodes']
 if frame=='MANTA-02':assert all(k in data['Nodes']for k in ['CaptureShoulder_L','CaptureShoulder_R'])
 if frame=='TORTOISE-03':assert 'ScoopPivot'in data['Nodes']
 if frame=='KRAKEN-04':assert 'ContainmentPivot'in data['Nodes'] and 'BossContainmentSocket'in data['Nodes']
 result[frame]=data
 print(frame,len(data['Meshes']),len(data['Nodes']),len(moving),tri_count,expected_sha)
payload='--!nonstrict\n-- GENERATED exact verified stylized near rigid fleet; optional visual-only. No native asset IDs.\nreturn '+serial(result)+'\n'
assert len(payload)<180000
if a.check:assert out.read_text()==payload,'Generated optional near manifest drift'
else:out.write_text(payload)
print('Exact selected near manifest',len(payload),'bytes',sha(payload.encode()))
