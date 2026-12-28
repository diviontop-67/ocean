"""Original modern exhibit model families, source-only. Apex is a real
transparent arched dry walkthrough below an elevated, unchanged Miremaw wet
prism. No fish, avatar, native asset ID, transaction, gameplay or activation
baked into exported geometry. Blender +Y forward -> Roblox -Z forward."""
import bpy,bmesh,math,json,hashlib,sys
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];TAU=2*math.pi
MATS={};ROLES={}

def mat(name,c,rough=.55,metal=0,alpha=1,emit=None):
 if name in MATS:return MATS[name]
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*c,alpha);p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal;p.inputs['Alpha'].default_value=alpha
 if alpha<1:
  if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
  if hasattr(m,'blend_method'):m.blend_method='BLEND'
  # Explicit glTF alpha, no unsupported refractive claim. Native importer
  # must separately set verified glass leaf Transparency/Material later.
 if emit:p.inputs['Emission Color'].default_value=(*emit[0],1);p.inputs['Emission Strength'].default_value=emit[1]
 MATS[name]=m;return m

def msh(name,verts,faces,m,role,weld=False):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);me.materials.append(m)
 if weld:
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
 me.validate();me.update();ROLES.setdefault(role,[]).append(o);return o

def box(name,loc,size,m,role,bevel=0,segments=1):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel:
  b=o.modifiers.new('Soft crafted corners','BEVEL');b.width=bevel;b.segments=segments;bpy.ops.object.modifier_apply(modifier=b.name)
 o.data.materials.append(m);ROLES.setdefault(role,[]).append(o);return o

def rock(name,loc,sc,m,role,lod):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if lod else 2,radius=1,location=loc);o=bpy.context.object;o.name=name
 for v in o.data.vertices:
  x,y,z=v.co;v.co.x*=sc[0]*(1+.064*math.sin(y*9.2));v.co.y*=sc[1]*(1+.083*math.cos(x*7.8));v.co.z*=sc[2];v.co.z=max(v.co.z,-loc[2]-.014)
 o.data.materials.append(m);ROLES.setdefault(role,[]).append(o)

def palette():return {
 'navy':mat('Deep_Navy_SatinStructural',(.032,.074,.118),.53,.16),
 'blue':mat('OceanBlue_CeramicAccent',(.045,.235,.37),.48,.12),
 'pearl':mat('Ivory_BrightArmor',(.72,.76,.69),.52,.08),
 'dark':mat('Graphite_Foundation',(.047,.081,.105),.68),
 'floor':mat('WarmSlate_DryWalkway',(.20,.245,.27),.72),
 'strip':mat('Luminous_AquaSafetyInlay',(.09,.50,.63),.42,.08,emit=((.14,.72,.80),.58)),
 'warm':mat('SoftWarm_InteriorGuide',(.84,.60,.27),.40,emit=((1,.61,.27),.30)),
 'glass':mat('Actual_AquaReservoir_Glass',(.36,.72,.80),.20,alpha=.14),
 'tunnel':mat('ClearTunnel_ArchedGlass',(.62,.90,.96),.14,alpha=.11),
 'water':mat('WaterSurface_TranslucentAqua',(.23,.61,.75),.23,alpha=.13),
 'under':mat('ElevatedClearWetDeck',(.47,.82,.88),.16,alpha=.075),
 'bed':mat('PaleSubstrate_MarineSand',(.40,.43,.39),.86),
 'stone':mat('NaturalDarkStone',(.12,.20,.24),.83),
 'jade':mat('MarineBasalt_Jade',(.075,.225,.21),.83)
 }

# Rounded rectangular perimeter with deterministic front/back portal cuts
# at x=+-3.78. All thin glass rings and trims use identical point order.
def perimeter(hx,hz,r,n,cut):
 p=[]
 def corner(cx,cz,a,b):
  for j in range(n+1):
   t=a+(b-a)*j/n;p.append((cx+r*math.cos(t),cz+r*math.sin(t)))
 corner(hx-r,hz-r,0,math.pi*.5);p.extend([(cut,hz),(-cut,hz)])
 corner(-hx+r,hz-r,math.pi*.5,math.pi);corner(-hx+r,-hz+r,math.pi,math.pi*1.5);p.extend([(-cut,-hz),(cut,-hz)])
 corner(hx-r,-hz+r,math.pi*1.5,TAU)
 return p

