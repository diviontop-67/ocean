"""Fast, honest preview of actual fresh-imported GLB triangles using
Blender's native BVHTree ray casting. Original scene renderer, not AI
concept art, not Studio screenshot. Simple stylized material lighting.
"""
import bpy,sys,math,struct,zlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parent.parent
def B(p):return Vector((p[0],-p[2],p[1]))
def clean():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def imported(key,offset=(0,0,0)):
 before=set(bpy.context.scene.objects)
 bpy.ops.import_scene.gltf(filepath=str(P/'models'/(key+'.glb')))
 new=[o for o in bpy.context.scene.objects if o not in before]
 for ob in new:
  if ob.parent not in new:ob.location+=B(offset)
 bpy.context.view_layer.update()
def linear_to_srgb(x):
 x=max(0,min(1,x));return x*12.92 if x<=.0031308 else 1.055*x**(1/2.4)-.055
def scene():
 verts=[];faces=[];mats=[]
 for obj in bpy.context.scene.objects:
  if obj.type!='MESH':continue
  obj.data.calc_loop_triangles();off=len(verts)
  verts.extend([obj.matrix_world@v.co for v in obj.data.vertices])
  for f in obj.data.loop_triangles:
   faces.append(tuple(off+i for i in f.vertices));mat=obj.data.materials[obj.data.polygons[f.polygon_index].material_index]
   bs=mat.node_tree.nodes.get('Principled BSDF')if mat.use_nodes else None
   c=tuple(bs.inputs['Base Color'].default_value)if bs else tuple(mat.diffuse_color)
   alpha=float(bs.inputs['Alpha'].default_value)if bs else c[3]
   if 'GlassBlue'in mat.name:alpha=.23
   mats.append((c[:3],alpha,'LightWarm'in mat.name))
 tree=BVHTree.FromPolygons(verts,faces,all_triangles=True)
 return tree,mats
def writepng(path,w,h,rows):
 def chunk(tag,data):
  return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
 raw=b''.join(b'\0'+r for r in rows)
 path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw,7))+chunk(b'IEND',b''))
def render(name,loc,target,ortho=None,lens=35,sz=(1000,640)):
 tree,mats=scene();w,h=sz;cam=B(loc);fwd=(B(target)-cam).normalized();right=fwd.cross(Vector((0,0,1))).normalized();up=right.cross(fwd).normalized()
 tan=36/(2*lens);sun=Vector((-.45,.62,.75)).normalized();fill=Vector((.7,-.3,.45)).normalized()
 def shadow(pos,normal,direction):
  at=pos+normal*.012
  for k in range(3):
   q,n,i,dist=tree.ray_cast(at,direction,200)
   if q is None:return 1.
   if mats[i][1]>.9:return .34
   at=q+direction*.015
  return .70
 def ground(o,d):
  if d.z>=-1e-6:return None
  t=(-.36-o.z)/d.z
  return t if t>.001 else None
 def trace(o,d,depth=0):
  p,n,i,dist=tree.ray_cast(o,d,300);gd=ground(o,d)
  if gd is not None and (p is None or gd<dist):
   q=o+d*gd;sh=shadow(q,Vector((0,0,1)),sun);base=(.31,.48,.51)
   illumination=.63+.35*sh;fade=1-min(.30,gd*.0015)
   return tuple(c*illumination*fade for c in base)
  if p is None:
   v=max(0,min(1,d.z*.6+.5));return(.32+.14*v,.48+.15*v,.53+.15*v)
  rgb,a,emit=mats[i]
  if n.dot(d)>0:n=-n
  nd=max(0,n.dot(sun));fd=max(0,n.dot(fill))
  sh=shadow(p,n,sun)if nd>.03 else .34
  lighting=.43+.57*nd*sh+.11*fd
  if emit:lighting=1.35
  # A gentle actual face-normal highlight; avoid crushing warm wood.
  c=tuple(min(1,x*lighting)for x in rgb)
  if a<.93 and depth<5:
   nxt=trace(p+d*.015,d,depth+1)
   c=tuple(c[j]*a+nxt[j]*(1-a)for j in range(3))
  return c
 rows=[]
 for iy in range(h):
  row=bytearray()
  for ix in range(w):
   u=(2*(ix+.5)/w-1);v=(1-2*(iy+.5)/h)*h/w
   if ortho:
    o=cam+right*(u*ortho*.5)+up*(v*ortho*.5);d=fwd
   else:
    o=cam;d=(fwd+right*(u*tan)+up*(v*tan)).normalized()
   col=trace(o,d)
   row.extend(int(round(255*linear_to_srgb(x)))for x in col)
  rows.append(bytes(row))
  if iy%120==0:print(name,iy,'/',h,flush=True)
 out=P/'previews'/(name+'.png');writepng(out,w,h,rows);print('ACTUAL GLB BVH RENDER',name,out.stat().st_size,flush=True)
clean();imported('AquariumPlotPad');imported('AquariumRoom_StarterHall',(0,0,-19))
render('StarterPlot_FINAL_ActualGLB_Exterior',(36,24,-55),(0,4,-21),51,sz=(860,550))
render('StarterHall_FINAL_ActualGLB_Interior',(0,4.65,-31.40),(0,3.7,-12.8),None,23,sz=(860,550))
render('StarterHall_FINAL_ActualGLB_Reception',(-1.8,4.5,-26.6),(10.4,1.7,-29.1),None,36,sz=(820,525))
clean();imported('AquariumPlotPad')
render('PlotPad_FINAL_ActualGLB_Overview',(51,68,-65),(0,0,0),108,sz=(860,550))
