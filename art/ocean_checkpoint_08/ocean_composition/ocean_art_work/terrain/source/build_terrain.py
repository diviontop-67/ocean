"""Tempest Tide native-scale ocean geology. All geometry is original.
Run Blender 4.3: blender -b -t 2 --python build_terrain.py -- --sector  OR --full.
Authoring axis Blender X,-Z,Y = Roblox X,Z,Y. Exported glTF is Y-up.
"""
import bpy,bmesh,math,random,json,sys,time
import numpy as np
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parent; OUT=P.parent; W=json.loads((P/'canonical_world.json').read_text()); PLAN=json.loads((P/'terrain_plan.json').read_text())
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
FULL='--full' in args; LOD='--lod' in args; FAST='--fast' in args; NO_RENDER='--no-render' in args
rng=random.Random(4122026)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for m in list(bpy.data.meshes):
 if m.users==0:bpy.data.meshes.remove(m)
for c in list(bpy.data.collections):
 if c.name!='Collection' and c.users==0:bpy.data.collections.remove(c)
scene=bpy.context.scene
def collection(name):
 c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
COL={n:collection(n) for n in ['00_Canonical_Bed_Visual','01_Sunlit_Shelf','02_Rootmaze','03_Deep_Grotto','04_Saltglass_Reach','05_Exterior_Cliffs','06_Gate_Wall_Visual','07_Existing_Boulder_Replacement','08_ProposedCollision_Only','98_Preview_Only']}
ZONECOL={'SunlitShelf':COL['01_Sunlit_Shelf'],'Rootmaze':COL['02_Rootmaze'],'DeepGrotto':COL['03_Deep_Grotto'],'SaltglassReach':COL['04_Saltglass_Reach']}
def vec(x,y,z):return (x,-z,y)
def rgb(v):return tuple(float(x) for x in v)
def lerp(a,b,t):return a*(1-t)+b*t
def periodic_noise(size,seed):
 rg=np.random.default_rng(seed)
 y,x=np.meshgrid(np.arange(size,dtype=np.float32)/size,np.arange(size,dtype=np.float32)/size,indexing='ij')
 result=np.zeros((size,size),np.float32)
 # Layered periodic harmonics with controlled large-to-grain scale.
 for octave,amp in [(2,.42),(4,.24),(8,.14),(16,.085),(32,.06),(64,.035),(97,.02)]:
  for i in range(5):
   kx=int(rg.integers(0,octave+1));ky=int(rg.integers(1,octave+1))
   if rg.random()<.5:kx=-kx
   result+=amp/5*np.sin(2*np.pi*(kx*x+ky*y)+rg.uniform(0,2*np.pi))
 result=(result-result.min())/(result.max()-result.min()+1e-7)
 return x,y,result
def periodic_cells(size,seed,count=9):
 rg=np.random.default_rng(seed)
 y,x=np.meshgrid(np.arange(size,dtype=np.float32)/size,np.arange(size,dtype=np.float32)/size,indexing='ij')
 px=x*count;py=y*count;ix=np.floor(px).astype(np.int32);iy=np.floor(py).astype(np.int32)
 offsets=rg.uniform(.17,.83,(count,count,2)).astype(np.float32);tones=rg.uniform(.15,.85,(count,count)).astype(np.float32)
 best=np.full((size,size),1e6,np.float32);second=best.copy();tone=np.zeros_like(best)
 for j in (-1,0,1):
  for i in (-1,0,1):
   gx=(ix+i)%count;gy=(iy+j)%count
   dx=ix+i+offsets[gy,gx,0]-px;dy=iy+j+offsets[gy,gx,1]-py
   d=dx*dx+dy*dy;new=d<best
   second=np.where(new,best,np.minimum(second,d));best=np.minimum(best,d);tone=np.where(new,tones[gy,gx],tone)
 edge=np.exp(-((np.sqrt(second)-np.sqrt(best))/.045)**2)
 return tone,edge
def image_from(name,a,noncolor=False):
 h,w=a.shape[:2];fp=OUT/'textures'/(name+'.png')
 if fp.is_file():
  im=bpy.data.images.load(str(fp),check_existing=False)
  if tuple(im.size)==(w,h):
   im.name=name
   if noncolor:im.colorspace_settings.name='Non-Color'
   im.pack();return im
  bpy.data.images.remove(im)
 im=bpy.data.images.new(name,width=w,height=h,alpha=True)
 if noncolor: im.colorspace_settings.name='Non-Color'
 if a.ndim==2:a=np.repeat(a[...,None],3,axis=2)
 rgba=np.concatenate([np.ascontiguousarray(a,dtype=np.float32),np.ones((h,w,1),np.float32)],axis=2)
 im.pixels.foreach_set(rgba.ravel());im.update()
 im.filepath_raw=str(OUT/'textures'/(name+'.png'));im.file_format='PNG';im.save();im.pack()
 return im
