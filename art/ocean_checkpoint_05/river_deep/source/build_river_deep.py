"""Original stylized River Gallery / Deep Dome and locked foundations.
Source coordinates native Roblox X/Y/Z; Blender (X,-Z,Y); no automatic
native install, imported mesh IDs, source change, or gameplay art collision.
Each family has exact pivot and shared structural near/LOD variants.
"""
from pathlib import Path
import bpy,math,bmesh,json,hashlib,sys
from mathutils import Vector,Matrix
from collections import defaultdict
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'models';REP=ROOT/'reports'
PAL={'CreamStone':'#E9DBC2','FloorSand':'#DCC6A1','TimberHoney':'#B9804B','TimberLight':'#D4AB75','TimberDark':'#734B32','OceanNavy':'#20445A','BlueTrim':'#3A75B1','GlassFrame':'#355C76','LightWarm':'#FFE3A7','Moss':'#729B55','Violet':'#7666B1','WallCream':'#F0E6D2','FloorLight':'#E6D3B2','FloorWarm':'#D5B88D','CedarRoof':'#8A593A','CedarShade':'#996844','StoneShade':'#CCB897','MossShade':'#52753C','VioletShade':'#574A87','GlassBlue':'#81C7DC','DeepGlass':'#8099C6','GlassLight':'#ADD7DB','Pewter':'#A9A8A5','Leaf':'#85A76A','Ink':'#263A40'}
def srgb(c):
 x=int(c,16)/255;return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
def B(v):return (v[0],-v[2],v[1])
def bx(v):return (v[0],v[2],v[1])
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if not m.users:bpy.data.meshes.remove(m)
 for c in list(bpy.data.curves):
  if not c.users:bpy.data.curves.remove(c)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
def mat(key):
 name='Aquarium_'+key
 if name in bpy.data.materials:return bpy.data.materials[name]
 m=bpy.data.materials.new(name);m.use_nodes=True
 c=PAL[key].lstrip('#');rgb=tuple(srgb(c[i:i+2])for i in [0,2,4])
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*rgb,1)
 bs.inputs['Roughness'].default_value=.71
 m.diffuse_color=(*rgb,1)
 if key in ('GlassBlue','DeepGlass','GlassLight'):
  bs.inputs['Base Color'].default_value=(*rgb,.31);bs.inputs['Alpha'].default_value=.31;bs.inputs['Roughness'].default_value=.24
  bs.inputs['IOR'].default_value=1.43
  try:m.surface_render_method='DITHERED'
  except:pass
  m.diffuse_color=(*rgb,.31)
 if key=='LightWarm':
  bs.inputs['Emission Color'].default_value=(*rgb,1);bs.inputs['Emission Strength'].default_value=.8
 if key=='Pewter':bs.inputs['Metallic'].default_value=.22;bs.inputs['Roughness'].default_value=.35
 return m
def mesh(name,verts,faces,material,group):
 me=bpy.data.meshes.new(name);me.from_pydata([B(v)for v in verts],[],faces);me.update()
 ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob);ob.data.materials.append(mat(material));ob['BatchGroup']=group
 # Recalculate winding for closed volumes; normal parity for flat panels authored.
 return ob
def bevel(ob,amount,segments=1):
 if amount<=0:return
 # Direct mesh-local chamfer, same source shape without repeated whole
 # scene dependency updates for every decorative beam.
 bm=bmesh.new();bm.from_mesh(ob.data)
 bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
 bmesh.ops.bevel(bm,geom=list(bm.edges),offset=amount,segments=segments,affect='EDGES',clamp_overlap=True,profile=.5)
 bm.to_mesh(ob.data);bm.free();ob.data.update()
def box(name,center,size,material,group='Structure',bev=0):
 x,y,z=center;a,b,c=[q/2 for q in size]
 vs=[(x+i*a,y+j*b,z+k*c)for i,j,k in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(3,7,6,2),(0,4,7,3),(1,2,6,5)]
 ob=mesh(name,vs,faces,material,group)
 bevel(ob,bev);return ob
