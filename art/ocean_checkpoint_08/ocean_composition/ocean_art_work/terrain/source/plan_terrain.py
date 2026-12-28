"""Deterministic art-only placement plan sampled from exported canonical Luau.
No runtime authorizations are changed. Interior sculptural formations are
proposals requiring explicit occlusion/collider + map route integration.
"""
import json, math, random
from pathlib import Path
P=Path(__file__).resolve().parent
W=json.loads((P/'canonical_world.json').read_text()); R=W['Radial']
rng=random.Random(4122026)
def v(p): return (float(p['X']),float(p['Y']),float(p['Z']))
def fv(p): return [round(float(n),5) for n in p]
def radial_floor(r):
 k=R['FloorKnots']
 for a,b in zip(k,k[1:]):
  if r<=b['Radius']:
   t=max(0,min(1,(r-a['Radius'])/(b['Radius']-a['Radius'])))
   return a['Y']+(b['Y']-a['Y'])*t
 return k[-1]['Y']
def inrect(x,z,r):
 return r['MinX']<=x<=r['MaxX'] and r['MinZ']<=z<=r['MaxZ']
def cell_floor(x,z,cells):
 for c in cells:
  if inrect(x,z,c):
   u=(x-c['MinX'])/(c['MaxX']-c['MinX']);t=(z-c['MinZ'])/(c['MaxZ']-c['MinZ'])
   a,b,d,e=[c[k]['Y'] for k in ['A','B','D','C']]
   if c['AC']:
    return a*(1-u)+b*(u-t)+e*t if t<=u else a*(1-t)+d*(t-u)+e*u
   return a*(1-u-t)+b*u+d*t if u+t<=1 else b*(1-t)+d*(1-u)+e*(u+t-1)
 return None
def floor(x,z):
 if z>=0 and math.hypot(x,z)<=580+1e-5:return radial_floor(math.hypot(x,z))
 if z>=-145 and z<0:return cell_floor(x,z,R['NorthFloorCells'])
 if z<-145:return cell_floor(x,z,R['SaltFloorCells'])
 return None
def distseg(p,a,b):
 dx,dz=b[0]-a[0],b[1]-a[1];t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/max(1e-10,dx*dx+dz*dz)))
 return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dz)
# Full-body route reserve: 12.012 horizontal half envelope plus comfort.
# 16-stud half width in open water; 28 in gate/dock arrival.
routes=[]
def route(name,pts,r):routes.append({'Name':name,'Points':pts,'HalfWidth':r})
route('East expedition descent',[(220,36),(205,62),(222,130),(251,210),(246,270),(279.61,333.23),(279.61,385),(306,460)],16)
route('West expedition descent',[(-145,126),(-170,200),(-190,260),(-210,325),(-225,430),(-245,515)],16)
route('Southern central descent',[(0,135),(0,220),(20,292),(12,390),(32,490),(60,550)],16)
route('Southeast coast cruise',[(258,15),(320,60),(390,100),(455,150),(512,205)],16)
route('North gate transit',[(235,-96),(235,-126),(235,-145),(235,-164),(235,-205),(265,-222)],18)
route('Salt center circulation',[(235,-205),(265,-222),(275,-265),(285,-306),(285,-333)],16)
# All 32 spawn locations protected beyond original patrol sphere/slot.
res=[]
def reserve(name,position,r):
 x,y,z=v(position);res.append({'Name':name,'X':x,'Y':y,'Z':z,'Radius':r})
for s in W['SpawnSites']:reserve(s['Id'],s['Position'],18.5)
for s in W['HabitatSites']:reserve(s['Id'],s['Position'],float(s['AvoidRadius'])+4)
for group in ('Launches','SaltLaunches'):
 for name,s in W[group].items():reserve(group+'_'+name,s['Position'],22)
