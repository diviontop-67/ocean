"""Independent real exported room/tank mesh intersection proof at canonical
Apex room-local source transform. No scene/model edits saved."""
from pathlib import Path
import bpy,json,hashlib,math
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];D=P/'delivery';R=P.parent/'aquarium_apex/models';sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def geom(path,shift=(0,0,0)):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update()
 V=[];F=[];labels=[];q=Vector(shift)
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  m=o.data;m.calc_loop_triangles();start=len(V);V.extend(o.matrix_world@v.co+q for v in m.vertices)
  for t in m.loop_triangles:F.append(tuple(start+i for i in t.vertices));labels.append(o.name)
 return {'V':V,'F':F,'Labels':labels,'Tree':BVHTree.FromPolygons(V,F,all_triangles=True),'Bounds':[[min(v[i]for v in V)for i in range(3)],[max(v[i]for v in V)for i in range(3)]]}
rows={};total=0
for suffix in ('','_LOD1'):
 room=R/f'AquariumRoom_ApexHall{suffix}.glb';tank=D/'Apex'/f'AquariumTank_Apex{suffix}.glb'
 a=geom(room);b=geom(tank,(0,-3.2,.12));contacts=a['Tree'].overlap(b['Tree']);pairs={}
 for i,j in contacts:
  k=a['Labels'][i]+' / '+b['Labels'][j];zmax=max(b['V'][n].z for n in b['F'][j]);zmin=min(b['V'][n].z for n in b['F'][j]);pairs.setdefault(k,{'Count':0,'MinTankTriangleZ':math.inf,'MaxTankTriangleZ':-math.inf});p=pairs[k];p['Count']+=1;p['MinTankTriangleZ']=min(p['MinTankTriangleZ'],zmin);p['MaxTankTriangleZ']=max(p['MaxTankTriangleZ'],zmax)
 # Physical floor and actual overhead: sample 13x13 points in tank planar
 # footprint, ray-cast real room geometry up and down from true tank top
 # and bottom. Empty above is naturally open; any earlier roof-contact
 # can't be hidden by bounding dimensions.
 low=[];up=[];xmin,ymin,zmin=b['Bounds'][0];xmax,ymax,zmax=b['Bounds'][1]
 for i in range(13):
  for j in range(13):
   x=xmin+.25+(xmax-xmin-.5)*i/12;y=ymin+.25+(ymax-ymin-.5)*j/12
   r=a['Tree'].ray_cast(Vector((x,y,zmin+.01)),Vector((0,0,-1)),2)
   if r[0] is not None:low.append(zmin-r[0].z)
   r=a['Tree'].ray_cast(Vector((x,y,zmax+.003)),Vector((0,0,1)),4)
   if r[0] is not None:up.append(r[0].z-zmax)
 total+=13*13*2+len(contacts)
 rows[suffix or'Near']={'ExactRoomSHA':sha(room),'ExactTankSHA':sha(tank),'CanonicalTankTransformBlender':[0,-3.2,.12],'RoomBounds':a['Bounds'],'TankBoundsInRoom':b['Bounds'],'ActualTriangleContacts':len(contacts),'ContactPairs':pairs,'ActualDownwardFloorRaySamples':len(low),'MeasuredFloorGapMin':min(low)if low else None,'ActualRoofRaySamples':len(up),'MeasuredRoofGapMin':min(up)if up else None,'ActualFrontVisitorLineToTankFrontGap':14.9-ymax,'NativeStudioVerified':False}
 print('APEX_PAIR',suffix or'Near','contacts',len(contacts),pairs,'min floor',min(low)if low else'-','roof gap',min(up)if up else'-',flush=True)
(D/'ACTUAL_APEX_ROOM_REFINED_TANK_PAIR_PROOF.json').write_text(json.dumps({'Variants':rows,'MeasuredRayAndContactChecks':total,'ReadOnlyActualPair':True,'NativeVerified':False},indent=2)+'\n')
