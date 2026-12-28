"""Read-only canonical shape/formation based offline scenic placement candidates.
This chooses *art staging only*, then validate selected disks directly in actual
WorldConfig and recalibrate exact authored model bounds. New native physics,
occlusion and creature/navigation authority require separate admission.
"""
import json,math
from pathlib import Path
P=Path(__file__).resolve().parent;W=json.loads((P/'canonical_world.json').read_text());T=json.loads((P/'terrain_plan.json').read_text())
R=W['Radial'];F=[q for q in T['Formations'] if q['Kind']=='ProposedInterior']
points=T['ProtectedPoints']+[
 {'Name':n,'X':x,'Y':y,'Z':z,'Radius':10.5} for n,x,y,z in [('JellyReefWest',205,-18,-263),('JellyReefSouth',249,-22,-288),('JellyReefMiddle',304,-20,-271),('JellyReefEast',368,-18,-308),('JellyReefNorth',266,-19,-210),('JellyReefChannel',350,-19,-230)]]
def radial_floor(r):
 for a,b in zip(R['FloorKnots'],R['FloorKnots'][1:]):
  if r<=b['Radius']:
   t=max(0,min(1,(r-a['Radius'])/(b['Radius']-a['Radius'])));return a['Y']+(b['Y']-a['Y'])*t
 return R['FloorKnots'][-1]['Y']
def floor(x,z):
 if z>=0 and math.hypot(x,z)<=580:return radial_floor(math.hypot(x,z))
 cells=R['SaltFloorCells'] if z<-145 else R['NorthFloorCells']
 for c in cells:
  if c['MinX']<=x<=c['MaxX'] and c['MinZ']<=z<=c['MaxZ']:
   u=(x-c['MinX'])/(c['MaxX']-c['MinX']);v=(z-c['MinZ'])/(c['MaxZ']-c['MinZ'])
   a,b,d,e=[c[k]['Y'] for k in ['A','B','D','C']]
   if c['AC']:return a*(1-u)+b*(u-v)+e*v if v<=u else a*(1-v)+d*(v-u)+e*u
   return a*(1-u-v)+b*u+d*v if u+v<=1 else b*(1-v)+d*(1-u)+e*(u+v-1)
def distseg(p,a,b):
 dx,dz=b[0]-a[0],b[1]-a[1];t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/max(1e-10,dx*dx+dz*dz)))
 return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dz)
def shape_clear(zone,x,z):
 spec=next(q for q in W['Zones'] if q['Id']==zone);r=math.hypot(x,z)
 if zone=='SaltglassReach':
  return min(x-182,388-x,z+345,-175-z)-2
 return min(z,r-spec['InnerRadius'],spec['OuterRadius']-r)-2
def space(zone,x,z,others=(),max_height=0,vertical_layers=False):
 c=shape_clear(zone,x,z)
 if c<4:return c
 y=floor(x,z)
 source_fish={r['Id'] for r in W['SpawnSites']}
 def protected(q):
  if vertical_layers and y is not None:
   # Conservative full sphere for actual site-local fish patrol/body and
   # verified decorative jelly drift. This is only preview siting, not a
   # promise of chase/lure native avoidance; real admission remains required.
   if q['Name'].startswith('JellyReef') and y+.04+max_height+2<q['Y']-10.5:return False
   if q['Name'] in source_fish and y+.04+max_height+2<q['Y']-10.5:return False
  return True
 safe=[q for q in points if protected(q)]
 c=min(c,min(math.hypot(x-q['X'],z-q['Z'])-q['Radius'] for q in safe)-1.5)
 if c<4:return c
 c=min(c,min(distseg((x,z),a,b)-q['HalfWidth'] for q in T['ProtectedCorridors'] for a,b in zip(q['Points'],q['Points'][1:]))-1.5)
 if c<4:return c
 c=min(c,min(math.hypot(x-q['Position'][0],z-q['Position'][2])-q['ClearanceRadius'] for q in F)-1.5)
 if others:c=min(c,min(math.hypot(x-q['Position'][0],z-q['Position'][2])-q['ReserveRadius'] for q in others)-3)
 return c