def perimeter_shell(name,hx,hz,rad,n,z0,z1,thickness,cut,m,role,portal=False):
 out=perimeter(hx,hz,rad,n,cut);inn=perimeter(hx-thickness,hz-thickness,max(.01,rad-thickness),n,cut);assert len(out)==len(inn)
 n1=len(out);verts=[];faces=[]
 # Coordinates param x, horizontal longitudinal Z, height Y in source;
 # our Blender +Y forward maps Roblox -Z via glTF, symmetry preserved.
 for y in (z0,z1):
  for seq in (out,inn):verts.extend([(x,z,y)for x,z in seq])
 ob,ib,ot,it=0,n1,n1*2,n1*3
 for i in range(n1):
  j=(i+1)%n1;a,b=out[i],out[j]
  skip=portal and abs(a[0])<=cut+1e-6 and abs(b[0])<=cut+1e-6 and abs(a[1])>=hz-1e-6 and abs(b[1]-a[1])<1e-6
  if skip:
   # Actual pane ends have true wall thickness and no center glass sheet.
   # Close each cut edge, never bridge portal.
   faces.extend([(ob+i,ot+i,it+i,ib+i),(ob+j,ib+j,it+j,ot+j)]);continue
  faces.extend([(ob+i,ob+j,ot+j,ot+i),(ib+i,it+i,it+j,ib+j),(ob+i,ib+i,ib+j,ob+j),(ot+i,ot+j,it+j,it+i)])
 # Discard no loose faces; all closed strip sections, weld true shared seams.
 return msh(name,verts,faces,m,role,weld=True)

def horizontal_slab(name,hx,hz,r,n,y0,y1,m,role):
 # Closed thin glass/deck slab with true interior transparent face; no fake
 # opaque square floor above the walkthrough. Rounded plan encloses wet box.
 seq=perimeter(hx,hz,r,n,3.78);mcount=len(seq);vv=[(x,z,y)for y in (y0,y1)for x,z in seq];ff=[tuple(range(mcount-1,-1,-1)),tuple(mcount+i for i in range(mcount))]
 for i in range(mcount):j=(i+1)%mcount;ff.append((i,j,mcount+j,mcount+i))
 return msh(name,vv,ff,m,role,weld=True)

# Exact dry aperture: vertical clear inner springline6.12, broad shallow
# arch rise.72, half-width3.35; min clear height at |x|<=2.8 >6.4.
def arch_section(radius,spring,rise,n,base):
 a=[(-radius,base),(-radius,spring)]
 for i in range(1,n):
  t=math.pi*(1-i/n);a.append((radius*math.cos(t),spring+rise*math.sin(t)))
 a.extend([(radius,spring),(radius,base)]);return a

def arch_tube(name,z0,z1,rin,spring,rise,rout,outerRise,n,m,role,base=-.02):
 inner=arch_section(rin,spring,rise,n,base);outer=arch_section(rout,spring,outerRise,n,base)
 N=len(inner);verts=[];faces=[]
 for z in (z0,z1):
  for seq in (inner,outer):verts.extend((x,z,y)for x,y in seq)
 i0,o0,i1,o1=0,N,2*N,3*N
 for j in range(N-1):
  k=j+1;faces.extend([(i0+j,i1+j,i1+k,i0+k),(o0+j,o0+k,o1+k,o1+j),(i0+j,i0+k,o0+k,o0+j),(i1+j,o1+j,o1+k,i1+k)])
 # End of arch strip at actual floor, never close whole portal.
 faces.extend([(i0,o0,o1,i1),(i0+N-1,i1+N-1,o1+N-1,o0+N-1)])
 return msh(name,verts,faces,m,role,weld=True)

def pillar(name,x,z,lod,m,role):
 # Seamless sculpted tall corner post outside exact wet X/Z prism;
 # tapered broad fins rather than repeating industrial cubes.
 prof=[(.02,.37,.46),(.34,.43,.52),(1.05,.35,.43),(6.85,.29,.39),(7.48,.37,.48),(16.85,.29,.39),(17.55,.43,.50),(17.64,.41,.49)]
 vv=[];ff=[]
 for y,rx,rz in prof:
  for j in range(8):a=TAU*j/8+math.pi/8;vv.append((x+rx*math.cos(a),z+rz*math.sin(a),y))
 for j in range(len(prof)-1):
  for i in range(8):a=j*8+i;b=j*8+(i+1)%8;ff.append((a,b,b+8,a+8))
 ff.extend([tuple(range(7,-1,-1)),tuple((len(prof)-1)*8+i for i in range(8))]);msh(name,vv,ff,m,role)

