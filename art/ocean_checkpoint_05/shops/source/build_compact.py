"""Compact dark oak candidate from exact approved editable shops, not new runtime.
Preserve all non-roof vertical avatar dimensions; 50.4% original horizontal
footprint, measured exact real art and separate future collision contract.
"""
from pathlib import Path
import bpy,sys,json,hashlib,math
from mathutils import Vector
P=Path(__file__).resolve().parents[1]
O=P.parent/'island_shop_exterior_revision'
sys.path.insert(0,str(O/'source'));import landmarks as L
A=P/'assets';R=P/'reports'
S_X=.72; S_Y=.70; Y_OFFSET=.36; Z_PIVOT=5.35; UPPER=.68
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
# Dark oak with readable warm shade variation, while keeping the original
# maritime blue trim, gold and ivory signs and actual interior display props.
PALETTE={
'Friendly_WoodLight':(.35,.175,.066),'Friendly_WoodMid':(.245,.113,.041),'Friendly_WoodShade':(.125,.051,.018),'Shop_WarmExteriorPlanks':(.25,.12,.045),
'Revised_ResRoofBase':(.16,.065,.020),'Revised_ResRoofHoney':(.28,.13,.043),'Revised_ResRoofAmber':(.225,.094,.027),'Revised_ResRoofPale':(.32,.155,.054),
'Revised_ResTrim':(.135,.053,.019),'Revised_ResGableWood':(.23,.103,.037),'Revised_ResBrace':(.105,.040,.014),'Revised_ResCreamWood':(.36,.185,.077),
'Revised_ServRoofBase':(.10,.038,.013),'Revised_ServRoofChestnut':(.18,.068,.023),'Revised_ServRoofCedar':(.22,.09,.030),'Revised_ServRoofHoney':(.255,.112,.039),
'Revised_ServTrim':(.115,.042,.014),'Revised_ServGable':(.21,.086,.029),'Revised_ServAwningWood':(.22,.091,.032),'Revised_ServAwningLight':(.265,.119,.044),'Revised_ServCopperWood':(.145,.058,.019)}
def zmap(z):return z if z<=Z_PIVOT else Z_PIVOT+(z-Z_PIVOT)*UPPER
def world_bounds(o):
 vs=[o.matrix_world@v.co for v in o.data.vertices];return [[min(p[i] for p in vs)for i in range(3)],[max(p[i] for p in vs)for i in range(3)]]

def deco_material(name,col):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*col,1);b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*col,1);b.inputs['Metallic'].default_value=0;b.inputs['Roughness'].default_value=.76;return m
def box(name,pos,size,mat,bevel=.025):
 bpy.ops.mesh.primitive_cube_add(size=1,location=pos);o=bpy.context.object;o.name=name;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mat)
 if bevel:
  q=o.modifiers.new('Tiny hand-cut oak bevel','BEVEL');q.width=min(bevel,min(size)*.36);q.segments=1;bpy.ops.object.modifier_apply(modifier=q.name)
 return o
def vial(name,pos,r,height,body,cap,lod):
 for suffix,z,rad,h,m in [('Body',pos[2]+height*.43,r,height*.86,body),('CorkCap',pos[2]+height*.94,r*.95,height*.12,cap)]:
  bpy.ops.mesh.primitive_cylinder_add(vertices=8 if lod else 12,radius=rad,depth=h,location=(pos[0],pos[1],z));o=bpy.context.object;o.name=name+'_'+suffix;o.data.materials.append(m)