# Distinct regional geology, not luminous materials or repetitive gray.
palettes={
 'ShelfSand':((.47,.59,.56),(.22,.39,.44),.90,'sand'),
 'ShelfRock':((.32,.44,.48),(.10,.21,.29),.82,'rock'),
 'ShelfLedge':((.43,.52,.53),(.16,.28,.34),.83,'rock'),
 'RootBed':((.29,.40,.40),(.11,.22,.27),.93,'sand'),
 'RootRock':((.29,.35,.45),(.075,.14,.24),.83,'rock'),
 'RootLedge':((.42,.46,.51),(.15,.23,.35),.86,'rock'),
 'DeepBed':((.20,.28,.39),(.055,.12,.23),.94,'sand'),
 'DeepRock':((.22,.26,.37),(.065,.095,.19),.80,'rock'),
 'DeepLedge':((.32,.36,.46),(.11,.18,.28),.85,'rock'),
 'SaltSand':((.52,.59,.56),(.24,.41,.44),.91,'sand'),
 'SaltRock':((.43,.47,.49),(.13,.24,.32),.84,'rock'),
 'SaltLedge':((.55,.55,.51),(.21,.32,.36),.87,'rock'),
 'GateRock':((.25,.30,.38),(.07,.13,.22),.85,'rock'),
}
M={}
def mat(name,pal):
 light,dark,rough,kind=pal;N=512 if not FULL or FAST else 1024
 cache={}
 for suffix in ('Color','Normal','Roughness'):
  fp=OUT/'textures'/('TT_GEO2_'+name+'_'+suffix+'.png')
  if fp.exists():
   im=bpy.data.images.load(str(fp),check_existing=False)
   if tuple(im.size)==(N,N):
    im.name='TT_GEO2_'+name+'_'+suffix
    if suffix!='Color':im.colorspace_settings.name='Non-Color'
    im.pack();cache[suffix]=im
   else:bpy.data.images.remove(im)
 if len(cache)!=3:
  X,Y,n=periodic_noise(N,123+sum(map(ord,name)));_,_,q=periodic_noise(N,797+sum(map(ord,name)));celltone,cracks=periodic_cells(N,612+sum(map(ord,name)),8 if kind=='sand' else 11)
  # Fine natural marine ripples and angular sediment plate patterns.
  if kind=='sand':
   waves=.5+.5*np.sin(2*np.pi*(13*Y+3*X+.55*np.sin(2*np.pi*X)+.85*n))
   flecks=(q>.76)*.11
   if name in ('RootBed','DeepBed','SaltSand'):
    height=.35*n+.18*q+.15*celltone-.10*cracks+.07*waves**1.2+flecks
    mix=np.clip(.28+.36*n+.17*q+.18*celltone-.17*cracks,0,1)
   else:
    height=.43*n+.19*q+.15*waves**1.2+.06*celltone-.035*cracks+flecks
    mix=np.clip(.39+.42*n+.10*q+.075*celltone-.07*cracks-.06*(1-waves),0,1)
  else:
   # Broken beds with steep mineral streaks, hairline cracks, speckled faces.
   phase=(7*Y+.34*np.sin(2*np.pi*(2*X+q*.15))+.65*n)
   band=.5+.5*np.sin(2*np.pi*phase)
   thin=np.exp(-((np.mod(phase+.5,1)-.5)/.06)**2)
   grit=np.abs(np.sin(2*np.pi*(23*X+15*Y+.70*q))*np.sin(2*np.pi*(14*X-19*Y+.8*n)))
   height=.37*n+.19*q+.09*band-.085*thin+.07*celltone-.125*cracks+.045*grit
   mix=np.clip(.31+.43*n+.14*q+.07*band+.13*celltone-.14*thin-.14*cracks-.04*grit,0,1)
  base=np.array(dark)[None,None,:]+mix[...,None]*(np.array(light)-np.array(dark))[None,None,:]
  # Grayscale roughness map plus tangent normal from periodic height gradient.
  du=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*3.8
  dv=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*3.8
  norm=np.stack((-du,-dv,np.ones_like(du)),axis=-1);norm/=np.linalg.norm(norm,axis=-1)[...,None];normal=norm*.5+.5
  roughmap=np.clip(rough+(q-.5)*.13,.50,1)
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*light,1)
 nt=m.node_tree;nd=nt.nodes;bs=nd.get('Principled BSDF');bs.inputs['Roughness'].default_value=rough
 bs.inputs['Specular IOR Level'].default_value=.24
 tex=nd.new('ShaderNodeTexImage');tex.label='Original tileable color';tex.image=cache.get('Color') or image_from('TT_GEO2_'+name+'_Color',base);tex.extension='REPEAT';nt.links.new(tex.outputs['Color'],bs.inputs['Base Color'])
 ntex=nd.new('ShaderNodeTexImage');ntex.label='Original tangent normal';ntex.image=cache.get('Normal') or image_from('TT_GEO2_'+name+'_Normal',normal,True);ntex.extension='REPEAT'
 nm=nd.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.75;nt.links.new(ntex.outputs['Color'],nm.inputs['Color']);nt.links.new(nm.outputs['Normal'],bs.inputs['Normal'])
 rt=nd.new('ShaderNodeTexImage');rt.label='Original roughness';rt.image=cache.get('Roughness') or image_from('TT_GEO2_'+name+'_Roughness',roughmap,True);rt.extension='REPEAT';nt.links.new(rt.outputs['Color'],bs.inputs['Roughness'])
 return m
for n,p in palettes.items():M[n]=mat(n,p)
# Map of per-zone visual shells. Native floor remains the real authority.
R=W['Radial']; K=R['FloorKnots']
def radial_floor(r):
 for a,b in zip(K,K[1:]):
  if r<=b['Radius']:
   t=max(0,min(1,(r-a['Radius'])/(b['Radius']-a['Radius'])))
   return lerp(a['Y'],b['Y'],t)
 return K[-1]['Y']
def cell_floor(x,z,c):
 u=(x-c['MinX'])/(c['MaxX']-c['MinX']);t=(z-c['MinZ'])/(c['MaxZ']-c['MinZ']);a,b,d,e=[c[q]['Y'] for q in ('A','B','D','C')]
 if c['AC']:return a*(1-u)+b*(u-t)+e*t if t<=u else a*(1-t)+d*(t-u)+e*u
 return a*(1-u-t)+b*u+d*t if u+t<=1 else b*(1-t)+d*(1-u)+e*(u+t-1)
def canonical(x,z):
 if z>=0 and math.hypot(x,z)<=580.0001:return radial_floor(math.hypot(x,z))
 cells=R['NorthFloorCells'] if z>=-145 else R['SaltFloorCells']
 for c in cells:
  if c['MinX']-1e-6<=x<=c['MaxX']+1e-6 and c['MinZ']-1e-6<=z<=c['MaxZ']+1e-6:return cell_floor(x,z,c)
 return None
def relief(x,z):
 # 0.035–0.115 studs above mathematical bed. Preserves actual floor tolerance.
 return .075+.023*math.sin(x*.32+z*.16)+.017*math.cos(z*.47-x*.08)
