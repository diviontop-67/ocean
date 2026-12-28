"""Original warm low-poly additive island marketplace. Uses actual prior
source route/placement plan and terrain base, no new native authority.
No synthetic merchant avatars, no baked interaction volumes or IDs."""
import bpy,sys,math,json,hashlib
from pathlib import Path
from mathutils import Vector,Matrix
from math import sin,cos,pi
P=Path(__file__).resolve().parents[1];ART=P.parent;BASE=ART/'island_village_refit';sys.path.insert(0,str(BASE/'source'));import village_mesh_lib as lib
from island_geometry_proof_lib import fresh,bvh_from_tris,yhit
import numpy as np
B=lib.B;PLAN=json.loads((P/'PUBLIC_MARKET_COMMON_PLAN.json').read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
PAL={'DarkOak':'#553721','DarkOakShade':'#3F2D22','HoneyOak':'#A87849','HoneyOakLight':'#C59A68','TimberDark':'#765236','WoodPlank':'#986C44','WoodShade':'#795032','WoodWarm':'#B38655','CreamStone':'#E6D5B6','StoneShade':'#B7AC95','MarineBlue':'#315D7D','DenimBlue':'#496C85','ClayRose':'#A65438','GardenGreen':'#54794A','WarmGold':'#CDA152','SeaTeal':'#4F8D91','OceanNavy':'#35586A','CreamLetter':'#F3DDB1','Terracotta':'#B86945','LeafDark':'#426A46','LeafGreen':'#688C4D','LeafLight':'#91AD65','PetalWhite':'#F1E1BE','PetalAmber':'#DFA747','PetalRose':'#CA7251','ClayGrey':'#7F9690','GlassJade':'#659E8B','GlassBlue':'#5E85A0','WarmLamp':'#F3D894','Slate':'#64737A','TextileCream':'#DFD1B6','TextileTeal':'#549491','TextileRust':'#B96643','PaveCream':'#E5D3AE','PaveEdge':'#BCAF90','PaveLight':'#F0DFC2'}
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);lib.M={}
 for k,h in PAL.items():
  rgb=[int(h[i:i+2],16)/255 for i in (1,3,5)];rgb=tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in rgb);m=bpy.data.materials.get('Market_'+k)or bpy.data.materials.new('Market_'+k);m.use_nodes=True;m.diffuse_color=(*rgb,1);bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(*rgb,1);bs.inputs['Metallic'].default_value=0;bs.inputs['Roughness'].default_value=.73
  if k=='WarmLamp':bs.inputs['Emission Color'].default_value=(*rgb,1);bs.inputs['Emission Strength'].default_value=.35
  lib.M[k]=m

def slab(q,g,m,points,thick=.14):
 vs=[B((p[0],p[1]-a,p[2]))for a in(0,thick)for p in points];n=len(points);ff=[tuple(range(n)),tuple(reversed(range(n,2*n)))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)];q.add(g,m,vs,ff)
def actual_gable_inset(q,g,m,points,depth=.10):
 vs=[B((p[0],p[1],p[2]+a))for a in(0,depth)for p in points];n=len(points);ff=[tuple(range(n)),tuple(reversed(range(n,2*n)))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)];q.add(g,m,vs,ff)
def flower(q,g,x,z,y,color,low=False):
 q.cyl(g,'LeafDark',(x,y+.21,z),.026,.42,6)
 # Broad organic petal forms at three local actual leaves, no textures.
 q.box(g,'LeafLight',(x-.11,y+.14,z+.04),(.30,.07,.14),.025);q.box(g,'LeafGreen',(x+.11,y+.20,z-.03),(.30,.07,.14),.025)
 n=4 if low else 5
 for j in range(n):
  a=2*pi*j/n;q.box(g,color,(x+.095*cos(a),y+.43,z+.095*sin(a)),(.15,.065,.15),.025)
 q.cyl(g,'WarmGold',(x,y+.455,z),.065,.045,8)
def planter(q,g,x,z,accent,low=False):
 q.cyl(g,'Terracotta',(x,.23,z),.32,.48,10 if low else 14);q.cyl(g,'WoodShade',(x,.46,z),.36,.13,10 if low else 14);q.cyl(g,'LeafDark',(x,.53,z),.25,.06,10)
 for j in range(3 if low else 5):
  a=2*pi*j/(3 if low else 5);flower(q,g,x+.16*cos(a),z+.16*sin(a),.51,accent,low)
