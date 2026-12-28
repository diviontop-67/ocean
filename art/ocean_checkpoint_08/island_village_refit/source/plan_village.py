"""Source-grounded exact island common visual layout.
Existing native ground/collision, owner IDs, merchant anchors untouched."""
from pathlib import Path
import json,math,hashlib
P=Path(__file__).resolve().parent.parent;ROOT=P.parent.parent
src=ROOT/'ocean_v12_ambient_integrated'/'src/overhaul_world'
proof=json.loads((P.parent/'aquarium_planning'/'ACTUAL_AQUARIUM_LAYOUT_SOURCE_PROOF.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
plots=[]
for k,v in sorted(proof['Plots'].items()):
 x,y,z=v['Position'];plots.append(dict(Id=k,Center=[x,y,z],Yaw=v['Yaw'],XZ=[x-36,z-41,x+36,z+41],Entrance=[x,z+(-40.2 if v['Yaw']==0 else 40.2)]))
merchants=[dict(Id='FrameDealer',Interact=[-88,-6],Stand=[-88,-10]),dict(Id='FrameEngineer',Interact=[-29,6],Stand=[-29,10]),dict(Id='UtilityDealer',Interact=[29,-6],Stand=[29,-10]),dict(Id='GearDealer',Interact=[88,6],Stand=[88,10])]
routes=[{'Id':'PromenadeToBoard','Points':[[-115,0],[125,0],[133,0]],'HalfWidth':3.0}]
for p in plots:routes.append({'Id':p['Id']+'_Entrance','Points':[[p['Entrance'][0],0],p['Entrance']],'HalfWidth':1.35})
for m in merchants:routes.append({'Id':m['Id']+'_Approach','Points':[[m['Interact'][0],0],m['Interact']],'HalfWidth':1.25})
for sg in(-1,1):
 routes.append({'Id':'SharedShopApproach'+str(sg),'Points':[[-104,0],[-108,sg*9],[-109,sg*9]],'HalfWidth':1.2})
 # Preserve continuous public interplot walkway with one side garden border.
 for x in(-38.7,38.7):routes.append({'Id':'InterPlotWalk'+str(x)+'_'+str(sg),'Points':[[x,sg*17],[x,sg*98]],'HalfWidth':1.05})
def pointseg(p,a,b):
 dx,dz=b[0]-a[0],b[1]-a[1];d=dx*dx+dz*dz
 t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/d))if d else 0
 return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dz)
def pointbox(p,b):return math.hypot(max(b[0]-p[0],p[0]-b[2],0),max(b[1]-p[1],p[1]-b[3],0))
def segbox(a,b,q):
 lo,hi=0,1
 for u,d,l,h in((a[0],b[0]-a[0],q[0],q[2]),(a[1],b[1]-a[1],q[1],q[3])):
  if abs(d)<1e-10:
   if not l<=u<=h:lo,hi=1,0
  else:
   t0,t1=sorted(((l-u)/d,(h-u)/d));lo=max(lo,t0);hi=min(hi,t1)
 if lo<=hi:return 0
 return min(pointbox(a,q),pointbox(b,q),*(pointseg(p,a,b)for p in[(x,z)for x in(q[0],q[2])for z in(q[1],q[3])]))
def overlap(a,b):
 return not(a[2]<=b[0] or a[0]>=b[2] or a[3]<=b[1] or a[1]>=b[3])
def box(x,z,rx,rz):return [x-rx,z-rz,x+rx,z+rz]
props=[]
def add(id,kind,x,z,rx,rz,height,color=None):
 b=box(x,z,rx,rz)
 assert -125<=b[0] and b[2]<=125 and -101<=b[1] and b[3]<=101,(id,b)
 assert not any(overlap(b,p['XZ'])for p in plots),(id,'private plot',b)
 assert not overlap(b,[-126,-17,-108,17]),(id,'shop reserve')
 assert not overlap(b,[105,-12,149,12]),(id,'harbor reserve')
 for m in merchants:assert pointbox(m['Stand'],b)>=2.05,(id,m['Id'])
 # Existing actual landscape entities (their conservative footprint).
 for xx in(-102,-64,-25,25,64,102):
  for zz in(-11.8,11.8):assert pointbox([xx,zz],b)>=1.0,(id,'old lamp',xx,zz)
 for zz in(-8.4,8.4):assert not overlap(b,box(-104,zz,2.7,1.2)),(id,'old bench')
 nearest=min((segbox(a,c,b)-r['HalfWidth'],r['Id'])for r in routes for a,c in zip(r['Points'],r['Points'][1:]))
 assert nearest[0]>=.08,(id,nearest)
 props.append(dict(Id=id,Kind=kind,X=x,Z=z,HalfExtent=[rx,rz],HeightMax=height,Color=color,NearestConservativeRouteReserve=round(nearest[0],4),NearestRoute=nearest[1]))
# Distinct public tree/gathering nooks away from all six entrances and merchant stops.
add('AmberGatheringGarden','GatheringNook',-52,-9.85,3.9,3.5,9.0,'AmberMaple')
add('RedGatheringGarden','GatheringNook',52,9.85,3.9,3.5,8.7,'RedMaple')
# More visible varied shade trees along the player-level promenade;
# canopy reserves outside actual source paths/entrances/merchant stands.
for id,x,z,col,h in [('NookShadeGreenW',-72,10.5,'GreenMaple',7.5),('NookShadeAmber',-15,-10.3,'AmberMaple',7.3),('NookShadeGreenE',15,10.3,'GreenMaple',7.8),('NookShadeRed',72,-10.5,'RedMaple',7.4)]:
 add(id,'CoastalTree',x,z,3.7,3.7,h,col)