def mesh_obj(name,vertices,faces,c,materials,indices=None,uv=None,smooth=True,attrs=None):
 mesh=bpy.data.meshes.new(name+'_Mesh');mesh.from_pydata(vertices,[],faces);mesh.validate(verbose=False);mesh.update()
 bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]);bm.to_mesh(mesh);bm.free()
 ob=bpy.data.objects.new(name,mesh);c.objects.link(ob)
 for m in materials:mesh.materials.append(m)
 if uv:
  layer=mesh.uv_layers.new(name='SeabedUV')
  for p in mesh.polygons:
   for li in p.loop_indices:layer.data[li].uv=uv(mesh.vertices[mesh.loops[li].vertex_index].co,p)
 for i,p in enumerate(mesh.polygons):
  p.use_smooth=smooth
  if indices:p.material_index=indices[i]%max(1,len(materials))
 if attrs:
  for k,v in attrs.items():ob[k]=v
 return ob
# Bed quad top plus closed lower slab; actual nodes share mathematical ring
# seam positions and fine amplitude independent of chunk id.
def bed_chunk(name,points,top_faces,matname,zone,thick=.62):
 n=len(points);verts=[vec(x,y+relief(x,z),z) for x,y,z in points]+[vec(x,y-thick,z) for x,y,z in points]
 faces=list(top_faces)+[tuple(n+i for i in reversed(f)) for f in top_faces]
 edge={}
 for f in top_faces:
  for a,b in zip(f,f[1:]+f[:1]):
   k=tuple(sorted((a,b)));edge[k]=edge.get(k,0)+1
 for (a,b),cnt in edge.items():
  if cnt==1:faces.append((a,b,n+b,n+a))
 ob=mesh_obj(name,verts,faces,COL['00_Canonical_Bed_Visual'],[M[matname]],uv=lambda co,p:((co.x/17,-co.y/17) if abs(p.normal.z)>.45 else ((co.x/17,co.z/4) if abs(p.normal.y)>abs(p.normal.x) else (co.y/17,co.z/4))),smooth=True,attrs={'Kind':'CanonicalBedVisualOnly','ZoneId':zone,'FloorAuthority':'WorldConfig.FloorAt; native floor proxy remains; hide old visual after verified import only'})
 if FULL:
  o=Vector((sum(p[0] for p in verts)/len(verts),sum(p[1] for p in verts)/len(verts),sum(p[2] for p in verts)/len(verts)))
  for vtx in ob.data.vertices:vtx.co-=o
  ob.location=o;ob.data.update()
 return ob
# Radius / angle topology split at actual knots; no old AABB seabeds. LOD
# coarsens samples only, preserving all authoritative slope breakpoints.
bands=[(0,180,'ShelfSand','CoastalApproach'),(180,270,'ShelfSand','SunlitShelf'),(270,300,'ShelfLedge','ShelfToRootmaze'),(300,380,'RootBed','Rootmaze'),(380,430,'RootLedge','RootmazeToDeep'),(430,580,'DeepBed','DeepGrotto')]
def build_radial():
 step=10 if LOD else 5
 for sector in range(12):
  a0=sector*15;a1=(sector+1)*15
  if not FULL and (a1<0 or a0>120):continue
  for bi,(r0,r1,matname,zone) in enumerate(bands):
   if r0==0:
    # true center fan, no collapsed duplicate radius-zero quads
    radial_rows=[r1*j/math.ceil(r1/step) for j in range(1,math.ceil(r1/step)+1)]
    iscenter=True
   else:
    radial_rows=[lerp(r0,r1,j/math.ceil((r1-r0)/step)) for j in range(math.ceil((r1-r0)/step)+1)]
    iscenter=False
   na=6 if LOD else 12
   pts=[]
   if iscenter:pts.append((0,radial_floor(0),0))
   for r in radial_rows:
    for ai in range(na+1):
     ang=math.radians(lerp(a0,a1,ai/na));x,z=r*math.cos(ang),r*math.sin(ang);pts.append((x,radial_floor(r),z))
   faces=[];offset=int(iscenter);stride=na+1
   if iscenter:
    for ai in range(na):faces.append((0,1+ai,2+ai))
   for j in range(len(radial_rows)-1):
    for ai in range(na):
     a=offset+j*stride+ai;b=a+1;faces.append((a,b,b+stride,a+stride))
   bed_chunk(f'TT_Bed_{sector+1:02}_{bi+1:02}',pts,faces,matname,zone)
def build_rect_cells(cells,key,matname,zone):
 # Preserve each actual planar diagonal by subdivision of each source triangle.
 for ci,c in enumerate(cells):
  corners=[tuple(c[k][a] for a in ('X','Y','Z')) for k in ('A','B','C','D')]
  trs=[(0,1,2),(0,2,3)] if c['AC'] else [(0,1,3),(1,2,3)]
  for ti,tri in enumerate(trs):
   a,b,d=[np.array(corners[i],dtype=float) for i in tri]
   n=max(1,min(28,math.ceil(max(np.linalg.norm(a-b),np.linalg.norm(b-d),np.linalg.norm(d-a))/(15 if LOD else 8))))
   pts=[];idx={}
   for i in range(n+1):
    for j in range(n-i+1):
     q=a+(b-a)*(i/n)+(d-a)*(j/n);idx[i,j]=len(pts);pts.append(tuple(map(float,q)))
   fs=[]
   for i in range(n):
    for j in range(n-i):
     fs.append((idx[i,j],idx[i+1,j],idx[i,j+1]))
     if i+j<n-1:fs.append((idx[i+1,j],idx[i+1,j+1],idx[i,j+1]))
   bed_chunk(f'TT_Bed_{key}_{ci+1:02}_{ti+1}',pts,fs,matname,zone)
build_radial()
if FULL:
 build_rect_cells(R['NorthFloorCells'],'North','ShelfSand','NorthApron')
 build_rect_cells(R['SaltFloorCells'],'Salt','SaltSand','SaltglassReach')
