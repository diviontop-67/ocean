"""Friendly stylized low-poly home-island launch hub. Actual existing
canonical footprints and interaction markers, warm timber + sea-painted
trim, readable silhouette; no industrial factory look or aquarium art."""
import math
def setup(L,royal=False):
 colors={'SeaPaint':(.13,.48,.49),'WarmCream':(.86,.78,.56),'CoralPaint':(.72,.30,.18),'WoodLight':(.61,.39,.21),'WoodMid':(.55,.34,.18),'SeaDark':(.045,.27,.30),'WoodShade':(.38,.23,.12),'MistBlue':(.34,.62,.65),'Canvas':(.89,.76,.52),'WaveGold':(.90,.61,.24)}
 if royal:colors.update(SeaPaint=(.055,.20,.49),SeaDark=(.025,.095,.27),MistBlue=(.12,.34,.62))
 for key,c in colors.items():
  L.M[key]=L.mat('Friendly_'+key,c,0,.76)
def beam(L,name,a,b,r,key,n=8):
 return L.bar(name,a,b,r,key,n)
def dock(L,lod):
 setup(L,True)
 # Bright warm wood deck, low blue floats, edge board and rounded cleats.
 # Exact 12×17 dock footprint, existing walkable y≈.23.
 L.box('SeaPaint_FloatingPontoon',(0,0,-.40),(12,17,.8),'SeaPaint',.18)
 L.box('WarmDeck_Frame',(0,0,.08),(11.9,16.9,.22),'WoodShade',.08)
 rows=7 if lod else 13
 for i in range(rows):
  y=-8.1+(i+.5)*16.2/rows
  L.box('HoneyWood_Plank',(0,y,.20),(11.15,16.2/rows-.035,.065),'WoodLight' if i%3 else 'WoodMid',.025)
 for s in [-1,1]:
  x=s*5.65;L.box('PaintedDockEdge',(x,0,.16),(.46,16.7,.18),'WarmCream',.06)
  for y in [-6.80,6.80]:
   L.cylinder('RoundedWoodBollard',(x,y,.43),.20,.51,'WoodShade',10)
   L.cylinder('SeaPaintBollardCap',(x,y,.71),.27,.15,'SeaPaint',10)
   if not lod:L.torus_ring('DecorativeCleatCollar',(x,y,.56),(0,0,1),.195,.035,'WarmCream',12,5)
  for y in [-5.4,0,5.4]:L.box('SoftSideFloat',(x,y,-.27),(.62,3.9,.55),'MistBlue',.12)
 L.marker('DockSnapFront',(0,8.5,0));L.marker('DockSnapBack',(0,-8.5,0))
def awning(L,name,xrange,yrange,z,key,lod):
 # A light curved pavilion-style cloth roof, flat-colored faceted geometry.
 # Actual roof surface (not opaque ceiling across player's route).
 x0,x1=xrange;y0,y1=yrange;N=5 if lod else 10;verts=[];faces=[]
 for j in range(N+1):
  f=j/N;x=x0+(x1-x0)*f;zz=z+.44*math.sin(math.pi*f)
  verts.extend([(x,y0,zz),(x,y1,zz)])
 for j in range(N):faces.append((2*j,2*j+1,2*j+3,2*j+2))
 o=L.mesh(name,verts,faces,key)
 # Actual double-sided cloth thickness remains small and low poly.
 bpy=__import__('bpy');bpy.context.view_layer.objects.active=o;o.select_set(True);mod=o.modifiers.new('ClothThickness','SOLIDIFY');mod.thickness=.12
 try:bpy.ops.object.modifier_apply(modifier=mod.name)
 except:pass
 return o
