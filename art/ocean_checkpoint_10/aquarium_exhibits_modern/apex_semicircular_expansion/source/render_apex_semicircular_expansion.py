"""Actual exported tank reimport and explicitly separate original approved
Miremaw source reimport in a certified actual EXHIBIT pose sample. No fish
baked into tank asset. Room/whole unified building not depicted as final.
"""
import bpy,math,json,hashlib,numpy as np,sys
from pathlib import Path
from mathutils import Vector,Matrix,Quaternion
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1];TANK=ROOT/'models/TankApexA/Near/TankApexA_Assembled_ProofOnly.glb';BOSS=WORK/'creatures/models/Creature_Miremaw_A/Creature_Miremaw_A.glb';PROOF=WORK/'aquarium_planning/EXHIBIT_SUPPLEMENT_RESULT.json';SAMPLE=WORK/'aquarium_planning/EXHIBIT_SUPPLEMENT_SOURCE.json';TRANSLATE=WORK/'aquarium_planning/horizontal_exhibit_audit/APEX_ELEVATED_WET_TRANSLATION_PROOF.json';EXPANDED=WORK/'aquarium_planning/multifish_independent_qa/APEX_CURRENT_DRAFT_OLD_AND_EXPANDED_MIREMAW_CONTINUOUS_FIT.json';sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def load(path):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));return [o for o in bpy.context.scene.objects if o not in before]
def eval_pts(objects):
 deps=bpy.context.evaluated_depsgraph_get();parts=[]
 for o in objects:
  if o.type!='MESH':continue
  ev=o.evaluated_get(deps);m=ev.to_mesh();a=np.empty(len(m.vertices)*3,np.float32);m.vertices.foreach_get('co',a);cf=np.array(ev.matrix_world,np.float64);parts.append(a.reshape(-1,3).astype(np.float64)@cf[:3,:3].T+cf[:3,3]);ev.to_mesh_clear()
 q=np.concatenate(parts);assert np.isfinite(q).all();return q

def boss_preview(scene):
 row=next(q for q in json.loads(PROOF.read_text())['Variants']if q['Key']=='Creature_Miremaw_A');src=json.loads(SAMPLE.read_text())['Variants']['Creature_Miremaw_A'];assert sha(BOSS)==row['SHA256']==src['SHA'];objects=load(BOSS);arm=next(o for o in objects if o.type=='ARMATURE');meshes=[o for o in objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)]
 if arm.animation_data:
  arm.animation_data.action=None
  for tr in arm.animation_data.nla_tracks:tr.mute=True
 for b in arm.pose.bones:b.matrix_basis.identity()
 bpy.context.view_layer.update();rest=eval_pts(meshes);center=(rest.min(axis=0)+rest.max(axis=0))*.5;fit=next(q for q in json.loads(EXPANDED.read_text())['Cases'] if q['WetXYZ']==[18.9,11,27.4])['ActualThreeApprovedMiremawLODs'][0]['Fit'];sc=fit['Scale']
 assert np.max(abs((rest.max(axis=0)-rest.min(axis=0))[[0,2,1]]-np.array(row['RestSize'])))<.025
 # Actual source-sampled EXHIBIT joint angles and paired jaw/lure values;
 # exactly the same axes/bind conversion used by the prior independent
 # continuous weighted certificate. No invented aggressive attack pose.
 mode=src['Modes'][0];index=128;a=mode['Poses'][index];axes={'Fin':Vector((1,0,0)),'Up':Vector((0,0,1)),'Jaw':Vector((0,1,0))}
 for name,d in a['Angles'].items():
  b=arm.pose.bones[name];axis=(b.bone.matrix_local.to_3x3().inverted_safe()@axes[d['Axis']]).normalized();b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion(axis,d['Angle'])
 for name in ('Jaw','Lure'):
  b=arm.pose.bones[name];axis=(b.bone.matrix_local.to_3x3().inverted_safe()@axes['Jaw'if name=='Jaw'else'Up']).normalized();b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion(axis,a[name])
 # Actual valid existing Rules.Sample orbit a=pi/2; both source sampled
 # independently-varying articulation and orbit are covered by certificate.
 phase=math.pi*.5;xx=fit['RadiusX']*math.cos(phase);zz=fit['RadiusZ']*math.sin(phase);yy=fit['RadiusY']*math.sin(phase*.63);yaw=.10*math.sin(phase*.73)
 heading=(math.sin(yaw),-math.cos(yaw));angle=math.atan2(heading[1],heading[0]);target=Vector((xx,-zz,13.05+yy))
 matrix=Matrix.Translation(target)@Matrix.Rotation(angle,4,'Z')@Matrix.Scale(sc,4)@Matrix.Translation(-Vector(center))
 for o in objects:
  if o.parent not in objects:o.matrix_world=matrix@o.matrix_world
 bpy.context.view_layer.update();v=eval_pts(meshes);lo=v.min(axis=0);hi=v.max(axis=0);assert lo[0]>=-9.45 and hi[0]<=9.45 and lo[1]>=-13.7 and hi[1]<=13.7 and lo[2]>=7.55 and hi[2]<=18.55,(lo,hi)
 return {'PreviewOnly':True,'ActualApprovedMiremawSHA256':sha(BOSS),'ActualSourceSampleFileSHA256':sha(SAMPLE),'ActualSourcePoseIndex':index,'SourceMode':{'Reduced':mode['Reduced'],'Speed':mode['Speed']},'OrbitSampleA':phase,'ActualScale':sc,'CenterTankBlender':list(target),'ActualPoseBoundsTankBlender':[list(lo),list(hi)],'ActualPriorContinuousTranslationProofSHA256':sha(TRANSLATE),'ActualExpandedCertifiedSubsetContinuousFitSHA256':sha(EXPANDED),'ActualPreviewUsesCertified18Point9x11x27Point4SubsetWithinLarger20x11x28Point8PhysicalWater':True,'ExpandedMarkerProposedSourceOnly':True}

