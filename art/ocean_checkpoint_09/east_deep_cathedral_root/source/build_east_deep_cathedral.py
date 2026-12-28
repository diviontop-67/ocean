"""Original sealed ruin-cavern geometry. Blender 4.x. Source only, no game IDs."""
import bpy, math, random, json, sys, os
from mathutils import Vector
from pathlib import Path
BASE=Path(__file__).resolve().parent.parent
TIER=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'near'
FAR=TIER=='lod1'
random.seed(50321)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for m in list(bpy.data.meshes):
    if not m.users: bpy.data.meshes.remove(m)
# Flat low-poly colors; cinematic lights only for proof render.
pal=[
('Basalt_ink',(0.047,0.092,0.152),0),('Basalt_blue',(0.089,0.169,0.268),0),
('Basalt_slate',(0.155,0.23,0.33),0),('Basalt_cold',(0.24,0.33,0.39),0),
('Ruined_masonry',(0.23,0.28,0.33),0),('Weathered_mortar',(0.105,0.15,0.19),0),
('Oxide_aged',(0.28,0.231,0.135),0),('Oxide_dark',(0.132,0.131,0.122),0),
('Crystal_deep',(0.04,0.20,0.35),0.22),('Crystal_cyan',(0.014,0.45,1.0),1.35),
('Crystal_core',(0.08,0.68,1.0),2.0),('Crystal_violet',(0.31,0.055,0.9),1.35),
('Crystal_lavender',(0.51,0.16,1.0),1.8),('Silt',(0.15,0.20,0.26),0),
('Void_rock',(0.016,0.025,0.055),0),('Anemone_indigo',(0.135,0.23,0.42),0)]
mats=[]
for name,c,e in pal:
    m=bpy.data.materials.new(name); m.diffuse_color=(*c,1);m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*c,1);bs.inputs['Roughness'].default_value=.85
    if e: bs.inputs['Emission Color'].default_value=(*c,1);bs.inputs['Emission Strength'].default_value=e
    mats.append(m)
groups={}
def add(group,vs,fs,mi):
    if group not in groups: groups[group]=[[],[],[]]
    V,F,M=groups[group]; off=len(V); V.extend(vs);F.extend(tuple(i+off for i in f) for f in fs);M.extend(mi if isinstance(mi,list) else [mi]*len(fs))
def ring_prism(group, levels, n, seed, colors, rough=.12, angle=0):
    """Levels: center x,y,z with elliptical radii. Each tier uses coherent strata."""
    rng=random.Random(seed); vv=[]
    factors=[1+rng.uniform(-rough,rough) for i in range(n)]
    for cx,cy,z,rx,ry in levels:
        for i in range(n):
            a=angle+2*math.pi*i/n
            vv.append((cx+rx*math.cos(a)*factors[i],cy+ry*math.sin(a)*factors[i],z))
    fs=[tuple(range(n-1,-1,-1))]; mm=[colors[0]]
    for j in range(len(levels)-1):
        for i in range(n):
            k=(i+1)%n;fs.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i));mm.append(colors[(i+j+rng.randint(0,1))%len(colors)])
    fs.append(tuple((len(levels)-1)*n+i for i in range(n)));mm.append(colors[-1]);add(group,vv,fs,mm)
def box(group,c,d,mi,angle=0,bevel=.12):
    # Truncated chamfered rectangle in plan. flat surfaces with deliberately chipped corner.
    x,y,z=c;w,l,h=d; a=w/2;b=l/2;k=min(bevel,a*.5,b*.5)
    points=[(-a+k,-b), (a-k,-b),(a,-b+k),(a,b-k),(a-k,b),(-a+k,b),(-a,b-k),(-a,-b+k)]
    co,si=math.cos(angle),math.sin(angle)
    vs=[(x+u*co-v*si,y+u*si+v*co,z+t*h/2) for t in (-1,1) for u,v in points]
    fs=[tuple(range(7,-1,-1)),tuple(range(8,16))]+[(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)]
    add(group,vs,fs,mi)