sites=[
 ('SunlitShelf','Landmark_SunkenTerrace_A',(181,163),'Major',11,170),
 ('Rootmaze','Landmark_RootmazeMonolith_A',(175,303),'Major',7.5,115),
 ('SaltglassReach','Landmark_SaltglassShrine_A',(285,-318),'Major',9.5,130),
 ('SaltglassReach','Landmark_SunkenSkiff_A',(216,-218),'Major',9,140),
 ('DeepGrotto','Landmark_DeepGeode_A',(-163,424),'Major',9,120),
 ('SunlitShelf','West drowned terrace court',(-143,173),'Minor',7,104),
 ('SunlitShelf','Central garden colonnade',(42,226),'Minor',7,90),
 ('SunlitShelf','Bright coastal approach remnants',(229,99),'Minor',6,90),
 ('Rootmaze','West root arch timber wreck',(-200,276),'Major',12,103),
 ('Rootmaze','Root central broken passage',(68,325),'Minor',8,90),
 ('Rootmaze','Root east submerged structure',(263,262),'Minor',8,90),
 ('DeepGrotto','East crystal gate sanctuary',(163,449),'Major',16,125),
 ('DeepGrotto','Central drowned rib memorial',(32,466),'Major',12,115),
 ('DeepGrotto','Outer far crystals and fossils',(-302,357),'Minor',9,115),
 ('SaltglassReach','East coral colonnade',(356,-284),'Minor',6,90),
 ('SaltglassReach','Northern salt ruin court',(304,-183),'Minor',6,90),
]
# Choose the largest reasonable contiguous floor patch near real landmarks;
# reserve major centers before satellites. No fake new canonical markers.
selected=[];rejected=[]
height_limits={'Landmark_SunkenTerrace_A':4.3,'Landmark_RootmazeMonolith_A':9,'Landmark_SaltglassShrine_A':8,'Landmark_SunkenSkiff_A':4.4,'Landmark_DeepGeode_A':10}
for zone,name,target,role,radius,lim in sites:
 tx,tz=target;options=[]
 for x in range(math.floor(tx-lim),math.ceil(tx+lim)+1,3):
  for z in range(math.floor(tz-lim),math.ceil(tz+lim)+1,3):
   d=math.hypot(x-tx,z-tz)
   if d>lim or d<17:continue
   c=space(zone,x,z,selected,height_limits.get(name,0),False)
   if c<radius:continue
   y=floor(x,z)
   if y is None:continue
   vals=[floor(x+radius*math.cos(math.tau*i/16),z+radius*math.sin(math.tau*i/16)) for i in range(16)]
   if any(v is None for v in vals) or max(vals+[y])-min(vals+[y])>.8:continue
   route=min(distseg((x,z),a,b) for q in T['ProtectedCorridors'] for a,b in zip(q['Points'],q['Points'][1:]))
   # Near enough to known routes to create a visible landmark, slightly
   # favor wider patch and select overall visual distance to motif target.
   score=d+max(0,route-38)*.23-min(10,c-radius)*.8
   options.append((score,x,y,z,c,route,d))
 vertical=False
 if not options and name in height_limits:
  # Second, explicitly identified vertical-layer preview search. Keep all
  # main routes and other physical structure reserves unchanged.
  h=height_limits[name]
  for x in range(math.floor(tx-lim),math.ceil(tx+lim)+1,2):
   for z in range(math.floor(tz-lim),math.ceil(tz+lim)+1,2):
    d=math.hypot(x-tx,z-tz)
    if d>lim or d<17:continue
    c=space(zone,x,z,selected,h,True)
    if c<radius:continue
    y=floor(x,z)
    if y is None:continue
    vals=[floor(x+radius*math.cos(math.tau*i/16),z+radius*math.sin(math.tau*i/16)) for i in range(16)]
    if any(v is None for v in vals) or max(vals+[y])-min(vals+[y])>.8:continue
    route=min(distseg((x,z),a,b) for q in T['ProtectedCorridors'] for a,b in zip(q['Points'],q['Points'][1:]))
    score=d+max(0,route-38)*.23-min(10,c-radius)*.8
    options.append((score,x,y,z,c,route,d))
  vertical=bool(options)
 if not options and name=='Landmark_SunkenTerrace_A':
  # Entire actual Shelf ring, not merely the east hero view. This keeps the
  # authentic full model if a safe western/coastal vista exists.
  for x in range(-272,273,3):
   for z in range(4,274,3):
    c=space(zone,x,z,selected,height_limits[name],True)
    if c<radius:continue
    y=floor(x,z)
    if y is None:continue
    vals=[floor(x+radius*math.cos(math.tau*i/16),z+radius*math.sin(math.tau*i/16)) for i in range(16)]
    if any(v is None for v in vals) or max(vals+[y])-min(vals+[y])>.8:continue
    route=min(distseg((x,z),a,b) for q in T['ProtectedCorridors'] for a,b in zip(q['Points'],q['Points'][1:]))
    d=math.hypot(x-tx,z-tz);score=min(d,150)*.45+max(0,route-38)*.6-min(10,c-radius)
    options.append((score,x,y,z,c,route,d))
  vertical=bool(options)
 if not options:
  rejected.append({'Zone':zone,'Name':name,'RequestedRadius':radius});continue
 score,x,y,z,c,route,d=min(options)
 selected.append({'Zone':zone,'Name':name,'Role':role,'Position':[x,y+.04,z],'ReserveRadius':radius,'ClearRadius':round(c,2),'VerticalLayerPreviewOnly':vertical,'FromExistingTarget':round(d,1),'FromNearestMajorRoute':round(route,1),'YawDeg':round(math.degrees(math.atan2(tz-z,tx-x)),1),'Authority':'Potential art only; exact model footprint, primitive/physical/native admission unresolved'})
out={'SourceCommit':T['SourceCommit'],'Selected':selected,'Rejected':rejected}
(P/'architecture_cluster_candidates.json').write_text(json.dumps(out,indent=2))
print('Architecture floor site candidates',len(selected),'of',len(sites))
for p in selected:print(p['Zone'],p['Name'],p['Position'],'reserve',p['ReserveRadius'],'available',p['ClearRadius'],'near route',p['FromNearestMajorRoute'])
print('unfit',rejected)