def apex(lod,m):
 n=4 if lod else 8;archN=12 if lod else 24;cut=3.78
 # Actual enclosing side and high reservoir glass. Broad curved corners, no
 # full opaque box, no glass across the centered dry portal below wet plane.
 perimeter_shell('LowerRoundGlazing',10.82,15.93,1.70,n,.23,7.40,.13,cut,m['glass'],'ReservoirGlassLower',True)
 perimeter_shell('UpperRoundGlazing',10.82,15.93,1.70,n,7.38,17.43,.13,cut,m['glass'],'ReservoirGlassUpper',False)
 horizontal_slab('RealClearElevatedWetDeck',10.64,15.71,1.52,n,7.34,7.41,m['under'],'ElevatedClearDeck')
 horizontal_slab('ActualWaterSurface',10.62,15.69,1.50,n,17.36,17.39,m['water'],'WaterSurface')
 # Base and crown perimeter outside all certified swim bounds and dry portal.
 perimeter_shell('LowerRecessedPlinth',11.12,15.98,1.82,n,-.02,.31,.54,cut,m['navy'],'OuterFrame',True)
 perimeter_shell('LowerPearlInlay',11.08,15.97,1.80,n,.32,.40,.23,cut,m['pearl'],'PearlTrim',True)
 perimeter_shell('GlassSupportContinuousTrim',11.00,15.98,1.78,n,7.23,7.49,.45,cut,m['navy'],'OuterFrame',False)
 perimeter_shell('UpperSlimAccent',11.04,15.99,1.79,n,7.49,7.57,.22,cut,m['strip'],'AquaTrim',False)
 perimeter_shell('UpperCrown',11.14,15.99,1.83,n,17.41,17.72,.49,cut,m['navy'],'OuterFrame',False)
 perimeter_shell('UpperPearlLip',11.13,15.99,1.83,n,17.64,17.73,.18,cut,m['pearl'],'PearlTrim',False)
 # The full transparent arched actual dry tunnel, two OPEN ends.
 arch_tube('ActualClearWalkthroughArch',-16,16,3.35,6.12,.72,3.51,.88,archN,m['tunnel'],'TunnelGlass')
 # Hero entrance rings and three thin spaced support rings. Actual source
 # inner aperture stays >= width5.6×height6.4. Roof never exceeds7.20.
 for i,z in enumerate((-15.74,-8.,0.,8.,15.74)):
  rim=(i in (0,4));width=.44 if rim else .20
  arch_tube('VaultFrame_%02d'%i,z-width*.5,z+width*.5,3.35,6.12,.72,3.70,1.02,archN,m['navy'],'TunnelFrames')
  if rim:
   # Deliberate thin accent outside glass, same robust clear aperture.
   arch_tube('VaultLuminousEdge_%02d'%i,z-.05,z+.05,3.52,6.12,.90,3.64,.99,archN,m['strip'],'TunnelLED')
 # Dry nonraised contiguous walkway art matches existing plot floor. No
 # stairs or wall across opening; navigation uses actual source floor.
 box('DryWalkwayArtwork',(0,0,-.018),(6.66,32.,.046),m['floor'],'DryFloor')
 for side in (-1,1):
  # Thin decorative floor guide rails outside walkable lane capsule.
  box('DryAisleInlay'+str(side),(side*3.08,0,.001),(.07,31.75,.008),m['strip'],'FloorGuidance')
  for z in (-12,-3.8,4.4,12.6):
   # Narrow side illumination above ground, outside the clear dry aperture.
   box('OuterSideIllumination', (side*3.59,z,3.76),(.10,1.36,.10),m['warm'],'SideGuide',.018,1)
  for z in (-15.18,15.18):
   box('PortalCheekSupport',(side*3.87,z,3.53),(.43,.31,7.0),m['blue'],'CheekSupports',.08,1 if lod else 2)
 # Four carved technology support piers at OUTSIDE wet prism corners.
 for x in (-10.38,10.38):
  for z in (-14.94,14.94):pillar('CornerSweep_'+str(x)+'_'+str(z),x,z,lod,m['blue'],'CornerPillars')
 # Substrate side beds and a few original low mineral contours, entirely
 # outside dry arch. No fabricated fish or catch species decoration.
 for side in (-1,1):
  box('SideBasinBed_'+str(side),(side*7.0,0,.015),(6.42,30.6,.07),m['bed'],'SideSubstrate',.028,1)
  for j,(x,z,h,sc) in enumerate([(5.2,-10,.46,(.88,.76,.46)),(8.4,-5,.62,(1.1,.75,.62)),(6.6,3,.55,(1.0,.65,.55)),(8.2,9,.73,(1.18,.85,.73)),(5.0,12,.30,(.59,.58,.30))]):
   rock('NaturalRock_%s_%02d'%(side,j),(side*x,z,h*.76),sc,m['stone']if j%2==0 else m['jade'],'SlateStone'if j%2==0 else'JadeStone',lod)
  for z in (-11.2,-2.2,7.2,12.6):
   box('OuterSubstrateLight',(side*9.75,z,.38),(.19,1.40,.15),m['strip'],'WetPerimeterLight',.035,1)
 # No exterior copy of the room label, no fake capture prop in tank.
 return {'TankId':'TankApexA','Template':'AquariumTank_Apex','ProposedRoomLocalOrigin':[0,.12,0],'OldRoomLocalOrigin':[0,.12,3.2],'ArtOuterMax':[11.25,17.80,16.0],'WetBoundsSizeRoblox':[18.9,9.5,27.4],'WetBoundsCenterTankLocal':[0,12.30,0],'WetBoundsLowerTankY':7.55,'WetBoundsUpperTankY':17.05,'WaterSurfaceTankY':17.36,'DryTunnel':{'ClearHalfWidth':3.35,'GlassInnerSpringline':6.12,'GlassInnerRise':.72,'PortalMinWidth':5.6,'PortalMinHeight':6.4,'MaximumOuterRoofTankY':7.20,'DryLongitudinalMin':-16,'DryLongitudinalMax':16,'LaneCenters':[-1.5,1.5],'DryFloorRoomTop':.10,'DryFloorArtTopTankY':.005},'GlassRoles':['ReservoirGlassLower','ReservoirGlassUpper','ElevatedClearDeck','WaterSurface','TunnelGlass'],'NoFishBaked':True,'NativeCollisionPolicy':'No full TankCollision AABB through dry tube; later source-authorized wet exclude volumes only above/side and actual segmented dry arch boundary, use exact existing room floor and physical entrance. Native material/alpha and imported visual mesh verification separate.'}