def rock(group,base,top,rb,rt,seed):
    x,y,z=base; X,Y,H=top
    rng=random.Random(seed); n=5 if FAR else 7
    # Continuous irregular compressed strata, asymmetric ledges and a split/jagged crown.
    levels=[(x,y,z,*rb),
        (x+.11*(X-x),y+.11*(Y-y),z+(H-z)*.16,rb[0]*1.00,rb[1]*.98),
        (x+.19*(X-x),y+.19*(Y-y),z+(H-z)*.25,rb[0]*.80,rb[1]*.80),
        (x+.37*(X-x)-.35,y+.37*(Y-y),z+(H-z)*.43,rb[0]*.88,rb[1]*.79),
        (x+.59*(X-x)+.35,y+.59*(Y-y),z+(H-z)*.57,rb[0]*.66,rb[1]*.68),
        (x+.75*(X-x),y+.75*(Y-y),z+(H-z)*.78,rb[0]*.54,rb[1]*.60),
        (X,Y,H,rt[0]*.53,rt[1]*.65)]
    if FAR: levels=[levels[i] for i in (0,1,3,5,6)]
    ring_prism(group,levels,n,seed,[0,1,1,2,3],.12,rng.random()*math.pi)
def gem(group,base,direction,length,radius,seed,violet=False):
    z=Vector(direction).normalized(); u=z.cross(Vector((0,1,0)))
    if u.length<.1:u=z.cross(Vector((1,0,0)))
    u.normalize();v=z.cross(u).normalized()
    n=5 if FAR else 6; rng=random.Random(seed); p=Vector(base)
    rings=[(0,.83),(.14,1),(.78,.88)];vs=[]
    for h,r in rings:
        for i in range(n):
            a=math.tau*i/n+seed*.37;vs.append(tuple(p+z*(length*h)+(u*math.cos(a)+v*math.sin(a))*radius*r))
    vs.append(tuple(p+z*length)); fs=[tuple(range(n-1,-1,-1))]; mi=[8]
    for j in range(2):
        for i in range(n):
            k=(i+1)%n;fs.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i))
            mi.append(([8,11,12,11] if violet else [8,9,10,9])[(i+j)%4])
    for i in range(n): fs.append((2*n+i,2*n+(i+1)%n,3*n));mi.append(12 if violet else (10 if i%2==0 else 9))
    add(group,vs,fs,mi)
# Tiered crater foundation, front crescent; actual bottom z=-.04.
ring_prism('Bedrock_Pedestal',[(0,0,-.04,13.5,7.4),(0,.1,.65,14.0,7.9),(0,.30,1.2,13.0,7.1)],10 if FAR else 14,19,[0,1,2,13],.035,.05)
ring_prism('Bedrock_Pedestal',[(0,1.3,1.02,10.8,6.0),(0,1.7,2.5,10.2,6.0),(0,2.1,3.05,9.4,5.8)],9 if FAR else 12,27,[0,1,2,13],.06)
# Tall irregular layered flank cliffs, arranged behind the ruin. Main high silhouette is asymmetrical.
cliffs=[
((-10.1,2.2,1.0),(-9.0,2.7,36.4),(3.55,4.0),(1.60,1.4)),
((-7.5,5.0,1.1),(-7.4,5.0,42.0),(4.30,3.2),(1.8,1.7)),
((-2.8,6.5,1.1),(-4.4,5.7,31.9),(3.80,2.91),(1.6,1.05)),
((3.0,6.1,1.2),(4.1,5.5,36.7),(4.1,3.3),(1.3,1.9)),
((7.6,4.6,1.0),(10.0,4.5,37.5),(4.2,3.9),(1.6,1.6)),
((10.7,1.6,.7),(11.1,1.2,29.5),(3.4,3.1),(.8,1.1)),
((-10.8,-2.0,.5),(-10.0,-1.8,20.0),(2.6,2.8),(1.0,.9)),
((10.1,-2.1,.7),(10.6,-2.5,18.7),(2.9,2.7),(.9,1.0))]
for i,(b,t,rb,rt) in enumerate(cliffs):rock('Colossal_Cliff_Strata',b,t,rb,rt,130+i)
for i,(b,t,rb,rt) in enumerate([
    ((-10.1,-3.2,.80),(-11.4,-2.4,12.2),(3.35,3.05),(1.4,1.2)),
    ((9.7,-3.3,.75),(11.2,-2.1,14.6),(3.4,3.0),(1.45,1.15)),
    ((-10.5,1.4,11.8),(-11.1,.3,22.6),(2.6,2.0),(1.0,1.25)),
    ((10.3,2.9,13.2),(10.9,1.9,23.2),(2.3,2.3),(.9,1.1)),
]):rock('Cliff_Buttress_Outcrops',b,t,rb,rt,330+i)
# Recessed but real sealed rocky facade: no pass-through portal. Stacked slope in deep void.
ring_prism('Sealed_Recessed_Cavern_Face',[(0,4.6,2.2,7.7,2.1),(0,4.65,7.0,7.4,2.3),(-.25,4.6,16.6,7.0,2.1),(.25,4.6,24.1,5.1,1.6),(-.1,4.8,28.0,2.3,1.3)],8 if FAR else 12,29,[14,0,1],.05)
# Fallen temple approach stairs, wide bent shape cut by tectonic movement.
for k in range(4):
    box('Drowned_Approach',(-.50+.2*k,-6.0+.81*k,.44+.42*k),(10.8-.50*k,2.15,.95),4 if k in (1,3) else 5,angle=.028,bevel=.35)