def beam(name,a,b,w,material,group='Trim',depth=None,bev=0):
 A=Vector(B(a));D=Vector(B(b))-A;mid=A+D/2;q=D.to_track_quat('Z','Y')
 dx,dy,dz=w/2,(depth or w)/2,D.length/2
 vertices=[]
 for i,j,k in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]:
  v=mid+q@Vector((i*dx,j*dy,k*dz));vertices.append((v.x,v.z,-v.y))
 faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(3,7,6,2),(0,4,7,3),(1,2,6,5)]
 ob=mesh(name,vertices,faces,material,group);bevel(ob,bev);return ob
def cylinder(name,center,rad,depth,material,group='Trim',axis='Y',n=12):
 bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=rad,depth=depth,location=B(center))
 o=bpy.context.object;o.name=name
 if axis=='X':o.rotation_euler[1]=math.pi/2
 elif axis=='Z':o.rotation_euler[0]=math.pi/2
 o.data.materials.append(mat(material));o['BatchGroup']=group;return o
def prism_xz(name,x0,x1,z0,z1,y0,y1,material,group='Structure'):
 return box(name,((x0+x1)/2,(y0+y1)/2,(z0+z1)/2),(x1-x0,y1-y0,z1-z0),material,group)
def poly_extrude(name,xy,z0,z1,material,group='Structure'):
 # xy ordered native X,Y around polygon, depth along native Z.
 v=[(x,y,z)for z in(z0,z1)for x,y in xy];n=len(xy)
 faces=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
 return mesh(name,v,faces,material,group)
def panel_quad(name,quad,thick,material,group='Roof'):
 # actual closed thin panel with top quad and lower vertical offset.
 vs=list(quad)+[(x,y-thick,z)for x,y,z in quad]
 fs=[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]
 ob=mesh(name,vs,fs,material,group)
 # Recalculate closed panel normals, preserving roof surface and thickness.
 bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(ob.data);bm.free();return ob
def text(name,body,center,width,height,material,facing='Front',lod=False):
 # Text naturally faces native -Z (Blender +Y) with up +Z.
 cu=bpy.data.curves.new(name,'FONT');cu.body=body;cu.align_x='CENTER';cu.align_y='CENTER';cu.size=1.0;cu.resolution_u=1 if lod else 3;cu.extrude=0 if lod else .006;cu.bevel_depth=0
 try:cu.font=bpy.data.fonts.load('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',check_existing=True)
 except:pass
 ob=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(ob);ob.location=B(center)
 # x column -X, vertical Z, outward +Y. Other face readable inside.
 ori=Matrix(((-1,0,0),(0,0,1),(0,1,0))) if facing=='Front' else Matrix(((1,0,0),(0,0,-1),(0,1,0)))
 ob.rotation_euler=ori.to_euler();ob.data.materials.append(mat(material));bpy.context.view_layer.update()
 # Scale in original font local axes from curve bbox.
 b=ob.bound_box;ww=max(x[0]for x in b)-min(x[0]for x in b);hh=max(x[1]for x in b)-min(x[1]for x in b)
 s=min(width/max(.001,ww),height/max(.001,hh));ob.scale=(s,s,s)
 bpy.context.view_layer.objects.active=ob;ob.select_set(True);bpy.ops.object.convert(target='MESH');ob['BatchGroup']='Lettering';return ob
def floor(lod,locked=False,accent='Moss'):
 # Full seam slab; tiled top surface blocks do not rise above true .10.
 top=.08 if locked else .10
 w=20.58 if locked else 21;d=39.58 if locked else 40
 box('ContinuousFoundation',(0,(top-.03-.25)/2,0),(w,top-.03+.25,d),'CreamStone','Floor')
 nx,nz=(3,5)if lod else(5,10)
 for i in range(nx):
  for j in range(nz):
   x=-w/2+(i+.5)*w/nx;z=-d/2+(j+.5)*d/nz
   if locked:key='StoneShade' if (i==0 or i==nx-1 or j==0 or j==nz-1)else'FloorSand'
   else:key='FloorWarm' if (i==0 or i==nx-1 or j==0 or j==nz-1)else('FloorLight' if (i+2*j)%4==0 else'FloorSand')
   box('FlushFloorPanel',(x,top-.015,z),(w/nx-.012,.03,d/nz-.012),key,'Floor')
 # Floor cap is horizontally exact. Subtle color band outside tank circulation.
 if not locked:
  for s in(-1,1):box('FloorInlaidTrim',(s*9.85,.1002,0),(.072,.003,39.9),accent,'Floor')