# Rock shape from carefully offset strata rings. Envelope clamp ensures
# all rendered vertices fit the announced radial exclusion; stages form
# broad ledges, undermined seams and asymmetric broken tabletop.
def rock_materials(zone):
 return {'SunlitShelf':('ShelfRock','ShelfLedge'),'Rootmaze':('RootRock','RootLedge'),'DeepGrotto':('DeepRock','DeepLedge'),'SaltglassReach':('SaltRock','SaltLedge')}[zone]
def make_rock(name,x,y,z,ax,az,height,yaw,seed,c,zone,envelope=None,center=None,top_limit=None,layers=None,world_floor=True,angular_power=.78):
 rg=random.Random(seed);N=12 if LOD else (18+2*(seed%3))
 # Ordered ring elevations with hard ledges physically modeled (not just normal).
 if layers is None:
  # Each rock is geologically different: lower plateau, steep fault face,
  # split shelf, asymmetric tilted pinnacle or massive broad cliff.
  kind=seed%4
  if kind==0:levels=[(.25,.86),(.57,.78),(.83,.56),(1,.47)]
  elif kind==1:levels=[(.19,.92),(.39,.70),(.76,.65),(1,.52)]
  elif kind==2:levels=[(.31,.80),(.66,.66),(1,.57)]
  else:levels=[(.18,.92),(.44,.82),(.63,.58),(.84,.53),(1,.34)]
  layers=[(-.075,1),(.008,1)];previous=1
  for t,root in levels:
   # broad near-vertical slabs and tiny chamfer step rings; irregular
   # downward taper, never repeated hourglass bulges.
   rad=max(.28,root+rg.uniform(-.045,.045))
   layers.extend([(t-.055,previous*.99),(t-.023,previous*.95),(t,rad)])
   previous=rad
  layers[-1]=(1,layers[-1][1])
 if LOD:layers=layers[::2]+([layers[-1]] if layers[-1] not in layers[::2] else [])
 angular_power=angular_power if not world_floor else (.38+.10*(seed%5))
 phase=[rg.uniform(0,6.283) for i in range(5)];rr=math.radians(yaw)
 driftX=rg.uniform(-.25,.25);driftZ=rg.uniform(-.22,.22)
 verts=[];base_colors=[]
 for li,(tf,rad) in enumerate(layers):
  f=max(0,tf)
  for ai in range(N):
   ang=ai*math.tau/N
   warp=1+.125*math.sin(ang*3+phase[0])+.073*math.sin(ang*5+phase[1])+.030*math.cos(ang*9+phase[2]+li*.19)+.035*math.cos(ang+f*3+phase[4])
   # moderately angular superellipse, large chipped ledge details by line.
   cx=math.copysign(abs(math.cos(ang))**angular_power,math.cos(ang));cz=math.copysign(abs(math.sin(ang))**angular_power,math.sin(ang))
   lx=ax*(rad*cx*warp+driftX*f+.035*math.sin(li*1.8+phase[3]));lz=az*(rad*cz*warp+driftZ*f+.03*math.sin(li*1.4+phase[4]))
   wx=x+lx*math.cos(rr)-lz*math.sin(rr);wz=z+lx*math.sin(rr)+lz*math.cos(rr)
   # Bottom ring penetrates canonical substrate at each point; entire visible
   # formation remains above actual floor and below declared top cap.
   wy=y+tf*height+height*(.060*math.cos(ang+phase[3])+.022*math.sin(ang*4+phase[1]+li*.35)+.012*math.sin(ang*9+phase[2]))
   bed=canonical(wx,wz) if world_floor else None
   if li==0 and bed is not None:wy=min(wy,bed-.7)
   if top_limit is not None:wy=min(wy,top_limit-.04)
   if envelope and center:
    dx,dz=wx-center[0],wz-center[1];d=math.hypot(dx,dz)
    if d>envelope*.98:wx=center[0]+dx*envelope*.98/d;wz=center[1]+dz*envelope*.98/d
   verts.append(vec(wx,wy,wz))
 faces=[];idx=[];mats=[M[n] for n in rock_materials(zone)]
 for li in range(len(layers)-1):
  for ai in range(N):
   a=li*N+ai;b=li*N+(ai+1)%N
   faces.append((a,b,b+N,a+N))
   # brighter sediment ledges, broad dark faces; no random patchy confetti.
   ledge=(layers[li+1][1]<layers[li][1]-.11) or li in (2,5,9,13)
   idx.append(int(ledge))
 # cap with central flattened point, bottom closed
 bottom=len(verts);verts.append(vec(x,y-height*.10,z));faces.extend([(bottom,(i+1)%N,i) for i in range(N)]);idx.extend([0]*N)
 top=len(verts);verts.append(vec(x,min(y+height*.984,top_limit-.04) if top_limit is not None else y+height*.984,z));off=(len(layers)-1)*N
 faces.extend([(top,off+i,off+(i+1)%N) for i in range(N)]);idx.extend([1]*N)
 def uv(co,p):
  # true 3D cylindrical UV for layered faces. Coordinate changes continuous
  # across rocks via repeating texture, scale matches native-world units.
  dx=co.x-x;dz=-co.y-z;a=math.atan2(dz,dx)
  return ((co.x-x)/12,(-co.y-z)/12) if abs(p.normal.z)>.85 else ((a/(math.tau))*math.tau*math.sqrt(ax*az)/12,(co.z-y)/9)
 ob=mesh_obj(name,verts,faces,c,mats,idx,uv,False)
 for p in ob.data.polygons:
  # Flat broad strata faces and smoother naturally eroded slopes, giving
  # actual large angular rock facets rather than vase-like silhouettes.
  p.use_smooth=abs(p.normal.z)>.63 and len(p.vertices)==4
 # UV seam repair: unwrap per face across wrap so no long diagonal texture.
 uvdata=ob.data.uv_layers.active.data
 for p in ob.data.polygons:
  us=[uvdata[i].uv.x for i in p.loop_indices]
  circ=math.tau*math.sqrt(ax*az)/12
  if abs(p.normal.z)<=.85 and max(us)-min(us)>circ*.6:
   for i in p.loop_indices:
    if uvdata[i].uv.x<0:uvdata[i].uv.x+=circ
 # Thin layer bevels and surface normal variation built in; no random cubes.
 return ob