reserve('Deep survey',W['DeepSurveyPoint'],26);reserve('Salt survey',W['SaltSurveyPoint'],24)
# Circumscribed horizontal arena incl full craft clearance.
reserve('Miremaw protected arena',W['MiremawArena']['Center'],math.hypot(38,38)+13)
formations=[]
# Evaluate new candidate against source footprint and conservative collision disk.
# Slope-bound formation datum uses exact min point for geological embedding.
def add_inside(zone,x,z,a,b,height,ang,seed,bank=False):
 rr=max(a,b)*1.06;f=floor(x,z)
 if f is None:return False
 if zone in ('SunlitShelf','Rootmaze','DeepGrotto'):
  band=next(q for q in W['Zones'] if q['Id']==zone);r=math.hypot(x,z)
  if z-rr<0 or r-rr<band['InnerRadius']+3 or r+rr>band['OuterRadius']-3:return False
 else:
  s=W['Regions']['Saltwater']
  if x-rr<s['MinX']+2 or x+rr>s['MaxX']-2 or z-rr<s['MinZ']+2 or z+rr>s['MaxZ']-2:return False
 if any(math.hypot(x-q['X'],z-q['Z'])<rr+q['Radius'] for q in res):return False
 if any(distseg((x,z),a0,b0)<rr+q['HalfWidth'] for q in routes for a0,b0 in zip(q['Points'],q['Points'][1:])):return False
 if any(q['Kind']=='ProposedInterior' and math.hypot(x-q['Position'][0],z-q['Position'][2])<(max(5,rr*.46) if bank else rr+q['ClearanceRadius']+3) for q in formations):return False
 # No new visual terrain intrudes into universal shallow cruise lane. Top
 # capped at -17.5, providing >3 studs vertical margin around level y=-10.
 top=min(f+height,-17.5 if zone!='DeepGrotto' else -34)
 if top-f<4:return False
 name=f'{zone}_'+('BedrockBank_' if bank else 'Mesa_')+f'{sum(q["Zone"]==zone and q["Kind"]=="ProposedInterior" for q in formations)+1:02}'
 formations.append({'Name':name,'Zone':zone,'Kind':'ProposedInterior','Shape':'TerracedBank' if bank else 'Mesa','Position':fv((x,f,z)),'HalfAxes':fv((a,b)),'Height':round(top-f,4),'YawDeg':round(ang,3),'Seed':seed,'ClearanceRadius':round(rr,5),'MaxY':round(top,4),'HabitatMembership':('SaltwaterApron' if zone=='SaltglassReach' and not (x-rr>=182 and x+rr<=388 and z-rr>=-345 and z+rr<=-175) else zone),'CollisionPolicy':'Requires registered geometric exclusion + visible matched proxy before runtime enabling'})
 return True
# Hand-placed scenic banks on actual approach + more distributed sites.
# Candidate testing may reject artistic intent when authored reservations conflict.
curated=[('SunlitShelf',172,149,13,9,10,18),('SunlitShelf',261,102,15,11,11,35),('SunlitShelf',210,125,12,8,10,80),('SunlitShelf',126,202,12,7,10,30),('Rootmaze',194,250,18,11,30,35),('Rootmaze',287,236,18,12,33,55),('Rootmaze',164,258,16,11,33,35),('Rootmaze',310,216,16,10,31,75),('Rootmaze',225,320,18,11,30,28),('Rootmaze',142,326,16,12,33,11),('DeepGrotto',220,451,23,13,70,30),('DeepGrotto',348,340,20,13,68,50)]
for i,q in enumerate(curated):add_inside(*q,seed=9001+i)
for zone,target,arange,brange,hrange,rrange in [
 ('SunlitShelf',36,(7,17),(5,10),(5,15),(197,268)),
 ('Rootmaze',45,(10,25),(6,17),(16,41),(305,382)),
 ('DeepGrotto',48,(14,34),(9,22),(30,92),(431,548))]:
 for i in range(2500):
  if sum(q['Zone']==zone and q['Kind']=='ProposedInterior' for q in formations)>=target:break
  angle=rng.uniform(5,175);r=rng.uniform(*rrange);a=rng.uniform(*arange);b=rng.uniform(*brange)
  x=r*math.cos(math.radians(angle));z=r*math.sin(math.radians(angle))
  add_inside(zone,x,z,a,b,rng.uniform(*hrange),angle+rng.uniform(38,135),rng.randrange(2**31))
