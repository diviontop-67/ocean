"""Original complementary source-only environment meshes from NOAA habitat references."""
import math,random,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_majestic_landmarks import material,mesh,rock,tube,coral,export
def brine(lod):
 rng=random.Random(1206);stone=material('Brine rim cool shale',(.12,.20,.23));ivory=material('Carbonate pale crust',(.67,.62,.39));ochre=material('Sulphur gold rim',(.58,.32,.09));dark=material('Deep shadow water',(.055,.13,.17));surf=material('Brine teal surface',(.025,.26,.32),.35);rimlight=material('Glinting mineral edge',(.13,.65,.65),.7);anem=material('Soft violet anemone',(.52,.19,.42))
 n=24 if lod else 42
 angles=[2*math.pi*j/n for j in range(n)]
 # Asymmetric terraced rock perimeter with mineral-encrusted narrow inner shelf.
 shapes=[1+.12*math.sin(3*a+.2)+.07*math.cos(5*a)+.04*math.sin(9*a+2) for a in angles]
 verts=[];faces=[];mi=[]
 params=[(1.06,0.0),(1.04,.50),(.96,1.15),(.80,1.38),(.70,.92),(.62,.72),(.47,.69)]
 for k,(r,z) in enumerate(params):
  for j,a in enumerate(angles):
   f=shapes[j];zz=z+.16*math.sin(5*a+j*.13)*(k!=0)
   verts.append((r*9.1*f*math.cos(a),r*7.0*f*math.sin(a),max(0,zz)))
 for k in range(len(params)-1):
  for j in range(n):
   faces.append((k*n+j,k*n+(j+1)%n,(k+1)*n+(j+1)%n,(k+1)*n+j))
   mi.append((0 if k==0 else 1 if k in (1,2) else 2 if k==3 else 5 if k==4 and j%7==0 else 2 if k==4 else 3))
 mesh('CrustTerraces',verts,faces,[stone,ivory,ochre,dark,surf,rimlight],mi)
 # A single recessed surface with broad angular color variation; this is a static material, no physical fluid.
 vs=[(0,0,.875)]
 for j,a in enumerate(angles):
  vs.append((.72*9.1*shapes[j]*math.cos(a),.72*7*shapes[j]*math.sin(a),.875))
 fs=[(0,j+1,(j+1)%n+1) for j in range(n)]
 mesh('BrineVisualSurface',vs,fs,[surf],[0 for j in range(n)])
 for k in range(9):
  a=2*math.pi*k/9+.27;z=.35;s=1+.10*math.sin(3*a);x=8.4*s*math.cos(a);y=6.3*s*math.sin(a)
  rock(f'CarbonateOutcrop_{k}',(x,y,z),(.67+(.2*(k%2)),.57,.70+.35*(k%3)),[stone,ivory,ochre],500+k,seg=6 if lod else 9)
  if k%2==0:coral(f'BrineRimAnemone_{k}',(x,y,z+.64),.65+.18*(k%3),anem,rng,lod)
def basalt(lod):
 rng=random.Random(1312);charcoal=material('Basalt dark blue gray',(.095,.15,.19));gray=material('Basalt cold facets',(.21,.29,.33));mineral=material('Warm rusty fracture',(.38,.21,.13));cyan=material('Glowing pale blue mineral',(.07,.49,.65),1.2);coralm=material('Deep red branching fauna',(.57,.13,.19));ochre=material('Golden glassy fauna',(.72,.44,.14));mats=[charcoal,gray,mineral]
 # Spheroidal pillow lava lobes in sculpted layers: different shape families, no repeated stack of boxes.
 def pillow(name,c,scale,seed):
  rr=random.Random(seed);seg=8 if lod else 13;rings=5 if lod else 8;vs=[];fs=[];mi=[]
  az=rr.uniform(0,math.pi);lean=rr.uniform(-.28,.28)
  for k in range(rings):
   lat=-math.pi/2+.10+(math.pi-.20)*k/(rings-1)
   for j in range(seg):
    th=2*math.pi*j/seg;f=1+rr.uniform(-.13,.14);dx=scale[0]*math.cos(lat)*math.cos(th)*f;dy=scale[1]*math.cos(lat)*math.sin(th)*f;x=c[0]+dx*math.cos(az)-dy*math.sin(az)+lean*math.sin(lat);y=c[1]+dx*math.sin(az)+dy*math.cos(az);z=max(.03,c[2]+scale[2]*math.sin(lat)*f+.21*math.sin(th*2+lat)*math.cos(lat));vs.append((x,y,z))
  for k in range(rings-1):
   for j in range(seg):
    fs.append((k*seg+j,k*seg+(j+1)%seg,(k+1)*seg+(j+1)%seg,(k+1)*seg+j));mi.append(2 if (j*7+k*3+seed)%23==1 else 1 if (j+k*3+seed)%7 in (0,2,5) or k>=rings-2 else 0)
  fs.extend([tuple(reversed(range(seg))),tuple((rings-1)*seg+j for j in range(seg))]);mi.extend([0,1]);mesh(name,vs,fs,mats,mi)
 for row,(count,radius,z,sz) in enumerate([(8,5.6,1.35,(3.05,1.85,1.82)),(5,3.7,3.4,(3.0,1.75,2.0)),(4,1.9,5.6,(2.8,1.65,2.1)),(1,0,7.9,(2.75,1.7,1.88))]):
  for j in range(count):
   a=2*math.pi*j/count+row*.63;f=rng.uniform(.9,1.1);c=(radius*f*math.cos(a)+.38*row,radius*f*math.sin(a)-.14*row,z+rng.uniform(-.38,.35));sc=tuple(v*rng.uniform(.79,1.17) for v in sz)
   pillow(f'RoundedVolcanicLobe_{row}_{j}',c,sc,100+row*30+j)
 # Natural radiating attached fauna on lower shelves and small brilliant mineral shards.
 for j in range(7):
  a=j*2.399;r=5.2+(j%2)*1.1;x=r*math.cos(a);y=r*math.sin(a)
  rock(f'MineralFracture_{j}',(x,y,2.0),(.35,.42,.85+(j%3)*.32),[charcoal,gray,cyan if j%2 else mineral],555+j,seg=5 if lod else 7)
  if j%2:coral(f'BasaltFan_{j}',(x,y,2.3),1.3+.35*(j%3),coralm if j%3 else ochre,rng,lod)
 for j,(x,y,z) in enumerate([(-2.1,-1.6,4.9),(2.3,-2.0,5.0),(-1.6,2.6,5.4),(1.3,1.9,7.1)]):
  coral(f'CrestColonies_{j}',(x,y,z),1.1+.3*(j%3),ochre if j%2 else coralm,rng,lod)
if __name__=='__main__':
 for name,fn in [('Habitat_BrineRimPool_A',brine),('Terrain_PillowBasaltDome_A',basalt)]:
  for lod in (False,True):export(name,lod,fn)