def move_origin(ob,world_pos):
 origin=Vector(world_pos)
 for v in ob.data.vertices:v.co-=origin
 ob.location=origin
 ob.data.update()
 return ob
def merge_at(name,objects,pivot):
 origin=Vector(pivot);vs=[];fs=[];face_data=[];materials=[];matmap={};c=objects[0].users_collection[0]
 attrs=dict(objects[0].items())
 for ob in objects:
  mesh=ob.data;offset=len(vs)
  vs.extend(tuple(ob.matrix_world@v.co-origin) for v in mesh.vertices)
  for mat in mesh.materials:
   if mat.name not in matmap:matmap[mat.name]=len(materials);materials.append(mat)
  uvs=mesh.uv_layers.active.data
  for face in mesh.polygons:
   fs.append(tuple(offset+i for i in face.vertices))
   face_data.append((matmap[mesh.materials[face.material_index].name],face.use_smooth,[tuple(uvs[i].uv) for i in face.loop_indices]))
 new=bpy.data.meshes.new(name+'_Mesh');new.from_pydata(vs,[],fs);new.update()
 main=bpy.data.objects.new(name,new);c.objects.link(main);main.location=origin
 for mat in materials:new.materials.append(mat)
 uv=new.uv_layers.new(name='SeabedUV')
 for face,(mi,smooth,uvrow) in zip(new.polygons,face_data):
  face.material_index=mi;face.use_smooth=smooth
  for li,coord in zip(face.loop_indices,uvrow):uv.data[li].uv=coord
 for k,v in attrs.items():main[k]=v
 for ob in objects:
  m=ob.data;bpy.data.objects.remove(ob,do_unlink=True)
  if not m.users:bpy.data.meshes.remove(m)
 return main
def collision_hull(ob,name,root):
 bm=bmesh.new()
 for v in ob.data.vertices:bm.verts.new(v.co)
 bm.verts.ensure_lookup_table()
 # Native convex hull is a conservative envelope for each closed component,
 # not one gross phantom box for the whole cliff or arch.
 try:
  result=bmesh.ops.convex_hull(bm,input=bm.verts[:],use_existing_faces=False)
  remove=[v for v in result.get('geom_unused',[]) if isinstance(v,bmesh.types.BMVert) and v.is_valid]
  remove+=[v for v in result.get('geom_interior',[]) if isinstance(v,bmesh.types.BMVert) and v.is_valid and v not in remove]
  if remove:bmesh.ops.delete(bm,geom=remove,context='VERTS')
  # Clean loose vertices discarded by convex hull, keep only valid solid.
  loose=[v for v in bm.verts if not v.link_faces]
  if loose:bmesh.ops.delete(bm,geom=loose,context='VERTS')
  bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:])
  mesh=bpy.data.meshes.new(name+'_Mesh');bm.to_mesh(mesh);bm.free();mesh.update()
 except Exception:
  bm.free();raise
 p=bpy.data.objects.new(name,mesh);COL['08_ProposedCollision_Only'].objects.link(p)
 p['FormationId']=root;p['ProxyOnly']=True;p['CollisionPolicy']='Unpublished conservative convex component; requires server and map admission'
 p.display_type='WIRE';p.hide_render=True;p.hide_viewport=True
 return p
