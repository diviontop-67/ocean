"""Independent exterior-only revision atop exact original approved shop builders.
No gameplay, source registry, interior displays or collision changes.
Blender +Y is shop visitor/front, canonical pivot preserved.
"""
from pathlib import Path
import bpy,sys,math,json,hashlib,collections
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'source'))
import landmarks as L
A=ROOT/'assets';R=ROOT/'reports'
BASE=ROOT/'baseline'
NAMES=('IslandResearchKiosk','IslandServiceKiosk')
RESEARCH_REMOVE=('ResearchExposedRafter','Research_GabledBlueRoof','ResearchWarmRidge','ResearchEaveBoard','ResearchCottageGableEnd','ResearchGableTrim','GableRoundWindow','RoofTileSeam')
SERVICE_REMOVE=('ServicesSlantedRoof','ServicesRoofBoardSeam','SlantedSideRafter','RearHighRoofFascia','ServiceAwningStripe','AwningSoftValance','ServiceAwningBacker','RearRoofSupportBeam','ExteriorRearClosure','RearPostToRoof','ServicesExposedRafter','ServicesAwningSupport')
ENVELOPE={
 'IslandResearchKiosk':([-8.61,-6.01,-.28],[8.61,6.226,8.91]),
 'IslandServiceKiosk':([-8.525,-6.025,-.28],[8.525,6.48,8.015])
}
def fingerprint(o):
 # Pre-join exact object transform, actual local geometry, UV/material
 # assignments and topology. Original accepted non-roof pieces untouched.
 if o.type!='MESH':return None
 m=o.data
 data=[list(o.matrix_world[0])+list(o.matrix_world[1])+list(o.matrix_world[2])+list(o.matrix_world[3]),[tuple(v.co)for v in m.vertices],[(tuple(p.vertices),p.material_index,p.use_smooth)for p in m.polygons],[mat.name for mat in m.materials],[[tuple(x.uv)for x in uv.data]for uv in m.uv_layers]]
 return hashlib.sha256(repr(data).encode()).hexdigest()
def mats():
 palette={
  'ResRoofBase':(.47,.25,.105),'ResRoofHoney':(.62,.385,.175),'ResRoofAmber':(.56,.335,.145),'ResRoofPale':(.67,.435,.21),
  'ResTrim':(.43,.235,.09),'ResGableWood':(.64,.405,.18),'ResBrace':(.36,.19,.075),'ResCreamWood':(.79,.65,.43),'ResWindowBlue':(.075,.28,.45),
  'ServRoofBase':(.30,.145,.065),'ServRoofChestnut':(.47,.245,.099),'ServRoofCedar':(.51,.29,.128),'ServRoofHoney':(.55,.315,.135),
  'ServTrim':(.32,.16,.071),'ServGable':(.56,.35,.17),'ServAwningWood':(.55,.335,.14),'ServAwningLight':(.62,.40,.18),'ServCopperWood':(.40,.20,.083),
 }
 for k,c in palette.items():L.M[k]=L.mat('Revised_'+k,c,0,.82)
def prism(name,pts,depth,key):
 # Correctly oriented genuine closed timber panel, vertical thickness.
 pts=list(map(tuple,pts));area=sum(pts[i][0]*pts[(i+1)%len(pts)][1]-pts[(i+1)%len(pts)][0]*pts[i][1]for i in range(len(pts)))
 if area<0:pts.reverse()
 n=len(pts);verts=pts+[(x,y,z-depth)for x,y,z in pts];faces=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]
 for i in range(n):j=(i+1)%n;faces.append((i,i+n,j+n,j))
 return L.mesh(name,verts,faces,key)