def sidewalls(style,lod):
 ac='Moss'if style=='River'else'Violet';shade='MossShade'if style=='River'else'VioletShade'
 outer=-1 if style=='River'else 1
 xedge=10.475;face=10.3175;th=.315
 for s in(-1,1):
  x=s*face;external=s==outer
  box('ContinuousStoneSideBase',(x,.70,0),(th,1.20,39.95),'CreamStone','Wall')
  box('SharedSillTimber',(s*10.33,1.37,0),(.34,.20,39.95),'TimberDark','Trim')
  # Full wall to nominal datum; only outer side has genuinely framed glazing.
  box('LowerSidePanelBand',(x,2.295,0),(th,1.65,39.95),ac if external else'WallCream','Wall')
  box('UpperContinuousWallHead',(x,7.30,0),(th,1.0,39.95),'WallCream','Wall')
  box('WallUpperBeam',(s*10.28,7.79,0),(.38,.27,39.95),'TimberDark','Trim')
  # Broad repeated structural bays, not tiny noise. Four near panels along each wall.
  boundaries=[-19.975,-15,-10,-5,0,5,10,15,19.975]
  for j in range(len(boundaries)-1):
   z0,z1=boundaries[j],boundaries[j+1];cz=(z0+z1)/2;span=z1-z0
   if external:
    # Actual translucent glazing in full aperture, bounded shell, deep purple frame vs river sage.
    box('GlazedSideBay',(x,4.96,cz),(.075,3.75,span-.44),'GlassLight' if style=='River'else'DeepGlass','Glass')
    # True solid sill and distinct outer timber frame at top/bottom.
    for yy in (3.11,6.80):
     box('WindowHorizontalFrame',(s*10.305,yy,cz),(.34,.20,span-.33),'GlassFrame','Trim',0 if lod else .022)
    if not lod:
     box('WindowMullion',(s*10.305,4.96,cz),(.28,3.7,.12),'TimberDark','Trim',.015)
     # Restrained accent panel beneath glazing; dark timber not blue industrial box.
     box('LowerPaintedPanel',(s*10.325,2.28,cz),(.30,1.18,span-.62),shade,'Wall')
     box('LowerInsetPanelRail',(s*10.37,2.04,cz),(.06,.10,span-.81),'TimberHoney','Trim')
   else:
    box('SolidInternalSideBay',(x,4.96,cz),(th,3.75,span-.05),'WallCream','Wall')
    # Interior vertical large colored panel only above body/eye lane.
    box('HighGalleryAccent',(s*10.142,5.45,cz),(.055,1.40,span-.75),ac,'Trim')
    if not lod:
     for yy in (4.73,6.17):box('AccentPanelTrim',(s*10.093,yy,cz),(.08,.07,span-.63),'TimberLight','Trim')
    if not lod and j in(1,3,5):
     # Original room-themed reliefs on actual high interior panel. All
     # are flush with the wall, well above the avatar/corner socket volume.
     xx=s*10.045
     if style=='River':
      for sign in(-1,1):
       zz=cz+sign*.58;yy=5.44
       # Pointed leaf, coherent tapered organic silhouette.
       pts=[(xx,yy-.40,zz-sign*.24),(xx,yy-.20,zz-sign*.08),(xx,yy+.06,zz+sign*.33),(xx,yy+.40,zz+sign*.63),(xx,yy+.38,zz+sign*.16),(xx,yy+.17,zz-sign*.26),(xx,yy-.08,zz-sign*.38)]
       mesh('RiverHighBotanicalRelief',pts,[tuple(range(len(pts)))],'CreamStone','HighMotif')
     else:
      for line in range(3):
       z0=cz-1.20;yy=5.18+line*.22
       pts=[(xx,yy+.13*math.sin(k*math.pi/4),z0+k*.30)for k in range(9)]
       for a,b in zip(pts,pts[1:]):beam('DeepHighWaveRelief',a,b,.055,'CreamStone','HighMotif',.045)
   # Timber posts aligned along real segment boundaries; keep corner socket discs free.
   if j>0:
    box('SideTimberColumn',(s*10.275,4.51,z0),(.40,6.28,.26),'TimberHoney','Trim',0 if lod else .025)
  # Outer side base trim robust but no fake collision across socket.
  if not lod:
   for z in(-15,-5,5,15):
    box('ExteriorBaseDetail',(s*10.415, .74,z),(.10,.22,2.35),'StoneShade','Trim',.015)
  # Interior wall-mounted warm lamps at comfortable height, above path, not floor props.
  for z in (-12,0,12):
   if external and lod:continue
   box('SconceBracket',(s*10.02,5.8,z),(.46,.32,.38),'TimberDark','Lights',.03 if not lod else 0)
   box('SconceLantern',(s*9.78,5.79,z),(.34,.48,.37),'LightWarm','Lights',.055 if not lod else 0)
   box('SconceCap',(s*9.78,6.06,z),(.47,.12,.48),'TimberDark','Lights',0)