# Actual low flower clusters beside broad curving central path, not
# merely hidden at the remote back of private plots.
for j,(x,z) in enumerate([(-95,8.9),(-63,-9.0),(-37,-9.0),(-6,-9.0),(95,-8.9),(63,9.0),(37,9.0),(6,9.0)]):
 add('PromenadeFlowerRibbon_'+str(j),'FlowerBed',x,z,2.7,.82,1.15,'Coral'if j%2 else'Ochre')
# Actual private plot edge strips are shared island only, outside pads.
for side in(-1,1):
 for j,z in enumerate((-72,-37,37,72)):
  add('CoastalTree_'+str(side)+'_'+str(j),'CoastalTree',side*120.0,z,3.7,3.7,8.7,['GreenMaple','AmberMaple','GreenMaple','RedMaple'][(j+(side>0))%4])
for sg in(-1,1):
 for j,x in enumerate((-97,-51,-15,15,51,97)):
  # Center pockets already contain a tree garden on their own side.
  if (x==-51 and sg==-1)or(x==51 and sg==1):continue
  add('PromenadeFlowerbed_'+str(sg)+'_'+str(j),'FlowerBed',x,sg*14.8,2.7,.72,1.25,'Coral'if j%2 else 'Ochre')
for sg in(-1,1):
 for x in(-41.22,41.22):
  for j,z in enumerate((28,52,80)):
   add('PlotBoundaryGarden_'+str(x)+'_'+str(sg)+'_'+str(j),'SlimGarden',x,sg*z,.62,3.65,1.2,'Coral'if j%2 else 'Ochre')
# Distinct real shaded public pergolas in actual unused central pockets.
add('WestTimberGardenPergola','PergolaWest',-38.5,10.8,3.15,2.75,7.7,'TimberGable')
add('EastCanvasGardenPergola','PergolaEast',37.5,-10.9,3.15,2.65,7.3,'CanvasAwning')
# Layered irregular lush green/flower banks, asymmetrically located.
for j,(x,z,rx,rz)in enumerate([(-83,13.9,2.0,1.1),(-35,-14.6,2.1,1.1),(-9,13.8,2.1,1.12),(9,-14.0,2.0,1.1),(83,-13.9,2.0,1.12),(45,-14.5,2.1,1.1),(-118,23,1.65,1.35),(118,-23,1.65,1.35)]):
 add('WildflowerBank_'+str(j),'WildflowerBank',x,z,rx,rz,1.55,'Coral'if j%3 else'Ochre')
strings=[]
for x,kind in [(-20,'Pennant'),(58,'Lantern')]:
 for sg in(-1,1):
  add('StringPost_'+str(x)+'_'+str(sg),'StringPost',x,sg*8.8,.45,.45,8.35,'OceanBlue')
 strings.append({'X':x,'FromZ':-8.8,'ToZ':8.8,'EndpointY':8.12,'MinStringY':7.36,'MinDecorationY':6.90,'Kind':kind})
d={'Schema':'TempestTideHomelyIslandPlanV1','Status':'Actual source-safe visual candidate, no activation/native authority','SourceWorldConfigSHA256':sha(src/'WorldConfig.luau'),'SourceWorldBuilderSHA256':sha(src/'WorldBuilder.luau'),'PriorIslandSHA256':sha(P.parent/'island_shared'/'models'/'StormglassIslandBase.glb'),
   'GroundY':3,'CanonicalNativeCoreXZ':[-125,-101,125,101],'CanonicalVoid':'Existing analytic 64-point ShorePolygon union native rectangle; preserve exact footprint and actual floor support',
   'Plots':plots,'Merchants':merchants,'ShopCenters':[['IslandResearchKiosk',-120,-9,-90],['IslandServiceKiosk',-120,9,-90]],'ShopReservedXZ':[-126,-17,-108,17],'HarborReservedXZ':[105,-12,169,12],'Routes':routes,
   'DecorativeProps':props,'OverheadDecorativeStrings':strings,'PathDesign':'Warm sandstone curving broad center promenade plus low flush timber harbor boardwalk, 6 exact plot branches and 4 actual merchant turnout branches; no new gameplay or collision. Curved flower beds, cozy village tree benches, outside plot/merchant reserves.',
   'ActualOldLandscape':'Preserve original canonical 14 palms/shrub pairs,12 lamps,2 benches, approved compact shops and AquaPort; do not duplicate or move.',
   'VisualPalette':'Warm cream/sand limestones, honey weathered timber, olive/lime grass, muted terracotta-amber flower and red/gold maples. New low-poly common island art only.'}
p=P/'VILLAGE_LAYOUT_SOURCE_PLAN.json';p.write_text(json.dumps(d,indent=2)+'\n')
print('PLAN',len(props),'source-safe prop AABBs',len(routes),'route reservations',sha(p),'minimum residual',min(x['NearestConservativeRouteReserve']for x in props))