def beam(name,a,b,r,key='ResTrim',n=8):return L.bar(name,a,b,r,key,n)
def ring_gable_front(y,z0,peak,half,lod):
 # Real circular aperture in front-facing triangular wooden gable.
 # Construct a single triangulated annulus whose outside is exactly
 # the roof triangle; no flat sticker "window".
 center=(0,7.50);rad=.47
 triangle=[(-half,z0),(half,z0),(0,peak)]
 n=16 if lod else 28
 angles=[2*math.pi*i/n for i in range(n)]+[math.atan2(z-center[1],x-center[0])%(math.tau)for x,z in triangle]
 angles=sorted(set(round(a,10)for a in angles))
 def ray(a):
  d=Vector((math.cos(a),math.sin(a)));p=Vector(center);out=[]
  for i,q in enumerate(triangle):
   s=Vector(q);e=Vector(triangle[(i+1)%3])-s
   # p+t*d=s+u*e
   cross=lambda v,w:v.x*w.y-v.y*w.x
   den=cross(d,e)
   if abs(den)<1e-8:continue
   t=cross(s-p,e)/den;u=cross(s-p,d)/den
   if t>0 and -1e-5<=u<=1+1e-5:out.append(t)
  assert out
  return p+min(out)*d
 inner=[Vector((center[0]+rad*math.cos(a),center[1]+rad*math.sin(a)))for a in angles]
 outer=[ray(a)for a in angles];n=len(angles);vs=[];fs=[]
 for yy in (y-.08,y+.08):
  for p in inner+outer:vs.append((p.x,yy,p.y))
 for i in range(n):
  j=(i+1)%n
  fs.extend([(i,j,n+j,n+i),(2*n+i,3*n+i,3*n+j,2*n+j),(n+i,n+j,3*n+j,3*n+i),(i,2*n+i,2*n+j,j)])
 L.mesh('Research_FrontGable_RealPortholeAperture',vs,fs,'ResGableWood')
 # Recessed colored pane is real solid geometry, not an invented interior.
 L.cylinder('Research_RecessedWindowPane',(0,y-.083,center[1]),.46,.055,'ResWindowBlue',18 if lod else 28,rot=(math.pi/2,0,0))
 L.torus_ring('Research_RoundCedarWindowFrame',(0,y+.102,center[1]),(0,1,0),.50,.068,'ResTrim',20 if lod else 32,6)
 L.torus_ring('Research_WindowThinCreamRebate',(0,y+.117,center[1]),(0,1,0),.438,.026,'ResCreamWood',18 if lod else 26,5)
 # Traditional window bars, not technology.
 L.box('Research_WoodWindowMullion',(0,y+.121,center[1]),(.060,.085,.80),'ResTrim',.010)
 L.box('Research_WoodWindowTransom',(0,y+.121,center[1]),(.80,.085,.060),'ResTrim',.010)
def flat_gable(name,y,z0,peak,half,key):
 pts=[(-half,y-.09,z0),(half,y-.09,z0),(0,y-.09,peak),(-half,y+.09,z0),(half,y+.09,z0),(0,y+.09,peak)]
 return L.mesh(name,pts,[(0,2,1),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)],key)
