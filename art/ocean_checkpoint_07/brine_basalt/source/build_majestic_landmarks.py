"""Original decorative ocean landmark visual models. Native Blender Z-up, GLB Y-up.
No gameplay colliders, no asset IDs. Models use floor-level pivot and actual studs.
"""
import bpy,math,random,sys,json,os
from mathutils import Vector
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
MODELS=ROOT/'models'; PREV=ROOT/'previews';REP=ROOT/'reports'
for p in (MODELS,PREV,REP):p.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version=0
def material(name,color,em=0):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*color,1);b.inputs['Roughness'].default_value=.84
 if em:b.inputs['Emission Color'].default_value=(*color,1);b.inputs['Emission Strength'].default_value=em
 return m
def clean():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if not m.users:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
def mesh(name,verts,faces,mats,mi=None):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update()
 ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob)
 for m in mats:me.materials.append(m)
 for i,p in enumerate(me.polygons):p.material_index=(mi[i] if mi else 0);p.use_smooth=False
 return ob
def tube(name,points,radii,mats,sides=9,roll=0,colors=None):
 vs=[];fs=[];mi=[]
 for i,p in enumerate(points):
  p=Vector(p);v=Vector(points[min(i+1,len(points)-1)])-Vector(points[max(i-1,0)])
  v.normalize();u=v.cross(Vector((0,1,0)))
  if u.length<.1:u=v.cross(Vector((1,0,0)))
  u.normalize();w=v.cross(u).normalized()
  rr=radii[i]; a,b=(rr,rr) if isinstance(rr,(int,float)) else rr
  for j in range(sides):
   th=2*math.pi*j/sides+roll
   vs.append(tuple(p+u*(a*math.cos(th))+w*(b*math.sin(th))))
 for i in range(len(points)-1):
  for j in range(sides):
   fs.append((i*sides+j,i*sides+(j+1)%sides,(i+1)*sides+(j+1)%sides,(i+1)*sides+j));mi.append(colors(i,j) if colors else 0)
 fs.extend([tuple(reversed(range(sides))),tuple((len(points)-1)*sides+j for j in range(sides))]);mi.extend([0,0])
 return mesh(name,vs,fs,mats,mi)
def rock(name,c,size,mats,seed,seg=7,levels=4):
 rng=random.Random(seed);rx,ry,h=size;vs=[];fs=[];mi=[];phase=rng.uniform(0,.5)
 for i in range(levels):
  t=i/(levels-1);f=[.86,1,.80,.31][i] if levels==4 else (.85 if i==0 else .38 if i==levels-1 else 1)
  for j in range(seg):
   a=phase+2*math.pi*j/seg;rr=f*rng.uniform(.79,1.16)
   vs.append((c[0]+rx*rr*math.cos(a)+t*rx*.15,c[1]+ry*rr*math.sin(a),c[2]+h*t+rng.uniform(-.05,.04)*h if i else c[2]))
 for i in range(levels-1):
  for j in range(seg):
   fs.append((i*seg+j,i*seg+(j+1)%seg,(i+1)*seg+(j+1)%seg,(i+1)*seg+j));mi.append((i+(j%4==0))%len(mats))
 fs.extend([tuple(reversed(range(seg))),tuple((levels-1)*seg+j for j in range(seg))]);mi.extend([0,len(mats)-1])
 return mesh(name,vs,fs,mats,mi)
def coral(name,origin,h,mat,rng,lod):
 x,y,z=origin; ns=5 if lod else 8
 pts=[(x,y,z),(x+.1,y,z+h*.35),(x-.08,y+.1,z+h*.68),(x+.12,y+.04,z+h)]
 tube(name+'_branch',pts,[h*.10,h*.075,h*.055,h*.026],[mat],ns)
 for k in range(3 if lod else 5):
  a=rng.uniform(0,2*math.pi);t=.25+.12*k;s=h*(.42+.10*rng.random());p=(x,y,z+t*h)
  tube(name+f'_fork{k}',[p,(x+math.cos(a)*s*.45,y+math.sin(a)*s*.45,p[2]+s*.45),(x+math.cos(a)*s,y+math.sin(a)*s,p[2]+s)],[h*.052,h*.041,h*.018],[mat],ns)