def facade(style,lod):
 ac='Moss'if style=='River'else'Violet';shade='MossShade'if style=='River'else'VioletShade';dc=-1.5 if style=='River'else 1.5
 # Front shared wall: true portal gap. All front elements inside face z≥-20.
 # Choose slightly more than5.6 clear gap, honor exact no-art prism.
 gap=2.88;z=-19.8175;th=.315
 for a,b in [(-10.475,dc-gap),(dc+gap,10.475)]:
  cx=(a+b)/2;w=b-a
  box('FrontStoneBase',(cx,.70,z),(w,1.20,th),'CreamStone','Wall')
  box('FrontSill',(cx,1.37,-19.827),(w,.20,.34),'TimberDark','Trim')
  box('FrontWallPanel',(cx,4.55,z),(w,6.16,th),'WallCream','Wall')
  # Broad accent bands inset high on face; no exterior door duplication.
  for yy,h in [(2.20,1.18),(5.8,.82)]:
   box('FrontAccentPanel',(cx,yy,-19.70),(w-.48,h,.05),ac,'Trim',0 if lod else .02)
  if not lod:
   for xx in (a+.20,b-.20):
    box('FrontInsetTimber',(xx,4.56,-19.78),(.17,5.85,.15),'TimberHoney','Trim',.02)
 # Above entire portal: underside≥6.43, header/label exact. Never put beam through aperture.
 box('PortalHighHeader',(dc,6.635,-19.80),(2*gap+.4,.39,.35),'TimberDark','Trim',.025 if not lod else 0)
 box('PortalWallAbove',(dc,7.78,z),(2*gap,.38,th),'WallCream','Wall')
 for s in(-1,1):
  px=dc+s*(gap+.14)
  box('PortalTimberJamb',(px,3.23,-19.81),(.28,6.26,.34),'TimberDark','Trim',.015 if not lod else 0)
 # Sign lives above head clearance, centered with true doorway. Cream lettering.
 box('EntranceSignPanel',(dc,7.21,-19.845),(2*gap,.76,.27),shade,'Trim',.025 if not lod else 0)
 text('EntranceWordmark','RIVER GALLERY'if style=='River'else'DEEP DOME',(dc,7.21,-19.987),4.95,.54,'CreamStone','Front',lod)
 # Visible rear wall is real solid fitted with high level window, no new door.
 z=19.8175
 box('RearStoneBase',(0,.70,z),(20.95,1.2,.315),'CreamStone','Wall')
 box('RearSill',(0,1.37,19.84),(20.95,.20,.34),'TimberDark','Trim')
 box('RearLowerWall',(0,2.37,z),(20.95,1.80,.315),'WallCream','Wall')
 box('RearWindowHead',(0,7.10,z),(20.95,1.38,.315),'WallCream','Wall')
 # Deep rear three oval-ish windows; River long high fenestration.
 for i in range(4):
  x=-7.5+i*5
  box('RearWindowGlass',(x,4.84,z),(4.68,3.0,.08),'GlassLight'if style=='River'else'DeepGlass','Glass')
  for yy in (3.25,6.43):box('RearWindowHorizontal',(x,yy,19.79),(4.76,.22,.34),'GlassFrame','Trim')
  for xx in (x-2.42,x+2.42):box('RearWindowVertical',(xx,4.84,19.79),(.22,3.23,.34),'TimberHoney','Trim')
  if not lod:box('RearMullion',(x,4.84,19.74),(.16,3.0,.25),'TimberDark','Trim')
 box('RearWallBeam',(0,7.79,19.80),(20.95,.27,.38),'TimberDark','Trim')
 # Single interior feature high above sightline, tasteful ocean botanical glyph geometry.
 if not lod:
  for s in(-1,1):
   box('RearGalleryPanel',(s*6.1,7.08,19.62),(3.4,.84,.13),ac,'Trim',.045)
