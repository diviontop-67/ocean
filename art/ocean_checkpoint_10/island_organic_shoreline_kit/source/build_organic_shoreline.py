"""Original organic visual-only shoreline detail, exact actual land support.
All geometry remains inside the authored candidate reserves. No new collision."""
from pathlib import Path
import sys,bpy,math,hashlib,json,random
from mathutils import Vector
from math import sin,cos,pi
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;BASE=ART/'island_village_refit';sys.path.insert(0,str(BASE/'source'));import village_mesh_lib as L
from island_geometry_proof_lib import fresh,bvh_from_tris,yhit
PLAN=json.loads((P/'ORGANIC_SHORELINE_EXACT_PLAN.json').read_text());B=L.B;sha=lambda f:hashlib.sha256(Path(f).read_bytes()).hexdigest()
PAL={'SandCream':'#E9D5AA','SandWarm':'#DAB985','SandShade':'#C7AC7E','SandWet':'#B69C76','StoneCream':'#CEBC98','StoneSand':'#A99B7E','StoneWarm':'#928B81','StoneSlate':'#768480','StoneDark':'#627471','Soil':'#9D7950','SoilEdge':'#C5AA72','FoliageDark':'#466B45','Foliage':'#668B4C','FoliageLight':'#8CAD59','FoliageGold':'#A9B865','PalmDark':'#50784A','PalmGreen':'#759B51','PalmLight':'#98B859','Bark':'#986A44','BarkLight':'#B28654','PetalCream':'#F5E4BA','PetalGold':'#E4AF52','PetalCoral':'#D8846A','PetalDark':'#B96054'}
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);L.M={}
 for k,h in PAL.items():
  rgb=[int(h[i:i+2],16)/255 for i in (1,3,5)];rgb=tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in rgb);m=bpy.data.materials.get('Organic_'+k)or bpy.data.materials.new('Organic_'+k);m.use_nodes=True;m.diffuse_color=(*rgb,1);bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(*rgb,1);bs.inputs['Metallic'].default_value=0;bs.inputs['Roughness'].default_value=.86;L.M[k]=m
def iso(g,m,c,rx,ry,rz,seed,lo,q):
 # Small faceted irregular pebbles or shrub masses, not large balls.
 rng=random.Random(seed);n=5 if lo else 7;angle=rng.uniform(0,2*pi);verts=[];levels=[(-.74,.60),(-.20,1.0),(.46,.83),(.84,.44)];levels=levels[::] if not lo else [levels[0],levels[1],levels[-1]]
 for j,(h,r) in enumerate(levels):
  for i in range(n):
   a=angle+2*pi*i/n+(j%2)*.18;rr=r*rng.uniform(.90,1.06);verts.append(B((c[0]+rx*rr*cos(a),c[1]+ry*h,c[2]+rz*rr*sin(a))))
 verts.append(B((c[0]+rx*.04,c[1]-ry,c[2])));bot=len(verts)-1;verts.append(B((c[0]-rx*.09,c[1]+ry,c[2]+rz*.06)));top=len(verts)-1;ff=[]
 for i in range(n):
  a=(i+1)%n;ff.append((bot,a,i))
  for j in range(len(levels)-1):
   k=j*n;ff.extend([(k+i,k+a,k+n+i),(k+a,k+n+a,k+n+i)])
  k=(len(levels)-1)*n;ff.append((top,k+i,k+a))
 q.add(g,m,verts,ff)
def palm(q,g,x,z,h,rx,rz,seed,lo,grade):
 rng=random.Random(seed);bend=(rng.uniform(-.20,.20),rng.uniform(-.15,.15));n=6 if lo else 8;v=[];ff=[];levels=[(0,.16),(.2,.15),(.48,.125),(.75,.10),(1,.10)];levels=levels[::2] if lo else levels
 for j,(u,r)in enumerate(levels):
  xx=x+bend[0]*u*u;zz=z+bend[1]*u*u;yy=grade-.03+h*u
  for i in range(n):
   a=i*2*pi/n;v.append(B((xx+r*cos(a),yy,zz+r*sin(a))))
 ff=[tuple(reversed(range(n))),tuple(range((len(levels)-1)*n,len(levels)*n))]
 for k in range(len(levels)-1):
  for i in range(n):
   j=(i+1)%n;ff.append((k*n+i,k*n+j,(k+1)*n+j,(k+1)*n+i))
 q.add(g,'Bark',v,ff);c=(x+bend[0],grade+h-.03,z+bend[1]);iso(g,'PalmDark',c,.24,.23,.24,seed+7,lo,q)
 # Curved real continuous frond meshes rooted into the crown, one common endpoint.
 fronds=5 if lo else 8;steps=4 if lo else 6;off=rng.uniform(0,pi)
 for j in range(fronds):
  a=2*pi*j/fronds+off;length=rng.uniform(.75,1.0);height=rng.uniform(.24,.43);verts=[];faces=[]
  for i in range(steps+1):
   t=i/steps; xx=c[0]+rx*length*t*cos(a);zz=c[2]+rz*length*t*sin(a);yy=c[1]+sin(pi*t)*height-.28*t*t;w=.028+.19*sin(pi*t)**.72
   verts.extend([B((xx-w*sin(a),yy-.055*sin(pi*t),zz+w*cos(a))),B((xx,yy+.055*sin(pi*t),zz)),B((xx+w*sin(a),yy-.055*sin(pi*t),zz-w*cos(a)))])
   if i:
    p=(i-1)*3;k=i*3;faces.extend([(p,p+1,k+1,k),(p+1,p+2,k+2,k+1)])
  q.add(g,('PalmGreen','PalmLight','PalmDark')[j%3],verts,faces)