def formation(q):
 x,y,z=q['Position'];ax,az=q['HalfAxes'];h=q['Height'];a=q['YawDeg'];rr=q['ClearanceRadius'];seed=q['Seed'];zone=q['Zone']
 c=COL['05_Exterior_Cliffs'] if q['Kind']=='ExteriorBoundary' else ZONECOL[zone]
 top=q.get('MaxY',y+h);rg=random.Random(seed)
 objects=[]
 if q.get('Shape')=='TerracedBank':
  # Wide eroded platform and thick overlapping sediment steps; the profile
  # hugs the floor rather than standing as another generic rock pillar.
  objects.append(make_rock(q['Name']+'_Plateau',x,y,z,ax*.98,az*.94,h*.73,a,seed,c,zone,rr,(x,z),top,layers=[(-.08,1),(.03,1),(.28,.97),(.32,.87),(.56,.84),(.60,.72),(.90,.68),(1,.52)]))
  theta=math.radians(a)
  for j,(dx,dz,hf,base,scale) in enumerate([(-.25,.05,.47,.46,.72),(.30,-.08,.29,.14,.78),(-.01,.38,.23,0,.79)]):
   wx=x+math.cos(theta)*ax*dx-math.sin(theta)*az*dz;wz=z+math.sin(theta)*ax*dx+math.cos(theta)*az*dz
   by=y+h*base
   objects.append(make_rock(q['Name']+f'_Shelf_{j+1}',wx,by,wz,ax*scale,az*scale,h*hf,a+rg.uniform(-12,12),seed+j+444,c,zone,rr,(x,z),top,layers=[(-.06,1),(.03,.99),(.38,.92),(.42,.82),(.79,.77),(.90,.62),(1,.51)],world_floor=base==0))
  for j in range(2 if not LOD else 1):
   ang=rg.uniform(0,math.tau);dist=rg.uniform(.53,.72);wx=x+math.cos(ang)*rr*dist;wz=z+math.sin(ang)*rr*dist
   by=canonical(wx,wz);by=y if by is None else by;small=min(ax,az)*rg.uniform(.18,.29)
   objects.append(make_rock(q['Name']+f'_Fracture_{j+1}',wx,by,wz,small*1.45,small*.8,min(h*.19,small*.75),a+rg.uniform(-72,72),seed+88+j,c,zone,rr,(x,z),top,layers=[(-.08,1),(.05,.98),(.45,.96),(.55,.74),(.90,.68),(1,.40)]))
 else:
  # broad central mass scaled down so the surrounding ledges have room
  objects.append(make_rock(q['Name']+'_Pinnacle',x,y,z,ax*.94,az*.86,h,a,seed,c,zone,rr,(x,z),top))
  theta=math.radians(a)
  # lower offset broken slabs: all share safe disk and visual material family.
  for j,(dx,dz,hf,sf) in enumerate([(-.36,.08,.34,.75),(.39,-.16,.58,.65),(-.02,.43,.23,.78)]):
   wx=x+math.cos(theta)*ax*dx-math.sin(theta)*az*dz;wz=z+math.sin(theta)*ax*dx+math.cos(theta)*az*dz
   bed=canonical(wx,wz)
   by=min(y,bed) if bed is not None else y
   objects.append(make_rock(q['Name']+f'_Ledge_{j+1}',wx,by,wz,ax*sf,az*sf,h*hf,a+rg.uniform(-22,22),seed+j+17,c,zone,rr,(x,z),top,layers=[(-.07,1),(.03,1),(.35,.95),(.39,.86),(.63,.84),(.67,.72),(.91,.70),(.96,.64),(1,.48)]))
  # Several broad geological fragments (never algae, crystals, or wildlife).
  for j in range(3 if LOD else 6):
   ang=rg.uniform(0,math.tau);dist=rg.uniform(.47,.76)
   wx=x+math.cos(ang)*rr*dist;wz=z+math.sin(ang)*rr*dist
   by=canonical(wx,wz);by=y if by is None else by
   small=min(ax,az)*rg.uniform(.10,.23);sh=min(h*.14,small*1.4)
   objects.append(make_rock(q['Name']+f'_Talus_{j+1}',wx,by,wz,small,small*rg.uniform(.5,.9),sh,a+rg.uniform(-80,80),seed+100+j,c,zone,rr,(x,z),top,layers=[(-.10,.82),(.12,1),(.60,.86),(.88,.55),(1,.23)]))
 for ob in objects:
  ob['FormationId']=q['Name'];ob['CollisionPolicy']=q['CollisionPolicy'];ob['ClearanceRadius']=rr;ob['ZoneId']=zone;ob['Lod']=1 if LOD else 0
 if FULL:
  if q["Kind"]=="ProposedInterior" and not LOD:
   for i,ob in enumerate(objects):collision_hull(ob,q["Name"]+f"_Collision_{i+1:02}",q["Name"])
  joined=merge_at(q["Name"],objects,vec(x,y,z));joined["FormationId"]=q["Name"];joined["ZoneId"]=zone;joined["CollisionPolicy"]=q["CollisionPolicy"];joined["ClearanceRadius"]=rr;return [joined]
 return objects
# Exact canonical existing boulder replacement: local origin at its floor.
# Existing native RockCollision is 7.9×2.3×5.3, visual fits actual site.
def make_boulder():
 name='Habitat_FreshBoulder_A';c=COL['07_Existing_Boulder_Replacement']
 objects=[]
 # Broad low stratified block envelops native 7.9×2.3×5.3 box; sculpted
 # margins are chipped rather than proxy-invisible sphere corners.
 objects.append(make_rock(name+'_Core',0,0,0,4.25,3.04,2.76,0,114,c,'SunlitShelf',5.40,(0,0),3.0,layers=[(-.12,.98),(.01,1),(.31,1),(.44,.97),(.67,.99),(.86,.96),(.94,.83),(1,.54)],world_floor=False,angular_power=.25))
 for i,(x,z,ax,az,h,ang) in enumerate([(-2.6,.3,1.55,1.55,1.25,13),(2.4,-.35,1.6,1.42,1.62,-22)]):
  objects.append(make_rock(name+f'_Talus_{i+1}',x,0,z,ax,az,h,ang,118+i,c,'SunlitShelf',5.40,(0,0),2.95,layers=[(-.12,.90),(.10,.99),(.30,.95),(.38,.65),(.55,.83),(.73,.72),(.90,.53),(1,.32)],world_floor=False))
 ob=merge_at(name,objects,(0,0,0));ob['TemplateKey']=name;ob['CollisionPolicy']='Retains existing WorldBuilder RockCollision and explicit site placement';ob.hide_render=True;ob.hide_viewport=True
 return [ob]
# Avoid visible proxy gaps at the gate. Two continuous rough solid walls
# inside canonical physical wall span, with deeply stepped front surfaces.
def gate_wall(q):
 x0,x1=q['Span'];z0=q['Z'];y0,y1=q['MinY'],q['MaxY'];th=q['HalfThickness'];rg=random.Random(q['Seed'])
 nx=max(5,math.ceil((x1-x0)/(8 if not LOD else 15)));ny=24 if not LOD else 13
 xnodes=[lerp(x0,x1,i/nx) for i in range(nx+1)]
 ys=[lerp(y0,y1,j/ny) for j in range(ny+1)]
 verts=[]
 for side in (-1,1):
  for j,y in enumerate(ys):
   for i,x in enumerate(xnodes):
    # linear strata edges with continuous primitive coverage, no gate intrusion.
    wave=.30+.39*abs(math.sin(j*.82+i*.43))+.42*(.5+.5*math.sin(i*.75+j*.19))
    zz=z0+side*(th-.04-wave*.18)
    yy=y if j in (0,ny) else y+.50*math.sin(i*.92+j*.7)
    verts.append(vec(x,yy,zz))
 stride=nx+1;sideN=(nx+1)*(ny+1);faces=[]
 for k in (0,sideN):
  for j in range(ny):
   for i in range(nx):
    a=k+j*stride+i;faces.append((a,a+1,a+1+stride,a+stride))
 for j in range(ny):
  for i in (0,nx):
   a=j*stride+i;faces.append((a,a+stride,a+stride+sideN,a+sideN))
 for i in range(nx):
  for j in (0,ny):
   a=j*stride+i;faces.append((a,a+1,a+1+sideN,a+sideN))
 return mesh_obj(q['Name'],verts,faces,COL['06_Gate_Wall_Visual'],[M['GateRock']],uv=lambda co,p:(co.x/10,co.z/8),smooth=True,attrs={'Kind':'ExistingGateWallVisual','CollisionAuthority':'Canonical existing SalinityBoundaryCollision','GateOpenX':[219,251]})
