"""Material/normal-only adaptation to actual Abyss terrace reference.
Warm broad readable sandy tops, darker angular cliff sides. Does not move
any vertex, pivot, collision, existing placement or boulder asset. Apply
identically to near and accepted LOD masters after decimation.
"""
import bpy,sys
import numpy as np
from pathlib import Path
O=Path(__file__).resolve().parent.parent;lod='--lod' in sys.argv
# Protect the finished separately delivered boulder exactly, including
# original embedded material map associations. No standalone GLB rewrite.
bk=bpy.data.collections.get('07_Existing_Boulder_Replacement')
if bk:
 copies={}
 for o in bk.objects:
  for i,m in enumerate(o.data.materials):
   if not m:continue
   if m.name not in copies:
    m0=m.copy();m0.name='Boulder_Approved_'+m.name;copies[m.name]=m0
   o.data.materials[i]=copies[m.name]
pal={
 'ShelfSand':((.43,.42,.32),(.70,.66,.50)),
 'ShelfLedge':((.50,.46,.35),(.75,.69,.52)),
 'RootBed':((.31,.34,.26),(.53,.54,.40)),
 'RootLedge':((.40,.40,.29),(.63,.59,.43)),
 'DeepBed':((.13,.20,.27),(.30,.36,.42)),
 'DeepLedge':((.22,.28,.34),(.40,.46,.54)),
 'SaltSand':((.51,.48,.35),(.77,.72,.54)),
 'SaltLedge':((.56,.49,.35),(.81,.72,.53)),
}
for name,(dark,light) in pal.items():
 m=bpy.data.materials.get(name)
 if not m:raise RuntimeError(name)
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Specular IOR Level'].default_value=.18
 tex=next(n for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and n.label=='Original tileable color')
 im=tex.image;w,h=im.size;fn='TT_GEO3_'+name+'_SandCap_Color';fp=O/'textures'/(fn+'.png')
 if fp.exists():
  out=bpy.data.images.load(str(fp),check_existing=False);out.name=fn;out.pack()
 else:
  raw=np.empty(w*h*4,dtype=np.float32);im.pixels.foreach_get(raw);rgb=raw.reshape(h,w,4)[...,:3]
  luma=(rgb*np.array([.25,.55,.20],np.float32)).sum(-1)
  lo,hi=np.quantile(luma,[.04,.96]);t=np.clip((luma-lo)/(hi-lo+1e-7),0,1)
  # Keep subtle real fractured sediment patterns, broad low-poly warm color.
  t=.22+.54*t;rgb=np.array(dark,np.float32)+(np.array(light,np.float32)-np.array(dark,np.float32))*t[...,None]
  rgba=np.ascontiguousarray(np.concatenate([rgb,np.ones((h,w,1),np.float32)],-1),dtype=np.float32)
  out=bpy.data.images.new(fn,w,h,alpha=True);out.pixels.foreach_set(rgba.ravel());out.update();out.filepath_raw=str(fp);out.file_format='PNG';out.save();out.pack()
 tex.image=out
 m.diffuse_color=tuple(float(v) for v in ((np.array(dark)+np.array(light))/2))+(1.0,)
 for n in m.node_tree.nodes:
  if n.type=='NORMAL_MAP':n.inputs['Strength'].default_value=.35
# Assign *only* real upward faces to brighter sandy ledge material. Dark
# side faces remain the original detailed enamel/slate. Bed normals are
# flat (no smooth side seam creating pizza-like shadows across exact tiles).
visual=[]
for col in bpy.data.collections:
 if col.name in ('98_Preview_Only','07_Existing_Boulder_Replacement','08_ProposedCollision_Only'):continue
 for o in col.objects:
  if o.type!='MESH' or (lod and o.get('NearOnly')==True):continue
  visual.append(o)
  if o.get('Kind')=='CanonicalBedVisualOnly':
   for p in o.data.polygons:p.use_smooth=False
  elif o.get('FormationId') or o.get('Kind')=='CanonicalFloorDetailVisual' or o.get('Kind')=='CanonicalLandColumnVisualOnly':
   mats=[m.name for m in o.data.materials if m]
   ledge=next((i for i,n in enumerate(mats) if n.endswith('Ledge')),None)
   rock=next((i for i,n in enumerate(mats) if n.endswith('Rock')),None)
   if ledge is not None and rock is not None:
    for p in o.data.polygons:
     p.material_index=ledge if p.normal.z>.48 else rock
     if p.normal.z>.48:p.use_smooth=False
  o.data.update()
# Preserve exact source geometry and collider collections. Re-export visual only.
name='Full_OceanTerrain_LOD1' if lod else 'Full_OceanTerrain'
bpy.context.scene['TT_TerrainMaterialStyle']='Abyss-inspired pale sandy tops/original dark sides; actual geometry unchanged.'
bpy.ops.wm.save_as_mainfile(filepath=str(O/'exports'/(name+'.blend')))
for o in bpy.context.selected_objects:o.select_set(False)
for o in visual:o.select_set(True)
bpy.context.view_layer.objects.active=visual[0]
bpy.ops.export_scene.gltf(filepath=str(O/'exports'/(name+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_apply=False,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_image_format='AUTO',export_extras=True)
print('Sandy material pass complete',name,len(visual),'visual objects',flush=True)