def riverroof(lod):
 # Long raised clerestory. Shared inner edge +X flush, exposed outer edge -X max1.0.
 profiles=[(-11.35,8.22),(-10.475,8.37),(-2.72,10.28),(-2.72,10.90),(0,11.55),(2.72,10.90),(2.72,10.28),(10.475,8.37)]
 zs=[-19.975,-13.4,-6.7,0,6.7,13.4,20.93]
 # Actual dual slopes + vertical clerestory; segmented glazing.
 for zi in range(len(zs)-1):
  z0,z1=zs[zi],zs[zi+1]
  for j in range(len(profiles)-1):
   a,b=profiles[j],profiles[j+1]
   if a[0]==b[0]:
    # Actual tall monitor side glass, vertical section, bounded timber.
    x=a[0];y0=min(a[1],b[1]);y1=max(a[1],b[1])
    box('ClerestoryGlazing',(x,(y0+y1)/2,(z0+z1)/2),(.10,y1-y0,z1-z0-.20),'GlassLight','Glass')
    for yy in (y0,y1):box('ClerestoryRail',(x,yy,(z0+z1)/2),(.20,.13,z1-z0),'TimberDark','RoofTrim')
    continue
   # Top panel closed with thickness; main timber roof shades, upper monitor lighter.
   key='CedarShade' if (zi+j)%3==0 else'CedarRoof'
   if j in (3,4) and zi in(1,3):key='GlassBlue'
   panel_quad('RiverTimberRoofPlate',[(a[0],a[1],z0),(b[0],b[1],z0),(b[0],b[1],z1),(a[0],a[1],z1)],.18,key,'Roof')
  # Distinct framed transverse roof ribs. Top ribs +.05 so never lower inside room.
  if zi==0 or not lod or zi%2==0:
   for j in range(len(profiles)-1):
    a,b=profiles[j],profiles[j+1];zz=max(-19.86,z0);beam('RiverRoofStructuralRib',(min(a[0],10.34),a[1]+.05,zz),(min(b[0],10.34),b[1]+.05,zz),.15,'TimberDark','RoofTrim',.17)
 for x,y in [profiles[0],profiles[-1],profiles[4]]:
  beam('LongRoofEaveAndRidge',(min(x,10.34),y+.02,zs[0]+.10),(min(x,10.34),y+.02,zs[-1]),.23,'TimberLight','RoofTrim',.23)
 # Front and rear genuine upper gable panels, including raised monitor.
 poly=[(-10.475,7.89)]+profiles[1:]+[(10.475,7.89)]
 # For monitor top, outline above can be simple concave polygon via explicit face tessellation by exporter.
 for z,s in [(-19.94,-1),(19.94,1)]:
  poly_extrude('RiverClerestoryGable',poly,z-.025,z+.025,'WallCream','Wall')
 # Visible interior triangle/truss rhythm unifies the conservatory rather
 # than a plain empty shell. Beam underside≥7.95 across the whole tank.
 for z in ((-10.5,10.5)if lod else (-13.5,-6.7,6.7,13.5)):
  beam('RiverInteriorTieBeam',(-10.02,8.10,z),(10.02,8.10,z),.24,'TimberHoney','RoofTrim',.22,0 if lod else .015)
  for sg in(-1,1):
   beam('RiverInteriorRafter',(sg*9.95,8.17,z),(sg*2.72,9.98,z),.15,'TimberDark','RoofTrim',.16)
   beam('RiverMonitorSupport',(sg*2.72,8.2,z),(sg*2.72,10.10,z),.14,'TimberDark','RoofTrim',.13)
 # High visible gable framed horizontal beam. Keep front shared seam exactly.
 # Exposed back projection ~1.0; shared front and inner no overhang.