def sign_text(root,sign):
 data=bpy.data.curves.new(root.name+'_SignGlyphs','FONT');data.body=sign;data.align_x='CENTER';data.align_y='CENTER';data.size=.43 if len(sign)<12 else .36;data.extrude=.007;data.bevel_depth=0;data.resolution_u=2;data.render_resolution_u=2
 o=bpy.data.objects.new(root.name+'_ActualSignText',data);bpy.context.collection.objects.link(o);o.parent=root;o.location=B((0,7.02,-1.663));o.rotation_mode='QUATERNION';o.rotation_quaternion=Matrix((Vector((-1,0,0)),Vector((0,0,1)),Vector((0,1,0)))).transposed().to_quaternion();data.materials.append(lib.M['CreamLetter']);bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.convert(target='MESH')
def roof(q,row,low):
 kind=row['RoofKind'];w=2.53;z0=-1.62;z1=4.61;eave=6.76;ridge=7.80;wood=['WoodShade','WoodPlank','WoodWarm'];n=4 if low else 7
 if kind in ('Gable','AsymmetricGable'):
  off=0 if kind=='Gable'else -.54;ht=7.78 if kind=='Gable'else 7.64
  for j in range(n):
   a=z0+(z1-z0)*j/n;b=z0+(z1-z0)*(j+1)/n
   slab(q,'RoofActualLeftSlope',wood[j%3],[(-w,eave,a),(off,ht,a),(off,ht,b),(-w,eave,b)])
   slab(q,'RoofActualRightSlope',wood[(j+1)%3],[(off,ht,a),(w,eave,a),(w,eave,b),(off,ht,b)])
  q.beam('RoofRidge','TimberDark',(off,ht+.035,z0),(off,ht+.035,z1),.16,.16)
  for z in (z0+.04,z1-.04):
   q.beam('RoofGableTrim',row['Timber'],(-w,eave,z),(off,ht,z),.20,.19);q.beam('RoofGableTrim',row['Timber'],(off,ht,z),(w,eave,z),.20,.19)
   actual_gable_inset(q,'GableActualUpperInset',row['Accent'],[(-w+.26,eave+.03,z),(off,ht-.22,z),(w-.26,eave+.03,z)],.10)
 elif kind=='LeanTo':
  for j in range(n):
   a=z0+(z1-z0)*j/n;b=z0+(z1-z0)*(j+1)/n;y=lambda z:7.38-(z-z0)/(z1-z0)*.58
   slab(q,'RoofActualWarmShed',wood[j%3],[(-w,y(a),a),(w,y(a),a),(w,y(b),b),(-w,y(b),b)])
  for x in(-w,w):q.beam('RoofShedSlopeEdge',row['Accent'],(x,7.38,z0),(x,6.80,z1),.17,.18)
 elif kind=='Hip':
  a=(0,7.72,-.40);b=(0,7.72,3.35)
  slab(q,'RoofHipFront','WoodWarm',[(-w,eave,z0),(w,eave,z0),a]);slab(q,'RoofHipBack','WoodShade',[(-w,eave,z1),b,(w,eave,z1)])
  slab(q,'RoofHipLeft','WoodPlank',[(-w,eave,z0),a,b,(-w,eave,z1)]);slab(q,'RoofHipRight','WoodWarm',[a,(w,eave,z0),(w,eave,z1),b]);q.beam('RoofActualHipRidge','TimberDark',a,b,.16,.16)
 for x in(-w,w):q.beam('RoofBroadEaveSide',row['Accent'],(x,eave,z0),(x,eave,z1),.21,.20)
 for z in(z0,z1):q.beam('RoofActualFascia',row['Timber'],(-w,eave,z),(w,eave,z),.21,.20)
 # Decorative sign is above complete source avatar column (≥6.55).
 q.box('HallSignActualAttachedTimberPlate','DarkOak',(0,7.02,-1.57),(4.42,.66,.19),.04)
 q.box('HallSignActualCreamTrim',row['Accent'],(0,6.72,-1.67),(4.35,.08,.07),.012)