def combine(key):
 out=[]
 for role,objs in ROLES.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objs:o.select_set(True)
  bpy.context.view_layer.objects.active=objs[0]
  if len(objs)>1:bpy.ops.object.join()
  o=bpy.context.object;o.name=key+'_'+role;o.data.name=o.name+'_Mesh';bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR');bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
  mats={m.name for m in o.data.materials if m};assert len(mats)==1,(role,mats);a=o.data.materials[0];o.data.materials.clear();o.data.materials.append(a)
  for poly in o.data.polygons:poly.material_index=0
  o.data.validate(verbose=False);o.data.update();out.append(o)
 return out

def stats(key,objects,design):
 points=[];le=[]
 for o in objects:
  o.data.calc_loop_triangles();v=[tuple(o.matrix_world@x.co)for x in o.data.vertices];points.extend(v);n=len(o.data.loop_triangles);assert 0<n<20000,(o.name,n);lo=[min(p[i]for p in v)for i in range(3)];hi=[max(p[i]for p in v)for i in range(3)];m=o.data.materials[0];bs=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED')
  le.append({'Name':o.name,'Triangles':n,'Vertices':len(v),'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'Material':m.name,'Alpha':bs.inputs['Alpha'].default_value})
 lo=[min(p[i]for p in points)for i in range(3)];hi=[max(p[i]for p in points)for i in range(3)];assert max(abs(lo[0]),abs(hi[0]))<=11.25 and max(abs(lo[1]),abs(hi[1]))<=16.0001 and hi[2]<=17.8 and lo[2]>=-.12,(lo,hi)
 return {'Key':key,'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'BoundsBlender':[lo,hi],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'Triangles':sum(q['Triangles']for q in le),'MaxLeafTriangles':max(q['Triangles']for q in le),'MeshCount':len(le),'Leaves':le,'Design':design,'BlenderVersion':bpy.app.version_string}

def build(key,lod):
 global MATS,ROLES
 bpy.ops.wm.read_factory_settings(use_empty=True);MATS={};ROLES={};full=key+('_LOD1'if lod else '')
 design=apex(lod,palette());obj=combine(full);data=stats(full,obj,design);folder=ROOT/'models'/key;folder.mkdir(parents=True,exist_ok=True)
 if not lod:bpy.ops.wm.save_as_mainfile(filepath=str(folder/(key+'.blend')))
 bpy.ops.object.select_all(action='DESELECT')
 for o in obj:o.select_set(True)
 path=folder/(full+'.glb');bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False)
 data.update(SHA256=hashlib.sha256(path.read_bytes()).hexdigest(),Bytes=path.stat().st_size);(folder/(full+'_ArtistStats.json')).write_text(json.dumps(data,indent=2)+'\n');print('BUILT MODERN EXHIBIT',full,data['Triangles'],data['MaxLeafTriangles'],data['BoundsRoblox'],data['SHA256'],flush=True)
if __name__=='__main__':
 for lod in (False,True):build('AquariumTank_Apex',lod)
