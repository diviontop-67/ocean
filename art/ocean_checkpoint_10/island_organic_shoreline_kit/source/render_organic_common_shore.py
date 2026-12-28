"""Actual near source scene shore-level composition, no synthetic native output."""
import bpy,sys,hashlib,json
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];f=P/'models'/'ActualOrganicCommonIslandAssembly.blend';m=json.loads((P/'reports'/'ACTUAL_ORGANIC_COMMON_ISLAND_ASSEMBLY_MANIFEST.json').read_text());assert hashlib.sha256(f.read_bytes()).hexdigest()==m['ArtistSceneSHA256'];bpy.ops.wm.open_mainfile(filepath=str(f));s=bpy.context.scene
bg=s.world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.31,.57,.91,1);bg.inputs['Strength'].default_value=.74
sun=bpy.data.lights.get('SoftCoastalSun');sun.energy=2.48;sun.color=(1,.92,.77)
d=bpy.data.cameras.new('ActualOrganicShoreReviewCamera');o=bpy.data.objects.new('ActualOrganicShoreReviewCamera',d);s.collection.objects.link(o);s.camera=o;o.location=(-133.5,68.5,8.0);target=Vector((-119.7,87.4,2.0));o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler();d.type='PERSP';d.lens=31
s.render.engine='CYCLES';s.cycles.samples=24;s.cycles.use_denoising=False;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.045;s.cycles.max_bounces=4;s.cycles.diffuse_bounces=2;s.cycles.glossy_bounces=2;s.render.threads_mode='FIXED';s.render.threads=3;s.render.resolution_x=1300;s.render.resolution_y=920;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.view_settings.view_transform='Standard';s.view_settings.look='None';s.view_settings.exposure=-.18;s.render.filepath=str(P/'previews'/'OrganicShorelineActualSource_Review.png');bpy.ops.render.render(write_still=True)