def characterful_vendor_backdrop(q,row,low):
 key=row['Id'];tim=row['Timber'];accent=row['Accent'];dark='DarkOakShade' if tim=='DarkOak'else'TimberDark';light='DarkOak'if tim=='DarkOak'else'WoodPlank'
 # Real warm wood rear half-wall, not another generic pavilion pole.
 # It naturally seats into the genuine rear posts and remains a full
 # stud beyond the exact merchant standing column. Open customer front.
 q.box('VendorBackdropActualGroundedBacking',dark,(0,2.08,4.12),(4.53,4.22,.25),.045)
 for j,x in enumerate((-1.77,-.89,0,.89,1.77)):
  q.box('VendorBackdropBroadActualWoodPanel',light if j%2 else tim,(x,2.11,3.987),(.80,4.10,.16),.035)
 q.box('VendorBackdropActualDarkLowerWainscot',dark,(0,.74,3.87),(4.46,1.28,.12),.03)
 q.box('VendorBackdropActualRoleColorStripe',accent,(0,1.32,3.78),(4.35,.25,.09),.02)
 q.box('VendorBackdropActualBroadTopCrown',tim,(0,4.24,4.02),(4.68,.20,.36),.045)
 # Low rear-side wings visually frame the seller, but NEVER occupy the
 # source merchant standing or incoming approach swept volumes.
 for sy in(-1,1):
  q.box('VendorBackdropActualRearSideWing',dark,(sy*2.28,1.21,3.10),(.22,2.46,1.82),.035)
  q.box('VendorBackdropActualRearSideCap',tim,(sy*2.28,2.48,3.10),(.30,.12,1.91),.035)
  q.box('VendorBackdropActualSideAccent',accent,(sy*2.15,1.88,3.10),(.07,.24,1.70),.02)
 # Purpose-specific actual display behind each real NPC location. All
 # decorative props are authored, seated, muted solids; no fake purchasable
 # content and no depicted weapons.
 if key=='FrameDealer':
  q.box('SalesBackdropActualOceanChartFrame','DarkOak',(0,2.98,3.83),(3.78,1.55,.20),.07)
  q.box('SalesBackdropActualOceanChart','MarineBlue',(0,2.98,3.713),(3.48,1.28,.075),.035)
  # Broad original wave chart glyphs and cream panels, source labels only.
  for k,z0 in enumerate((-.24,.19)):
   for j in range(6 if low else 10):
    n=6 if low else 10;a=-1.30+2.60*j/n;b=-1.30+2.60*(j+1)/n;ya=2.98+z0+sin(a*1.8)*.12;yb=2.98+z0+sin(b*1.8)*.12
    q.beam('SalesBackdropActualSeatedChartWave','CreamLetter',(a,ya,3.670),(b,yb,3.670),.055,.055,.012)
  q.box('SalesBackdropActualChartLegend','CreamLetter',(1.03,2.53,3.669),(.66,.11,.045),.012)
  q.box('SalesBackdropActualLowerDisplayShelf',tim,(0,2.10,3.73),(4.15,.13,.59),.035)
  for j,(x,m)in enumerate(((-1.28,'MarineBlue'),(-.62,'CreamLetter'),(.0,'SeaTeal'),(.66,'WoodWarm'),(1.26,'WarmGold'))):q.box('SalesBackdropActualLedgerSpine',m,(x,2.28,3.70),(.46,.27,.43),.025)
 elif key=='FrameEngineer':
  q.box('EngineerBackdropActualFramedServiceBoard','DarkOak',(0,3.04,3.83),(3.77,1.51,.22),.055)
  q.box('EngineerBackdropActualDarkSlateWorkPanel','Slate',(0,3.04,3.70),(3.46,1.26,.08),.045)
  # Three simple abstract repair/maintenance shapes on real sign panel;
  # visual stationery only, not engineering components or instructions.
  for j,(x,col)in enumerate(((-1.1,'CreamLetter'),(0,'WoodWarm'),(1.1,'CreamLetter'))):
   q.box('EngineerBackdropActualWorkCategoryTile',col,(x,3.08,3.65),(.52,.48,.075),.055)
   q.box('EngineerBackdropActualWorkIconInset','DarkOak',(x,3.08,3.603),(.29,.09,.035),.018)
  q.box('EngineerBackdropActualStoredShelf',tim,(0,2.14,3.76),(4.18,.13,.63),.04)
  for j,x in enumerate((-1.37,-.56,.27,1.10)):
   q.box('EngineerBackdropActualClosedWorkshopBox','WoodWarm'if j%2 else'Slate',(x,2.37,3.72),(.66,.34,.50),.04)
   q.box('EngineerBackdropActualStorageStripe',accent,(x,2.36,3.454),(.47,.095,.065),.02)
 elif key=='UtilityDealer':
  q.box('UtilityBackdropActualHighStockShelf',tim,(0,3.26,3.76),(4.18,.13,.60),.04)
  for j,(x,m)in enumerate(((-1.39,'GlassBlue'),(-.73,'GlassJade'),(-.06,'WarmGold'),(.61,'ClayGrey'),(1.29,'GlassJade'))):
   hh=.42+.10*(j%3);q.cyl('UtilityBackdropActualStoredJar',m,(x,3.315+hh*.5,3.72),.23,hh,8 if low else 12);q.cyl('UtilityBackdropActualJarLid','DarkOak',(x,3.342+hh,3.72),.24,.075,8 if low else 12)
  q.box('UtilityBackdropActualGreenShelfAccent',accent,(0,3.24,3.43),(4.12,.12,.075),.02)
 elif key=='GearDealer':
  q.box('GearBackdropActualHighTextileShelf',tim,(0,3.21,3.76),(4.18,.14,.61),.04)
  for j,(x,m)in enumerate(((-1.28,'TextileCream'),(-.45,'DenimBlue'),(.40,'TextileRust'),(1.22,'TextileTeal'))):
   q.box('GearBackdropActualFoldedExplorerCloth',m,(x,3.37,3.72),(.70,.20,.51),.06)
   q.box('GearBackdropActualFoldedOuterLayer',m,(x,3.57,3.75),(.60,.21,.46),.055)
  q.box('GearBackdropActualActualBlueShelfTrim',accent,(0,3.19,3.42),(4.13,.12,.075),.02)