for i in range(3500):
 if sum(q['Zone']=='SaltglassReach' and q['Kind']=='ProposedInterior' for q in formations)>=18:break
 # Edge banks with central navigation untouched.
 x=rng.uniform(167,403);z=rng.uniform(-351,-166)
 add_inside('SaltglassReach',x,z,rng.uniform(6,15),rng.uniform(5,10),rng.uniform(10,38),rng.uniform(0,180),rng.randrange(2**31))
# Lower connected geological banks form actual winding terrain, not a
# gallery of isolated towers. Deliberate overlap with already-reserved rock
# solids is allowed (same proposed obstacle area), never with real route,
# spawn, habitat, launch, survey or boss reservations.
# Evaluate curated east-side banks around actual safe expedition path.
for zone,x0,x1,z0,z1 in [
 ('SunlitShelf',174,272,126,218),('Rootmaze',173,301,176,332),
 ('DeepGrotto',210,381,312,502),('SaltglassReach',200,391,-340,-200)]:
 for side in (-1,1):
  for j in range(15):
   u=j/14;z=z0+(z1-z0)*u
   # Wind along opposing shoulders, varied low strata offset.
   x=(x0 if side==-1 else x1)+10*math.sin(u*math.pi*2+side*.5)
   a=rng.uniform(9,16);b=rng.uniform(5,9)
   add_inside(zone,x,z,a,b,rng.uniform(6,13) if zone=='SunlitShelf' else rng.uniform(9,23),90+rng.uniform(-18,18),rng.randrange(2**31),bank=True)
# Other sectors: angled connecting bank/plateaus among existing mesa
# neighbors. Exact route test runs on every new disk.
for zone,rtarget in [('SunlitShelf',24),('Rootmaze',32),('DeepGrotto',36),('SaltglassReach',18)]:
 basis=[f for f in formations if f['Zone']==zone and f.get('Shape')=='Mesa']
 for i in range(1400):
  if sum(f.get('Shape')=='TerracedBank' and f['Zone']==zone for f in formations)>=rtarget:break
  q=rng.choice(basis);x,y,z=q['Position'];ang=rng.uniform(0,math.tau);dist=rng.uniform(q['ClearanceRadius']*.70,q['ClearanceRadius']*1.55)
  x+=math.cos(ang)*dist;z+=math.sin(ang)*dist
  a=rng.uniform(8,17) if zone=='SunlitShelf' else rng.uniform(11,23);b=rng.uniform(4,10)
  h=rng.uniform(5,12) if zone=='SunlitShelf' else rng.uniform(8,20) if zone=='Rootmaze' else rng.uniform(13,30) if zone=='DeepGrotto' else rng.uniform(7,19)
  add_inside(zone,x,z,a,b,h,math.degrees(ang)+90+rng.uniform(-20,20),rng.randrange(2**31),bank=True)
# Genuine horizon rock curtain outside the admitted half-disc. Entire
# conservative circle remains outside 580; no proxy or extra region.
for i in range(40):
 angle=(i+.5)*180/40;rr=rng.uniform(35,46);depth=rng.uniform(22,33)
 r=581+max(rr,depth)*1.06+rng.uniform(2,6);x=r*math.cos(math.radians(angle));z=r*math.sin(math.radians(angle))
 formations.append({'Name':f'OuterDeep_Cliff_{i+1:02}','Zone':'DeepGrotto','Kind':'ExteriorBoundary','Position':fv((x,-133,z)),'HalfAxes':fv((rr,depth)),'Height':round(rng.uniform(58,118),4),'YawDeg':round(angle+90+rng.uniform(-12,12),3),'Seed':rng.randrange(2**31),'ClearanceRadius':round(max(rr,depth)*1.06,5),'CollisionPolicy':'Outside canonical admitted freshwater radius; no collision proxy'})