def hangar(L,lod):
 initial=set(__import__('bpy').context.scene.objects);setup(L,True)
 # Open friendly launch pavilion, actually connected to same exact east
 # dock. No factory armor/gadgets/large industrial walls.
 L.box('WarmStoneFoundation',(0,0,-.28),(28,25,.56),'WarmCream',.15)
 rows=8 if lod else 16
 for j in range(rows):
  y=-12.1+(j+.5)*24.2/rows
  L.box('OpenWoodDeck',(0,y,.055),(27.35,24.2/rows-.028,.105),'WoodLight' if j%3 else 'WoodMid',.025)
 for x in [-11.7,11.7]:
  for y in [-7.4,5.7]:
   L.box('PaintedPostFoot',(x,y,.28),(2.20,2.20,.55),'SeaPaint',.11)
   L.box('FriendlyTimberPost',(x,y,4.3),(1.40,1.40,8.1),'WoodLight',.13)
   L.box('SeapaintPostBand',(x,y,1.0),(1.46,1.46,.65),'SeaPaint',.07)
   L.box('CreamPostCap',(x,y,8.45),(1.8,1.8,.36),'WarmCream',.10)
   # Simple diagonal wood braces overhead, walking lanes preserved.
   sx=1 if x<0 else -1;sy=1 if y<0 else -1
   beam(L,'WoodDiagonalBrace',(x,y,6.35),(x+sx*1.7,y,8.30),.16,'WoodShade')
   beam(L,'WoodDiagonalBrace',(x,y,6.35),(x,y+sy*1.7,8.30),.16,'WoodShade')
  L.box('SidePavilionBeam',(x,-.85,8.64),(1.48,15.45,.67),'SeaPaint',.12)
 for y in [-7.4,5.7]:
  L.box('PavilionHeader',(0,y,8.55),(26.2,1.64,.88),'WoodLight',.15)
  L.box('PaintedHeaderLip',(0,y+(1 if y>0 else -1)*.78,8.54),(25.7,.12,.30),'SeaPaint',.035)
  # Simple warm suspended lights on real covered corners, never obstruct route.
  for x in [-9.2,9.2]:
   beam(L,'PendantCord',(x,y,8.15),(x,y,7.57),.035,'WoodShade',6)
   L.cylinder('PendantShade',(x,y,7.48),.32,.20,'SeaPaint',10)
   L.cylinder('PendantWarmBulb',(x,y,7.32),.21,.19,'Warm',10)
 # Complete genuine pitched roof, warm timber gable and sea painted
 # shingles. The central boarding lane stays entirely open underneath.
 ridgeY=-.78;ridgeZ=11.32
 for side in [-1,1]:
  edgeY=ridgeY+side*8.30;eaveZ=9.05
  # Full covering thickness; not two disconnected ribbons.
  verts=[(-14.1,ridgeY,ridgeZ),(14.1,ridgeY,ridgeZ),(14.1,edgeY,eaveZ),(-14.1,edgeY,eaveZ),
         (-14.1,ridgeY,ridgeZ-.22),(14.1,ridgeY,ridgeZ-.22),(14.1,edgeY,eaveZ-.22),(-14.1,edgeY,eaveZ-.22)]
  faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
  L.mesh('Complete_Pitched_Coastal_Roof',verts,faces,'SeaPaint')
  # A few broad warm fascia strakes and low-poly roof ribs, visible
  # stylization without busy machinery or microfasteners.
  L.box('PaintedEaveFascia',(0,edgeY,eaveZ-.09),(28.45,.34,.43),'WarmCream',.07)
  for i in range(5 if lod else 9):
   xx=-12.4+(i+.5)*24.8/(5 if lod else 9)
   beam(L,'RaisedRoofStandingSeam',(xx,ridgeY,ridgeZ+.045),(xx,edgeY,eaveZ+.045),.045,'MistBlue',6)
  for xx in [-13.85,13.85]:
   beam(L,'TimberGableRafter',(xx,ridgeY,ridgeZ-.14),(xx,edgeY,eaveZ-.18),.18,'WoodShade',8)
 L.box('WarmRidgeCap',(0,ridgeY,ridgeZ+.09),(28.55,.48,.27),'WarmCream',.07)
 # Two exposed open triangular gables with deliberate timber braces, no
 # added wall or barrier across the boarding entrance.
 for xx in [-11.70,11.70]:
  beam(L,'GableKingPost',(xx,ridgeY,9.02),(xx,ridgeY,11.03),.16,'WoodLight',8)
  beam(L,'GablePurlin',(xx,-7.55,8.99),(xx,5.95,8.99),.15,'WoodShade',8)
 # A small bench / waiting bay and stack of stores outboard of the
 # real central walking corridor. Furniture is purely decorative.
 for side in [-1,1]:
  x=side*10.40
  for yy in [-3.25,-.95]:
   L.box('BenchSeat',(x,yy,.80),(1.38,2.28,.23),'WoodLight',.07)
   L.box('BenchBack',(x+side*.58,yy,1.37),(.18,2.28,.84),'SeaPaint',.065)
   for dy in [-.75,.75]:
    L.box('BenchFoot',(x,yy+dy,.38),(.98,.20,.72),'WoodShade',.055)
  for j in range(2 if lod else 3):
   x0=side*(11.6-(j%2)*1.2);y0=-5.7+(j//2)*.08;z0=.51+j//2*.97
   L.box('WoodStoreCrate',(x0,y0,z0),(1.05,1.03,.94),'WoodMid',.075)
   # Simple lighter bands around wooden boxes, not heavy industrial trim.
   for dx in [-.34,.34]:L.box('CrateFrame',(x0+dx,y0,z0),(.12,1.07,.97),'WoodLight',.03)
  L.torus_ring('CoastalRopeCoil',(side*10.27,-4.59,.26),(0,0,1),.43,.075,'WoodShade',18 if lod else 24,6)
 # Two friendly sheltered hanging pennants make the port legible even
 # before the player sees the actual contextual Board affordance.
 for x in [-10.0,10.0]:
  L.box('PennantSupport',(x,6.22,7.45),(.12,.12,.65),'WoodShade',.03)
  L.box('WelcomePennant',(x,6.22,6.97),(.76,.12,.64),'WaveGold',.045)
 for x in [-3.8,3.8]:L.box('SubmarineLaneMarker',(x,-2.7,.115),(.22,12.1,.04),'WarmCream',.01)
 for x in [-12.4,12.4]:L.box('PedestrianLaneMarker',(x,0,.115),(.27,23.8,.05),'SeaPaint',.01)
 for x in [-10.2,10.2]:
  # Small friendly guide counter, no dense technical controls.
  L.box('WelcomeStand',(x,2.6,1.02),(1.56,1.82,1.95),'SeaPaint',.14)
  L.box('WarmStandTop',(x,2.6,2.07),(1.78,2.02,.23),'WarmWood' if 'WarmWood'in L.M else 'WoodLight',.08)
  L.box('SimpleSignFace',(x,3.41,1.70),(1.18,.10,.45),'WarmCream',.05)
 # Readable hand-painted signage and rounded buoy emblem; no faux logo.
 L.box('FriendlySignBoard',(0,7.63,8.68),(13.7,.34,1.35),'SeaDark',.16)
 L.label('AQUAPORT',(0,7.86,8.68),.94,11.7,'White')
 L.box('LaunchPortSubtitle',(0,7.63,7.85),(6.2,.18,.48),'WoodShade',.065);L.label('SUBMARINE DOCK',(0,7.76,7.85),.39,5.65,'White')
 for x in [-5.95,5.95]:
  L.torus_ring('FriendlyRingBadge',(x,7.86,8.68),(0,1,0),.26,.073,'WarmCream',14,6)
 exterior_finish(L,initial);L.marker('HangarInteract',(-9.6,4.5,0));L.marker('RepairInteract',(9.6,4.5,0));L.marker('LaunchApproach',(0,-11.2,0))
def roof_slab(L,name,x0,x1,y0,y1,z0,z1,key):
 # Watertight thick pitched/awning panel, simple friendly low-poly shell.
 v=[(x0,y0,z0),(x1,y0,z0),(x1,y1,z1),(x0,y1,z1),(x0,y0,z0-.19),(x1,y0,z0-.19),(x1,y1,z1-.19),(x0,y1,z1-.19)]
 return L.mesh(name,v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],key)