# Tall distinct ancient pilasters standing partly buried. Upper arch blocks form segmented bowed crown.
for sign,base_x,top in [(-1,-6.35,24.2),(1,6.27,22.1)]:
    x=base_x
    box('Ruined_Stone_Pier',(x,-1.55,3.1),(3.1,3.15,2.2),4,bevel=.30)
    box('Ruined_Stone_Pier',(x,-1.45,4.5),(2.65,2.75,.94),6,bevel=.20)
    count=6 if FAR else 9
    for j in range(count):
        z=5.0+((top-5.3)/count)*(j+.5)
        wh=2.17-.18*(j/count)
        box('Ruined_Stone_Pier',(x+sign*.04*j,-1.25+(.09*j if sign==1 else 0),z),(wh,2.30,(top-5.3)/count-.09),4 if j%4 else 5,angle=sign*.019*j,bevel=.22)
    box('Ruined_Stone_Pier',(x+sign*.19,-1.1,top),(3,2.61,1.02),6,bevel=.3)
    # Actual continuous rear stone spine joins each individually exposed masonry course.
    spine_top=max(top+.34,23.4); box('Ruined_Stone_Pier',(x+sign*.12,.12,(3.1+spine_top)/2),(1.89,1.65,spine_top-3.1),5,bevel=.22)
# Actual ruined masonry shoulders: lower collapsed wing-walls and cornices merge with cliff architecture.
for sign,x in [(-1,-8.35),(1,8.34)]:
    for k in range(2 if FAR else 3):
        box('Ruin_Side_Buttresses',(x+sign*.17*k,-.43,3.25+2.45*k),(2.3+.2*k,2.5,2.63),5 if k%2 else 4,angle=sign*.06,bevel=.45)
    box('Ruin_Side_Buttresses',(x,-.7,10.8),(3.02,2.23,.71),6,angle=sign*.025,bevel=.31)
# Sculpted arch with wedge segments (actual masonry surfaces) curves over dark recess; partially eroded edges.
def wedge(i,n,start,end):
    r1=6.2;r2=8.1;cx=-.1;cz=22.4
    a=start+(end-start)*i/n; b=start+(end-start)*(i+1)/n-.018
    vs=[]
    for yy in (-2.20,.15):
        for r,t in [(r1,a),(r2,a),(r2,b),(r1,b)]:
            vs.append((cx+r*math.cos(t),yy,cz+r*math.sin(t)))
    fs=[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]
    add('Weathered_Arch_Masonry',vs,fs,[4,5,5,4,5,4])
count=8 if FAR else 13
# Connected recessed masonry arch web, behind face voussoirs, visibly dark through missing fragment.
vs=[]
for i in range(count+1):
    a=.035+(math.pi-.07)*i/count
    for y,r in [(-.13,6.27),(-.13,8.00),(1.45,6.27),(1.45,8.00)]:
        vs.append((-.1+r*math.cos(a),y,22.4+r*math.sin(a)))
fs=[(0,2,3,1),(count*4,count*4+1,count*4+3,count*4+2)]
for i in range(count):
    j=i*4;k=j+4
    fs.extend([(j,j+1,k+1,k),(j+2,k+2,k+3,j+3),(j,k,k+2,j+2),(j+1,j+3,k+3,k+1)])
add('Weathered_Arch_Masonry',vs,fs,5)
for i in range(count):
    if i not in ({2,3} if not FAR else {1,2}):wedge(i,count,.04,math.pi-.04)