def identity(key):
 # Exact compact exterior-only details. Do not obstruct central customer
 # or real NPC clear volumes. No text or humanoid invented in the asset.
 lod=key.endswith('_LOD1');wood=deco_material('CompactIdentityDarkOak',(.09,.035,.011));wood2=deco_material('CompactIdentityOakEdge',(.17,.075,.023));light=deco_material('CompactIdentityWarmCream',(.58,.44,.23));blue=deco_material('CompactIdentitySpecimenBlue',(.055,.21,.32))
 if 'Research' in key:
  # Real narrow open-sided sample niche attached flush to the outer left
  # post, before its front face. Distinct vertical sign/display silhouette.
  x=-5.02;y=4.015
  box('Research_UniqueVerticalSampleNicheBack',(x,y,3.66),(.98,.11,2.02),wood)
  for d in(-1,1):box('Research_UniqueNicheFrame',(x+d*.48,y+.145,3.66),(.11,.37,2.02),wood2)
  for z in (2.68,3.33,4.01,4.64):box('Research_UniqueActualSampleShelf',(x,y+.16,z),(1.03,.39,.115),wood2)
  box('Research_UniqueNicheCrown',(x,y+.15,4.76),(1.10,.42,.19),wood2)
  vial('Research_ExteriorSampleAmber',(x-.12,y+.25,2.76),.13,.40,light,wood,lod)
  vial('Research_ExteriorSampleTide',(x+.15,y+.25,2.76),.13,.28,blue,wood,lod)
  vial('Research_ExteriorSampleDeep',(x-.16,y+.25,3.42),.12,.43,blue,light,lod)
  vial('Research_ExteriorSamplePale',(x+.15,y+.25,3.42),.13,.30,light,wood,lod)
  box('Research_ExteriorSampleChart',(x,y+.19,4.25),(.57,.045,.30),blue,bevel=.015)
  for d,z in [(0,4.23),(.04,4.33)]:box('Research_SampleChartInkMark',(x+d,y+.217,z),(.34,.01,.035),light,0)
 else:
  # Distinct low broad workbench emphasis and real hanging wooden service
  # sign on right porch cheek. Abstract painted spanner-like service mark,
  # no functional object or mechanism.
  x=4.86;y=4.30
  for d in(-1,1):box('Services_UniqueHangingSignSupport',(x+d*.43,y,5.55),(.095,.11,.84),wood)
  box('Services_UniqueWoodServicePlaque',(x,y,4.91),(1.55,.16,1.02),wood2,.045)
  box('Services_UniquePlaqueDarkInset',(x,y+.09,4.91),(1.36,.065,.82),wood,.035)
  # Closed flat relief of a repair icon, not working hardware.
  a=box('Services_ReliefServiceMarkStem',(x-.045,y+.137,4.89),(.15,.026,.51),light,.012);a.rotation_euler.y=.55
  box('Services_ReliefServiceMarkCap',(x+.105,y+.137,5.12),(.34,.026,.13),light,.01)
  for d in(-1,1):box('Services_ReliefServiceMarkEnd',(x+.105+d*.128,y+.137,5.18),(.08,.026,.15),light,.01)
  box('Services_UniqueWideCounterApron',(0,3.43,1.17),(9.22,.10,.56),wood2,.025)
  box('Services_UniqueCounterHorizontalInlay',(0,3.493,1.19),(8.91,.025,.12),wood,.009)
 return [o.name for o in bpy.context.scene.objects if ('Unique' in o.name or 'ExteriorSample' in o.name or 'SampleChartInkMark' in o.name or 'ReliefServiceMark' in o.name)]