# Salt cove exterior cliff silhouettes: entire horizontal bounding circle
# outside cove. North wall uses existing exact physical boundary separately.
for side in ('West','East','North'):
 for i in range(10 if side!='North' else 11):
  a=rng.uniform(13,21);b=rng.uniform(10,15);rr=max(a,b)*1.06
  if side=='West':x=155-rr-2;z=(-145-rr-2)+(i/9)*(-365+rr+2-(-145-rr-2));ang=90+rng.uniform(-15,15)
  elif side=='East':x=415+rr+2;z=(-145-rr-2)+(i/9)*(-365+rr+2-(-145-rr-2));ang=90+rng.uniform(-15,15)
  else:x=155+i*26;z=-365-rr-2;ang=rng.uniform(-15,15)
  formations.append({'Name':f'SaltCove_{side}_{i+1:02}','Zone':'SaltglassReach','Kind':'ExteriorBoundary','Position':fv((x,-90,z)),'HalfAxes':fv((a,b)),'Height':round(rng.uniform(65,83),4),'YawDeg':round(ang,3),'Seed':rng.randrange(2**31),'ClearanceRadius':round(rr,5),'CollisionPolicy':'Entire conservative disk outside canonical salt rectangle; no collision proxy'})
# Northern apron underwater cliffs: wholly outside the admitted rectangle
# and away from the south disc seam. They give the harbor approach organic
# banks instead of a visible rectangular edge.
for side in ('West','East'):
 for i in range(6):
  a=rng.uniform(11,16);b=rng.uniform(8,12);rr=max(a,b)*1.06
  x=(-165-rr-2) if side=='West' else (415+rr+2)
  z=-124+i*19
  if z+rr>=-.5:continue
  formations.append({'Name':f'NorthApron_{side}_{i+1:02}','Zone':'SunlitShelf','Kind':'ExteriorBoundary','Position':fv((x,-34,z)),'HalfAxes':fv((a,b)),'Height':round(rng.uniform(22,31),4),'YawDeg':round(90+rng.uniform(-15,15),3),'Seed':rng.randrange(2**31),'ClearanceRadius':round(rr,5),'CollisionPolicy':'Wholly outside canonical north apron/south disc; no collision proxy'})
# Gate physical boundary is exactly two spans, 9 studs thick, Y -84..0.
# This is not a proposed new barrier. Keep exact aperture outside this art.
walls=[{'Name':f'GateRidge_{i+1}','Span':[s['MinX'],s['MaxX']],'Z':W['Gate']['BoundaryZ'],'MinY':-84,'MaxY':-.14,'HalfThickness':4.5,'Seed':48+i} for i,s in enumerate(W['Gate']['WallSpans'])]
payload={'SourceCommit':'334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56','AxisConvention':'Blender (X,-Z,Y); GLB Y-up coordinates (X,Y,Z); 1 unit=1 stud','ProtectedPoints':res,'ProtectedCorridors':routes,'Formations':formations,'GateWallVisuals':walls,'RuntimeNote':'Only exterior/boundary and exact existing replacements are authority-compatible without additional gameplay work. Interior formations are art placements and cannot be enabled as obstacles until map and physical collision contracts consume explicit conservative envelopes. All keep universal shallow −10 cruise clear.'}
(P/'terrain_plan.json').write_text(json.dumps(payload,indent=2))
from collections import Counter
print('Protected',len(res),'points',len(routes),'corridors; formations',Counter((q['Zone'],q['Kind']) for q in formations))