# Interrupted gold inlay across outer arch and column plinths; no mechanical gate.
for i in range(6 if FAR else 10):
    a=.20+i*(math.pi-.40)/(5 if FAR else 9)
    if .68<a<1.00:continue
    x=-.1+8.2*math.cos(a);z=22.4+8.2*math.sin(a)
    # box at stone face with orientation authored in x-z manually
    w=.26;h=.95;d=.28
    tangent=Vector((-math.sin(a),0,math.cos(a)));radial=Vector((math.cos(a),0,math.sin(a)));center=Vector((x,-2.24,z))
    vs=[tuple(center+tangent*(s*w/2)+radial*(r*h/2)+Vector((0,y*d/2,0))) for y in (-1,1) for s,r in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    add('Weathered_Gold_Fragment',vs,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],6)
# Broken ledges and fallen stone fragments rooted on uneven base.
rubble=[(-10.2,-3.8,2.5,2.8,1.8,1.8),(-8.6,-4.7,1.4,2.4,2,1.0),(9.2,-4.0,2.1,2.7,1.9,1.6),(7.4,-5.3,1.5,1.8,1.6,1.1),(-4.5,-4.9,1.7,1.8,1.2,.7),(4.5,-4.65,2.0,1.5,1.4,.9)]
for i,(x,y,z,w,l,h) in enumerate(rubble):
    box('Ancient_Collapsed_Stones',(x,y,z),(w,l,h),4 if i%2 else 5,math.sin(i*3)*.3,.25)
# Large oblique mineral growths arranged asymmetrically from attached strata, not isolated decorative dots.
# Cavern discovery is sealed stone, crystal seams sit across cliff face.
crystals=[
((-10.1,-2.4,8.1),(.30,-.26,.95),12.0,1.55,False),
((-9.5,-1.7,7.4),(-.15,-.29,.95),9.2,1.35,True),
((-10.9,-2.1,6.5),(-.22,-.15,.96),7.9,1.1,False),
((10.3,-1.9,11.8),(-.31,-.22,.92),14.5,1.78,False),
((10.6,-1.5,11.4),(.16,-.25,.96),10.6,1.30,True),
((9.0,-1.6,10.3),(-.25,-.15,.96),8.8,1.2,False),
((-5.7,4.01,29.2),(.21,-.18,.96),10.5,1.3,True),
((7.7,4.22,30.2),(-.1,-.16,.99),6.0,1.1,False),
((-.7,1.80,9.6),(-.2,-.19,.96),11.4,1.65,False),
((.9,1.82,10.6),(.24,-.15,.96),9.5,1.3,True),
((-2.1,2.0,8.4),(-.25,-.15,.95),7.0,.92,False)]
for i,(b,d,l,r,vio) in enumerate(crystals):
    # Each crystal grows out of a visibly intersecting basalt mineral matrix, no loose jewels on facade.
    x,y,z=b
    ring_prism('Mineral_Matrix_Sockets',[(x,y+.25,z-r*.92,r*1.34,r*1.1),(x,y+.32,z+r*.20,r*1.14,r*1.04),(x+d[0]*r*.5,y+d[1]*r*.2,z+r*.65,r*.76,r*.73)],5 if FAR else 7,410+i,[0,1,2,8],.13)
    gem('Luminous_Mineral_Growth',b,d,l,r,201+i,vio)
# Small rooted visual splinters near the cavern walls to show mineral variation, not uniform scatter.
for i,(x,y,z) in enumerate([(-8.5,-4.35,1.5),(-11.7,-3.5,1.0),(8.4,-4.4,1.35),(11.1,-2.7,1.9),(-5.0,-4.9,1.11),(5.6,-4.5,1.28)]):
    for j in range(2 if FAR else 4):
        d=((j-1.3)*.13,-.15,.98);h=2.15+.65*(j%3);gem('Luminous_Talus', (x+.45*(j-1.4),y+.07*j,z),d,h,.38+.08*(j%2),i*5+j,j%3==1)
# Small marine encrustation in crevices (original low-poly finger tube forms).
for i,(x,y,z) in enumerate([(-9.15,-4.8,1.45),(7.4,-5.2,1.51),(-7.1,-3.9,.85),(10.6,-3.7,1.65)]):
    for j in range(2 if FAR else 4):
        cx=x+.22*j;cy=y+.14*(j%2);h=.72+.26*(j%3)
        ring_prism('Deep_Reef_Encrustation',[(cx,cy,z,.20,.18),(cx+.10,cy,z+h*.74,.22,.20),(cx+.11,cy,z+h,.16,.15)],5,300+i*5+j,[15,1,15],.08)