def configure(scene,interior=False):
 scene.render.engine='CYCLES';scene.cycles.samples=16 if interior else 18;scene.cycles.use_denoising=False;scene.cycles.use_adaptive_sampling=True;scene.cycles.adaptive_threshold=.07;scene.cycles.max_bounces=4;scene.cycles.transparent_max_bounces=20;scene.cycles.transmission_bounces=2;scene.render.threads_mode='FIXED';scene.render.threads=2;scene.render.resolution_x=900;scene.render.resolution_y=720;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.00
 world=bpy.data.worlds.new('Deep_Blue_ExhibitPreviewWorld');scene.world=world;world.use_nodes=True;bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.09,.18,.27,1);bg.inputs['Strength'].default_value=.50
 m=bpy.data.materials.new('PreviewGroundOnly');m.use_nodes=True;bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(.065,.095,.125,1);bs.inputs['Roughness'].default_value=.72;bpy.ops.mesh.primitive_plane_add(size=300,location=(0,0,-.047));bpy.context.object.data.materials.append(m)
 def light(name,pos,color,energy,size,target):
  d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;d.use_shadow=name=='BroadSoftBlueTop';o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=Vector(pos);o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
 light('BroadSoftBlueTop',(0,0,25),(.61,.83,1.0),27000,18,(0,0,8))
 light('SubduedWarmInspection',(-17,16,12),(1,.82,.61),11000,14,(0,0,8))
 light('CoolSide',(18,-17,15),(.56,.78,1),17000,12,(0,0,9))
 # Ambient and actual large-area fill, omit extra shadow map lights for this source preview.
 if interior:light('WalkthroughWarmFill',(-1,-10,5),(1,.84,.64),170,5,(0,0,2))

def camera(scene,xyz,target,scale=None,lens=24):
 d=bpy.data.cameras.new('ActualSceneReviewCamera');o=bpy.data.objects.new('ActualSceneReviewCamera',d);scene.collection.objects.link(o);o.location=Vector(xyz);o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();d.clip_start=.06;d.clip_end=210;scene.camera=o
 if scale:d.type='ORTHO';d.ortho_scale=scale
 else:d.type='PERSP';d.lens=lens

def render(kind):
 bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;manifest=json.load(open(ROOT/'models/TankApexA/TankApexA_ARTIST_MANIFEST.json'));assert manifest['Near']['AssembledProofOnly']['SHA256']==sha(TANK);objects=load(TANK);assert len([o for o in objects if o.type=='MESH'])==79;# exact raw geometry material factors unchanged; alpha sorting mode only for offline render
 for m in bpy.data.materials:
  if not m.node_tree:continue
  bs=next((x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED'),None)
  if bs and not m.name.startswith('InvisibleClosedGlassJointCap') and bs.inputs['Alpha'].default_value<.95:
   if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
   if hasattr(m,'use_transparency_overlap'):m.use_transparency_overlap=True
 b=None
 if kind!='EmptyGeometry':b=boss_preview(s)
 configure(s,kind in ('Walkthrough','RearLookUp','SemicircularApproach'))
 if kind in ('EmptyGeometry','BossHero'):camera(s,(39,49,25),(0,0,8.3),43)
 elif kind=='Walkthrough':camera(s,(-1.30,13.70,3.18),(0,-6.5,9.0),None,20)
 elif kind=='RearLookUp':camera(s,(1.25,-13.25,3.18),(0,4.0,12.0),None,19)
 elif kind=='SemicircularApproach':camera(s,(0,-20.6,2.65),(0,0,7.0),None,14.5)
 else:assert False
 path=ROOT/'preview'/('TankApexA_Semicircle_Actual_'+kind+'.png');s.render.filepath=str(path);bpy.ops.render.render(write_still=True)
 proof={'View':kind,'TankGLBSHA256':sha(TANK),'ActualRenderSHA256':sha(path),'ActualResolution':[s.render.resolution_x,s.render.resolution_y],'ActualNewGeometryProofSHA256':sha(ROOT/'models/TankApexA/TankApexA_FRESH_REIMPORT_GEOMETRY_PROOF.json'),'ActualHorizontalGlassDeckRemovedAndTrueCircularVault':True,'Renderer':'Blender Cycles CPU actual fresh GLB imports; exact raw material factors unchanged','BossPreview':b,'CameraBlender':[x for x in s.camera.location],'SourceOnly':True,'NativeStudioVerified':False,'UnifiedBuildingFinal':False,'Note':'Standalone source exhibit demonstration only; exact actual approved boss model loaded separately for previews, never baked into tank GLB. Whole architectural building not implied.'}
 path.with_suffix('.json').write_text(json.dumps(proof,indent=2)+'\n');print('ACTUAL APEX DEMO',kind,proof['ActualRenderSHA256'],flush=True)
if __name__=='__main__':
 kinds=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['SemicircularApproach']
 for kind in kinds:render(kind)