def build(key):
 base=O/'assets'/(key+'.blend');prev=O/'assets'/(key+'.glb')
 bpy.ops.wm.open_mainfile(filepath=str(base));sc=bpy.context.scene;bpy.context.view_layer.update()
 before=L.stat(list(sc.objects));sources={};colors={};textrows=[]
 for o in sc.objects:
  if o.type!='MESH':continue
  assert not o.modifiers,(key,o.name,'unapplied modifier')
  # Vertex-space affine horizontal shrink: counters, supports, shelving,
  # panels and structural joints align. Low vertical clearance and floor
  # elevation are unchanged. Keep original text face mostly full width.
  m=o.matrix_world.copy();inv=m.inverted();lbs=world_bounds(o)
  typ='text' if o.name.startswith('Engraved_') else 'architecture'
  center=Vector(((lbs[0][0]+lbs[1][0])/2,(lbs[0][1]+lbs[1][1])/2,(lbs[0][2]+lbs[1][2])/2))
  for v in o.data.vertices:
   p=m@v.co
   if typ=='text':
    p.x=center.x*S_X+(p.x-center.x)*.92
    p.y=p.y*S_Y+Y_OFFSET
    p.z=zmap(center.z)+(p.z-center.z)*.85
   else:
    p.x*=S_X; p.y=p.y*S_Y+Y_OFFSET;p.z=zmap(p.z)
   v.co=inv@p
  o.data.update()
  if typ=='text':textrows.append({'Name':o.name,'Before':lbs,'After':world_bounds(o)})
  if o.name in ('ShopCounterCore','WarmCountertop','KioskPaleBase','ResearchFrontSign','ServicesFrontSign'):sources[o.name]={'OldBounds':lbs,'NewBounds':world_bounds(o)}
 for m in bpy.data.materials:
  if m.name in PALETTE and m.users and m.use_nodes:
   bs=m.node_tree.nodes.get('Principled BSDF')
   if bs:
    old=list(bs.inputs['Base Color'].default_value);rgba=(*(v*.48 for v in PALETTE[m.name]),1)
    bs.inputs['Base Color'].default_value=rgba;m.diffuse_color=rgba
    colors[m.name]={'Old':old,'New':list(rgba)}
  if m.name=='Lettering' and m.users and m.use_nodes:
   bs=m.node_tree.nodes.get('Principled BSDF')
   if bs:bs.inputs['Base Color'].default_value=(.94,.80,.51,1);m.diffuse_color=(.94,.80,.51,1)
 bpy.context.view_layer.update();preIdentity=L.stat(list(sc.objects));added=identity(key);bpy.context.view_layer.update();after=L.stat(list(sc.objects))
 area=lambda q:(q['BoundsMax'][0]-q['BoundsMin'][0])*(q['BoundsMax'][1]-q['BoundsMin'][1])
 assert .5039<=area(after)/area(before)<=.5041 and before['Triangles']==preIdentity['Triangles'] and after['Triangles']>preIdentity['Triangles'],(before,after)
 assert after['BoundsMin'][2]==before['BoundsMin'][2]
 assert len(textrows)==1
 markers=[{'Name':o.name,'XYZ':list(o.matrix_world.translation)}for o in sc.objects if o.type=='EMPTY']
 assert any(x['Name']=='KioskInteract' and abs(x['XYZ'][1]-5.8)<1e-5 for x in markers)
 for im in bpy.data.images:
  if im.users:
   try: im.pack()
   except RuntimeError: pass
 out=A/(key+'.blend');bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
 L.join_batch();root=L.root_group(key.split('_LOD1')[0]);bpy.context.view_layer.update()
 counts=[]
 for o in sc.objects:
  if o.type=='MESH':o.data.calc_loop_triangles();n=len(o.data.loop_triangles);assert 0<n<20000;counts.append((o.name,n))
 glb=A/(key+'.glb');bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=False,export_extras=True,export_animations=False)
 info={'ApprovedSourceBlendSHA256':sha(base),'ApprovedSourceGLBSHA256':sha(prev),'Before':before,'After':after,'FootprintRatio':area(after)/area(before),'AreaReductionPercent':100*(1-area(after)/area(before)),'Triangles':after['Triangles'],'AddedIdentityObjects':added,'AddedIdentityTriangles':after['Triangles']-preIdentity['Triangles'],'MaximumIndividualMesh':max(n for _,n in counts),'MeshTrianglesAfterBatch':counts,'GeometryContract':sources,'EngravedText':textrows,'RetainedMarkers':markers,'DarkOakMaterialChanges':colors,'SHA256':sha(glb),'BlendSHA256':sha(out),'Bytes':glb.stat().st_size,'NativeSelected':False}
 (R/(key+'.json')).write_text(json.dumps(info,indent=2)+'\n')
 print('COMPACT_FINISH',key,after['BoundsMin'],after['BoundsMax'],info['AreaReductionPercent'],info['Triangles'],info['MaximumIndividualMesh'],flush=True)
for name in ('IslandResearchKiosk','IslandServiceKiosk'):
 for suffix in ('','_LOD1'):build(name+suffix)