def booth(row,low):
 reset();q=lib.Batch();tim=row['Timber'];accent=row['Accent'];key=row['Id']
 # Real posts physically seated outside exact source merchant stand.
 for x in(-2.28,2.28):
  for z in(-1.08,3.97):
   q.box('ActualSupportPlinth','CreamStone',(x,.14,z),(.61,.34,.61),.05)
   q.box('ActualWoodPost',tim,(x,3.31,z),(.39,6.38,.39),.045)
   q.box('ActualWoodPostLowerTrim','TimberDark',(x,.46,z),(.46,.16,.46),.025)
   q.box('ActualWoodPostSeatedCap',tim,(x,6.49,z),(.57,.25,.57),.035)
   # Actual side brace runs back/outside clear stand/approach column.
   q.beam('ActualKneeBrace','TimberDark',(x,5.86,z),(x,6.58,z+(.72 if z<0 else-.72)),.16,.16)
 for x in(-2.28,2.28):q.beam('ActualSideEaveHeader',tim,(x,6.72,-1.10),(x,6.72,4.06),.26,.25)
 for z in(-1.12,4.04):q.beam('ActualHeaderBeam',tim,(-2.4,6.75,z),(2.4,6.75,z),.27,.24)
 roof(q,row,low)
 characterful_vendor_backdrop(q,row,low)
 # Rear small display counter and side pieces, deliberately behind the
 # actual NPC's 3.7×3.7 stand reserve. Existing open E-interaction remains.
 q.box('RearDisplayActualWoodenCounter',tim,(0,.64,3.35),(3.94,1.34,.94),.06)
 q.box('RearDisplayActualSeatedCounterTop','WoodWarm',(0,1.35,3.35),(4.08,.14,1.10),.05)
 q.box('RearDisplayActualAccentFrieze',accent,(0,.72,2.859),(3.68,.48,.09),.035)
 # Actual open-front role-specific decorative displays; no invented sale
 # buttons, avatar fake, gameplay objects or inaccessible stock claims.
 if key=='FrameDealer':
  for j,x in enumerate((-1.3,-.72,.68,1.30)):
   q.box('RearSalesActualLedger','TextileCream'if j%2==0 else'MarineBlue',(x,1.48,3.31),(.42,.15,.36),.02)
  q.box('RearSalesActualLedgerStand','TimberDark',(0,1.61,3.52),(.52,.43,.19),.04)
  q.box('RearSalesActualCreamFacing','CreamLetter',(0,1.63,3.411),(.42,.32,.035),.015)
  q.beam('RearSalesActualAccentBar','MarineBlue',(-2.29,2.18,3.97),(2.29,2.18,3.97),.13,.10)
 elif key=='FrameEngineer':
  for j,x in enumerate((-1.36,-.69,.02)):
   q.box('RearEngineerActualSeatedStorageBin','Slate',(x,1.66,3.38),(.54,.55,.61),.04);q.box('RearEngineerActualStorageLid','WoodWarm',(x,1.97,3.38),(.57,.10,.64),.025)
  q.box('RearEngineerActualLedger','TextileCream',(1.13,1.51,3.32),(.76,.16,.42),.02)
  q.box('RearEngineerActualSimpleLamp','TimberDark',(1.45,1.60,3.63),(.21,.45,.22),.035);q.box('RearEngineerActualWarmLampHead','WarmLamp',(1.45,1.91,3.63),(.29,.21,.28),.04)
 elif key=='UtilityDealer':
  q.box('RearUtilityActualShelf','HoneyOak',(0,2.16,3.87),(4.30,.15,.55),.035)
  for j,(x,m)in enumerate(((-1.38,'GlassJade'),(-.83,'GlassBlue'),(-.28,'GlassJade'),(.40,'ClayGrey'),(1.19,'WarmGold'))):
   h=.42+.13*(j%3);q.cyl('RearUtilityActualBenignJar',m,(x,1.41+h*.5,3.38),.19,h,8 if low else 12);q.cyl('RearUtilityActualJarLid','WoodWarm',(x,1.448+h,3.38),.205,.095,8 if low else 12)
  q.box('RearUtilityActualStorageCrate','WoodWarm',(0,2.49,3.81),(1.25,.52,.41),.05)
 else:
  q.box('RearGearActualFoldedTextileShelf','TimberDark',(0,2.15,3.87),(4.30,.15,.55),.035)
  for j,(x,m)in enumerate(((-1.27,'TextileTeal'),(-.45,'TextileCream'),(.37,'TextileRust'),(1.19,'MarineBlue'))):
   q.box('RearGearActualFoldedShoreTextile',m,(x,1.51,3.32),(.68,.20,.61),.055);q.box('RearGearActualSecondFold',m,(x,1.71,3.35),(.58,.21,.52),.05)
  q.box('RearGearActualSeatedWoodCrate','WoodWarm',(0,2.46,3.77),(1.15,.50,.39),.05)
 # Quiet greenery at rear corners, not across visitor or merchant stand.
 planter(q,'RearSeatedFlowerPlanterLeft',-2.20,3.60,'PetalAmber'if key in('FrameDealer','UtilityDealer')else'PetalRose',low)
 planter(q,'RearSeatedFlowerPlanterRight',2.20,3.64,'PetalWhite'if key!='GearDealer'else'PetalAmber',low)
 root=q.finish('PublicMerchantCanopy_'+key);sign_text(root,row['SignText']);bpy.context.view_layer.update();return root

