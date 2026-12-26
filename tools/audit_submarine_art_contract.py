#!/usr/bin/env python3
"""Read-only exact authored art integration contract. No Blender or network
required. Checks real GLBs/JSON, native CFrame hierarchy and sampled
animation; cosmetic data only, not gameplay or a Studio import claim."""
import argparse,json,math,struct
from pathlib import Path
ap=argparse.ArgumentParser();ap.add_argument('--root',type=Path,default=Path(__file__).resolve().parents[1]);args=ap.parse_args()
assets=args.root/'assets/models/submarine'
def glb(path):
 raw=path.read_bytes();magic,version,length=struct.unpack_from('<III',raw,0)
 assert magic==0x46546c67 and version==2 and length==len(raw),path
 off=12;chunks={}
 while off<len(raw):
  n,t=struct.unpack_from('<II',raw,off);off+=8;chunks[t]=raw[off:off+n];off+=n
 return json.loads(chunks[0x4E4F534A]),chunks.get(0x004E4942,b'')
def read_accessor(g,b,i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']]
 assert a['componentType']==5126 and v.get('buffer',0)==0 and 'sparse' not in a
 k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
 at=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',4*k)
 return [struct.unpack_from('<'+'f'*k,b,at+j*stride)for j in range(a['count'])]
def norm(v):return math.sqrt(sum(x*x for x in v))
def mat(c):
 assert len(c)==12 and all(math.isfinite(x)for x in c)
 return [c[3:6]+[c[0]],c[6:9]+[c[1]],c[9:12]+[c[2]],[0,0,0,1]]
def mul(a,b):return [[sum(a[i][k]*b[k][j]for k in range(4))for j in range(4)]for i in range(4)]
def cp(m):return [m[i][3]for i in range(3)]+[m[i][j]for i in range(3)for j in range(3)]
def pos(m):return [m[i][3]for i in range(3)]
def matrix_error(a,b):return max(abs(a[i][j]-b[i][j])for i in range(4)for j in range(4))
def is_rigid(m):
 err=max(abs(sum(m[k][i]*m[k][j]for k in range(3))-(i==j))for i in range(3)for j in range(3))
 det=m[0][0]*(m[1][1]*m[2][2]-m[1][2]*m[2][1])-m[0][1]*(m[1][0]*m[2][2]-m[1][2]*m[2][0])+m[0][2]*(m[1][0]*m[2][1]-m[1][1]*m[2][0])
 assert err<2e-5 and abs(det-1)<2e-5,(err,det)
def ordered(nodes):
 ordered=[];visiting=set();visited=set()
 def go(n):
  if n in visited:return
  assert n not in visiting,('cyclic',n);visiting.add(n)
  p=nodes[n]['parent']
  if p is not None:assert p in nodes;go(p)
  visiting.remove(n);visited.add(n);ordered.append(n)
 for n in nodes:go(n)
 return ordered
def compose(nodes,order,local):
 out={}
 for n in order:
  m=mat(local[n]);is_rigid(m);p=nodes[n]['parent'];out[n]=mul(out[p],m)if p else m
 return out
def verify_glb(path,nodes,animated):
 g,b=glb(path)
 names={n['name']for n in g['nodes']};assert set(nodes)==names,(path,len(names),len(nodes),names-set(nodes),set(nodes)-names)
 assert all('uri' not in x for x in g.get('buffers',[])),path
 assert all('uri' not in x for x in g.get('images',[])),path
 anim=g.get('animations',[]);assert len(anim)==1
 ch=anim[0]['channels'];targets={g['nodes'][x['target']['node']]['name']for x in ch}
 assert targets==set(animated),(path,targets,set(animated))
 for x in ch:
  sa=anim[0]['samplers'][x['sampler']];times=read_accessor(g,b,sa['input']);vals=read_accessor(g,b,sa['output'])
  assert len(times)==len(vals) and len(times)>=2
  assert all(math.isfinite(t[0])for t in times)and all(a[0]<z[0]for a,z in zip(times,times[1:]))
  assert all(math.isfinite(w)for v in vals for w in v)
  if x['target']['path']=='rotation':assert all(abs(norm(v)-1)<1e-4 for v in vals)
 return len(ch),len(names)
frames=['GUPPY_01','MANTA_02','TORTOISE_03','KRAKEN_04']
report={'status':'PASS','frames':{},'modules':{},'simultaneousMounts':[]}
frame_markers={}
for name in frames:
 d=json.loads((assets/(name+'_rig.json')).read_text());nodes=d['rigNodes'];order=ordered(nodes);anim=d['animationSamples30Hz']
 channels,actual=verify_glb(assets/(name+'.glb'),nodes,anim)
 max_e=0
 for pose in d['stateFrames']:
  roots=compose(nodes,order,{n:nodes[n]['poses'][pose]['parentLocalCFrame']for n in nodes})
  for n,v in roots.items():
   err=matrix_error(v,mat(nodes[n]['poses'][pose]['rootCFrame']));max_e=max(max_e,err);assert err<.0001,(name,pose,n,err)
 prev=None;maxStep=0;contacts=[]
 for i in range(112):
  roots=compose(nodes,order,{n:anim[n][i]if n in anim else nodes[n]['poses']['Idle']['parentLocalCFrame']for n in nodes})
  contact=pos(roots['CaptureContact']);contacts.append(contact)
  if prev:maxStep=max(maxStep,norm(a-b for a,b in zip(contact,prev)))
  prev=contact
 assert norm(a-b for a,b in zip(contacts[0],contacts[-1]))<.001
 assert maxStep<1.5,(name,maxStep)
 expected={'GUPPY_01':14,'MANTA_02':12,'TORTOISE_03':13,'KRAKEN_04':12}[name]
 assert abs(norm(contacts[44])-expected)<.015
 frame_markers[name]={key:mat(nodes[key]['poses']['Idle']['rootCFrame'])for key in ('Hardpoint_L','Hardpoint_R')}
 report['frames'][name]={'actualGltfNodes':actual,'animatedChannels':channels,'sampledRigidJointCount':len(anim),'meshLeaves':sum(v['kind']=='MESH'for v in nodes.values()),'maxParentCompositionError':max_e,'maxContactStepStudsAt30Hz':maxStep,'endpointsLoopError':norm(a-b for a,b in zip(contacts[0],contacts[-1])),'deployedContactRuntime':contacts[44]}
menu,_=glb(assets/'MenuGuppyModel.glb');assert not menu.get('animations') and any(n.get('name')=='SubRoot'for n in menu['nodes'])
mods={}
for name in ('BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'):
 p=assets/'modules';d=json.loads((p/(name+'_manifest.json')).read_text());nodes=d['rigNodes'];anim=d['animationSamples30Hz'];order=ordered(nodes)
 channels,actual=verify_glb(p/(name+'.glb'),nodes,anim)
 roots=compose(nodes,order,{n:nodes[n]['parentLocalCFrame']for n in nodes})
 assert max(matrix_error(v,mat(nodes[n]['rootCFrame']))for n,v in roots.items())<.0001
 assert norm(a-b for a,b in zip(pos(roots['EffectOrigin']),d['effectOriginRuntime']))<.0001
 assert abs(d['sourceBounds'][0][2])<.0001
 for n,seq in anim.items():
  assert len(seq)==36
  for c in seq:is_rigid(mat(c))
  assert matrix_error(mat(seq[0]),mat(seq[-1]))<.0001
 mods[name]=d;report['modules'][name]={'actualGltfNodes':actual,'clipChannels':channels,'effectOriginRuntime':d['effectOriginRuntime'],'bottomMountSourceZ':d['sourceBounds'][0][2]}
# Broad-phase only: verify two simultaneously mounted fictional art
# skins' bounding boxes do not overlap each other for valid GDD capacity
# combinations. Hull surface intersection is a separate real mesh/Studio
# check, not inferred from this diagnostic.
cost={'BubbleRepeater':2,'SonicDisruptor':3,'TetherHarpoon':4,'ArcLance':5}
cap={'GUPPY_01':4,'MANTA_02':6,'TORTOISE_03':8,'KRAKEN_04':10}
def bb(d,m):
 l,h=d['sourceBounds'];pts=[]
 for x in (l[0],h[0]):
  for y in (l[1],h[1]):
   for z in (l[2],h[2]):
    p=(-y,z,-x,1);pts.append([sum(m[i][j]*p[j]for j in range(4))for i in range(3)])
 return [min(p[i]for p in pts)for i in range(3)],[max(p[i]for p in pts)for i in range(3)]
for f,marks in frame_markers.items():
 for a,d1 in mods.items():
  for b,d2 in mods.items():
   if cost[a]+cost[b]>cap[f]:continue
   lo1,hi1=bb(d1,marks['Hardpoint_L']);lo2,hi2=bb(d2,marks['Hardpoint_R'])
   gap=max(lo1[i]-hi2[i] for i in range(3));gap=max(gap,max(lo2[i]-hi1[i]for i in range(3)))
   assert gap>0,(f,a,b,gap)
   report['simultaneousMounts'].append({'frame':f,'left':a,'right':b,'separatingAABBGapStuds':gap})
report['minimumPairMountGap']=min(x['separatingAABBGapStuds']for x in report['simultaneousMounts'])
print(json.dumps(report,indent=2))
