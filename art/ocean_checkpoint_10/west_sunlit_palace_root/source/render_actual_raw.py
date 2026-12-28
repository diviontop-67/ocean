import bpy,hashlib
from pathlib import Path
from mathutils import Vector
BASE=Path(__file__).resolve().parent.parent
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
raw=BASE/'models'/'WestSunlit_PalaceRuins_near.glb';bpy.ops.import_scene.gltf(filepath=str(raw))
print('actual raw SHA',hashlib.sha256(raw.read_bytes()).hexdigest())
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=16;scene.cycles.use_denoising=False
scene.render.resolution_x=1160;scene.render.resolution_y=920;scene.render.resolution_percentage=100
scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.055,.15,.21,1);scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.8
scene.view_settings.view_transform='AgX'
m=bpy.data.materials.new('PreviewSandBed');m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.39,.39,.26,1);m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.94
bpy.ops.mesh.primitive_plane_add(size=140,location=(0,0,-.07));bpy.context.object.data.materials.append(m)
def area(name,p,target,energy,size,color):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.shape='DISK';d.size=size;d.color=color;o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('FilteredSun',(-13,-15,24),(0,0,6),3500,15,(.86,.95,1))
area('TealSideFill',(13,-7,11),(0,0,4),900,12,(.60,.87,1))
area('WarmUpperRim',(7,12,22),(0,0,7),2300,12,(1,.92,.69))
cam_d=bpy.data.cameras.new('OfflineCamera');cam=bpy.data.objects.new('OfflineCamera',cam_d);scene.collection.objects.link(cam);scene.camera=cam;cam_d.type='ORTHO';cam_d.ortho_scale=26.0
def render(n,p,target):
 cam.location=p;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();scene.render.filepath=str(BASE/'previews'/n);bpy.ops.render.render(write_still=True)
render('Sunlit_Palace_HERO_ACTUAL.png',(20,-27,18),(0,0,6.0))
render('Sunlit_Palace_APPROACH_ACTUAL.png',(3,-28,7),(0,0,6.4))