def export(root,name):
 rows=[];pts=[]
 for o in root.children_recursive:
  if o.type=='MESH':o.data.calc_loop_triangles();tc=len(o.data.loop_triangles);assert 0<tc<20000,(o.name,tc);rows.append({'Mesh':o.name,'Triangles':tc});pts.extend(o.matrix_world@v.co for v in o.data.vertices)
 bpy.context.preferences.filepaths.save_version=0;blend=P/'models'/(name+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(blend),compress=True);g=P/'models'/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(g),export_format='GLB',export_yup=True,export_animations=False,export_apply=True,export_materials='EXPORT')
 bounds=[[min(v[i]for v in pts)for i in range(3)],[max(v[i]for v in pts)for i in range(3)]];out={'Name':name,'SourcePlanSHA256':sha(P/'PUBLIC_MARKET_COMMON_PLAN.json'),'ExactBlendSHA256':sha(blend),'ExactGLBSHA256':sha(g),'TotalTriangles':sum(r['Triangles']for r in rows),'MaximumMeshTriangles':max(r['Triangles']for r in rows),'ActualArtistBounds':bounds,'Meshes':rows,'NoRuntimeOrNativeActivation':True};(P/'reports'/(name+'_authored.json')).write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_MARKET_ART',name,out['TotalTriangles'],out['MaximumMeshTriangles'],out['ExactGLBSHA256'],flush=True)

