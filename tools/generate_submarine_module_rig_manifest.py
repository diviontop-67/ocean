#!/usr/bin/env python3
"""Compact native visual data from the exact verified fantasy game module
assets. No inferred mechanics or gameplay authority."""
import argparse,json,pathlib
p=argparse.ArgumentParser();p.add_argument('--root',type=pathlib.Path,default=pathlib.Path(__file__).resolve().parents[1]);a=p.parse_args()
root=a.root;assets=root/'assets/models/submarine/modules';docs={}
for id in ('BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'):
 path=assets/(id+'_manifest.json');d=json.loads(path.read_text())
 v=json.loads((assets/(id+'_verification.json')).read_text())
 assert d['itemId']==id and d['cosmeticOnly'] and v['status']=='PASS'
 n=d['rigNodes'];samples=d['animationSamples30Hz'];animated=set(samples)
 def affected(s):
  visited=set()
  while s is not None:
   assert s not in visited;visited.add(s)
   if s in animated:return True
   s=n[s]['parent']
  return False
 leaves={k for k,v in n.items()if v['kind']=='MESH'and affected(k)}
 required=set(leaves)|{'ModuleRoot','EffectOrigin','Muzzle','VisualPulsePivot','StatusLens'}
 for k in list(required):
  assert k in n
  while n[k]['parent']:
   k=n[k]['parent'];required.add(k)
 docs[id]={'Nodes':{k:{'Parent':n[k]['parent'],'Local':n[k]['parentLocalCFrame'],'IdleRoot':n[k]['rootCFrame'],'Leaf':k in leaves,
  'Samples':samples.get(k)}for k in sorted(required)},
  'Meshes':{k:{'IdleRoot':x['rootCFrame'],'Bounds':x['meshBoundsLocalRuntime']}for k,x in sorted(n.items())if x['kind']=='MESH'},
  'Source':path.name,'LeafCount':len(leaves),'SampleCount':d['sampleEndFrame']-d['sampleStartFrame']+1,'FPS':d['sampleFPS'],
  'EffectOrigin':d['effectOriginRuntime']}
def lua(x):
 if x is None:return 'nil'
 if isinstance(x,bool):return str(x).lower()
 if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
 if isinstance(x,(int,float)):return format(x,'.9g')
 if isinstance(x,list):return '{'+','.join(lua(v)for v in x)+'}'
 if isinstance(x,dict):return '{'+','.join('['+lua(k)+']='+lua(v)for k,v in x.items()if v is not None)+'}'
 raise TypeError(type(x))
out=root/'src/submarine/SubmarineModuleRigManifest.luau'
out.write_text('--!nonstrict\n-- Generated from exact verified numbered fantasy decorative module artist data. Cosmetic only.\nreturn '+lua(docs)+'\n',encoding='utf-8',newline='\n')
for k,d in docs.items():print(k,'moving leaves',d['LeafCount'],'total meshes',len(d['Meshes']),'animated samples',d['SampleCount'])
