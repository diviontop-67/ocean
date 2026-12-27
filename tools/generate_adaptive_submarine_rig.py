#!/usr/bin/env python3
"""Generate exact OPTIONAL verified native adaptive rig data from actual
artist near GLB, matching measured rig JSON and verified half-frame matrix samples.
Never assume a Roblox mesh ID or enable an unverified import.
"""
import argparse,hashlib,json,pathlib,struct,math
p=argparse.ArgumentParser()
p.add_argument('--glb',type=pathlib.Path,required=True)
p.add_argument('--rig',type=pathlib.Path,required=True)
p.add_argument('--samples',type=pathlib.Path,help='optional independently measured reference JSON for older artist source')
p.add_argument('--manifest',type=pathlib.Path,required=True)
p.add_argument('--frames',type=pathlib.Path,required=True)
p.add_argument('--test-fixture',action='store_true')
a=p.parse_args()
sha=lambda x:hashlib.sha256(x.read_bytes()).hexdigest()
b=a.glb.read_bytes();assert b[:4]==b'glTF'
n,kind=struct.unpack_from('<II',b,12);assert kind==0x4e4f534a
glb=json.loads(b[20:20+n]);d=json.loads(a.rig.read_text())
if a.samples:
 s=json.loads(a.samples.read_text())
else:
 # Current source actual Blender 60Hz exported and reimport-verified;
 # check all integer overlaps against its independent 30Hz series.
 assert d['sample60HzFPS']==60 and d['sample60HzFrameInterval']==.5
 assert d['artistFPS']==30 and d['sampleStartFrame']==1
 measured=d['animationSamples60Hz'];scales=d['animationScales60Hz']
 assert set(measured)==set(scales)==set(d['animationSamples30Hz'])==set(d['animationScales30Hz'])
 rows={};srows={};checks=0;mx=0
 for name,arr in measured.items():
  assert len(arr)==223==len(scales[name])
  rows[name]=arr[106:165];srows[name]=scales[name][106:165]
  for i in range(0,59,2):
   j=53+i//2
   for x,y in ((rows[name][i],d['animationSamples30Hz'][name][j]),(srows[name][i],d['animationScales30Hz'][name][j])):
    assert len(x)==len(y)
    err=max(abs(v-w)for v,w in zip(x,y));checks+=len(x);mx=max(mx,err)
    assert err<.0001,(name,j,err)
 s={'RigSHA256':sha(a.rig),'ArtistFrameStart':54,'ArtistFrameEnd':83,'Step':.5,'Frames':[54+i*.5 for i in range(59)],'CFrames':rows,'Scales':srows,'IntegerCheckCount':checks,'MaxIntegerError':mx}
assert d['frameId']=='GUPPY-01' and d['nativeAdapterRequired'] and d['sourceAsset']==a.glb.name
assert s['RigSHA256']==sha(a.rig) and s['Step']==.5 and s['ArtistFrameStart']==54 and s['ArtistFrameEnd']==83 and len(s['Frames'])==59
assert s['IntegerCheckCount']>0 and s['MaxIntegerError']<.0001
nodes=d['rigNodes'];animated=set(d['animatedLocalJoints']);contract=d['adaptiveNetContract'];poses=d['stateFrames']
assert set(poses)=={'Idle','AimOpen','Closed','BayOpen','NetExit','NetSwing','NetOutside','Handoff','NetCaptured','NetContract','NetReturnSwing','NetEntry','NetRetract','Retrieve'}
assert contract['VisualSpecies']=='PEBBLEFIN' and contract['VisualSizeClass']=='Standard'
# All genuine exported mesh names must match the independently measured artist data.
native_mesh_names={n['name']for n in glb['nodes']if 'mesh'in n}
expected_mesh_names={v['actualGltfNode']for v in nodes.values()if v['kind']=='MESH'}
assert native_mesh_names==expected_mesh_names and len(native_mesh_names)==sum(v['kind']=='MESH'for v in nodes.values())
def affected(k):
 seen=set()
 while k:
  assert k not in seen;seen.add(k)
  if k in animated:return True
  k=nodes[k]['parent']
 return False
leaves={k for k,v in nodes.items()if v['kind']=='MESH'and affected(k)}
required=set(leaves)
markers={'CaptureMount','CaptureContact','CaptureBase','CaptureYaw','CaptureShoulder','CaptureElbow','CaptureHead','CaptureClawContact','CaptureNetContact','CaptureNetStow','CaptureNetFold_L','CaptureNetLid_L','CaptureNetPivot_L','CaptureNetBayDoor_L','SonarPivot','HullStatus','TetherVisualAnchor','BossContainmentSocket'}
required.update(k for k,v in nodes.items()if v['kind']=='EMPTY'and(k in markers or k.startswith('Hardpoint_')or k.endswith('_SpecimenCenter')or k.endswith('_BubbleExit')or k.startswith('Searchlight_')or k.startswith('UtilitySocket_')))
assert all(k in nodes for k in markers.intersection({'CaptureContact','CaptureClawContact','CaptureNetContact','CaptureNetStow','CaptureNetPivot_L','CaptureNetBayDoor_L','CaptureNetFold_L','CaptureNetLid_L'}))
for k in list(required):
 while nodes[k]['parent']:
  k=nodes[k]['parent'];required.add(k)
