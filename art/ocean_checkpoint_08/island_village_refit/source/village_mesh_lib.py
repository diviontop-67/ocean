"""Original low-poly geometry batch shared from the authored Starter kit.
No external mesh or texture source. Roblox local XYZ -> Blender X,-Z,Y."""
import bpy,math
from mathutils import Vector,Matrix
B=lambda p:Vector((p[0],-p[2],p[1]))
M={}
class Batch:
 def __init__(self):self.groups={}
 def add(self,group,material,verts,faces):
  k=(group,material);v,f=self.groups.setdefault(k,([],[]));off=len(v);v.extend([tuple(x)for x in verts]);f.extend([tuple(off+i for i in q)for q in faces])
 def boxB(self,group,mat,center,dim,bevel=0,rotation=None):
  h=[max(.0001,float(x)/2)for x in dim];bb=min(float(bevel),min(h)*.46);vv=[];ff=[]
  if bb<.0001:
   signs=[(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]
   vv=[Vector(tuple(s[i]*h[i]for i in range(3)))for s in signs];ff=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
  else:
   import itertools
   D={}
   for axis in range(3):
    for s in itertools.product((-1,1),repeat=3):
     D[(axis,s)]=len(vv);vv.append(Vector(tuple(s[i]*(h[i] if axis==i else h[i]-bb)for i in range(3))))
   for axis in range(3):
    o=[i for i in range(3)if i!=axis]
    for t in (-1,1):
     q=[]
     for a,b in [(-1,-1),(1,-1),(1,1),(-1,1)]:
      s=[0,0,0];s[axis]=t;s[o[0]]=a;s[o[1]]=b;q.append(D[(axis,tuple(s))])
     ff.append(tuple(q))
   for i in range(3):
    for j in range(i+1,3):
     k=3-i-j
     for a in(-1,1):
      for b in(-1,1):
       s1=[0,0,0];s2=[0,0,0]
       s1[i]=s2[i]=a;s1[j]=s2[j]=b;s1[k]=-1;s2[k]=1
       ff.append((D[(i,tuple(s1))],D[(j,tuple(s1))],D[(j,tuple(s2))],D[(i,tuple(s2))]))
   for s in itertools.product((-1,1),repeat=3):ff.append(tuple(D[(i,s)]for i in range(3)))
   # Keep all normals outward, including each chamfer and corner.
   ff=[q if (vv[q[1]]-vv[q[0]]).cross(vv[q[2]]-vv[q[0]]).dot(sum((vv[i]for i in q),Vector()))>0 else tuple(reversed(q))for q in ff]
  center=Vector(center);rot=rotation if rotation is not None else Matrix.Identity(3)
  self.add(group,mat,[center+rot@p for p in vv],ff)
 def box(self,g,m,c,s,b=0):self.boxB(g,m,B(c),(s[0],s[2],s[1]),b)
 def beam(self,g,m,a,b,width,depth=None,bev=.025):
  a,b=B(a),B(b);d=b-a
  if d.length<1e-5:return
  r=d.to_track_quat('Z','Y').to_matrix()
  self.boxB(g,m,(a+b)/2,(width,depth or width,d.length),bev,r)
 def prism(self,g,m,polyR,y0,y1):
  # Horizontal polygon in Roblox x,z, real thick geometry.
  verts=[B((x,y,z))for y in(y0,y1)for x,z in polyR];n=len(polyR)
  faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
  self.add(g,m,verts,faces)
 def cyl(self,g,m,c,r,h,n=12,axis='Y'):
  center=B(c);up={'Y':Vector((0,0,1)),'Z':Vector((0,-1,0)),'X':Vector((1,0,0))}[axis]
  rmat=up.to_track_quat('Z','Y').to_matrix();verts=[]
  for zz in(-h/2,h/2):
   for i in range(n):
    t=2*math.pi*i/n;verts.append(center+rmat@Vector((r*math.cos(t),r*math.sin(t),zz)))
  ff=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
  self.add(g,m,verts,ff)
 def ring(self,g,m,c,r,thick,depth,n=24,axis='Z'):
  center=B(c);axisv={'Y':Vector((0,0,1)),'Z':Vector((0,-1,0)),'X':Vector((1,0,0))}[axis]
  rot=axisv.to_track_quat('Z','Y').to_matrix();verts=[]
  for zz in (-depth/2,depth/2):
   for rad in (r-thick,r):
    for i in range(n):
     t=2*math.pi*i/n;verts.append(center+rot@Vector((rad*math.cos(t),rad*math.sin(t),zz)))
  ff=[]
  for i in range(n):
   j=(i+1)%n
   ff.extend([(i,j,j+n,i+n),(i+2*n,i+3*n,j+3*n,j+2*n),(i,i+2*n,j+2*n,j),(i+n,j+n,j+3*n,i+3*n)])
  self.add(g,m,verts,ff)
 def finish(self,name):
  root=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(root);root.empty_display_type='PLAIN_AXES'
  # Static visual meshes share materials to reduce real native MeshPart
  # count. Preserve distinct roof/upper truss readability and glass; the
  # artist's individual source groups remain in the generator.
  merged={}
  for (group,mat),(verts,faces)in sorted(self.groups.items()):
   if name=="StormglassIslandBase":family="Island"
   elif group.startswith(("Roof","Skylight","Gable","Interior","SideShed","FrontRafter")):family="Roof"
   elif group.startswith(("Reception","Index","RearWallDecorative","Pendant","RearWallDisplay","HallSign")):family="Fixtures"
   else:family="Hall"
   v,f=merged.setdefault((family,mat),([],[]));off=len(v);v.extend(verts);f.extend([tuple(off+i for i in row)for row in faces])
  for (group,mat),(verts,faces)in sorted(merged.items()):
   mesh=bpy.data.meshes.new(group+'_'+mat);mesh.from_pydata(verts,[],faces);mesh.update()
   # Recalculate normals consistently for polygons/wood decorative parts.
   import bmesh
   bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
   ob=bpy.data.objects.new(group+'_'+mat,mesh);bpy.context.collection.objects.link(ob);ob.parent=root;mesh.materials.append(M[mat])
  return root