def deeproof(lod):
 # Original shell vault: broad central raised arc with actual segmented shell
 # rise across full tank width; faceted round profile, distinct from River.
 xs=[-10.475,-9.72,-8.55,-7.40,-5.50,-2.8,0,2.8,5.50,7.40,8.55,9.72,10.475]
 ys=[8.20,8.60,9.48,10.04,11.12,11.89,12.14,11.89,11.12,10.04,9.48,8.60,8.20]
 zs=[-19.975,-15,-9.5,-3,4.5,11.5,17.5,21.15]
 fac=[.74,.88,1,1,1,1,.93,.74]
 def hp(i,j):return 8.2+(ys[i]-8.2)*fac[j]
 for j in range(len(zs)-1):
  z0,z1=zs[j],zs[j+1]
  for i in range(len(xs)-1):
   # Glazed facets only in central bands; use roof tinted blue and real wood.
   k='CedarShade'if(i+j)%4==0 else'CedarRoof'
   if i in(3,8) and j in(1,2,3,4,5):k='DeepGlass'
   if i in(5,6)and j in(2,4):k='VioletShade'
   q=[(xs[i],hp(i,j),z0),(xs[i+1],hp(i+1,j),z0),(xs[i+1],hp(i+1,j+1),z1),(xs[i],hp(i,j+1),z1)]
   panel_quad('DeepVaultFacet',q,.20,k,'Roof')
 # Actual raised timber ribs delineate shell curvature, not cheap shape blocks.
 for j,z in enumerate(zs):
  if lod and j not in(0,3,7):continue
  # Front/outside no crossing adjacent room; beam ends stay within z.
  zz=z+.09 if j==0 else(z-.08 if j==len(zs)-1 else z)
  for i in range(len(xs)-1):beam('DeepShellSpanningRib',(max(xs[i],-10.34),hp(i,j)+.07,zz),(max(xs[i+1],-10.34),hp(i+1,j)+.07,zz),.14,'TimberDark','RoofTrim',.15)
 for i in ((0,6,12)if lod else(0,3,6,9,12)):
  for j in range(len(zs)-1):beam('DeepLengthwiseRib',(max(xs[i],-10.34),hp(i,j)+.08,zs[j]+(.10 if j==0 else 0)),(max(xs[i],-10.34),hp(i,j+1)+.08,zs[j+1]),.13,'TimberLight','RoofTrim',.14)
 # Actual closed front/rear upper facade, not open gable. At front z exact.
 for end,j in [(-19.94,0),(19.94,6)]:
  k=0 if end<0 else 6
  t=(end-zs[k])/(zs[k+1]-zs[k]);yy=lambda i:hp(i,k)*(1-t)+hp(i,k+1)*t
  xy=[(xs[0],7.89)]+[(x,yy(i))for i,x in enumerate(xs)]+[(xs[-1],7.89)]
  poly_extrude('DeepCurvedVaultEnd',xy,end-.025,end+.025,'WallCream','Wall')
  # High violet band over existing facade; safely above portal.
  box('DeepVaultAccentBand',(0,8.13,end),(19.4,.35,.10),'VioletShade','RoofTrim')
 # Visible interior curved timber ribs follow actual shell; the inner
 # rib underside over the full separate tank X/Z region remains >9.35.
 for z,j in ((-9.5,2),(11.5,5))if lod else ((-15,1),(-9.5,2),(4.5,4),(11.5,5),(17.5,6)):
  for i in range(len(xs)-1):
   a=max(-10.22,min(10.22,xs[i]));b=max(-10.22,min(10.22,xs[i+1]))
   beam('DeepInteriorVaultRib',(a,hp(i,j)-.30,z),(b,hp(i+1,j)-.30,z),.19,'TimberHoney','RoofTrim',.18,0)
 # Outward right eave allowance narrow ledge only. Inner left flush.
 beam('DeepOuterEave',(10.76,8.16,-19.86),(10.76,8.16,21.06),.25,'TimberLight','RoofTrim')
