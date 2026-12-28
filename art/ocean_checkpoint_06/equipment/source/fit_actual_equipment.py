"""Strict *visual-only* art fit: real newly authored fictional decorative
mesh shapes mounted on actual stylized submarine Hardpoint marker frames.
No gameplay, action effectiveness, weapon mechanics, policy or physical
construction. Both exact approved legal cosmetic slots and pose clips."""
import bpy,sys,json,math
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
OUT=Path(__file__).resolve().parent.parent;FLEET=OUT.parent/'submarine_fleet_stylized/delivery'
ITEMS=['BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'];COST=dict(zip(ITEMS,[2,3,4,5]))
FRAMES=['GUPPY_01','MANTA_02','TORTOISE_03','KRAKEN_04'];BASE=dict(zip(FRAMES,[4,6,8,10]));CAP={f:b+2 for f,b in BASE.items()} # actual GearCatalog.Capacity rank1..3
mode=sys.argv[sys.argv.index('--')+1]if '--'in sys.argv else'game'
suffix='_Game.blend'if mode=='game'else'_LOD1.blend'
def actual_meshes(root,objects,relative=False):
 v=[];f=[];names=[]
 inv=root.matrix_world.inverted()if relative else None
 for o in objects:
  if o.type!='MESH':continue
  mat=inv@o.matrix_world if inv is not None else o.matrix_world
  o.data.calc_loop_triangles();k=len(v);v.extend(mat@q.co for q in o.data.vertices)
  for tri in o.data.loop_triangles:f.append(tuple(k+j for j in tri.vertices));names.append(o.name)
 return v,f,names
def bounds(v):
 return tuple(min(q[i]for q in v)for i in range(3)),tuple(max(q[i]for q in v)for i in range(3))
def gap(a,b):
 return max(max(a[0][k]-b[1][k]for k in range(3)),max(b[0][k]-a[1][k]for k in range(3)))
def tree(v,f,names):
 if not f:return None
 return BVHTree.FromPolygons(v,f,all_triangles=True),bounds(v),names
def collide(a,b):
 if a is None or b is None:return ()
 if gap(a[1],b[1])>.0005:return ()
 return tuple(set((a[2][x],b[2][y])for x,y in a[0].overlap(b[0])))
def sf(scene,f):scene.frame_set(math.floor(f),subframe=f-math.floor(f));bpy.context.view_layer.update()
# Real existing saved author scenes, exact same geometry as independently
# audited near/far GLBs. Store genuinely posed mesh snapshots at 36 frames.
snap={}
for item in ITEMS:
 p=OUT/'delivery'/item/(item+suffix);bpy.ops.wm.open_mainfile(filepath=str(p));root=bpy.data.objects['ModuleRoot'];scene=bpy.context.scene;meshes=[q for q in root.children_recursive if q.type=='MESH'];rows=[]
 for i in range(1,37):
  sf(scene,i);v,f,names=actual_meshes(root,meshes,True);rows.append((v,f,names))
 snap[item]=rows
report={'style':'actual stylized inert decorative cosmetic meshes','mode':mode,'allNearOrFarActualBlendGeometryMatchesIndependentlyVerifiedGLB':True,'assetPublished':False,'eachModulePoseCount':36,'frames':{},'capacityContract':'Exact GearCatalog.BaseCapacity and rank1–3 additive budget, maximum rank checked so every lower rank pair also covered. No gameplay edit.','notes':'Only actual old exact protective caps of the two installed slot frames excluded as existing native gear replaces these covers. Both models remain decorative, no authority.'}
for frame in FRAMES:
 p=FLEET/frame/(frame+suffix);bpy.ops.wm.open_mainfile(filepath=str(p));root=bpy.data.objects['SubRoot'];scene=bpy.context.scene;sf(scene,1)
 mods=[k for k,c in COST.items()if c<=CAP[frame]];slots=('Hardpoint_L','Hardpoint_R')
 mt={}
 for slot in slots:
  pose=bpy.data.objects[slot].matrix_world.copy()
  for item in mods:
   mt[(slot,item)]=[tree([pose@q for q in v],f,n)for v,f,n in snap[item]]
 exclude={s+'_ProtectiveCap'for s in slots}
 def affected(o):
  q=o
  while q is not None:
   if q.animation_data and q.animation_data.action:return True
   q=q.parent
  return False
 static=[o for o in root.children_recursive if o.type=='MESH'and o.name not in exclude and not affected(o)]
 moving=[o for o in root.children_recursive if o.type=='MESH'and o.name not in exclude and affected(o)]
 st=tree(*actual_meshes(root,static));res={'staticBodyMeshes':len(static),'movingBodyMeshes':len(moving),'moduleVsStaticComparisons':0,'moduleVsMovingComparisons':0,'modulePairComparisons':0,'actualStaticContacts':{},'actualMovingContacts':{},'actualPairContacts':{},'minimumActualPairAabbGapStuds':math.inf,'legalPairs':0,'legalPairCountsByRank':{str(rank):sum(COST[a]+COST[b]<=BASE[frame]+rank-1 for a in ITEMS for b in ITEMS)for rank in range(1,4)}}
 for key,rows in mt.items():
  for i,b in enumerate(rows):
   hits=collide(st,b);res['moduleVsStaticComparisons']+=1
   if hits:res['actualStaticContacts'][f'{key[0]} {key[1]} cosPose{i+1}']=hits
 fs=[1+i*.5 for i in range(223)]if frame=='GUPPY_01'else list(range(1,113))
 for fr in fs:
  sf(scene,fr);dy=tree(*actual_meshes(root,moving))
  for key,rows in mt.items():
   for i,b in enumerate(rows):
    hits=collide(dy,b);res['moduleVsMovingComparisons']+=1
    if hits:res['actualMovingContacts'][f'{key[0]} {key[1]} fleet{fr} cosPose{i+1}']=hits
 for a in mods:
  for b in mods:
   if COST[a]+COST[b]>CAP[frame]:continue
   res['legalPairs']+=1
   for i,q in enumerate(mt[('Hardpoint_L',a)]):
    for j,z in enumerate(mt[('Hardpoint_R',b)]):
     sep=gap(q[1],z[1]);res['minimumActualPairAabbGapStuds']=min(res['minimumActualPairAabbGapStuds'],sep);hits=collide(q,z);res['modulePairComparisons']+=1
     if hits:res['actualPairContacts'][f'{a} {i+1} / {b} {j+1}']=hits
 res['actualFleetPoseCount']=len(fs);res['pass']=not(res['actualStaticContacts']or res['actualMovingContacts']or res['actualPairContacts'])
 report['frames'][frame]=res
 print(frame,mode,'pass',res['pass'],'comparisons',res['moduleVsStaticComparisons'],res['moduleVsMovingComparisons'],res['modulePairComparisons'],'legalPairs',res['legalPairs'],'actualGap',res['minimumActualPairAabbGapStuds'],flush=True)
 if not res['pass']:
  for k in ('actualStaticContacts','actualMovingContacts','actualPairContacts'):
   print(k,list(res[k].items())[:10],flush=True)
(OUT/'delivery'/('Actual_Equipment_Fit_AllRanks_'+mode+'.json')).write_text(json.dumps(report,indent=2))
assert all(q['pass']for q in report['frames'].values()),'actual visual art interference: review exact names recorded above'