assert set(contract['ScaleLeaves'])<=leaves and len(contract['ScaleLeaves'])>=2
for k in contract['ScaleLeaves']:
 assert k.startswith(('NetBasket_','NetLid_')) and nodes[k]['kind']=='MESH'
 assert nodes[k]['parent'] in ('CaptureNetFold_L','CaptureNetLid_L')
assert 'SubRoot'in required
asset=sha(a.glb);base={'Schema':'InternalAdaptiveNetV1','AssetSHA256':asset,'RigSHA256':sha(a.rig),'FrameId':'GUPPY-01','TestFixture':a.test_fixture,'Nodes':{},'Meshes':{},'LeafCount':len(leaves),'Source':a.rig.name,'StateFrames':poses,'ScaleLeaves':contract['ScaleLeaves'],'BaselineScale':contract['VisualScale'][1:]+contract['VisualScale'][:1]}
def diff(x,y):return max(abs(i-j)for i,j in zip(x,y))
def finite(vals,n):
 assert len(vals)==n and all(math.isfinite(x)for x in vals)
for k,v in nodes.items():
 q=v['poses']['Idle'];root=q['rootCFrame'];scale=q['rootScale'];finite(root,12);finite(scale,3)
 if v['kind']=='MESH':
  assert v['meshBoundsLocalRuntime']
  base['Meshes'][k]={'IdleRoot':root,'Bounds':v['meshBoundsLocalRuntime'],'IdleScale':scale}
 if k not in required:continue
 qidle=q['parentLocalCFrame'];sIdle=q['parentLocalScale']
 ps={'Idle':qidle};ss={'Idle':sIdle}
 for name in poses:
  q=v['poses'][name];pc=q['parentLocalCFrame'];sc=q['parentLocalScale']
  finite(pc,12);finite(sc,3)
  if diff(pc,qidle)>1e-5:ps[name]=pc
  if diff(sc,sIdle)>1e-5:ss[name]=sc
 base['Nodes'][k]={'Parent':v['parent'],'Leaf':k in leaves,'Animated':k in animated,'Poses':ps,'PoseScales':ss,'IdleRoot':root,'IdleScale':scale,'Bounds':v['meshBoundsLocalRuntime']if k in leaves else None}
frameData={'AssetSHA256':asset,'Start':54,'End':83,'Step':.5,'Count':59,'CFrames':{},'Scales':{}}
# Only actual samples that differ from Idle are carried. Constant
# transforms/scales use the exact decoded Idle value. No missing arm/door
# animation time inferred from a generic four-pose rig.
for k in sorted(required):
 if k not in s['CFrames']:continue
 cf=s['CFrames'][k];sc=s['Scales'][k];assert len(cf)==len(sc)==59
 idle=base['Nodes'][k]['Poses']['Idle'];ids=base['Nodes'][k]['PoseScales']['Idle']
 if any(diff(q,idle)>1e-5 for q in cf):frameData['CFrames'][k]=cf
 if k in contract['ScaleLeaves']:
  assert any(diff(q,ids)>1e-5 for q in sc);frameData['Scales'][k]=sc
 else:assert all(diff(q,[1,1,1])<.00003 for q in sc),(k,sc[0])
assert 'CaptureNetBayDoor_L'in frameData['CFrames']
assert set(contract['ScaleLeaves'])<=set(frameData['Scales'])
def lua(x):
 if x is None:return 'nil'
 if isinstance(x,bool):return 'true'if x else 'false'
 if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
 if isinstance(x,(int,float)):
  if abs(x)<.0000005:return '0'
  return ('%.6f'%x).rstrip('0').rstrip('.') if x%1 else str(int(x))
 if isinstance(x,list):return '{'+','.join(lua(v)for v in x)+'}'
 if isinstance(x,dict):return '{'+','.join('['+lua(k)+']='+lua(v)for k,v in x.items()if v is not None)+'}'
 raise TypeError(type(x))
for path,data in [(a.manifest,base),(a.frames,frameData)]:
 path.parent.mkdir(parents=True,exist_ok=True)
 content='--!nonstrict\n-- GENERATED from exact artist verified near GLB and 60Hz poses. No Roblox ID.\nreturn '+lua(data)+'\n'
 path.write_text(content);print(path.name,len(content),'bytes')
print('adaptive',asset,len(base['Meshes']),len(leaves),len(base['Nodes']),len(frameData['CFrames']),len(frameData['Scales']))