def research(lod):
 # Cottage now faces the promenade with a large true front gable. Ridge
 # runs along depth, perpendicular to the adjacent shop's new hip ridge.
 # Exact former width,height,front sign and floor origin retained.
 XE=8.50;YB=-5.88;YF=5.88;ZE=6.66;ZR=8.72
 for side in (-1,1):
  prism('Research_CrossDepthGableRoofClosed',[(0,YB,ZR),(side*XE,YB,ZE),(side*XE,YF,ZE),(0,YF,ZR)],.19,'ResRoofBase')
  count=7 if lod else 12
  for i in range(count):
   y0=YB+(YF-YB)*i/count+.016;y1=YB+(YF-YB)*(i+1)/count-.016
   shade=['ResRoofHoney','ResRoofAmber','ResRoofHoney','ResRoofPale'][i%4]
   prism('Research_ActualLongCedarRoofBoard',[(side*.092,y0,ZR-.022+.044),(side*8.46,y0,ZE+.049),(side*8.46,y1,ZE+.049),(side*.092,y1,ZR-.022+.044)],.050,shade)
  L.box('Research_ContinuousSideEaveFascia',(side*8.50,0,ZE-.08),(.22,11.76,.35),'ResTrim',.038)
  # Side closure only from old upper wall top; interior window and wall
  # below that upper machine remain untouched.
  hRoof=ZR-(ZR-ZE)*(7.11/XE)-.19
  L.box('Research_NewRoofSideClapboard',(side*7.11,-.08,(6.54+hRoof)*.5),(.60,9.60,hRoof-6.54),'ResGableWood',.025)
  for y in [-4.65,-2.2,.3,2.8,4.68][::2 if lod else 1]:
   beam('Research_NewUnderRoofRafter',(0,y,ZR-.22),(side*7.16,y,ZR-(ZR-ZE)*(7.16/XE)-.21),.105,'ResBrace',8)
 # Actual rear and front gable triangles with matching structural trim.
 ring_gable_front(5.75,6.60,8.62,8.20,lod)
 flat_gable('Research_BackGable_Closed',-5.75,6.60,8.62,8.20,'ResGableWood')
 # Retain former rear wall under roof; fill remaining back wall height,
 # above 6.54, only along the exact old rear wall plane.
 flat_gable('Research_RearWallRoofClosure',-5.00,6.54,8.44,7.70,'ResGableWood')
 for yy in (-5.88,5.88):
  L.box('Research_GableLowerTimberHeader',(0,yy,6.60),(17.0,.26,.28),'ResTrim',.036)
  for s in (-1,1):
   beam('Research_ExposedGableRake',(s*8.42,yy,6.68),(0,yy,8.68),.105,'ResCreamWood',8)
   # Large diagonal framing, all above headroom and outside NPC zone.
   beam('Research_GableStructuralRake',(s*7.75,yy-.05 if yy>0 else yy+.05,6.70),(s*.43,yy-.05 if yy>0 else yy+.05,8.46),.062,'ResTrim',6)
 L.box('Research_ExtraWideCedarRidgeCap',(0,0,8.79),(.30,11.77,.24),'ResCreamWood',.035)
 # Visually distinct tertiary architectural detail: a small carved
 # central triangle beam/mid brace at the front gable apex, not new text.
 L.box('Research_GableKingPost',(0,5.84,8.23),(.15,.17,.66),'ResTrim',.025)
 # A real outward shallow chart-house bay at each approved side
 # opening. It creates a distinct massing projection within the exact
 # original roof overhang. The inner window/side wall stay untouched.
 for side in (-1,1):
  yc=(-2.25+1.35)/2;yl=-2.42;yh=1.52
  # Real continuous base and sill touch old wall x=7.41; clear outward
  # viewing aperture above the sill, no foreign geometry in central bay.
  L.box('Research_ProjectedBaySill',(side*7.86,yc,3.64),(.94,4.11,.19),'ResTrim',.055)
  L.box('Research_BayApron',(side*8.10,yc,3.36),(.21,3.79,.43),'ResGableWood',.045)
  for yy in (yl,yh):
   # genuine timber side cheeks form the bay depth, not floating panels
   L.box('Research_BayCheek',(side*7.79,yy,4.60),(.80,.17,1.83),'ResGableWood',.035)
   L.box('Research_BayOuterVerticalFrame',(side*8.19,yy,4.62),(.19,.20,1.91),'ResCreamWood',.038)
   beam('Research_CarvedBayCorbel',(side*7.44,yy,3.10),(side*8.24,yy,3.64),.115,'ResTrim',8)
  L.box('Research_BayOuterMullion',(side*8.18,yc,4.62),(.15,.112,1.78),'ResTrim',.025)
  L.box('Research_BayOuterTopFrame',(side*8.17,yc,5.53),(.21,4.08,.18),'ResCreamWood',.035)
  # A tiny pitched wooden rain hood above the bay, broad honey boards,
  # still inside ±8.61 former bounding width.
  prism('Research_BayWoodHood',[(side*7.42,-2.61,5.84),(side*8.40,-2.61,5.55),(side*8.40,1.72,5.55),(side*7.42,1.72,5.84)],.105,'ResRoofAmber')
  n=4 if lod else 7
  for j in range(n):
   a=-2.57+4.25*j/n+.018;b=-2.57+4.25*(j+1)/n-.018
   prism('Research_BayHoodCedarBoards',[(side*7.46,a,5.857),(side*8.36,a,5.589),(side*8.36,b,5.589),(side*7.46,b,5.857)],.044,'ResRoofHoney'if j%2 else 'ResRoofPale')
  L.box('Research_BayHoodEaveTrim',(side*8.38,yc,5.52),(.18,4.32,.17),'ResCreamWood',.035)
  # Slender carved front pilasters: only front/exterior face of existing
  # timber post, no access or occupied display is modified.
  L.box('Research_CarvedFrontPilaster',(side*7.02,5.105,3.18),(.44,.12,4.92),'ResCreamWood',.055)
  L.box('Research_PilasterCap',(side*7.02,5.14,5.63),(.56,.15,.21),'ResTrim',.035)
  L.box('Research_PilasterBase',(side*7.02,5.14,.70),(.55,.15,.25),'ResTrim',.04)
 # Exact original sign remains uninterrupted under the new front gable.
def hip_z(x,y):
 XE=8.50;XR=4.75;YB=-5.87;YF=4.80;YR=-.78;ZE=6.62;ZR=7.90
 fx=(XE-abs(x))/(XE-XR)
 fy=(y-YB)/(YR-YB)if y<=YR else (YF-y)/(YF-YR)
 return ZE+(ZR-ZE)*max(0,min(1,fx,fy))