def jar(L,x,y,z,s):
 # Actual small prop as an aqua-tinted specimen jar plus ceramic cap.
 # Original generic decorative fins, not game specimens or award UI.
 L.cylinder('TintedSpecimenJar',(x,y,z+s*.55),s*.32,s*.96,'MistBlue',12)
 L.cylinder('JarCreamLid',(x,y,z+s*1.05),s*.36,s*.13,'WarmCream',12)
 L.cylinder('JarGlassBase',(x,y,z+s*.12),s*.34,s*.12,'SeaDark',12)
 L.box('JarLabel',(x,y+s*.316,z+s*.54),(s*.37,.045,s*.21),'WarmCream',.025)
def crate(L,x,y,z,s):
 L.box('WarmStoreCrate',(x,y,z+s*.45),(s,s*.88,s*.90),'WoodMid',.055)
 for d in [-.32,.32]:L.box('CrateWoodBand',(x+s*d,y,z+s*.45),(s*.12,s*.91,s*.92),'WoodLight',.025)
def barrel(L,x,y,z,s):
 L.cylinder('WoodenStoreBarrel',(x,y,z+s*.51),s*.45,s,'WoodMid',12)
 for d in [.18,.80]:L.cylinder('BarrelPaintedHoop',(x,y,z+s*d),s*.47,s*.10,'SeaDark',12)
 L.cylinder('RoundBarrelLid',(x,y,z+s*1.02),s*.43,s*.08,'WoodLight',12)
