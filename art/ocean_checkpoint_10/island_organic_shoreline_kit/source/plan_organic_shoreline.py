"""Additive visual-only organic common shoreline design, derived from the
actual approved 195-point source island union, exact native reserves and
existing scene props/routes. Never extend walkable land or water authority."""
from pathlib import Path
import json,hashlib,math,random
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';market=ART/'island_public_market_completion/PUBLIC_MARKET_COMMON_PLAN.json';base=B/'VILLAGE_LAYOUT_SOURCE_PLAN.json';d=json.loads(base.read_text());m=json.loads(market.read_text());outline=json.loads((B/'reports/StormglassIslandBase_authored.json').read_text())['ExactCanonicalOutlineXZ'];assert len(outline)==195;asmbly=json.loads((B/'reports/ACTUAL_COMMON_ISLAND_ASSEMBLY_SOURCE_MANIFEST.json').read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
reserved=[(p['Id'],p['XZ'])for p in d['Plots']]+[('CompactShops',d['ShopReservedXZ']),('HarborAndProtectedDock',d['HarborReservedXZ'])];props=[]
for o in d['DecorativeProps']:
 x,z=o['X'],o['Z'];rx,rz=o['HalfExtent'];props.append((o['Id'],[x-rx,z-rz,x+rx,z+rz]))
for r in asmbly['ExactActualGLBPlacements']:
 key=r['Tag'];x,y,z=r['PositionLocalRobloxXYZ'];s=r['UniformScale'];rad={'NativePalm':(4.25,4.25),'NativeShrub':(1.75,1.75),'NativeLamp':(1.0,1.52),'NativeBench':(2.60,1.15)}.get(key)
 if rad:rx,rz=rad[0]*s,rad[1]*s;props.append((key+str((x,z)),[x-rx,z-rz,x+rx,z+rz]))
for o in m['MarketCanopies']:props.append((o['Id']+'_MarketCanopy',o['WorldConservativeRoofBoxXZ']))
for o in m['FlatPublicInlays']:
 x,z=o['CenterXZ'];r=o['Radius'];props.append((o['Id']+'_PublicGroundInlay',[x-r,z-r,x+r,z+r]))
routes=m['ActualExistingProtectedRoutes']+m['AdditionalNativeStandApproachVerificationRoutes']
def inside(x,z):
 hit=False
 for i,(a,b) in enumerate(outline):
  c,e=outline[(i+1)%len(outline)]
  if (b>z)!=(e>z) and x<(c-a)*(z-b)/(e-b)+a:hit=not hit
 return hit
def distedge(x,z):
 best=1e6
 for i,(a,b)in enumerate(outline):
  c,e=outline[(i+1)%len(outline)];dx,dz=c-a,e-b;den=dx*dx+dz*dz;t=max(0,min(1,((x-a)*dx+(z-b)*dz)/max(1e-12,den)));best=min(best,math.hypot(x-(a+t*dx),z-(b+t*dz)))
 return best
def hit(a,b,p=.0):return a[0]<b[2]+p and a[2]>b[0]-p and a[1]<b[3]+p and a[3]>b[1]-p
def crosses(a,b,r,pad):
 x0,z0,x1,z1=r;x0-=pad;z0-=pad;x1+=pad;z1+=pad;dx=b[0]-a[0];dz=b[1]-a[1];lo=0.;hi=1.
 for P,Q in ((-dx,a[0]-x0),(dx,x1-a[0]),(-dz,a[1]-z0),(dz,z1-a[1])):
  if abs(P)<1e-9:
   if Q<0:return False
  else:
   t=Q/P
   if P<0:lo=max(lo,t)
   else:hi=min(hi,t)
   if lo>hi:return False
 return True
claims=[];rows=[];trials=0
def ok(x,z,rx,rz,kind):
 global trials;trials+=1
 bb=[x-rx,z-rz,x+rx,z+rz]
 for a,b in reserved:
  if hit(bb,b,.16):return False
 # An entire conservative actual artist rectangle inside the exact
 # canonical polygon, with minimum land reserve. Never touch water.
 for xx in (-rx,-rx*.5,0,rx*.5,rx):
  for zz in (-rz,-rz*.5,0,rz*.5,rz):
   if not inside(x+xx,z+zz) or distedge(x+xx,z+zz)<(.16 if kind=='SandPatch'else.32):return False
 if kind!='SandPatch':
  for a,b in props+claims:
   if hit(bb,b,.22):return False
  for r in routes:
   for a,b in zip(r['Points'],r['Points'][1:]):
    if crosses(a,b,bb,r['HalfWidth']+.65):return False
 return True
def propose(kind,group,x,z,rx,rz,seed,style,offsets):
 for dx,dz,scale in offsets:
  xx=x+dx;zz=z+dz;r=rx*scale;s=rz*scale
  if ok(xx,zz,r,s,kind):
   oid=f'{group}_{len(rows)+1:02d}';row={'Id':oid,'Kind':kind,'Group':group,'X':round(xx,4),'Z':round(zz,4),'HalfExtent':[round(r,4),round(s,4)],'Style':style,'Seed':seed,'VisualOnly':True};rows.append(row)
   if kind!='SandPatch':claims.append((oid,[xx-r,zz-s,xx+r,zz+s]))
   return True
 return False