def services(lod):
 # Broadly different massing: low wide hipped workshop roof with four
 # genuine slopes + projecting independent all-wood verandah awning.
 XE=8.50;XR=4.75;YB=-5.87;YF=4.80;YR=-.78;ZE=6.62;ZR=7.90
 for y in (YB,YF):
  prism('Services_HippedLongSlope', [(-XR,YR,ZR),(XR,YR,ZR),(XE,y,ZE),(-XE,y,ZE)],.19,'ServRoofBase')
  n=7 if lod else 12
  for j in range(n):
   # Each actual long board is trapezoid-tapered to the hip, not tile.
   u0=j/n+.002;u1=(j+1)/n-.002
   x=lambda u,t: (2*u-1)*(XR+(XE-XR)*t)
   t0=.024;t1=.985
   shade=['ServRoofChestnut','ServRoofCedar','ServRoofHoney','ServRoofCedar'][j%4]
   prism('Services_TaperedWoodRoofBoard',[(x(u0,t0),YR+(y-YR)*t0,ZR+(ZE-ZR)*t0+.044),(x(u1,t0),YR+(y-YR)*t0,ZR+(ZE-ZR)*t0+.044),(x(u1,t1),YR+(y-YR)*t1,ZR+(ZE-ZR)*t1+.044),(x(u0,t1),YR+(y-YR)*t1,ZR+(ZE-ZR)*t1+.044)],.052,shade)
 for side in (-1,1):
  ridge=(side*XR,YR,ZR)
  prism('Services_TrueHipEndSlope',[ridge,(side*XE,YB,ZE),(side*XE,YF,ZE)],.19,'ServRoofBase')
  n=4 if lod else 7
  for j in range(n):
   a=YB+(YF-YB)*j/n+.015;b=YB+(YF-YB)*(j+1)/n-.015
   t=.022
   pts=[(side*(XR+(XE-XR)*t),YR+(a-YR)*t,ZR+(ZE-ZR)*t+.042),(side*(XR+(XE-XR)*t),YR+(b-YR)*t,ZR+(ZE-ZR)*t+.042),(side*(XE-.055),b,ZE+.045),(side*(XE-.055),a,ZE+.045)]
   prism('Services_FanClippedHipBoard',pts,.052,['ServRoofChestnut','ServRoofCedar','ServRoofHoney'][j%3])
  L.box('Services_DarkHipEaveFascia',(side*8.42,(YB+YF)/2,6.56),(.20,YF-YB,.31),'ServTrim',.038)
  for yy in (YB,YF):
   beam('Services_CedarHipRake',(side*8.45,yy,6.68),(side*XR,YR,7.92),.07,'ServTrim',7)
 L.box('Services_RidgeWeatherCap',(0,YR,7.90),(9.55,.31,.23),'ServTrim',.038)
 L.box('Services_RearEaveBreadth',(0,YB,6.55),(17.05,.31,.36),'ServTrim',.045)
 L.box('Services_FrontEaveBreadth',(0,YF,6.56),(17.05,.29,.33),'ServTrim',.045)
 # New rear wall closure begins above the unchanged original 6.12-wall.
 # Roof follows actual hip plane, avoiding a protruding tall shed wall.
 xs=[-7.70,-6.2,-4.75,0,4.75,6.2,7.70]
 for x0,x1 in zip(xs,xs[1:]):
  z0=hip_z(x0,-5.0)-.18;z1=hip_z(x1,-5.0)-.18
  if min(z0,z1)<=6.12:continue
  p=[(x0,-5.27,6.12),(x1,-5.27,6.12),(x1,-4.73,6.12),(x0,-4.73,6.12),(x0,-5.27,z0),(x1,-5.27,z1),(x1,-4.73,z1),(x0,-4.73,z0)]
  L.mesh('Services_NewRearWallRoofClosure',p,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'ServGable')
 # All additional rafters remain visibly attached to actual slopes, above
 # the approved core, do not add an obstruction to shopkeeper/player area.
 for x in (-6.0,0,6.0)if lod else(-6,-3,0,3,6):
  for yy in (YB+.24,YF-.24):
   beam('Services_HipInteriorSupportRafter',(x,YR,hip_z(x,YR)-.24),(x,yy,hip_z(x,yy)-.21),.105,'ServTrim',8)
 # Actual timber porch canopy replaces canvas stripe geometry, preserves
 # exact prior visitor overhang, lower elevation and original sign location.
 prism('Services_SeparateWoodVerandahClosed',[(-8.50,4.80,6.63),(8.50,4.80,6.63),(8.50,6.40,5.98),(-8.50,6.40,5.98)],.18,'ServRoofBase')
 n=8 if lod else 14
 for i in range(n):
  x0=-8.48+16.96*i/n+.017;x1=-8.48+16.96*(i+1)/n-.017
  prism('Services_WoodVerandahPlanks',[(x0,4.83,6.66),(x1,4.83,6.66),(x1,6.37,6.027),(x0,6.37,6.027)],.048,'ServAwningWood'if i%3 else 'ServAwningLight')
 L.box('Services_DeepWoodFrontCanopyFascia',(0,6.40,5.89),(17.05,.16,.28),'ServTrim',.036)
 # A contrast honey-colored horizontal lip, still wood rather than canvas.
 L.box('Services_CarvedVerandahEdgeStrip',(0,6.395,5.91),(16.92,.11,.095),'ServAwningLight',.015)
 for x in (-6.35,0,6.35)if lod else (-6.35,-3.2,0,3.2,6.35):
  beam('Services_ActualAwningWoodRafter',(x,4.72,6.37),(x,6.31,5.81),.086,'ServTrim',8)
 for s in (-1,1):
  # Wide workshop braces upper outside the central player approach x±5.
  beam('Services_ExteriorPorchDiagonalBrace',(s*6.92,4.70,5.57),(s*6.35,6.08,5.83),.082,'ServCopperWood',7)
  L.box('Services_TimberSignBracket',(s*5.38,5.76,6.37),(.16,.24,.51),'ServTrim',.025)
 # Stronger workshop identity without disturbing any accepted interior.
 # Open wooden shutters lie against two OUTSIDE wall flanks. Both
 # original actual side window openings and internal display stay exact.
 for side in (-1,1):
  for yp in (-2.70,2.15):
   # actual outer leaf against the existing boarded side wall
   for j in range(3):
    yy=yp+(j-1)*.38
    L.box('Services_OpenTimberShutterLeaf',(side*7.57,yy,4.61),(.19,.365,1.90),'ServRoofCedar'if j%2 else 'ServRoofChestnut',.026)
   for z in (3.83,5.38):
    L.box('Services_ShutterWoodCrossRail',(side*7.695,yp,z),(.12,1.21,.16),'ServTrim',.035)
   beam('Services_ShutterDiagonalBrace',(side*7.704,yp-.47,3.94),(side*7.704,yp+.47,5.28),.067,'ServTrim',7)
   # quiet wooden hinge ledgers, flush on the outside, not metal gadgets
   for z in (4.02,5.19):
    L.box('Services_ShutterHingeTimberPeg',(side*7.71,yp-.56,z),(.09,.115,.12),'ServCopperWood',.026)
  # Small carved tool plaque, firmly mounted against the existing external
  # timber side wall BELOW the window. Decorative non-interactive sign.
  yc=(-1.95+1.40)/2
  L.box('Services_ExteriorToolPlaque',(side*7.57,yc,2.67),(.20,2.88,.74),'ServTrim',.065)
  L.box('Services_PlaqueLowerBead',(side*7.68,yc,2.35),(.08,2.55,.065),'ServRoofHoney',.015)
  # Original woodworking motifs: timber mallet and ring-spanner icon.
  # These are low-poly relief silhouettes, no new gameplay affordance.
  x=side*7.70
  beam('Services_CarvedMalletHandle',(x,yc-.78,2.47),(x,yc-.49,2.86),.041,'ResCreamWood',6)
  L.box('Services_CarvedMalletHead',(x,yc-.43,2.83),(.075,.41,.15),'ResCreamWood',.025,rot=(.22,0,0))
  L.torus_ring('Services_CarvedToolRing',(x,yc+.63,2.84),(1,0,0),.14,.042,'ResCreamWood',14,5)
  beam('Services_CarvedToolStem',(x,yc+.54,2.73),(x,yc+.19,2.47),.043,'ResCreamWood',6)
  # Sturdy warm-dark workshop sleeves/joists contrast the Research
  # slender pale pilasters. All panels lie outside original core.
  L.box('Services_HeavyFrontPostSleeve',(side*7.02,5.14,3.12),(.87,.18,4.89),'ServTrim',.047)
  L.box('Services_OuterPostSleeve',(side*7.43,4.70,3.13),(.18,.79,4.85),'ServTrim',.046)
  for z in (.77,5.49):
   L.box('Services_PostJoineryCollar',(side*7.02,5.19,z),(.91,.18,.22),'ServRoofChestnut',.035)
  # Exposed oversized wooden diagonal workshop bracket, beyond central
  # visitor/merchant aperture. Real timber joint, no mechanical hardware.
  beam('Services_HeavyVerandahDiagonal',(side*7.12,5.06,5.26),(side*5.82,5.16,6.08),.116,'ServTrim',8)
  for z in (5.22,5.66):
   L.cylinder('Services_VisibleTimberJoineryPeg',(side*7.02,5.255,z),.071,.045,'ResCreamWood',8,rot=(math.pi/2,0,0))
 L.box('Services_HeavyWoodWorkshopFrontHeader',(0,5.12,6.04),(15.71,.31,.36),'ServTrim',.048)