def coast_skirt():
 # Outer ray intersections of the **same source shoreline polygon and actual
 # rectangular land proxy**. All wall vertices inward from occupied column.
 coast=[(q['X'],q['Z']) for q in W['ShorePolygon']]
 core=W['IslandCollisionFootprint']
 rect=[(core['MinX'],core['MinZ']),(core['MaxX'],core['MinZ']),(core['MaxX'],core['MaxZ']),(core['MinX'],core['MaxZ'])]
 def ray_poly(theta,poly):
  dx,dz=math.cos(theta),math.sin(theta);rs=[]
  for (ax,az),(bx,bz) in zip(poly,poly[1:]+poly[:1]):
   vx,vz=bx-ax,bz-az;den=dx*vz-dz*vx
   if abs(den)<1e-8:continue
   t=(ax*vz-az*vx)/den;u=(ax*dz-az*dx)/den
   if t>=0 and 0<=u<=1:rs.append(t)
  return max(rs,default=0)
 n=80 if LOD else 160
 heights=[(-27,.97),(-23,.995),(-20,.988),(-17,.974),(-13,.995),(-10,.985),(-7,.996),(-4,.981),(-.06,.997)]
 verts=[]
 for j,(y,scale) in enumerate(heights):
  for i in range(n):
   angle=i*math.tau/n;rad=max(ray_poly(angle,coast),ray_poly(angle,rect))
   r=rad*scale-abs(math.sin(i*.63+j*.79))*.25
   verts.append(vec(r*math.cos(angle),y+.15*math.sin(i*.55+j*.25) if j not in (0,len(heights)-1) else y,r*math.sin(angle)))
 faces=[];indices=[]
 for j in range(len(heights)-1):
  for i in range(n):
   a=j*n+i;b=j*n+(i+1)%n;faces.append((a,b,b+n,a+n));indices.append(int(j%3==1))
 faces.append(tuple(range(n-1,-1,-1)));indices.append(0)
 faces.append(tuple(range((len(heights)-1)*n,len(heights)*n)));indices.append(1)
 return mesh_obj('TT_CoastalLandColumn_Sculpted',verts,faces,COL['00_Canonical_Bed_Visual'],[M['ShelfRock'],M['ShelfLedge']],indices,uv=lambda co,p:(math.atan2(-co.y,co.x)*16,co.z/6),smooth=True,attrs={'Kind':'CanonicalLandColumnVisualOnly','CollisionAuthority':'Existing canonical land column, inside source shoreline/core union'})
formations=[]
for q in PLAN['Formations']:
 x,y,z=q['Position']
 if not FULL:
  if z<0 or x<-60 or x>540 or z>620:continue
  if q['Kind']=='ExteriorBoundary' and not (0<=x<=540):continue
 formations.extend(formation(q))
if FULL:
 coast_skirt()
 for q in PLAN['GateWallVisuals']:gate_wall(q)
 boulder=make_boulder()
# Preview-only scene context: no placeholder fish/ruins, actual geologic
# meshes only. Material textures and authored lighting render in Blender.
def look(ob,p):ob.rotation_euler=(Vector(p)-ob.location).to_track_quat('-Z','Y').to_euler()
def camera(name,pos,target,lens):
 data=bpy.data.cameras.new(name);ob=bpy.data.objects.new(name,data);COL['98_Preview_Only'].objects.link(ob);ob.location=vec(*pos);look(ob,vec(*target));data.lens=lens;data.clip_start=.15;data.clip_end=1400;return ob
def area(name,pos,target,energy,color,size):
 data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.color=color;data.shape='DISK';data.size=size;ob=bpy.data.objects.new(name,data);COL['98_Preview_Only'].objects.link(ob);ob.location=vec(*pos);look(ob,vec(*target));return ob
def sun(name,strength,color,rotation):
 data=bpy.data.lights.new(name,'SUN');data.energy=strength;data.color=color;data.angle=math.radians(8);o=bpy.data.objects.new(name,data);COL['98_Preview_Only'].objects.link(o);o.rotation_euler=rotation;return o