# Sand pockets are soft irregular flush layers on the actual existing
# ground. Sizes vary by shore curvature; don't place any outside true land.
for sy in(-1,1):
 for j,z in enumerate((-92,-78,-56,-31,26,50,76,93)):
  rx=2.5+((j*7+int(sy>0))%4)*.32;rz=4.3+((j*3)%5)*.76
  offs=[(sy*dx,dz,sc)for sc in(1,.86,.70)for dx in(0,-.8,1.0,-1.6)for dz in(0,-2.2,2.3)]
  propose('SandPatch','SideScallop',sy*122.2,z+(.8 if sy>0 else-1.1),rx,rz,800+j*13+(sy>0)*170,'WarmSand'if j%2 else'CreamSand',offs)
for sy in(-1,1):
 for j,x in enumerate((-102,-76,-55,-24,5,30,61,88,111)):
  rx=4.2+(j%4)*.67;rz=1.1+(j%3)*.27;offs=[(dx,sy*dz,sc)for sc in(1,.83,.68)for dz in(0,-.8,.8,-1.45)for dx in(0,-1.6,2.0)]
  propose('SandPatch','NorthSouthSandyLobe',x,sy*102.0,rx,rz,1500+j*7+(sy>0)*180,'CreamSand'if j%2 else'WetSand',offs)
# Irregular clustered solid beach stones, entirely within actual dry land.
for sy in(-1,1):
 for j,z in enumerate((-91,-62,-47,-27,30,54,83,97)):
  rx=2.0+(j%3)*.18;rz=2.15+(j%4)*.35;offs=[(sy*dx,dz,sc)for sc in(1,.85,.72)for dx in(0,-1.3,.65,-2.2)for dz in(0,-3.3,3.5,-5.0,5.5)]
  propose('RockPocket','SideCoastalRock',sy*124.0,z+(1.4 if sy>0 else-.8),rx,rz,2200+j*31+(sy>0)*310,'SlateCream'if j%2 else'Sandstone',offs)
# Small mixed rock pockets between the original equally spaced palms.
for sy in(-1,1):
 for j,x in enumerate((-94,-56,-18,19,57,95)):
  offs=[(dx,sy*dz,sc)for sc in(1,.83,.67)for dz in(0,-.6,.8,-1.1)for dx in(0,-2.1,2.1)]
  propose('RockPocket','BackCoastalRock',x+((j%3)-1)*1.2,sy*102.0,1.85,1.16,2900+j*23+(sy>0)*180,'WarmGrey',offs)
# Grouped small wind-bent palms, low mixed rounded bushes and colorful
# planted understory deliberately between original row of maples/palms.
for sy in(-1,1):
 for j,z in enumerate((-88,-53,-29,29,56,91)):
  offs=[(sy*dx,dz,sc)for sc in(1,.86,.72)for dx in(0,-.9,1.1)for dz in(0,-3.6,3.3,-5.2,5.5)]
  propose('CoastalGarden','SideOrganicGarden',sy*119.55,z+(1.5 if sy>0 else-1),2.80,3.05,3600+j*53+(sy>0)*430,('AmberPalms','CoralBush','LeafCluster')[(j+(sy>0))%3],offs)
for sy in(-1,1):
 for j,x in enumerate((-94,-56,-18,19,57,95)):
  offs=[(dx,sy*dz,sc)for sc in(1,.78,.65)for dz in(0,-.55,.75,-1.0)for dx in(3,-3,5.0,-5.0,0)]
  propose('CoastalGarden','BackMixedLowGarden',x+(((-4,3,-2,5,-3,2)[j])if sy>0 else 0),sy*(101.0+(.14*math.sin(j+1)if sy>0 else 0)),1.90,1.20,4300+j*23+(sy>0)*220,'CoralBush'if j%2 else'LeafCluster',offs)
# Distinct small flower garden pockets in free public strip; no scenery
# is allowed inside any previous actual walk, marketplace or plot reserve.
for sy in(-1,1):
 for j,x in enumerate((-103,-61,-13,17,59,103)):
  offs=[(dx,sy*dz,sc)for sc in(1,.87,.70)for dz in(0,-1.3,.8,-2.3)for dx in(0,-3.1,3.0,-5.0,5.2,7.0)]
  propose('PromenadeGarden','PublicLayeredFlowerPocket',x+((4,-5,3,4,-3,-2)[j]if sy>0 else 0),sy*(13.0+(.4*math.sin(j*1.3)if sy>0 else 0)),1.65+(j%3)*.23,1.00+(j%2)*.17,5000+j*47+(sy>0)*240,('CoastalCream','CoralBush','AmberPalms')[(j+(sy>0))%3],offs)
from collections import Counter
stats=Counter(v['Kind']for v in rows);assert stats['SandPatch']>=12 and stats['RockPocket']>=8 and stats['CoastalGarden']>=6 and stats['PromenadeGarden']>=4,stats
out={'Schema':'TempestTideOrganicPublicShorelineCandidateV1','ExactPreviousIslandPlanSHA256':sha(base),'ExactNewPublicMarketPlanSHA256':sha(market),'ExactActualExistingCanonicalOutlineSourceSHA256':sha(B/'reports/StormglassIslandBase_authored.json'),'ExactCanonicalWorldConfigSHA256':d['SourceWorldConfigSHA256'],'ExactNativeLandFootprintUnchanged':True,'ActualOutlineVertexCount':len(outline),'ExactOriginalSixPlotReserves':d['Plots'],'ProtectedShopAndHarborReserves':reserved[-2:],'NoWalkableLandExtensionOrWaterApproachIntrusion':True,'ActualCandidateRectangleTests':trials,'CountsByKind':dict(stats),'Rows':rows,'NoNewGameplayCollisionOrNativeAuthority':True};f=P/'ORGANIC_SHORELINE_EXACT_PLAN.json';f.write_text(json.dumps(out,indent=2)+'\n');print('EXACT_ORGANIC_SHORE_PLAN',stats,trials,sha(f))
