"""Original region-aware low-profile visual ground dressing, source-defined
route/ecology placement, never native collision or new terrain authority."""
import json,math,random,hashlib
from pathlib import Path
B=Path(__file__).resolve().parents[1];T=B.parent;P=T/'source';ns={'__file__':str(P/'plan_architecture_clusters.py')};exec((P/'plan_architecture_clusters.py').read_text().split('sites=[')[0],ns)
W,D,F=ns['W'],ns['T'],ns['floor'];forms=[q for q in D['Formations']if q['Kind']=='ProposedInterior'];rng=random.Random(6812931);rows=[];shapes=('AlgaeVeil','ShellMineralBed','CreepingSeaFlower','MineralRibbon')
def zone(x,z):
 r=math.hypot(x,z)
 if z<-175 and 182<x<388 and -345<z<-175:return 'SaltglassReach'
 if z>=0:
  if 180<r<270:return 'SunlitShelf'
  if 300<r<380:return 'Rootmaze'
  if 430<r<580:return 'DeepGrotto'
 return None

def safe(x,z,r):
 q=zone(x,z);y=F(x,z)
 if not q or y is None or ns['shape_clear'](q,x,z)<r+.75:return None
 # Actual complete radial/planar CONSTANT bed, not a false flat ramp.
 samples=[(x+r*math.cos(j*math.tau/40),z+r*math.sin(j*math.tau/40))for j in range(40)]
 if any(zone(a,b)!=q or F(a,b) is None or abs(F(a,b)-y)>.0002 for a,b in samples):return None
 # No expensive hidden floor overlay under actual formation core. Edges may
 # nest visually flush beneath naturally raised actual bedrock, never float.
 if any(math.hypot(x-f['Position'][0],z-f['Position'][2])<f['ClearanceRadius']*.67 for f in forms):return None
 if any(math.hypot(x-p['Position'][0],z-p['Position'][2])<.72*(r+p['Radius']) for p in rows):return None
 return q,y

def add(x,z,r,ratio,yaw,kind,anchor,depth=False):
 r=round(r,3);x,z=round(x,3),round(z,3);rr=safe(x,z,r)
 if rr is None:return False
 q,y=rr;seed=rng.randrange(2**31);rows.append({'Id':f'BenthicPatch_{len(rows)+1:04d}','Zone':q,'Position':[x,y,z],'Radius':r,'AxisRatio':ratio,'YawWorldDeg':yaw,'Kind':kind,'Seed':seed,'SourceAnchor':anchor,'ChannelAccent':depth,'VisualOnly':True,'Collider':False,'MaxFloorOffset':.098,'MinFloorOffset':.023});return True
# Along actual routes, generous irregular textured mats on each shoulder,
# no periodic grid. Leave central clear channel; sparse neutral flush accents
# preserve route readability and do not affect full hull clearance.
for q in D['ProtectedCorridors']:
 distance=0
 for a,b in zip(q['Points'],q['Points'][1:]):
  dx,dz=b[0]-a[0],b[1]-a[1];ll=math.hypot(dx,dz);fx,fz=dx/ll,dz/ll;at=3+rng.uniform(0,9)
  while at<ll:
   cx,cz=a[0]+fx*at,a[1]+fz*at;yaw=math.degrees(math.atan2(fz,fx))+rng.uniform(-55,55);side=-1 if int(distance/16+rng.random()*.4)%2 else 1
   for j in range(2):
    # neighboring botanical clusters different broad form, not a repeated tile.
    off=(6.5+rng.uniform(3,9))*side*(1 if j==0 else -1);x=cx+fz*off+fx*rng.uniform(-3,3);z=cz-fx*off+fz*rng.uniform(-3,3);rad=rng.uniform(6.2,11.3);kind=shapes[(len(rows)+j+int(distance))%len(shapes)]
    for k in range(4):
     if add(x,z,rad*(1-k*.13),rng.uniform(.52,.91),yaw+rng.uniform(-20,20),kind,q['Name'],False):break
     x+=fz*side*1.7;z-=fx*side*1.7
   # Every third local group slight central sediment swatch at bed only;
   # actual collision/route is still canonically exact and unobstructed.
   if rng.random()<.30:add(cx,cz,rng.uniform(3.5,6.3),rng.uniform(.37,.62),yaw,'MineralRibbon',q['Name'],True)
   advance=rng.uniform(13,23);distance+=advance;at+=advance
# Additional coherent real habitat/landmark base community carpets around
# actual canonical sites (not per-camera staging or invented resources).
anchors=[]
for q in W['HabitatSites']:
 if q['ZoneId'] in ('SunlitShelf','Rootmaze','DeepGrotto','SaltglassReach'):
  p=q['Position'];anchors.append((q['Id'],q['ZoneId'],p['X'],p['Z'],q['AvoidRadius']))
for q in json.load(open(P/'majestic_layout_proposal.json'))['NewMajesticPlacements']:
 anchors.append((q['Id'],q['Zone'],q['Position'][0],q['Position'][2],q['Radius']))
# Existing source ecology gives visual clustering beyond only hero previews.
for name,zid,cx,cz,r0 in anchors:
 for j in range(2):
  ang=rng.uniform(0,math.tau)+j*1.3;rad=rng.uniform(5.8,10.8);dist=r0+rad*.60+rng.uniform(.8,4)
  for k in range(8):
   aa=ang+k*.83;x=cx+dist*math.cos(aa);z=cz+dist*math.sin(aa)
   if zone(x,z)!=zid:continue
   if add(x,z,rad,rng.uniform(.45,.88),math.degrees(aa)+rng.uniform(-30,30),shapes[(len(rows)+j)%len(shapes)],name,False):break
from collections import Counter
report={'Scope':'Actual original broad visual-only benthic floor cover. No native collision, loot, vegetation interaction, spawn or terrain change. Plan uses canonical true supported constant floor, exact zone, existing route/habitat/model source anchors. Floor collision margin .25 unchanged.','SourceCommit':D['SourceCommit'],'Counts':dict(Counter(q['Zone']for q in rows)),'Patches':rows,'MaxVisualOffsetStuds':.098,'MinVisualOffsetStuds':.023}
path=B/'source'/'BenthicFloorPlan.json';path.write_text(json.dumps(report,indent=2));print(len(rows),report['Counts'],hashlib.sha256(path.read_bytes()).hexdigest())
