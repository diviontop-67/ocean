import bpy,math,hashlib
from pathlib import Path
from mathutils import Vector
BASE=Path(__file__).resolve().parent.parent
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
raw=BASE/'models'/'EastDeep_RuinedCavern_near.glb'
bpy.ops.import_scene.gltf(filepath=str(raw))
print('Actual fresh raw rendered:',hashlib.sha256(raw.read_bytes()).hexdigest())
# Offline showcase, asset remains mesh-only. Lighting/camera/plane not in saved delivery.
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.render.resolution_x=1120;scene.render.resolution_y=920;scene.render.resolution_percentage=100
scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.012,.030,.058,1)
scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.70
scene.view_settings.view_transform='AgX'
ground=bpy.data.materials.new('PreviewGround');ground.diffuse_color=(.055,.085,.11,1);ground.use_nodes=True;ground.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.055,.085,.11,1)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.075));bpy.context.object.data.materials.append(ground)
def area(name,loc,target,power,size,color):
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size;data.color=color;obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=loc;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
area('ColdOceanKey',(-30,-35,55),(0,0,15),7300,30,(.46,.73,1))
area('CyanBounce',(19,-15,25),(0,0,14),3800,18,(.25,.73,1))
area('LavenderRim',(12,14,46),(0,0,18),5700,22,(.58,.49,1))
area('WarmRuinFill',(-11,-24,10),(0,0,12),400,12,(.92,.89,.72))
for name,loc,col,power in [('MineralL',(-8,-3,17),(.12,.77,1),115),('MineralR',(7,-3,21),(.36,.32,1),180),('Recess',(0,-.4,14),(.13,.74,1),140)]:
    d=bpy.data.lights.new(name,'POINT');d.energy=power;d.color=col;d.shadow_soft_size=2; o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=loc
cam_data=bpy.data.cameras.new('OfflineCamera');cam=bpy.data.objects.new('OfflineCamera',cam_data);scene.collection.objects.link(cam);scene.camera=cam;cam_data.type='ORTHO';cam_data.ortho_scale=62
def render(name,loc,target):
    cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(BASE/'previews'/name);bpy.ops.render.render(write_still=True)
render('EastDeep_Cavern_HERO_ACTUAL.png',(35,-57,29),(0,1,21))
cam_data.ortho_scale=61
render('EastDeep_Cavern_FRONT_ACTUAL.png',(0,-65,24),(0,0,21))
