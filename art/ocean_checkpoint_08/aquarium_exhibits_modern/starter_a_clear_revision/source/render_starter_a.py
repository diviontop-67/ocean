"""Actual raw modular tank renders from reimported GLBs; only display context
and separate real approved Pebblefin are placed for inspection. Never baked."""
import bpy,math,json,hashlib,numpy as np,sys
from pathlib import Path
from mathutils import Vector,Matrix,Quaternion
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1]
P=ROOT/'preview';P.mkdir(exist_ok=True)
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
M=json.load((ROOT/'STARTERA_ARTIST_MANIFEST.json').open());GLB=ROOT/M['Near']['AssembledProofOnly']['File']
assert SHA(GLB)==M['Near']['AssembledProofOnly']['SHA256']
def load(path):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));return [o for o in bpy.context.scene.objects if o not in before]

def points(objs):
 dg=bpy.context.evaluated_depsgraph_get();q=[]
 for o in objs:
  if o.type!='MESH':continue
  ev=o.evaluated_get(dg);me=ev.to_mesh();a=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get('co',a)
  cf=np.array(ev.matrix_world,np.float64);q.append(a.reshape(-1,3).astype(np.float64)@cf[:3,:3].T+cf[:3,3]);ev.to_mesh_clear()
 return np.concatenate(q)

def pebble():
 key='Fish_Pebblefin_A'
 path=WORK/'creatures/models'/key/(key+'.glb')
 src=json.load((WORK/'aquarium_planning'/'EXHIBIT_CURRENT_SOURCE_SAMPLES.json').open())['Variants'][key]
 assert SHA(path)==src['SHA']
 o=load(path);arm=next(x for x in o if x.type=='ARMATURE');mesh=[x for x in o if x.type=='MESH' and any(m.type=='ARMATURE'for m in x.modifiers)]
 if arm.animation_data:
  arm.animation_data.action=None
  for tr in arm.animation_data.nla_tracks:tr.mute=True
 for b in arm.pose.bones:b.matrix_basis.identity()
 bpy.context.view_layer.update();rest=points(mesh);center=(rest.min(axis=0)+rest.max(axis=0))*.5
 fit=next(c['Fit']for c in src['Cases'] if c['Tank']=='TankStarterA'and c['SizeClass']=='Standard')
 index=96;pose=src['Poses'][index];axes={'Fin':Vector((1,0,0)),'Up':Vector((0,0,1))}
 for name,d in pose['Angles'].items():
  b=arm.pose.bones[name];axis=(b.bone.matrix_local.to_3x3().inverted_safe()@axes[d['Axis']]).normalized()
  b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion(axis,d['Angle'])
 # Derive sample exactly from actual AquariumExhibitRules.Sample with phase=3pi/2,
 # independent accepted weighted morphology sample; no invented bigger fish.
 a=3*math.pi/2;x=fit['RadiusX']*math.cos(a);z=fit['RadiusZ']*math.sin(a);y=fit['RadiusY']*math.sin(a*.63)
 hx=-fit['RadiusX']*math.sin(a);hz=fit['RadiusZ']*math.cos(a);ang=math.atan2(-hz,hx)
 target=Vector((x,-z,3.45+y));transform=Matrix.Translation(target)@Matrix.Rotation(ang,4,'Z')@Matrix.Scale(fit['Scale'],4)@Matrix.Translation(-Vector(center))
 for obj in o:
  if obj.parent not in o:obj.matrix_world=transform@obj.matrix_world
 bpy.context.view_layer.update();q=points(mesh);lo=q.min(axis=0);hi=q.max(axis=0)
 assert np.all(lo>=np.array([-3.6,-2.1,1.45])-1.e-5) and np.all(hi<=np.array([3.6,2.1,5.45])+1.e-5)
 return {'SourceSHA256':SHA(path),'Species':'PEBBLEFIN','SizeClass':'Standard','ActualWeightedSourceSampleIndex':index,'ActualOrbitPhase':a,'Scale':fit['Scale'],'BoundsBlender':[lo.tolist(),hi.tolist()],'SeparatePreviewOnly':True}