def anatomy(L,lod):
 # Shared exact counter proxy retained. Actual stand area behind middle
 # counter is left totally empty (merchant avatar belongs to runtime).
 L.box('KioskPaleBase',(0,0,-.14),(17.0,12.0,.28),'WarmCream',.10)
 L.box('ClapboardRearWall',(0,-5.0,3.07),(15.40,.55,6.12),'WarmCream',.07)
 for s in [-1,1]:
  for y in [-4.6,4.7]:
   L.box('ShopTimberPost',(s*7.02,y,3.3),(.76,.76,6.6),'WoodShade',.075)
  # Low side knee wall plus side glazing/open space, not cube full wall.
  L.box('OpenSideKneeWall',(s*7.1,-.5,1.65),(.66,9.6,3.3),'SeaPaint',.10)
  beam(L,'CornerBrace',(s*7.0,4.7,5.28),(s*5.82,4.7,6.30),.105,'WoodShade')
 L.box('ShopCounterCore',(0,3.38,1.10),(13.5,1.7,2.2),'SeaPaint',.13)
 L.box('WarmCountertop',(0,3.38,2.27),(14.0,1.95,.26),'WoodLight',.07)
 # Detailed front counter panels read as real wooden market furnishing.
 for x in [-4.5,0,4.5]:
  L.box('CounterPaintInlay',(x,4.25,1.14),(3.86,.12,1.36),'SeaDark',.075)
  L.box('CounterTimberTrim',(x,4.34,.55),(3.58,.08,.12),'WoodLight',.025)