# Principled volume confined to real underwater scene bounds. Strong blue
# transmission, lighting depth and distant silhouette rather than flat tint.
def fog(boxcenter,boxsize,density=.008):
 bpy.ops.mesh.primitive_cube_add(size=1,location=vec(*boxcenter));ob=bpy.context.object;ob.name='RENDER_ONLY_UnderwaterVolume';ob.dimensions=(boxsize[0],boxsize[2],boxsize[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 for co in list(ob.users_collection):co.objects.unlink(ob)
 COL['98_Preview_Only'].objects.link(ob)
 m=bpy.data.materials.new('Preview underwater scattering');m.use_nodes=True;n=m.node_tree.nodes;n.clear()
 out=n.new('ShaderNodeOutputMaterial');volume=n.new('ShaderNodeVolumeScatter');volume.inputs['Color'].default_value=(.10,.46,.79,1);volume.inputs['Density'].default_value=density;volume.inputs['Anisotropy'].default_value=.18
 m.node_tree.links.new(volume.outputs['Volume'],out.inputs['Volume']);ob.data.materials.append(m);ob['PreviewOnly']=True
 return ob
scene.render.engine='CYCLES';scene.cycles.samples=16 if FULL else 18;scene.cycles.use_denoising=False;scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=1;scene.cycles.volume_bounces=1
scene.render.resolution_x=1280;scene.render.resolution_y=720;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.world.color=(.025,.11,.21)
scene.world.use_nodes=True;bg=scene.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.075,.24,.45,1);bg.inputs[1].default_value=.48
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.45
cam=camera('Shelf_to_Rootmaze_Expedition',(246,-43,258),(202,-42,335),23.5);scene.camera=cam
sun('Filtered blue overhead',3.7,(.48,.77,1.0),(.65,-.50,.6))
area('Shelf Warm Scatter',(168,-1,183),(205,-30,226),14500,(.46,.88,1),115)
area('Canyon cool fill',(288,-8,260),(220,-50,244),16000,(.18,.55,1),130)
area('Near neutral readability',(212,-8,125),(237,-29,202),3500,(.66,.88,1),70)
volume=fog((0,-83,105),(1380,160,1150),.0019);volume.hide_render=True
scene_view=scene.view_layers[0];scene_view.use_pass_mist=True
scene.world.mist_settings.start=9;scene.world.mist_settings.depth=220;scene.world.mist_settings.falloff='QUADRATIC'
scene.use_nodes=True;nt=scene.node_tree;nt.nodes.clear();rl=nt.nodes.new('CompositorNodeRLayers');mix=nt.nodes.new('CompositorNodeMixRGB');mix.blend_type='MIX';mix.inputs[2].default_value=(.034,.30,.58,1);nt.links.new(rl.outputs['Mist'],mix.inputs[0]);nt.links.new(rl.outputs['Image'],mix.inputs[1]);output=nt.nodes.new('CompositorNodeComposite');nt.links.new(mix.outputs[0],output.inputs[0])
# Source artifact and truthful mesh metadata. Render-only fog/lights/camera
# excluded from game export.
scene['TT_SourceCommit']=PLAN['SourceCommit'];scene['TT_CoordinateConvention']=PLAN['AxisConvention'];scene['TT_ArtOnly']=True
def stats():
 bpy.context.view_layer.update()
 rows=[]
 for c in COL.values():
  if c.name in ('98_Preview_Only','08_ProposedCollision_Only'):continue
  for o in c.objects:
   if o.type!='MESH':continue
   m=o.data;m.calc_loop_triangles()
   bounds=[o.matrix_world@Vector(p) for p in o.bound_box]
   lo=[min(q[i] for q in bounds) for i in range(3)];hi=[max(q[i] for q in bounds) for i in range(3)]
   bm=bmesh.new();bm.from_mesh(m)
   row={'Name':o.name,'Collection':c.name,'Triangles':len(m.loop_triangles),'Vertices':len(m.vertices),'NonManifold':sum(not e.is_manifold for e in bm.edges),'Degenerate':sum(f.calc_area()<1e-9 for f in bm.faces),'UVLayers':len(m.uv_layers),'BoundsBlender':[[round(v,4) for v in lo],[round(v,4) for v in hi]],'FormationId':o.get('FormationId'),'Kind':o.get('Kind')}
   bm.free();rows.append(row)
 return rows
rows=stats();bad=[r for r in rows if r['NonManifold'] or r['Degenerate'] or not r['UVLayers']]
print('MESH VALIDATION',len(rows),'meshes',sum(r['Triangles'] for r in rows),'tris',len(bad),'bad meshes',flush=True)
mode='Full' if FULL else 'FirstSector'
if LOD:mode+='_LOD1'
(OUT/'exports'/(mode+'_MeshStats.json')).write_text(json.dumps({'Mode':mode,'Rows':rows,'Bad':bad,'SourceCommit':PLAN['SourceCommit']},indent=2))
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'exports'/(mode+'_OceanTerrain.blend')))
if FULL:
 # Keep original local editable source; export actual authorized read-only
 # world-model candidate, excluding preview context.
 for o in bpy.context.selected_objects:o.select_set(False)
 selected=[o for c in COL.values() if c.name not in ('98_Preview_Only','07_Existing_Boulder_Replacement','08_ProposedCollision_Only') for o in c.objects if o.type=='MESH']
 for o in selected:o.select_set(True)
 bpy.context.view_layer.objects.active=selected[0]
 bpy.ops.export_scene.gltf(filepath=str(OUT/'exports'/(mode+'_OceanTerrain.glb')),export_format='GLB',use_selection=True,export_yup=True,export_apply=False,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_image_format='AUTO',export_extras=True)
 for o in selected:o.select_set(False)
 for o in boulder:o.hide_viewport=False;o.hide_render=False;o.select_set(True)
 bpy.context.view_layer.objects.active=boulder[0]
 bpy.ops.export_scene.gltf(filepath=str(OUT/'exports'/('Habitat_FreshBoulder_A'+('_LOD1' if LOD else '')+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_apply=False,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_image_format='AUTO',export_extras=True)
 for o in boulder:o.select_set(False);o.hide_viewport=True;o.hide_render=True
 if not LOD:
  proxies=list(COL['08_ProposedCollision_Only'].objects)
  proxy_rows=[]
  for o in proxies:
   o.hide_viewport=False;o.hide_render=False;o.select_set(True);o.data.calc_loop_triangles();proxy_rows.append({'Name':o.name,'FormationId':o['FormationId'],'Vertices':len(o.data.vertices),'Triangles':len(o.data.loop_triangles)})
  if proxies:
   bpy.context.view_layer.objects.active=proxies[0];bpy.ops.export_scene.gltf(filepath=str(OUT/'exports'/'ProposedTerrainCollisionOnly.glb'),export_format='GLB',use_selection=True,export_yup=True,export_apply=False,export_materials='NONE',export_extras=True)
  (OUT/'exports'/'ProposedTerrainCollisionStats.json').write_text(json.dumps(proxy_rows,indent=2))
  for o in proxies:o.select_set(False);o.hide_viewport=True;o.hide_render=True
if not NO_RENDER:
 scene.render.filepath=str(OUT/'preview'/(mode+'_Sunlit_to_Rootmaze.png'));bpy.ops.render.render(write_still=True)
 print('RENDER DONE',scene.render.filepath,flush=True)