def fossil(lod):
 rng=random.Random(601);bone=material('Bleached ancient ivory',(0.67,.54,.36));top=material('Warm worn bone',(.91,.77,.53));use=material('Ochre erosion',(.38,.27,.16));stone=material('Blue-grey seabed stone',(.14,.23,.27));stone2=material('Slate planes',(.25,.35,.36));cor=material('Muted rose coral',(.57,.13,.20));gold=material('Ochre sea fans',(.86,.36,.09))
 mats=[bone,top,use];n=7 if lod else 11;steps=9 if lod else 15
 # Colossal rib vault on seabed: six pairs of varying, weathered ribs; natural asymmetric break ends.
 for i in range(8):
  x=-13.0+i*3.90; h=11.5*(.79+.22*math.sin((i+1)*math.pi/9)+.035*math.sin(2.3*i));w=8.7*(.78+.22*math.sin((i+1)*math.pi/9)+.035*math.cos(i*1.9))
  for sign in (-1,1):
   pts=[];rs=[]; angmax=1.48-(.24 if (i in (0,3,7) and sign>0) else .14 if (i==5 and sign<0) else 0)
   for j in range(steps):
    t=j/(steps-1);a=t*angmax
    # connected spine at crown, sloping into a buried tip; elliptical natural curvature.
    pts.append((x+sign*.17+(0.3+0.20*i)*t*t,sign*w*math.sin(a)*(1+.035*math.sin(7*t+i*2)), max(.08,h*math.cos(a)-.9*t)))
    r=(1.06*(1-t)**.62+.20)*(1+.17*math.sin(5*t+i));rs.append((r*1.0,r*.77))
   tube(f'Rib_{i+1}_{sign:+d}',pts,rs,mats,n,roll=.10*i,colors=lambda q,j:(1 if j%5==0 else 2 if q%5==2 and j%4==0 else 0))
  # Broad faceted vertebra articulated organically rather than evenly-sized mechanical segments.
  rock(f'Vertebra_{i+1}',(x,0,h-.48),(1.67,1.18,1.15),[use,bone,top],320+i,seg=8 if lod else 12)
  if i<7:
   tube(f'SpineJoint_{i+1}',[(x+.65,0,h+.05),(x+2,0,h+.1),(x+3.4,0,11.5*(.79+.22*math.sin((i+2)*math.pi/9)+.035*math.sin(2.3*(i+1)))+.04)],[.62,.50,.62],mats,n)
 # Sculpted fractured cranium at one end, two natural open orbital arches and asymmetric jaw pieces.
 # Aged fossil, not a creature or live encounter. Keep the rib-vault central opening unobstructed.
 rock('CraniumCrown',(-13.7,0,.05),(3.15,2.65,3.1),[use,bone,top],1002,seg=9 if lod else 14)
 for side in (-1,1):
  pts=[(-16.1,side*1.1,5.85),(-16.3,side*2.12,6.8),(-15.55,side*3.1,7.75),(-14.0,side*3.1,8.04),(-12.4,side*2.8,7.48),(-11.9,side*2.2,6.40)]
  pts=[(a,b,c-5.18) for a,b,c in pts]
  tube(f'OrbitalArch_{side}',pts,[.48,.63,.73,.71,.56,.39],mats,n,colors=lambda k,j:1 if j%4==0 else 0)
  pts=[(-16.2,side*1.7,2.7),(-15.5,side*2.25,2.33),(-14.4,side*2.7,2.12),(-12.5,side*3.0,2.4),(-11.8,side*3.06,3.2)]
  pts=[(a,b,c-1.92) for a,b,c in pts]
  tube(f'FracturedJaw_{side}',pts,[.30,.54,.68,.59,.29],mats,n,colors=lambda k,j:2 if j%5==0 else 0)
 # One dislodged bone segment lying amid calcified substrate, varied asymmetry.
 tube('BuriedBrokenRib',[(-8.6,-7.4,.20),(-5.8,-8.25,.65),(-3.5,-7.8,.42)],[.45,.63,.17],mats,n)
 # Concentrated accents at feet, unobstructed open rib channel.
 for i,(x,y) in enumerate([(-13,-7),(-7,7),(0,-8),(8,7),(14,-6),(12,6),(-14,5)]):
  rock(f'BuriedStone_{i}',(x,y,0),(1.7,1.3,.94),[stone,stone2],711+i,seg=6 if lod else 9)
  coral(f'FossilCoral_{i}',(x+delt(i),y,.45),1.1+(i%3)*.58,cor if i%2 else gold,rng,lod)
