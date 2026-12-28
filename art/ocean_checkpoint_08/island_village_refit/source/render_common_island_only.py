"""Actual source-driven common island assembly preview.
Every model is a fresh imported actual GLB, repeated via exact native
WorldConfig transforms. No synthetic NPCs, no game state, no activation.
"""
import bpy,math,json,hashlib,sys
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parent.parent;ART=P.parent;BASE=ART/'island_shared/models';CHECK=ART/'checkpoint05_new_models';LAND=ART/'landmarks_and_capture/assets'
# Exact proven Blender actual triangle preview renderer (not Studio).
lib=ART/'aquarium_starter_plot/source/render_actual_bvh_preview.py'
code=lib.read_text();anchor="clean();imported('AquariumPlotPad');imported('AquariumRoom_StarterHall',(0,0,-19))";assert code.count(anchor)==1
prefix=code.split(anchor)[0]
prefix=prefix.replace("t=(-.36-o.z)/d.z","t=(-3.0-o.z)/d.z").replace("base=(.31,.48,.51)","base=(.105,.39,.49)")
# Actual model assembly uses brighter coastal ambient and soft stylized
# direct shadows. Model colors remain from imported real GLB materials.
prefix=prefix.replace("lighting=.43+.57*nd*sh+.11*fd","lighting=.54+.53*nd*sh+.10*fd")
prefix=prefix.replace("tree.ray_cast(o,d,300)","tree.ray_cast(o,d,1500)")
exec(compile(prefix,str(lib),'exec'))
# P is companion root because __file__ remains this script.
P=Path(__file__).resolve().parent.parent;ART=P.parent;BASE=ART/'island_shared/models';CHECK=ART/'checkpoint05_new_models';LAND=ART/'landmarks_and_capture/assets'
plan=json.loads((P/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text())
templates={};placed=[]
def digest(f):return hashlib.sha256(f.read_bytes()).hexdigest()
proof=json.loads((P/'reports/ISLAND_ACTUAL_FRESH_GEOMETRY_ROUTE_PROOF.json').read_text())
assert proof['PlanSHA256']==digest(P/'VILLAGE_LAYOUT_SOURCE_PLAN.json')
pinned={
 'island_village_refit/models/StormglassIslandBase.glb':proof['Models']['StormglassIslandBase']['SHA256'],
 'island_shop_compact_revision/assets/IslandResearchKiosk.glb':'8b50de5f867d624f956bb0e1c7f736380e6edbc2585e44bbf26c531061b674af',
 'island_shop_compact_revision/assets/IslandServiceKiosk.glb':'dfc2d6df5472d4dd5aa768bab329391ba79af677264e1ce4e0ebefff84eade48',
 'landmarks_and_capture/assets/AquaForgeHangar.glb':'14205ccff3144cc92fa9a774553b41ad0e8ef0bdba2f76c181c887ee8c2a87b9',
 'landmarks_and_capture/assets/LaunchDockSegment.glb':'4dcd0e102647a7e10c861e5fd7f29edf97e73865094cb2e28e96b59275faea8c',
 'island_shared/models/IslandPalm_A.glb':'fdf1e9b544e1cd9c950b096aea776fe808b4c4346cfb3789cf3e05066fc735ab',
 'island_shared/models/IslandShrub_A.glb':'4f4e9926891367769bd76421fa70774eaa177367286406d7eb6c52e4d99b460d',
 'island_shared/models/IslandLamp_A.glb':'94da874c129b51075375e1c3cf1e542337809f95d83bc4b7fc441b043033d9ba',
 'island_shared/models/IslandBench_A.glb':'0273bbe32825458100433eb5f32520b5b67ff96bb3fc63fd4b450e29c2d2e027',
 'landmarks_and_capture/assets/HarborBuoy_A.glb':'cf1d7039e39df3bdbb17958914a08f35cb47b38388033305fbe45896a6bfe1b0'}

def place(path,pos,yaw=0,scale=1,tag=None):
 path=Path(path);assert path.is_file(),path
 rel=str(path.relative_to(ART));assert rel in pinned and digest(path)==pinned[rel],('Exact selected source mismatch',rel)
 if path not in templates:
  before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update()
  new=[o for o in bpy.context.scene.objects if o not in before]
  templates[path]=[(o.data,o.matrix_world.copy(),o.name)for o in new if o.type=='MESH']
  for o in new:bpy.data.objects.remove(o,do_unlink=True)
 M=Matrix.Translation(B(pos))@Matrix.Rotation(math.radians(yaw),4,'Z')@Matrix.Scale(scale,4)
 for data,local,name in templates[path]:
  o=bpy.data.objects.new((tag or path.stem)+'_'+name,data);bpy.context.collection.objects.link(o);o.matrix_world=M@local
 placed.append({'Path':str(path.relative_to(ART)),'SHA256':digest(path),'PositionLocalRobloxXYZ':list(pos),'YawDegrees':yaw,'UniformScale':scale,'Tag':tag})
def source_block(name,pos,size,c):
 # Exact native WorldBuilder visual source primitive, not new art
 # or fabricated geometry. Local base normalized GroundY=3 to Y0.
 bpy.ops.mesh.primitive_cube_add(size=1,location=B(pos));o=bpy.context.object;o.name=name;o.dimensions=(size[0],size[2],size[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 m=bpy.data.materials.new(name);m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF')
 def lin(v):return v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4
 col=tuple(lin(v/255)for v in c);bs.inputs['Base Color'].default_value=(*col,1);m.diffuse_color=(*col,1);o.data.materials.append(m)
clean();place(P/'models/StormglassIslandBase.glb',(0,0,0),tag='OriginalHomelyIsland')
# Actual approved compact shops from immutable checkpoint, exact native transforms.
for key,x,z,yaw in plan['ShopCenters']:place(ART/'island_shop_compact_revision/assets'/(key+'.glb'),(x,0,z),yaw,tag=key)
place(LAND/'AquaForgeHangar.glb',(146,0,0),90,tag='ApprovedAquaPort')
for i in range(4):place(LAND/'LaunchDockSegment.glb',(172+i*12,0,0),90,tag='LaunchDock'+str(i))
source_block('ActualNativeHangarPeninsula',(149,-.15,0),(40,.5,36),(188,210,198))
source_block('ActualNativeLaunchApproach',(132,.12,0),(26,.26,19),(243,248,230))
for i,x in enumerate((-112,-78,-39,0,39,78,112),1):
 for z in(-102,102):
  place(BASE/'IslandPalm_A.glb',(x,0,z),math.degrees(i*.65),.9+(i%3)*.1,tag='NativePalm')
  place(BASE/'IslandShrub_A.glb',(x+3,0,z+(-2 if z>0 else 2)),0,1.2,tag='NativeShrub')
for x in(-102,-64,-25,25,64,102):
 for z in(-11.8,11.8):place(BASE/'IslandLamp_A.glb',(x,0,z),180 if z>0 else 0,tag='NativeLamp')
for z in(-8.4,8.4):place(BASE/'IslandBench_A.glb',(-104,0,z),180 if z>0 else 0,tag='NativeBench')
for x in(182,202):
 for z in(-12,12):place(LAND/'HarborBuoy_A.glb',(x,-3,z),tag='NativeHarborBuoy')
# All six canonical private plot footprints remain empty. No superseded
# aquarium room/pad/tank model appears in this building-independent
# common-space preview. Current modern gallery art will assemble separately.
bpy.context.view_layer.update()
out={'SourcePlanSHA256':digest(P/'VILLAGE_LAYOUT_SOURCE_PLAN.json'),'GeometryProofSHA256':digest(P/'reports/ISLAND_ACTUAL_FRESH_GEOMETRY_ROUTE_PROOF.json'),'ModelPlacementCount':len(placed),'ExactActualGLBPlacements':placed,'NativeSourcePreviewPrimitives':[{'Name':'HangarPeninsula','Position':[149,-.15,0],'Size':[40,.5,36]},{'Name':'LaunchApproach','Position':[132,.12,0],'Size':[26,.26,19]}],'ReservedPrivateAquariumPlots':plan['Plots'],'NoHistoricalAquariumArchitecture':True,'NativeStudioTested':False}
(P/'reports'/'ACTUAL_COMMON_ISLAND_ASSEMBLY_SOURCE_MANIFEST.json').write_text(json.dumps(out,indent=2)+'\n')
print('ACTUAL ASSEMBLY',len(placed),'asset placements',len(templates),'unique actual GLBs',flush=True)
# Actual approved AquaPort/other source roof uses embedded PBR texture.
# The fast BVH renderer samples actual UV triangle centroid color from
# each linked base-color image instead of displaying unlinked white.
# This avoids misrepresenting the approved wooden harbor roof. Preview
# lighting is intentionally simple, source asset/material untouched.
import numpy as np
def scene_textured():
 verts=[];faces=[];mats=[];images={};cache={}
 def colorspace_lin(v):return v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4
 def texture_for(bs):
  if not bs or not bs.inputs['Base Color'].is_linked:return None
  pending=[bs.inputs['Base Color'].links[0].from_node];seen=set()
  while pending:
   node=pending.pop()
   if node in seen:continue
   seen.add(node)
   if node.type=='TEX_IMAGE'and node.image:return node.image
   for n in node.inputs:
    if n.is_linked:pending.extend(link.from_node for link in n.links)
  return None
 for obj in bpy.context.scene.objects:
  if obj.type!='MESH':continue
  obj.data.calc_loop_triangles();off=len(verts);verts.extend(obj.matrix_world@v.co for v in obj.data.vertices)
  for f in obj.data.loop_triangles:
   faces.append(tuple(off+i for i in f.vertices));k=(obj.data,f.index)
   if k in cache:mats.append(cache[k]);continue
   mat=obj.data.materials[obj.data.polygons[f.polygon_index].material_index]
   bs=mat.node_tree.nodes.get('Principled BSDF')if mat.use_nodes else None
   c=tuple(bs.inputs['Base Color'].default_value)if bs else tuple(mat.diffuse_color)
   alpha=float(bs.inputs['Alpha'].default_value)if bs else c[3];rgb=c[:3]
   if 'GlassBlue'in mat.name:alpha=.23
   im=texture_for(bs)
   uv=obj.data.uv_layers.active
   if im is not None and uv is not None:
    if im not in images:
     iw,ih=im.size;buf=np.empty(iw*ih*4,dtype=np.float32);im.pixels.foreach_get(buf)
     images[im]=(iw,ih,buf.reshape((ih,iw,4)),im.colorspace_settings.name)
    iw,ih,buf,space=images[im]
    u=sum(float(uv.data[j].uv.x)for j in f.loops)/3;v=sum(float(uv.data[j].uv.y)for j in f.loops)/3
    px=buf[min(ih-1,max(0,int((v%1)*ih))),min(iw-1,max(0,int((u%1)*iw)))]
    rgb=tuple(colorspace_lin(float(ch))if space.lower()=='srgb'else float(ch)for ch in px[:3])
   value=(rgb,alpha,'LightWarm'in mat.name);cache[k]=value;mats.append(value)
 tree=BVHTree.FromPolygons(verts,faces,all_triangles=True)
 print('Actual preview textured images:',[(im.name,im.size[:])for im in images],flush=True)
 return tree,mats
cached=scene_textured()
def scene():return cached
selected=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['all']
if 'all'in selected or 'overview'in selected:render('CommonIsland_FINAL_Actual_Source_Overview',(235,205,315),(25,1,0),402,sz=(1050,690))
if 'all'in selected or 'promenade'in selected:render('CommonIsland_FINAL_Homely_Promenade',(102,5.45,-1.3),(-5,4.4,0),None,27,sz=(960,615))
if 'all'in selected or 'pergolas'in selected:
 render('CommonIsland_FINAL_West_Garden_Pergola',(-49,7.4,1.5),(-38.5,3.5,10.8),None,32,sz=(900,600))
 render('CommonIsland_FINAL_East_Shade_Garden',(50,7.0,-1.8),(37.5,3.4,-10.9),None,32,sz=(900,600))
