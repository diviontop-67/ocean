"""One actual final source exterior-campus image of the parent-reviewed
approved shell, separate purchased foundation/tile/sign inspection."""
from pathlib import Path
import bpy,sys,json,hashlib
from mathutils import Vector
P=Path(__file__).resolve().parents[1];n='ActualOrganicIslandSixUnifiedCampus_3a77c80ae2_ProofOnly';m=json.loads((P/'reports'/(n+'_MANIFEST.json')).read_text());f=P/'models'/(n+'.blend');assert hashlib.sha256(f.read_bytes()).hexdigest()==m['ActualSourceSceneSHA256'];assert m['ActualIndividuallyPurchasedFloorPartPlacements']==960 and m['ActualSeparatelyPurchasedArrivalSignParts']==12 and m['SourceActualCommonPlacementCount']==62;assert m['ActualApprovedShellProofRawSHA256IfPresent']=='3a77c80ae201bdb6e5f700994dbd8037327bb2e844402acd4211f15c2c68d2c6'
bpy.ops.wm.open_mainfile(filepath=str(f));s=bpy.context.scene
bg=s.world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.31,.57,.91,1);bg.inputs['Strength'].default_value=.75
sun=bpy.data.lights.get('SoftCoastalSun');sun.energy=2.45;sun.color=(1,.92,.77)
d=bpy.data.cameras.new('FinalActualSourceCampusCamera');o=bpy.data.objects.new('FinalActualSourceCampusCamera',d);s.collection.objects.link(o);s.camera=o;o.location=(285,-178,238);target=Vector((27,0,5));o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=385
s.render.engine='CYCLES';s.cycles.samples=36;s.cycles.use_denoising=False;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.040;s.cycles.max_bounces=4;s.cycles.diffuse_bounces=2;s.cycles.glossy_bounces=2;s.render.threads_mode='FIXED';s.render.threads=4;s.render.resolution_x=1800;s.render.resolution_y=1200;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.view_settings.view_transform='Standard';s.view_settings.look='None';s.view_settings.exposure=-.18;s.render.filepath=str(P/'previews'/'ActualOrganicIslandSixUnifiedCampus_FINAL_EXTERIOR_ART.png');bpy.ops.render.render(write_still=True)