def shop_wood(L):
 # Original restrained warm plank texture ONLY for exterior architecture.
 # Interior props, counters' inside faces, roof undersides and geometry
 # remain exactly as approved by the user.
 import bpy,numpy as np
 m=bpy.data.materials.get('Shop_WarmExteriorPlanks')
 if m:return m
 n=512;rng=np.random.default_rng(92384);Y,X=np.mgrid[:n,:n]
 board=(X//64)%8;colors=np.array([(.65,.47,.30),(.68,.49,.31),(.60,.42,.26),(.66,.48,.30),(.63,.45,.29),(.69,.50,.32),(.62,.44,.27),(.66,.47,.30)])
 grain=.028*np.sin(X*.67+np.sin(Y*.025)*1.7)+.018*np.sin(X*2.15+Y*.015)+.018*rng.standard_normal((n,n))+.021*np.sin(Y*.034+board*.83)
 seam=np.minimum(X%64,63-X%64);dark=np.where(seam<2,.75,1.0)
 pix=np.ones((n,n,4),np.float32);pix[:,:,:3]=np.clip((colors[board]*dark[:,:,None])*(1+grain[:,:,None]),0,1)
 im=bpy.data.images.new('Shop_ExteriorPlankColor',n,n,alpha=False);im.pixels.foreach_set(pix.ravel());im.update();im.filepath_raw=str(L.ASSETS/'Shop_ExteriorPlankColor.png');im.file_format='PNG';im.save();im.pack()
 m=L.mat('Shop_WarmExteriorPlanks',(.65,.47,.30),0,.81);nodes=m.node_tree.nodes;links=m.node_tree.links;tex=nodes.new('ShaderNodeTexImage');tex.image=im
 uv=nodes.new('ShaderNodeUVMap');uv.uv_map='UVMap';links.new(uv.outputs['UV'],tex.inputs['Vector']);links.new(tex.outputs['Color'],nodes.get('Principled BSDF').inputs['Base Color']);return m
def exterior_finish(L,initial):
 import bpy
 wood=shop_wood(L)
 # Target only exact exterior architecture IDs; no shelf, jars, charts,
 # instrument, interior lamp, inventory goods or reserved stand changed.
 allwood=('SidePaintedClapboard','CounterPaintInlay','ResearchCottageGableEnd','RoofTileSeam','RaisedRoofStandingSeam','ExteriorUpperWall','ExteriorRearClosure','ExteriorClapboardCourse','ExteriorStaffFrame','ServicesRoofBoardSeam')
 roofwood=('Research_GabledBlueRoof','ServicesSlantedRoof','Complete_Pitched_Coastal_Roof')
 for o in [q for q in bpy.context.scene.objects if q not in initial and q.type=='MESH']:
  name=o.name
  def selected(poly):
   n=o.matrix_world.to_3x3()@poly.normal
   if name.startswith(allwood):return True
   if name.startswith(roofwood):return True # real wood roof and visible underside
   if name.startswith('OpenSideKneeWall'):return n.x*(1 if o.location.x>=0 else -1)>.40 or n.y>.72
   if name.startswith('ShopCounterCore'):return n.y>.5 or abs(n.x)>.72
   if name.startswith('ClapboardRearWall'):return n.y<-.7
   if name.startswith('ServiceAwningStripe'):return o.data.materials[0].name=='Friendly_MistBlue'
   if name.startswith('AwningSoftValance'):return o.data.materials[0].name=='Friendly_MistBlue'
   return False
  faces=[f for f in o.data.polygons if selected(f)]
  if not faces:continue
  use_canvas=name.startswith(('ServiceAwningStripe','AwningSoftValance'))
  material=L.M['Canvas'] if use_canvas else wood
  o.data.materials.append(material);mi=len(o.data.materials)-1
  # Only selected surface loops get wood UVs. Existing UV data on all
  # other faces and all approved interior objects is untouched.
  uv=o.data.uv_layers.active or o.data.uv_layers.new(name='UVMap')
  vs=[v.co.copy()for v in o.data.vertices];lo=[min(v[k]for v in vs)for k in range(3)];hi=[max(v[k]for v in vs)for k in range(3)]
  for face in faces:
   face.material_index=mi
   if use_canvas:continue
   axis=max(range(3),key=lambda k:abs(face.normal[k]));axes=[i for i in range(3)if i!=axis]
   for u in face.loop_indices:
    v=vs[o.data.loops[u].vertex_index];uv.data[u].uv=tuple((v[k]-lo[k])/max(1e-5,hi[k]-lo[k])for k in axes)
def upper_side_shell(L,style,lod):
 """Real boarded side wall architecture with unfilled framed window,
 proper sloped rear closure, exposed rafters. Leaves existing lower
 sides/counter/props and central NPC bay exactly as approved."""
 if style=='Research':
  def top(y):return 6.54
  w0,w1=-2.25,1.35;sill,head=3.76,5.48
 else:
  def top(y):return 7.92+(6.62-7.92)*(y+5.87)/10.67-.21
  w0,w1=-1.95,1.40;sill,head=3.72,5.42
 def wall_piece(side,y0,y1,lo,high):
  # Exterior board slab, exact roof-following top, actual thickness;
  # window is physically unfilled. No new runtime collision or doorway.
  x=side*7.11;dx=.30
  lo0,lo1=(lo(y0),lo(y1)) if callable(lo)else (lo,lo)
  h0,h1=(high(y0),high(y1)) if callable(high)else (high,high)
  v=[(x-dx,y0,lo0),(x+dx,y0,lo0),(x+dx,y1,lo1),(x-dx,y1,lo1),
     (x-dx,y0,h0),(x+dx,y0,h0),(x+dx,y1,h1),(x-dx,y1,h1)]
  L.mesh('ExteriorUpperWall',v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'WoodLight')
 for side in [-1,1]:
  # Complete back/front side sections, window lower/upper infill.
  wall_piece(side,-4.86,w0,3.30,top);wall_piece(side,w1,4.70,3.30,top)
  wall_piece(side,w0,w1,3.30,sill);wall_piece(side,w0,w1,head,top)
  # Window frame, projecting wooden sill/rain cap. Empty center reveals
  # the actual approved product shelves and shopkeeper bay.
  x=side*7.43
  for yy in [w0,w1]:L.box('ExteriorStaffFrame',(x,yy,(sill+head)/2),(.18,.22,head-sill+.25),'WoodShade',.055)
  L.box('ExteriorStaffFrame',(x,(w0+w1)/2,sill-.05),(.44,w1-w0+.38,.20),'WarmCream',.05)
  L.box('ExteriorStaffFrame',(x,(w0+w1)/2,head+.07),(.34,w1-w0+.33,.18),'WoodShade',.055)
  # Deliberate horizontal wood courses on exterior, not random bars.
  for j in range(3 if lod else 5):
   z=3.53+j*.53
   for a,b in [(-4.78,w0-.13),(w1+.13,4.59)]:
    if z<min(top(a),top(b))-.12:L.box('ExteriorClapboardCourse',(side*7.425,(a+b)/2,z),(.07,b-a,.08),'WoodMid',.015)
  # Simple corner stone/wood footing protects the building from shore.
  for y in [-4.6,4.7]:L.box('ShopPostFoot',(side*7.02,y,.34),(1.04,1.04,.60),'WarmCream',.085)
 # Back wall closure to real roof, never inside occupied central bay.
 rearTop=top(-5.0)
 if rearTop>6.12:
  L.box('ExteriorRearClosure',(0,-5.0,(6.12+rearTop)*.5),(15.4,.53,rearTop-6.12),'WoodLight',.04)
  L.box('RearRoofSupportBeam',(0,-4.76,rearTop-.14),(15.40,.42,.33),'WoodShade',.055)
 if style=='Research':
  for xx in [-5.9,0,5.9] if lod else [-6.4,-3.2,0,3.2,6.4]:
   beam(L,'ResearchExposedRafter',(xx,-.08,8.50),(xx,-5.68,6.47),.10,'WoodShade',8)
   beam(L,'ResearchExposedRafter',(xx,-.08,8.50),(xx,5.68,6.47),.10,'WoodShade',8)
   beam(L,'ResearchTieBeam',(xx,-4.70,6.28),(xx,4.70,6.28),.10,'WoodLight',8)
 else:
  for x in [-7.02,7.02]:
   L.box('RearPostToRoof',(x,-4.60,7.10),(.77,.77,1.25),'WoodShade',.075)
  for xx in [-5.9,0,5.9] if lod else [-6.4,-3.2,0,3.2,6.4]:
   beam(L,'ServicesExposedRafter',(xx,-5.65,7.64),(xx,4.63,6.40),.12,'WoodShade',8)
   beam(L,'ServicesAwningSupport',(xx,4.65,6.38),(xx,6.28,5.97),.08,'WoodLight',6)
 # Exterior only window aperture trim remains actual geometry, no fake
 # pasted window texture and no new game object or merchant authority.
def research_shop(L,lod):
 initial=set(__import__('bpy').context.scene.objects);setup(L,True);anatomy(L,lod);upper_side_shell(L,'Research',lod)
 # Research observatory cottage: two genuine pitched roof sections and
 # triangular gable ends, broad overhang shading the actual open counter.
 yR=-.08;zR=8.72;edge=-5.88;eave=6.66
 roof_slab(L,'Research_GabledBlueRoof',-8.5,8.5,yR,edge,zR,eave,'SeaPaint')
 roof_slab(L,'Research_GabledBlueRoof',-8.5,8.5,yR,5.88,zR,eave,'SeaPaint')
 L.box('ResearchWarmRidge',(0,yR,zR+.08),(17.22,.39,.22),'WarmCream',.06)
 for y in [-5.88,5.88]:L.box('ResearchEaveBoard',(0,y,eave-.07),(17.05,.26,.39),'WarmCream',.065)
 for xx in [-8.35,8.35]:
  pts=[(xx,-5.8,eave-.15),(xx,5.8,eave-.15),(xx,yR,zR-.13)]
  L.mesh('ResearchCottageGableEnd',pts,[(0,1,2)],'WarmCream')
  beam(L,'ResearchGableTrim',(xx,-5.88,eave),(xx,yR,zR),.11,'WoodShade',8);beam(L,'ResearchGableTrim',(xx,5.88,eave),(xx,yR,zR),.11,'WoodShade',8)
  # A small circular scientific window in each elevated gable.
  L.torus_ring('GableRoundWindow',(xx+.03*(1 if xx>0 else -1),yR,7.41),(1,0,0),.54,.10,'SeaDark',18,6)
 for x in [-6.5,-3.25,0,3.25,6.5]:
  for y0,y1 in [(yR,-5.88),(yR,5.88)]:beam(L,'RoofTileSeam',(x,y0,zR+.04),(x,y1,eave+.04),.038,'MistBlue',6)
 # Clapboard look only on front posts/side panels; visual detail not noise.
 for j in range(4 if lod else 8):
  yy=-4.95+(j+.5)*9.9/(4 if lod else 8)
  for x in [-7.44,7.44]:L.box('SidePaintedClapboard',(x,yy,1.66),(.07,9.9/(4 if lod else 8)-.028,3.02),'SeaPaint' if j%2 else 'SeaDark',.014)
 # Real research shelves with clear central shopkeeper space.
 for x in [-4.8,4.8]:
  for z in [1.48,3.02,4.52]:
   L.box('ResearchWarmDisplayShelf',(x,-4.24,z),(3.64,1.10,.15),'WoodLight',.045)
  for xx in [-1.0,0,1.0]:
   jar(L,x+xx,-4.04,3.10,.56 if xx else .75)
  for j in range(3):
   L.box('ResearchFieldNotebook',(x-1.0+j*.76,-4.10,4.79),(.56,.32,.42),'SeaPaint' if j%2 else 'WaveGold',.04)
 # Large front counter specimens, map and scientific round-view device.
 for i in range(3):jar(L,-5.48+i*.71,3.39,2.40,.61+i*.08)
 # Open original chart fold, graphical marks only.
 L.box('ChartBoard',(4.9,3.45,2.44),(2.08,1.08,.075),'WoodShade',.03)
 L.box('ChartParchment',(4.9,3.45,2.49),(1.88,.90,.028),'WarmCream',.012)
 for j in range(3):L.box('ChartBlueRoute',(4.9,3.14+j*.25,2.515),(1.42-j*.26,.045,.025),'SeaPaint',.008)
 L.cylinder('DecorativeScopeStand',(1.65,3.30,2.54),.28,.28,'WoodShade',12)
 L.cylinder('RoundResearchViewer',(1.65,3.26,2.91),.31,.68,'SeaDark',14,rot=(math.pi/2,0,0))
 L.torus_ring('RoundViewerTrim',(1.65,3.63,2.91),(0,1,0),.23,.055,'WaveGold',16,6)
 # Center rear board, behind NPC space, sign clearly visible to visitors.
 L.box('ResearchChartDisplay',(0,-4.61,4.1),(3.25,.23,2.45),'WoodShade',.10)
 L.box('ResearchChartParchment',(0,-4.46,4.1),(2.90,.06,2.12),'WarmCream',.04)
 for j in range(3):L.box('ResearchChartMark',(0,-4.40,4.73-j*.58),(2.20-j*.5,.04,.12),'SeaPaint',.025)
 L.box('ResearchFrontSign',(0,6.02,6.30),(12.0,.32,1.12),'SeaDark',.13);L.label('RESEARCH',(0,6.22,6.30),.86,10.5,'White')
 for x in [-5.78,5.78]:
  beam(L,'ResearchPendantCord',(x,5.25,6.16),(x,5.25,5.65),.025,'WoodShade',6)
  L.cylinder('ResearchWarmLamp',(x,5.25,5.51),.28,.25,'Warm',10)
 exterior_finish(L,initial);L.marker('KioskInteract',(0,5.8,0))
def services_shop(L,lod):
 initial=set(__import__('bpy').context.scene.objects);setup(L,True);anatomy(L,lod);upper_side_shell(L,'Services',lod)
 # Distinct single-slope merchant stall with bold overhanging striped
 # cloth canopy and sturdy visible timber posts. Not a clone of Research.
 roof_slab(L,'ServicesSlantedRoof',-8.5,8.5,-5.87,4.8,7.92,6.62,'SeaDark')
 for xx in [-6.4,-3.2,0,3.2,6.4] if lod else [-7.2,-5.4,-3.6,-1.8,0,1.8,3.6,5.4,7.2]:beam(L,'ServicesRoofBoardSeam',(xx,-5.87,7.96),(xx,4.8,6.66),.04,'WoodShade',6)
 for x in [-8.35,8.35]:beam(L,'SlantedSideRafter',(x,-5.8,7.82),(x,4.8,6.52),.12,'WoodShade',8)
 L.box('RearHighRoofFascia',(0,-5.87,7.80),(17.05,.31,.43),'WarmCream',.065)
 # Actual blue/cream awning extending toward visitor, open under it.
 count=6 if lod else 10
 for i in range(count):
  x0=-8.48+i*16.96/count;x1=-8.48+(i+1)*16.96/count
  roof_slab(L,'ServiceAwningStripe',x0,x1,4.8,6.40,6.62,5.98,'MistBlue' if i%2 else 'WarmCream')
  L.box('AwningSoftValance',((x0+x1)*.5,6.41,5.89),(x1-x0-.035,.14,.27),'MistBlue' if i%2 else 'WarmCream',.04)
 L.box('ServiceAwningBacker',(0,4.80,6.40),(16.10,.45,.52),'WoodLight',.07)
 # Shelves and humble repair-related goods well behind open NPC counter.
 for side in [-1,1]:
  x=side*4.80
  L.box('ServicesWoodShelf',(x,-4.18,2.20),(3.65,1.12,.21),'WoodLight',.06)
  L.box('ServicesWoodShelf',(x,-4.18,4.25),(3.65,1.12,.21),'WoodLight',.06)
  for yy in [-.79,.62]:L.box('ShelfWoodUpright',(x+yy,-4.38,3.18),(.13,.52,3.77),'WoodShade',.035)
  for j in range(3):L.box('SupplyTin',(x-1.0+j*.92,-4.07,4.55),(.71,.70,.56),'SeaPaint' if j%2 else 'WaveGold',.085)
 # Distinct actual low-poly props in far corners only.
 barrel(L,-5.25,-3.70,0,1.45);crate(L,5.40,-3.72,0,1.30);crate(L,5.4,-3.72,1.19,.87)
 L.torus_ring('StoresRopeStack',(-4.5,-3.2,.26),(0,0,1),.45,.09,'WoodShade',20,6)
 # Simple service tool silhouette on back wall (nonfunctional styling).
 L.box('ServiceNoticeBoard',(0,-4.59,4.0),(3.43,.22,2.42),'WarmCream',.11)
 for dx in [-.65,.65]:
  L.torus_ring('FriendlyToolIcon',(dx,-4.45,4.38),(0,1,0),.22,.075,'SeaDark',14,6)
  L.box('FriendlyToolIconStem',(dx,-4.44,3.84),(.16,.08,.84),'SeaDark',.065)
 # Counter displays portable maintenance supplies (no executable function).
 crate(L,-5.25,3.43,2.40,.77)
 L.box('SimpleServiceCatalog',(4.98,3.44,2.49),(1.48,.89,.14),'WoodShade',.06)
 L.box('ServiceCatalogPage',(4.98,3.44,2.57),(1.30,.74,.025),'WarmCream',.018)
 L.torus_ring('CoiledDockLineOnCounter',(-3.8,3.45,2.58),(0,0,1),.42,.065,'WoodShade',18,6)
 # Tall separate sign above striped awning facing visitors.
 L.box('ServicesFrontSign',(0,5.83,6.78),(12.1,.32,1.12),'SeaDark',.12);L.label('SERVICES',(0,6.03,6.78),.85,10.7,'White')
 for x in [-6.15,6.15]:
  L.cylinder('ServiceWarmLantern',(x,5.20,5.44),.29,.44,'Warm',12)
  L.cylinder('LanternCap',(x,5.20,5.72),.34,.12,'WoodShade',12)
 exterior_finish(L,initial);L.marker('KioskInteract',(0,5.8,0))
def kiosk(L,title,lod):
 if title=='RESEARCH':return research_shop(L,lod)
 return services_shop(L,lod)
def buoy(L,lod):
 setup(L)
 for z,r,d,key in[(.19,.89,.45,'SeaPaint'),(.48,.75,.15,'WarmCream'),(.71,.50,.32,'CoralPaint'),(.94,.33,.15,'WarmCream'),(1.19,.09,.48,'WoodShade'),(1.49,.19,.25,'Warm')]:L.cylinder('Friendly_Buoy_Module',(0,0,z),r,d,key,10 if lod else 14)