def flower(q,g,x,z,y,s,seed,lo):
 rng=random.Random(seed);h=s*rng.uniform(.62,.95);q.beam(g,'FoliageDark',(x,y-.021,z),(x,y+h,z),.042*s+.014,bev=.007)
 # Two real leaves and solid colored broad corolla. Petal centers physically
 # touch central calyx; no separated floating particle.
 iso(g,'FoliageLight',(x-.11*s,y+h*.40,z),.15*s,.06*s,.071*s,seed+2,True,q)
 iso(g,'Foliage',(x+.11*s,y+h*.62,z+.02*s),.15*s,.06*s,.072*s,seed+3,True,q)
 iso(g,'PetalGold',(x,y+h,z),.085*s,.05*s,.085*s,seed+1,True,q)
 n=4 if lo else 5;col=('PetalCream','PetalGold','PetalCoral','PetalDark')[seed%4]
 for i in range(n):
  a=i*2*pi/n;r=.10*s;iso(g,col,(x+r*cos(a),y+h+.006*s,z+r*sin(a)),.08*s,.045*s,.08*s,seed+i+5,True,q)
def patch(q,g,row,lo,tree,soil=False):
 x,z=row['X'],row['Z'];rx,rz=row['HalfExtent'];rng=random.Random(row['Seed']);n=12 if lo else 20;phase=rng.uniform(0,2*pi);shape=[.82+.09*sin(i*2*pi/n*3+phase)+.05*sin(i*2*pi/n*5-phase)for i in range(n)]
 layers=(0,.66,.89,1);mat=('Soil','SoilEdge','SoilEdge')if soil else {'WarmSand':('SandWarm','SandCream','SandShade'),'CreamSand':('SandCream','SandWarm','SandShade'),'WetSand':('SandWarm','SandShade','SandWet')}[row['Style']]
 def pt(i,r):
  a=i*2*pi/n;xx=x+rx*shape[i]*r*cos(a);zz=z+rz*shape[i]*r*sin(a);h=yhit(tree,xx,zz,.09,-1);assert h is not None,(row['Id'],xx,zz);return B((xx,h+(.015 if soil else .0065),zz))
 for j in range(3):
  a,b=layers[j:j+2]
  for i in range(n):
   k=(i+1)%n;v=[pt(i,a),pt(i,b),pt(k,b)]if not a else[pt(i,a),pt(i,b),pt(k,b),pt(k,a)];q.add(g,mat[j],v,[tuple(range(len(v)))])
