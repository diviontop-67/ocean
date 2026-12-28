"""Actual visual decoration-only loadout preview, never a gameplay template.
Appends exact saved cosmetic art onto actual exact Hardpoint markers in a
temporary Blender scene. No physics/weapon mechanics or native changes."""
import bpy,sys
from pathlib import Path
from mathutils import Matrix
OUT=Path(__file__).resolve().parent.parent
a=sys.argv[sys.argv.index('--')+1:];frame,left,right=a[:3];dest=Path(a[3])
bpy.ops.wm.open_mainfile(filepath=str(OUT.parent/'submarine_fleet_stylized/delivery'/frame/(frame+'_Game.blend')))
scene=bpy.context.scene;root=bpy.data.objects['SubRoot']
for side,item in [('L',left),('R',right)]:
 cap=bpy.data.objects.get('Hardpoint_'+side+'_ProtectiveCap')
 if cap:bpy.data.objects.remove(cap,do_unlink=True)
 slot=bpy.data.objects['Hardpoint_'+side]
 source=OUT/'delivery'/item/(item+'_Game.blend')
 with bpy.data.libraries.load(str(source),link=False)as (src,dst):
  dst.objects=list(src.objects)
 loaded=[o for o in dst.objects if o]
 group=bpy.data.collections.new('ActualDecorativeSlotPreview_'+side);scene.collection.children.link(group)
 for o in loaded:group.objects.link(o)
 module=next(o for o in loaded if o.parent is None and o.name.startswith('ModuleRoot'))
 module.parent=slot;module.matrix_parent_inverse=Matrix.Identity(4);module.matrix_local=Matrix.Identity(4)
 # Exact pose/asset IDs do not change. Only actual visual attachment.
 module.name='ActualDecorativeSlotPreview_'+side+'_'+item
scene.frame_set(1);bpy.context.view_layer.update();dest.parent.mkdir(parents=True,exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=str(dest))