def create_inlays(low=False):
 # Exact actual existing common terrain GLB reimport, only top visible
 # support triangles from the earlier verified shared source.
 base=BASE/'models'/(('StormglassIslandBase_LOD1'if low else'StormglassIslandBase')+'.glb');tri,_,_=fresh(base);floor=tri[(tri[:,:,1].min(axis=1)>=-.005)&(tri[:,:,1].max(axis=1)<=.066)];tree=bvh_from_tris(floor);reset();q=lib.Batch();ys=[];points=0
 def surface(x,z,nudge=.010):
  nonlocal points
  h=yhit(tree,float(x),float(z),.085,-1);assert h is not None and -.002<=h<=.066,(x,z,h);points+=1;ys.append(h+nudge);return B((x,h+nudge,z))
 rods=20 if low else 36
 for item in PLAN['FlatPublicInlays']:
  x,z=item['CenterXZ'];r=item['Radius'];color=item['Accent'];rings=(0,.58*r,.78*r,.96*r,r);mats=('PaveLight','PaveCream',color,'PaveEdge')
  for j in range(4):
   rr0,rr1=rings[j:j+2]
   for i in range(rods):
    a=2*pi*i/rods;b=2*pi*(i+1)/rods
    if rr0<1e-6:poly=[surface(x,z),surface(x+rr1*cos(a),z+rr1*sin(a)),surface(x+rr1*cos(b),z+rr1*sin(b))]
    else:poly=[surface(x+rr0*cos(a),z+rr0*sin(a)),surface(x+rr1*cos(a),z+rr1*sin(a)),surface(x+rr1*cos(b),z+rr1*sin(b)),surface(x+rr0*cos(b),z+rr0*sin(b))]
    q.add('GroundPave_'+item['Id'],mats[j],poly,[tuple(range(len(poly)))])
  # Two original flowing ocean wave marks, shallow surface art sampled
  # directly onto the actual existing support, never an obstacle.
  for j,zshift in enumerate((-.22*r,.15*r)):
   nx=12 if low else 20
   for k in range(nx):
    a=-.47*r+.94*r*k/nx;b=-.47*r+.94*r*(k+1)/nx;za=z+zshift+sin(a/r*pi*2.3)*.12*r;zb=z+zshift+sin(b/r*pi*2.3)*.12*r;w=.075*r
    poly=[surface(x+a,za-w,.020),surface(x+b,zb-w,.020),surface(x+b,zb+w,.020),surface(x+a,za+w,.020)];q.add('GroundWaveInlay',color,poly,[(0,1,2,3)])
 root=q.finish('IslandPublicPathInlays');bpy.context.view_layer.update();meta={'ExactPriorSupportGLBSHA256':sha(base),'ActualSampledTerrainSurfaceVertices':points,'MinMaxOverlayHeightRelativeGrade':[min(ys),max(ys)],'NoPhysicalAuthority':True};(P/'reports'/('PathInlayActualSurfaceSamples'+('_LOD1'if low else'')+'.json')).write_text(json.dumps(meta,indent=2)+'\n');return root
if __name__=='__main__':
 selected=sys.argv[sys.argv.index('--')+1]if '--' in sys.argv else None
 for low in(False,True):
  suffix='_LOD1'if low else''
  for row in PLAN['MarketCanopies']:
   if selected is None or selected==row['Id']:export(booth(row,low),'PublicMerchantCanopy_'+row['Id']+suffix)
  if selected is None:export(create_inlays(low),'IslandPublicPathInlays'+suffix)