def build(family,rows,lo,tree):
 reset();q=L.Batch();placements=[]
 for row in rows:
  g=row['Id'];x,z=row['X'],row['Z'];rx,rz=row['HalfExtent'];rng=random.Random(row['Seed'])
  def y(xx,zz):
   h=yhit(tree,xx,zz,.09,-1);assert h is not None,(g,xx,zz);return h
  if row['Kind']=='SandPatch':patch(q,g,row,lo,tree)
  elif row['Kind']=='RockPocket':
   # Mixed rounded angular ledge boulders, asymmetric groups rather than a line.
   n=3 if lo else 5;origin=rng.uniform(0,2*pi)
   for j in range(n):
    a=j*2*pi/n+origin;xx=x+rx*.45*cos(a);zz=z+rz*.42*sin(a);s=rng.uniform(.65,1);h=rng.uniform(.24,.70)*(1.15 if j==1 else .8);ax=rx*.34*s;az=rz*.36*s;grade=y(xx,zz);m=('StoneSlate','StoneWarm','StoneCream','StoneSand','StoneDark')[(j+row['Seed'])%5];iso(g,m,(xx,grade+h-.035,zz),ax,h,az,row['Seed']+j,lo,q)
   # Highest central irregular grounded rock, still inside reserved footprint.
   h=.65 if row['Group']=='SideCoastalRock' else .34;iso(g,'StoneSand'if row['Style']=='Sandstone'else'StoneSlate',(x,y(x,z)+h-.055,z),rx*.46,h,rz*.50,row['Seed']+55,lo,q)
  else:
   patch(q,g,row,lo,tree,True);tall=row['Group']=='SideOrganicGarden' and row['Style']=='AmberPalms'
   # Grounded varied foliage; modest companion accent, no giant repeated tiles.
   n=4 if lo else 6;start=rng.uniform(0,2*pi)
   for j in range(n):
    a=start+2*pi*j/n;xx=x+rx*.47*cos(a);zz=z+rz*.43*sin(a);s=rng.uniform(.72,1.04);h=(.42 if row['Kind']=='PromenadeGarden'else .66)*s;ax=rx*.23*s;az=rz*.23*s;grade=y(xx,zz);m=('FoliageDark','Foliage','FoliageLight','Foliage','FoliageGold')[(row['Seed']+j)%5];iso(g,m,(xx,grade+h-.035,zz),ax,h,az,row['Seed']+j+15,lo,q)
   if tall:
    # Two grouped wind-bent palms at nonuniform heights, seated close to
    # shrubs and kept within the pre-certified crown footprint.
    for j,sg in enumerate((-1,1)):
     xx=x+rx*.29*sg;zz=z+rz*.18*(1 if j==0 else-1);palm(q,g,xx,zz,4.65+1.1*j,rx*.42,rz*.39,row['Seed']+j*23,lo,y(xx,zz))
   else:
    # More intimate low flower beds by the central walk, with a little color.
    nf=3 if lo else 5
    for j in range(nf):
     a=start+2*pi*j/nf+.48;xx=x+rx*.24*cos(a);zz=z+rz*.21*sin(a);ss=.55 if row['Kind']=='PromenadeGarden' else .76;flower(q,g,xx,zz,y(xx,zz)+.015,ss,row['Seed']+j,lo)
  # Check actual source vertices by actual row before merging materials.
  points=[(v[0],v[2],-v[1])for (gg,m),(vs,fs)in q.groups.items()if gg==g for v in vs];assert points
  pts=np.array(points);a=pts.min(axis=0);b=pts.max(axis=0);assert a[0]>=x-rx-.003 and b[0]<=x+rx+.003 and a[2]>=z-rz-.003 and b[2]<=z+rz+.003,(g,a,b,row)
  placements.append({'Id':g,'ActualArtistBoundsRuntimeXYZ':[a.tolist(),b.tolist()],'VerticesBeforeMerge':len(pts)})
 # Static compatible same-material groups, but coast quadrants remain
 # separate bounded mesh leaves for streaming/render culling.
 root=bpy.data.objects.new(family+('_LOD1'if lo else''),None);bpy.context.collection.objects.link(root);merged={}
 place={r['Id']:r for r in rows}
 for (g,m),(vs,fs)in sorted(q.groups.items()):
  r=place[g];region=('East'if r['X']>=0 else'West')+('South'if r['Z']>=0 else'North');v,f=merged.setdefault((region,m),([],[]));off=len(v);v.extend(vs);f.extend([tuple(off+i for i in face)for face in fs])
 meshes=[]
 import bmesh
 for (r,m),(vs,fs)in merged.items():
  mesh=bpy.data.meshes.new(r+'_'+m);mesh.from_pydata(vs,[],fs);mesh.update();bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free();o=bpy.data.objects.new(r+'_'+m,mesh);bpy.context.collection.objects.link(o);o.parent=root;mesh.materials.append(L.M[m]);mesh.calc_loop_triangles();t=len(mesh.loop_triangles);assert 0<t<20000;meshes.append({'Name':o.name,'Triangles':t})
 name=root.name;blend=P/'models'/(name+'.blend');f=P/'models'/(name+'.glb');bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(blend),compress=True);bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',export_yup=True,export_animations=False,export_apply=True,export_materials='EXPORT')
 data={'Name':name,'ExactPlanSHA256':sha(P/'ORGANIC_SHORELINE_EXACT_PLAN.json'),'ExactGLBSHA256':sha(f),'ExactBlendSHA256':sha(blend),'TotalTriangles':sum(m['Triangles']for m in meshes),'MaxSingleMeshTriangles':max(m['Triangles']for m in meshes),'ActualRows':placements,'ActualMeshLeaves':meshes,'NoNewNativeCollisionOrAuthority':True};(P/'reports'/(name+'_authored.json')).write_text(json.dumps(data,indent=2)+'\n');print('ORGANIC_ART',name,len(rows),data['TotalTriangles'],data['MaxSingleMeshTriangles'],sha(f),flush=True)
if __name__=='__main__':
 for low in (False,True):
  f=BASE/'models'/('StormglassIslandBase'+('_LOD1'if low else'')+'.glb');tri,_,_=fresh(f);floor=tri[(tri[:,:,1].min(axis=1)>=-.005)&(tri[:,:,1].max(axis=1)<=.0651)];tree=bvh_from_tris(floor)
  for key,kinds in [('IslandOrganicShoreSand',['SandPatch']),('IslandCoastalRockEdgeArt',['RockPocket']),('IslandOrganicGardenAccents',['CoastalGarden','PromenadeGarden'])]:build(key,[r for r in PLAN['Rows']if r['Kind'] in kinds],low,tree)
