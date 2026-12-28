"""Render genuine fresh-imported GLB architecture, not an image concept.
No unapproved dummy tanks or invented room objects; standalone room shell
views until separate tank artist's actual model arrives. Preview lighting
and ground plane are not part of exported assets."""
import bpy,math,json,sys,os
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
def B(v):return Vector((v[0],-v[2],v[1]))
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def aim(obj,p):obj.rotation_euler=(B(p)-obj.location).to_track_quat('-Z','Y').to_euler()
def area(name,p,target,energy,size,color):
 bpy.ops.object.light_add(type='AREA',location=B(p));o=bpy.context.object;o.name=name;o.data.energy=energy;o.data.shape='DISK';o.data.size=size;o.data.color=color;aim(o,target);return o
def simplemat(name,color):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1);m.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.78;return m
def cam(p,target,lens):
 bpy.ops.object.camera_add(location=B(p));o=bpy.context.object;aim(o,target);o.data.lens=lens;o.data.clip_end=200;bpy.context.scene.camera=o
def render(key,mode):
 reset();f=ROOT/'models'/(key+'.glb');bpy.ops.import_scene.gltf(filepath=str(f))
 s=bpy.context.scene;s.render.engine=os.environ.get('ROOM_RENDER_ENGINE','BLENDER_EEVEE_NEXT')
 if s.render.engine=='CYCLES':s.cycles.device='CPU';s.cycles.samples=12;s.cycles.use_denoising=False
 elif s.render.engine=='BLENDER_EEVEE_NEXT':s.eevee.taa_render_samples=24
 else:
  sh=s.display.shading;sh.light='STUDIO';sh.color_type='MATERIAL';sh.show_shadows=True;sh.show_cavity=True;sh.cavity_type='BOTH'
 s.render.resolution_x=1024;s.render.resolution_y=704;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG'
 s.render.film_transparent=False
 try:s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast'
 except:pass
 s.world.color=(.25,.28,.32)
 if s.world.use_nodes:
  s.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.48,.60,.66,1)
  s.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.5
 river='River' in key;locked='Locked' in key;side=-1 if river else 1
 # Floor-stage is render-only plain support, never an exported model.
 if mode=='Exterior':
  bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.252));plane=bpy.context.object;plane.name='RENDER_ONLY_StudioGround';plane.data.materials.append(simplemat('RenderOnlyCreamSand',(.51,.61,.59)))
  area('WarmKey',(side*29,28,-33),(0,4,0),8500,27,(1,.86,.68))
  area('CoolFill',(-side*28,18,-6),(0,5,0),4600,25,(.65,.84,1))
  area('RoofRim',(0,31,33),(0,6,0),6500,22,(1,.93,.78))
  bpy.ops.object.light_add(type='SUN',location=B((-25,36,-34)));sun=bpy.context.object;sun.data.energy=1.65;sun.data.angle=math.radians(15);sun.data.color=(1,.94,.84);aim(sun,(0,0,0))
  if locked:cam((side*24,25,-34),(0,0,2),43)
  else:cam((side*30,23,-37),(0,4.4,1),42)
 else:
  # Actual room shell eye-height view, no fake exhibit mesh. Broad clean
  # sightline from original visitor front aisle, looking toward real tank
  # position. Lights correspond just to illustrative ambient daylight.
  area('InteriorSoftDaylight',(side*8,7.2,-11),(0,2,1),1300,8,(.84,.94,1))
  area('InteriorSoftWarm',(-side*5,7.0,9),(0,2,0),1100,8,(1,.88,.72))
  area('InteriorRearFill',(0,7,17),(0,2,1),900,7,(.82,.88,1))
  area('ExteriorWindowDay',(side*17,12,-2),(0,3,0),2300,12,(.86,.96,1))
  cam((side*-3.8,3.35,-17.4),(0,4.0,5.4),23)
 s.render.filepath=str(ROOT/'previews'/(key+'_'+mode+'_Actual.png'));bpy.ops.render.render(write_still=True);print('ACTUAL_RENDER',key,mode,s.render.filepath,flush=True)
if __name__=='__main__':
 for key in ('AquariumRoom_RiverGallery','AquariumRoom_DeepDome','AquariumLocked_RiverGallery','AquariumLocked_DeepDome'):
  render(key,'Exterior')
  if 'Room'in key:render(key,'Interior')