def locked(style,lod):
 ac='Moss'if style=='River'else'Violet';shade='MossShade'if style=='River'else'VioletShade';floor(lod,True,ac)
 # Low cream foundation lip only at remote sides; keep full front seam clear.
 for s in(-1,1):
  box('FoundationLongEdge',(s*10.06,.255,1.0),(.42,.35,36.9),'CreamStone','LockedStructure',0 if lod else .02)
 box('FoundationRearEdge',(0,.255,19.52),(20.15,.35,.40),'CreamStone','LockedStructure')
 # Actual distinct low construction features away from approach and entry.
 if style=='River':
  # Future long conservatory framing: distant rear timber foundation/ridge samples.
  for x in(-8.5,8.5):
   for z in(3,9,15,18):
    box('ConservatoryPier',(x,.61,z),(.84,1.06,.84),'CreamStone','LockedStructure',.06 if not lod else 0)
    box('ConservatoryShortTimber',(x,1.30,z),(.36,.54,.36),'TimberHoney','LockedTrim',.03 if not lod else 0)
   box('RearTimberStagingBeam',(x,1.66,10.5),(.38,.34,16.1),shade,'LockedTrim',.03 if not lod else 0)
  # Low orderly stacked material crates at back, no fake price or portal sign.
  for x in(-6,6):
   box('RiverStoredTimber',(x,.42,15.7),(2.65,.65,1.05),'TimberHoney','LockedTrim',.035 if not lod else 0)
   if not lod:
    box('RiverStoredTimberTop',(x,.82,15.7),(2.35,.14,.88),'TimberLight','LockedTrim',.02)
    for dx in(-.72,.72):box('RiverBundleStrap',(x+dx,.895,15.7),(.12,.07,1.09),'TimberDark','LockedTrim')
   box('RiverFoundationTimberSample',(x,.27,11.6),(1.60,.29,.80),shade,'LockedTrim',0)
 else:
  # Future shell footprint shown by low curved stone plinth pieces at back.
  pts=[(-8.8,12.0),(-7.6,15.6),(-4.6,18.0),(0,18.75),(4.6,18.0),(7.6,15.6),(8.8,12.0)]
  for a,b in zip(pts,pts[1:]):
   beam('DeepFoundationArc',(a[0],.40,a[1]),(b[0],.40,b[1]),.55,'StoneShade','LockedStructure',.55,0 if lod else .035)
  for x,z in pts[::2]:
   box('DeepShellSamplePedestal',(x,.70,z),(.92,1.08,.92),'CreamStone','LockedStructure',.04 if not lod else 0)
   box('DeepShellVioletCap',(x,1.30,z),(.75,.18,.75),shade,'LockedTrim',.03 if not lod else 0)
  # Two compact actual violet/cream staging panels, not walls enclosing lot.
  for s in(-1,1):
   box('DeepStagingSample',(s*6.5,.55,13.8),(2.10,.91,1.1),'Violet','LockedTrim',.045 if not lod else 0)
   if not lod:box('DeepStagingCap',(s*6.5,1.07,13.8),(2.18,.18,1.18),'TimberHoney','LockedTrim')
   for z in (4.2,9.0):
    box('DeepSideFoundationPier',(s*8.8,.55,z),(.84,.93,.84),'CreamStone','LockedStructure',.04 if not lod else 0)
    box('DeepPierVioletCrown',(s*8.8,1.05,z),(.70,.14,.70),shade,'LockedTrim')