def delt(i):return (-1 if i%2 else 1)*.23
def vent(lod):
 rng=random.Random(711);dark=material('Obsidian blue-black',(.055,.10,.13));rockm=material('Faceted basalt',(.11,.19,.22));light=material('Weathered slate',(.21,.30,.30));ochre=material('Rust mineral',(.56,.22,.065));gold=material('Golden sulphur crystal',(.95,.56,.12),.24);cyan=material('Glowing teal mineral',(.025,.64,.67),1.7);coralmat=material('Magenta tubeworm fan',(.52,.12,.23));mats=[dark,rockm,light,ochre,gold]
 sites=[(0,1,14,2.2),(-4.7,-1.7,9.5,1.72),(5.3,2.8,11.8,1.70),(-2.6,5.5,6.8,1.36),(4.6,-4.6,7.1,1.42),(-7.1,4.2,4.8,.93),(1.1,-7.1,4.6,1.20)]
 n=9 if lod else 15;levels=7 if lod else 13
 for i,(x,y,h,r) in enumerate(sites):
  vs=[];fs=[];mi=[];phase=rng.uniform(0,1.4)
  angles=[2*math.pi*j/n+phase for j in range(n)]
  asym=[rng.uniform(.72,1.26) for j in range(n)]
  leanX=rng.uniform(-1.3,1.3);leanY=rng.uniform(-1.0,1.0)
  for k in range(levels):
   t=k/(levels-1);rad=r*(1.25-.55*t+.23*math.sin(t*11+i*.8)+.12*math.sin(t*27+i))
   if k==levels-1:rad*=1.13
   for j,a in enumerate(angles):
    rr=rad*asym[j]*(1+.19*math.sin(8*t+j*.8+i)+.08*math.sin(17*t+j*2.2)); aa=a+.11*math.sin(t*7+i)
    cx=x+leanX*t+.38*math.sin(t*4+i)*t;cy=y+leanY*t+.32*math.sin(t*5-i)*t
    vs.append((cx+rr*math.cos(aa),cy+rr*math.sin(aa),h*t+(0 if k==0 else .35*math.sin(j*2.3+i)*t+.19*math.sin(j+2*k))))
  # Hollow, visibly faceted rim and closed dark inner recess, not a pipe mechanism.
  for j,a in enumerate(angles):
   outer=Vector(vs[(levels-1)*n+j]); center=Vector((x+leanX+.38*math.sin(4+i),y+leanY+.32*math.sin(5-i),h))
   p=center+(outer-center)*.64;p.z=outer.z-.08;vs.append(tuple(p))
  for j,a in enumerate(angles):
   p=Vector(vs[levels*n+j]);p.z-=h*.13;vs.append(tuple(p))
  for k in range(levels+1):
   for j in range(n):
    fs.append((k*n+j,k*n+(j+1)%n,(k+1)*n+(j+1)%n,(k+1)*n+j))
    mi.append((4 if (k==levels-1 and j%3==0) else 3 if (k>=levels-4 and (j+k+i)%5==1) or ((3*k+j*2+i)%17==1) else 1 if (j+k+i)%7==0 else 0 if (j+2*k)%5 in (0,1) else 2))
  fs.append(tuple(reversed(range(n))));mi.append(0);fs.append(tuple((levels+1)*n+j for j in range(n)));mi.append(0)
  mesh(f'VentChimney_{i+1}',vs,fs,mats,mi)
  # Mineral outgrowths at the base, no active emission or functional systems.
  for q in range(2 if lod else 4):
   a=2*math.pi*q/4+i*.7;p=(x+math.cos(a)*r*.95,y+math.sin(a)*r*.95,0)
   rock(f'Mineral_{i}_{q}',p,(.46,.40,.8+.36*q),[rockm,ochre,gold if q%2 else cyan],100+i*11+q,seg=5 if lod else 7)
 for i in range(9):
  a=i*2.39;r=6.8+(i%3)*.8;x=r*math.cos(a);y=r*math.sin(a)
  rock(f'BasaltShelf_{i}',(x,y,0),(1.6+(i%3)*.3,1.18,.7+(i%2)*.8),[dark,rockm,light],998+i,seg=7 if lod else 9)
  if i%2==0:coral(f'VentTubeworms_{i}',(x,y,.5),1.1+(i%3)*.4,coralmat,rng,lod)
def consolidate_material_groups(obs):
 data={}
 for ob in obs:
  for poly in ob.data.polygons:
   mat=ob.data.materials[poly.material_index]
   vv,ff,remap=data.setdefault(mat.name,( [],[],{} ))
   indices=[]
   for idx in poly.vertices:
    key=(ob.name,idx)
    if key not in remap:
     remap[key]=len(vv);vv.append(tuple(ob.matrix_world@ob.data.vertices[idx].co))
    indices.append(remap[key])
   ff.append(tuple(indices))
 for ob in obs:bpy.data.objects.remove(ob,do_unlink=True)
 return [mesh('ArtGroup_'+key.replace(' ','_'),vv,ff,[bpy.data.materials[key]]) for key,(vv,ff,_) in sorted(data.items())]
