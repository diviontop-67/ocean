"""Individual actual fresh GLB rest-pose Blender previews for new source art.
No external source shape, no fake game scene, no actual native play claim."""
import bpy,sys,json,math,hashlib,struct
from pathlib import Path
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P));from build_creatures import SPEC,render
root=P.parent;args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else [];keys=args[0].split(',')if args else list(SPEC)
for sp in keys:
 s=SPEC[sp];key=s['key'];out=root/'models'/key;raw=out/(key+'.glb');dest=out/(key+'_Beauty.png');assert raw.exists()
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(raw));arms=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'];mesh=[o for o in bpy.context.scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)];assert len(arms)==1 and len(mesh)==1
 arm=arms[0];arm.animation_data.action=None
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for b in arm.pose.bones:b.matrix_basis.identity()
 for o in list(bpy.context.scene.objects):
  if o.type=='MESH'and o not in mesh:
   assert o.name.startswith('Icosphere');o.hide_render=True
 bpy.context.view_layer.update();render(s,sp,dest,arm,[],'Beauty',1)
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 q={'Family':sp,'ActualNearGLB':str(raw.relative_to(root)),'ExactNearGLBSHA256':sha(raw),'ImagePath':str(dest.relative_to(root)),'ImageSHA256':sha(dest),'ActualRawSkinCount':len(mesh),'ActualBlenderModelPreview':True,'NativeVerified':False}
 (out/(key+'_ActualPreviewProof.json')).write_text(json.dumps(q,indent=2));print('ACTUAL STARTER FISH RAW HERO',sp,sha(dest),flush=True)