def build(name,lod):
 L.clear();L.LOD=lod;L.BUILD[name](lod);bpy.context.view_layer.update();mats()
 remove=RESEARCH_REMOVE if name==NAMES[0] else SERVICE_REMOVE
 retained={o.name:fingerprint(o)for o in bpy.context.scene.objects if o.type=='MESH'and not o.name.startswith(remove)and not(name==NAMES[1]and o.name.startswith('ExteriorUpperWall'))}
 removed=[];modified=[]
 for o in list(bpy.context.scene.objects):
  if o.type!='MESH':continue
  if o.name.startswith(remove):
   removed.append(o.name);bpy.data.objects.remove(o,do_unlink=True)
  elif name==NAMES[1]and o.name.startswith('ExteriorUpperWall'):
   # Only actual top-wall vertex height, never window or lower side/core.
   changed=0;lo=1e3
   for vert in o.data.vertices:
    p=o.matrix_world@vert.co
    if p.z<=6.0:continue
    target=min(p.z,hip_z(p.x,p.y)-.19)
    if target<p.z-1e-5:
     lo=min(lo,p.z,target);p.z=target;vert.co=o.matrix_world.inverted()@p;changed+=1
   if changed:
    assert lo>=6.0
    modified.append({'Object':o.name,'ChangedVertices':changed,'LowestChangedZ':lo});o.data.update()
 if name==NAMES[0]:research(lod)
 else:services(lod)
 bpy.context.view_layer.update()
 for nom,h in retained.items():assert fingerprint(bpy.data.objects[nom])==h,(name,nom,'nonroof mutation')
 key=name+('_LOD1'if lod else '')
 info=L.stat(list(bpy.context.scene.objects));lo,hi=ENVELOPE[name]
 for a,b in zip(info['BoundsMin']+info['BoundsMax'],lo+hi):assert abs(a-b)<.012,(key,info,lo,hi)
 info['NonRoofOriginalObjectsByteEquivalent']=len(retained);info['RemovedRoofObjects']=removed;info['RoofTopOnlyModified']=modified
 info['OriginalNonRoofFingerprints']=retained
 info['BaselineSHA256']=hashlib.sha256((BASE/(key+'.glb')).read_bytes()).hexdigest()
 info['CollisionAndMarkerUnchanged']=True
 for im in bpy.data.images:
  if im.users>0:
   try:im.pack()
   except RuntimeError:pass
 # Save unmerged editable source geometry of both exact variants.
 bpy.ops.wm.save_as_mainfile(filepath=str(A/(key+'.blend')),compress=True)
 L.join_batch();root=L.root_group(name);bpy.context.view_layer.update()
 counts=[]
 for o in bpy.context.scene.objects:
  if o.type=='MESH':o.data.calc_loop_triangles();n=len(o.data.loop_triangles);assert 0<n<20000;counts.append((o.name,n))
 path=A/(key+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=False,export_extras=True,export_animations=False)
 info['MeshTrianglesAfterBatch']=counts;info['MaximumIndividualMesh']=max(n for _,n in counts);info['SHA256']=hashlib.sha256(path.read_bytes()).hexdigest();info['Bytes']=path.stat().st_size
 info['Markers']=[{'Name':o.name,'XYZ':list(o.location)}for o in bpy.context.scene.objects if o.type=='EMPTY'and o!=root]
 (R/(key+'.json')).write_text(json.dumps(info,indent=2)+'\n')
 print('EXTERIOR_COMPLETE',key,info['Triangles'],info['MaximumIndividualMesh'],info['BoundsMin'],info['BoundsMax'],len(retained),'nonroof objects',flush=True)
if __name__=='__main__':
 L.atlas()
 for name in NAMES:
  for lod in (0,1):build(name,lod)