def configure(s,w,h,samples):
 s.render.engine='BLENDER_EEVEE_NEXT';s.render.resolution_x=w;s.render.resolution_y=h;s.render.resolution_percentage=100
 s.eevee.taa_render_samples=samples
 s.render.image_settings.file_format='PNG';s.render.film_transparent=False
 s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.22
 world=bpy.data.worlds.new('ReviewBackdrop');s.world=world;world.use_nodes=True
 world.node_tree.nodes['Background'].inputs[0].default_value=(.05,.095,.125,1);world.node_tree.nodes['Background'].inputs[1].default_value=.63
 # Render-only alpha method honours actual raw material alpha. Avoid a stack of
 # opaque glass sorting artifacts from Blender's old alpha-blend mode.
 for m in bpy.data.materials:
  if m.use_nodes:
   n=next((q for q in m.node_tree.nodes if q.type=='BSDF_PRINCIPLED'),None)
   if n and n.inputs['Alpha'].default_value<.95 and hasattr(m,'surface_render_method'):m.surface_render_method='BLENDED'
 floor=bpy.data.materials.new('PreviewFloorOnly');floor.use_nodes=True;n=floor.node_tree.nodes['Principled BSDF'];n.inputs['Base Color'].default_value=(.055,.105,.13,1);n.inputs['Roughness'].default_value=.78
 bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.025));bpy.context.object.name='ReviewFloor_NotPartOfAsset';bpy.context.object.data.materials.append(floor)

def light(s,name,loc,target,c,power,size,shadow=False):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=c;d.shape='DISK';d.size=size;d.use_shadow=shadow
 o=bpy.data.objects.new(name,d);s.collection.objects.link(o);o.location=Vector(loc);o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def camera(s,loc,target,scale):
 d=bpy.data.cameras.new('ReviewCamera');o=bpy.data.objects.new('ReviewCamera',d);s.collection.objects.link(o);o.location=Vector(loc);o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=scale;d.clip_end=200;s.camera=o

def render(kind):
 bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;fish=None
 first=load(GLB);assert len([o for o in first if o.type=='MESH'])==31
 if kind=='Hero':
  fish=pebble();configure(s,1050,850,16)
  light(s,'SoftTop',(0,4,13),(0,0,2.8),(.81,.94,1),1950,8,True)
  light(s,'WarmSide',(-8,2,7),(0,0,2.8),(1,.86,.69),1150,7)
  light(s,'BlueRim',(5,-7,7),(0,0,3.5),(.52,.83,1),1650,6)
  light(s,'SoftFront',(3,12,5),(0,0,3),(.94,1,1),950,9)
  camera(s,(12,19,8.3),(0,0,2.95),12.0)
  subsets={'Full31':list(M['Near']['Pieces'])}
 elif kind=='Stages':
  # Separate full actual source imports for each visible construction state.
  base_ids={M['PiecePrefix']+s for s in ('BasePlate','Pedestal','LowerFrame')}
  private_ids=set(M['PrivateFunctionalWetRequiredPieceIds']);subsets={}
  for name,group,offset,included in [('BaseThree',first,11.3,base_ids),('Private18',load(GLB),0,private_ids),('Complete31',load(GLB),-11.3,set(M['Near']['Pieces']))]:
   actual={o.get('TT_ConstructionPieceId')for o in group if o.type=='MESH'and o.get('TT_ConstructionPieceId') in included};assert actual==included
   for o in group:
    if o.type=='MESH'and o.get('TT_ConstructionPieceId')not in included:o.hide_render=True

    if o.parent not in group:o.location.x+=offset
   subsets[name]=sorted(actual)
  configure(s,1360,600,10)
  light(s,'SoftTop',(0,4,16),(0,0,2.6),(.80,.94,1),7000,30,True)
  light(s,'Front',(0,14,9),(0,0,2.5),(.96,1,1),5500,24)
  light(s,'Side',(0,-10,10),(0,0,3),(.60,.82,1),3800,22)
  camera(s,(0,26,14),(0,0,2.8),34.8)
 else:raise ValueError(kind)
 p=P/('StarterA_Actual_'+kind+'.png');s.render.filepath=str(p);bpy.ops.render.render(write_still=True)
 data={'SourceOnly':True,'NativeStudioVerified':False,'StandaloneReviewNotWholeBuilding':True,'SourceTankSHA256':SHA(GLB),'RenderSHA256':SHA(p),'ActualResolution':[s.render.resolution_x,s.render.resolution_y],
 'View':kind,'InstalledActualComponentSubsets':subsets,'SeparateActualFish':fish,'RenderOnlyLightFloorAndBackdrop':True,'NoBakedSpecimenOrGameplay':True}
 p.with_suffix('.json').write_text(json.dumps(data,indent=2)+'\n');print('ACTUAL STARTERA RENDER',kind,SHA(p),flush=True)

if __name__=='__main__':
 for name in (sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else ['Hero','Stages']):render(name)