def export(name,lod,fn):
 clean();fn(lod)
 # Consolidate by semantic material group only; preserve all original per-mesh topology.
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
 # Enlarge the vertical silhouettes to genuine landmark scale while keeping exact broad clearance.
 factor=(.92,.92,1.50) if name.startswith('Landmark_Leviathan') else (1.10,1.10,1.80) if name.startswith('Habitat_ThermalChimney') else (.72,.72,1.10) if name.startswith('Habitat_BrineRimPool') else (1,1,1.22) if name.startswith('Terrain_PillowBasalt') else (1,1,1)
 for ob in obs:
  for v in ob.data.vertices:
   for axis in range(3):v.co[axis]*=factor[axis]
  ob.data.update()
 if name.startswith(('Terrain_PillowBasalt','Landmark_Leviathan')):
  bottom=min(v.co.z for ob in obs for v in ob.data.vertices)
  for ob in obs:
   for v in ob.data.vertices:v.co.z-=bottom
   ob.data.update()
 obs=consolidate_material_groups(obs)
 verts=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
 bounds=[[min(v[i] for v in verts),max(v[i] for v in verts)] for i in range(3)]
 counts=[]
 for o in obs:o.data.calc_loop_triangles(); counts.append(len(o.data.loop_triangles))
 assert max(counts)<20000
 suffix='_LOD1' if lod else ''; stem=name+suffix
 bpy.ops.object.select_all(action='DESELECT')
 for o in obs:o.select_set(True)
 bpy.context.view_layer.objects.active=obs[0]
 bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/(stem+'.blend')))
 bpy.ops.export_scene.gltf(filepath=str(MODELS/(stem+'.glb')),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,export_materials='EXPORT')
 (REP/(stem+'.json')).write_text(json.dumps(dict(Name=stem,BoundsBlender=bounds,MeshCount=len(obs),TotalTriangles=sum(counts),MaxIndividualMeshTriangles=max(counts),NativeVerified=False,Scope='decorative source only, floor origin'),indent=2)+'\n')
 if not lod and os.environ.get('RENDER_LANDMARKS','1')!='0':render(stem,bounds)
def render(stem,bounds):
 minx,maxx=bounds[0];miny,maxy=bounds[1];minz,maxz=bounds[2];center=Vector(((minx+maxx)/2,(miny+maxy)/2,(minz+maxz)/2));length=max(maxx-minx,maxy-miny,maxz-minz)
 scene=bpy.context.scene;scene.render.engine='BLENDER_WORKBENCH' if os.environ.get('RENDER_ENGINE')=='WORKBENCH' else 'BLENDER_EEVEE_NEXT' if os.environ.get('RENDER_ENGINE')=='EEVEE' else 'CYCLES';scene.cycles.samples=40;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=3
 scene.render.resolution_x=960;scene.render.resolution_y=640;scene.render.resolution_percentage=100
 scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.045,.075,.095,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.50
 bpy.ops.mesh.primitive_plane_add(size=length*5,location=(0,0,-.06));plane=bpy.context.object;plane.data.materials.append(material('Render-only muted ocean sand',(.23,.32,.34)))
 def aim(ob,at):ob.rotation_euler=(Vector(at)-ob.location).to_track_quat('-Z','Y').to_euler()
 bpy.ops.object.camera_add(location=center+Vector((length*.78,-length*1.45,length*.66)));cam=bpy.context.object;aim(cam,center+Vector((0,0,-.7)));cam.data.type='ORTHO';cam.data.ortho_scale=max(length*1.34,(maxz-minz)*1.85);scene.camera=cam
 for pos,energy,color,size in [((-length,-length,length*1.5),length**2*8,(.75,.90,1),length*.9),((length*.8,length*.3,length),length**2*5,(1,.76,.48),length*.85),((0,length*1.5,length*.5),length**2*5,(.20,.66,1),length)]:
  bpy.ops.object.light_add(type='AREA',location=pos);o=bpy.context.object;o.data.energy=energy;o.data.color=color;o.data.shape='DISK';o.data.size=size;aim(o,center)
 
 if scene.render.engine=='BLENDER_WORKBENCH':
  for mat in bpy.data.materials:
   if mat.use_nodes and mat.node_tree:
    bs=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
    if bs:mat.diffuse_color=bs.inputs['Base Color'].default_value
  sh=scene.display.shading;sh.light='STUDIO';sh.color_type='MATERIAL';sh.show_shadows=True;sh.show_cavity=True;sh.cavity_type='BOTH';sh.background_type='WORLD';scene.world.color=(.055,.095,.13)
 scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG';scene.render.filepath=str(PREV/(stem+'_Hero.png'));bpy.ops.render.render(write_still=True)
if __name__=='__main__':
 for name,fn in [('Landmark_LeviathanFossilVault_A',fossil),('Habitat_ThermalChimneyGarden_A',vent)]:
  for lod in (False,True):export(name,lod,fn)