# Actual authorable geometry assembled into semantic meshes, with per-face colors.
root=bpy.data.objects.new('EastDeepRuinedCavern_Root',None);bpy.context.collection.objects.link(root)
stat={}
for g,(vs,fs,mi) in groups.items():
    mesh=bpy.data.meshes.new(g);mesh.from_pydata(vs,[],fs);mesh.update()
    ob=bpy.data.objects.new(g,mesh);bpy.context.collection.objects.link(ob);ob.parent=root
    for m in mats:mesh.materials.append(m)
    for p,mat in zip(mesh.polygons,mi):p.material_index=mat;p.use_smooth=False
    mesh.calc_loop_triangles(); stat[g]={'verts':len(mesh.vertices),'tris':len(mesh.loop_triangles)}
allv=[v for V,_,_ in groups.values() for v in V];rmax=max(math.hypot(x,y) for x,y,z in allv); zmin=min(v[2] for v in allv);zmax=max(v[2] for v in allv)
assert rmax<=16 and zmin>=-.041 and zmax<=43, (rmax,zmin,zmax)
assert all(s['tris']<20000 for s in stat.values())
# Actual export of authorable geometry only.
bpy.ops.object.select_all(action='SELECT')
stem='EastDeep_RuinedCavern_'+TIER
bpy.context.preferences.filepaths.save_version=0; bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'models'/f'{stem}.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(BASE/'models'/f'{stem}.glb'),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT')
report={'tier':TIER,'source_radius':rmax,'source_z_min':zmin,'source_z_max':zmax,'triangles':sum(s['tris'] for s in stat.values()),'max_mesh_triangle':max(s['tris'] for s in stat.values()),'meshes':stat,'source_only':True,'no_native':True,'no_game_ids':True,'sealed_recess_not_passage':True,'candidate_world':[482,-124.96,288],'yaw_degrees':160}
(BASE/'reports'/f'{stem}_source.json').write_text(json.dumps(report,indent=2))
print('SOURCE_REPORT',json.dumps(report))
if FAR or 'no_render' in sys.argv:sys.exit(0)
# Offline showcase, asset remains mesh-only. Lighting/camera/plane not in saved delivery.
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.render.resolution_x=1120;scene.render.resolution_y=920;scene.render.resolution_percentage=100
scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.012,.030,.058,1)
scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.70
scene.view_settings.view_transform='AgX'
ground=bpy.data.materials.new('PreviewGround');ground.diffuse_color=(.055,.085,.11,1);ground.use_nodes=True;ground.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.055,.085,.11,1)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.075));bpy.context.object.data.materials.append(ground)
def area(name,loc,target,power,size,color):
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size;data.color=color;obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=loc;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
area('ColdOceanKey',(-30,-35,55),(0,0,15),7300,30,(.46,.73,1))
area('CyanBounce',(19,-15,25),(0,0,14),3800,18,(.25,.73,1))
area('LavenderRim',(12,14,46),(0,0,18),5700,22,(.58,.49,1))
area('WarmRuinFill',(-11,-24,10),(0,0,12),400,12,(.92,.89,.72))
for name,loc,col,power in [('MineralL',(-8,-3,17),(.12,.77,1),115),('MineralR',(7,-3,21),(.36,.32,1),180),('Recess',(0,-.4,14),(.13,.74,1),140)]:
    d=bpy.data.lights.new(name,'POINT');d.energy=power;d.color=col;d.shadow_soft_size=2; o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=loc
cam_data=bpy.data.cameras.new('OfflineCamera');cam=bpy.data.objects.new('OfflineCamera',cam_data);scene.collection.objects.link(cam);scene.camera=cam;cam_data.type='ORTHO';cam_data.ortho_scale=62
def render(name,loc,target):
    cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(BASE/'previews'/name);bpy.ops.render.render(write_still=True)
render('EastDeep_Cavern_HERO_ACTUAL.png',(35,-57,29),(0,1,21))
cam_data.ortho_scale=61
render('EastDeep_Cavern_FRONT_ACTUAL.png',(0,-65,24),(0,0,21))
