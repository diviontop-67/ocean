#!/usr/bin/env python3
"""Generate exact optional near decorative art metadata from verified offline files.
No assets, IDs, native publication or game rules are authored by this tool.
Supply the final private source delivery folder explicitly."""
import argparse,hashlib,json,struct
from pathlib import Path
ap=argparse.ArgumentParser();ap.add_argument('delivery',type=Path);ap.add_argument('--out',type=Path,default=Path(__file__).resolve().parents[1]/'src/submarine/SubmarineStylizedModuleManifest.luau');a=ap.parse_args()
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();src=a.delivery
packet=src/'equipment_stylized_integration_manifest.json';packetsha=sha(packet)
assert packetsha=='88ec49026c24d17e1a200fa1627b12f7f7ce0b63b16eed94ad51a0bb10fc4c95'
p=json.loads(packet.read_text());assert p['nativePublished'] is False and p['actualAssetIds'] is None
out={'Schema':'StylizedModuleNearV1','SourcePacketSHA256':packetsha,'Items':{}}
for id in ('BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'):
 row=p['items'][id];base=src/id;asset=base/(id+'.glb');rig=base/(id+'_manifest.json');proof=base/(id+'_verification.json')
 for q in (asset,rig,proof):assert sha(q)==row['sourceFiles'][q.name]['sha256']
 d=json.loads(rig.read_text());v=json.loads(proof.read_text());assert d['itemId']==id and d['cosmeticOnly'] and d['textureMaps']==0 and v['status']=='PASS' and v['glbSha256']==sha(asset) and v['largestMeshTriangles']<20000
 assert row['freshGameReimport']['status']=='PASS' and row['freshLodReimport']['status']=='PASS'
 assert all(x['pass']for x in p['fitActual_game']['frames'].values()) and all(x['pass']for x in p['fitActual_lod']['frames'].values())
 b=asset.read_bytes();n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);assert not g.get('images')
 raw=d['rigNodes'];samples=d['animationSamples30Hz'];assert all(len(r)==36 for r in samples.values())
 def affected(n):
  seen=set()
  while n is not None:
   assert n not in seen;seen.add(n)
   if n in samples:return True
   n=raw[n]['parent']
  return False
 leaves={n for n,r in raw.items()if r['kind']=='MESH'and affected(n)}
 markers={n:v['rootCFrame']for n,v in raw.items()if v['kind']=='EMPTY'}
 # Keep all actual authored markers plus moving mesh hierarchy. Static mesh rows
 # have their independent source rest geometry witness.
 required=set(leaves)|set(markers)
 for n in list(required):
  while raw[n]['parent']:
   n=raw[n]['parent'];required.add(n)
 gl={n['name']:n for n in g['nodes']};mesh={}
 for n,r in sorted(raw.items()):
  if r['kind']!='MESH':continue
  primitives=g['meshes'][gl[n]['mesh']]['primitives'];assert len(primitives)==1
  mat=g['materials'][primitives[0]['material']];assert mat.get('alphaMode','OPAQUE') in ('OPAQUE','BLEND') and mat.get('doubleSided') is True
  mesh[n]={'IdleRoot':r['rootCFrame'],'Bounds':r['meshBoundsLocalRuntime'],'AlphaMode':mat.get('alphaMode','OPAQUE'),'DoubleSided':True}
 out['Items'][id]={'Id':id,'Variant':'StylizedNear','TemplateName':id+'_Stylized','AssetSHA256':sha(asset),'RigSHA256':sha(rig),'Source':rig.name,'Nodes':{n:{'Parent':raw[n]['parent'],'Local':raw[n]['parentLocalCFrame'],'IdleRoot':raw[n]['rootCFrame'],'Leaf':n in leaves,'Samples':samples.get(n)}for n in sorted(required)},'Meshes':mesh,'Markers':markers,'LeafCount':len(leaves),'MeshCount':len(mesh),'MarkerCount':len(markers),'SampleCount':36,'FPS':30,'EffectOrigin':d['effectOriginRuntime']}
def lua(x):
 if x is None:return 'nil'
 if isinstance(x,bool):return str(x).lower()
 if isinstance(x,(int,float)):return format(x,'.9g')
 if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
 if isinstance(x,list):return '{'+','.join(map(lua,x))+'}'
 if isinstance(x,dict):return '{'+','.join('['+lua(k)+']='+lua(v)for k,v in x.items()if v is not None)+'}'
 raise TypeError(type(x))
a.out.write_text('--!nonstrict\n-- Generated from the exact sealed original stylized near cosmetic art. No native IDs or gameplay.\nreturn '+lua(out)+'\n')
print(a.out,sha(a.out))