def open_room(style,lod):
 ac='Moss'if style=='River'else'Violet'
 floor(lod,False,ac);sidewalls(style,lod);facade(style,lod)
 if style=='River':riverroof(lod)
 else:deeproof(lod)
def combine(key):
 # Group original meshes by semantic category (and material families remain
 # distinct) to preserve native leaf count and editable geometry, avoid per
 # trim-piece instance overhead. Actual Blender joined raw world transform.
 groups=defaultdict(list)
 for o in bpy.context.scene.objects:
  if o.type=='MESH':groups[str(o.get('BatchGroup','Structure'))].append(o)
 out=[]
 for role,obs in sorted(groups.items()):
  bpy.ops.object.select_all(action='DESELECT')
  for o in obs:o.select_set(True)
  bpy.context.view_layer.objects.active=obs[0]
  bpy.ops.object.join();o=bpy.context.object;o.name=f'{key}_{role}';o.data.name=o.name+'_Mesh'
  # Apply transform to freeze actual authored root origin per leaf, all local origin=0.
  bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
  o['BatchGroup']=role
  # Exact outward normals in all closed components.
  bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(o.data);bm.free()
  out.append(o)
 return out
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def metrics(obs):
 verts=[];meshes={}
 for o in obs:
  o.data.calc_loop_triangles();n=len(o.data.loop_triangles);meshes[o.name]=n
  verts.extend([(o.matrix_world@v.co)for v in o.data.vertices])
 xyz=[(v.x,v.z,-v.y)for v in verts];lo=[min(v[k]for v in xyz)for k in range(3)];hi=[max(v[k]for v in xyz)for k in range(3)]
 return {'Triangles':sum(meshes.values()),'Meshes':meshes,'LargestMeshTriangles':max(meshes.values()),'BoundsNativeYUp':[lo,hi]}
def build(style,islocked,lod):
 reset()
 family=('AquariumLocked_'if islocked else'AquariumRoom_')+('RiverGallery'if style=='River'else'DeepDome')
 key=family+('_LOD1'if lod else'')
 if islocked:locked(style,lod)
 else:open_room(style,lod)
 obs=combine(key)
 d=metrics(obs);print('BUILT',key,d,flush=True)
 assert d['LargestMeshTriangles']<20000
 target=900 if islocked and lod else 2000 if islocked else 4000 if lod else 12000
 d['TargetTriangles']=target;d['TargetMet']=d['Triangles']<=target
 # Genuine authored root marker empty at exact original floor origin, not
 # native asset ID, no mesh collision intent. Leaves have root world pose.
 root=bpy.data.objects.new(key,None);bpy.context.collection.objects.link(root)
 root.location=(0,0,0)
 for o in obs:o.parent=root
 # Save true editable source near & LOD (mesh batches retain material slots);
 # source script recreates individual named elements before grouping.
 bpy.context.scene.unit_settings.system='METRIC';bpy.context.preferences.filepaths.save_version=0
 f=OUT/(key+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(f))
 glb=OUT/(key+'.glb');bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',export_materials='EXPORT',export_texcoords=True,export_normals=True,export_yup=True,export_animations=False,export_extras=False)
 d.update({'Key':family,'Tier':'LOD1'if lod else'Near','NativeName':key,'File':glb.name,'Bytes':glb.stat().st_size,'SHA256':sha(glb),'EditableBlend':f.name,'EditableBlendSHA256':sha(f),'Origin':[0,0,0],'Axis':'gltf+Y_up_Roblox_local_1_stud','SourceOnly':True,'NativeVerified':False,'Activation':False})
 return d
def main():
 rows=[]
 for style in ('River','Deep'):
  for islocked in (False,True):
   for lod in(False,True):
    rows.append(build(style,islocked,lod))
 (REP/'RIVER_DEEP_ART_MANIFEST.json').write_text(json.dumps({'SchemaVersion':1,'SourceOnly':True,'NativeVerified':False,'FamilyCount':4,'VariantCount':8,'Rows':rows},indent=2)+'\n')
 print('DONE',[(r['NativeName'],r['Triangles'],r['TargetMet'])for r in rows],flush=True)
if __name__=='__main__':main()
