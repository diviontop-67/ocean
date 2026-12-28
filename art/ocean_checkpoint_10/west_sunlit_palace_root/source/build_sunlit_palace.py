"""Original submerged warm-sandstone courtyard and freshwater garden. Visual-only."""
import bpy,math,random,json,sys
from mathutils import Vector
from pathlib import Path
BASE=Path(__file__).resolve().parent.parent
TIER=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'near'
FAR=TIER=='lod1'
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for m in list(bpy.data.meshes):
    if not m.users:bpy.data.meshes.remove(m)
pal=[('Sandstone_Pale',(.83,.68,.43)),('Warm_Stone',(.62,.45,.27)),('Shadow_Stone',(.33,.37,.29)),('Ochre_Worn',(.71,.44,.18)),('Moss_Stone',(.32,.43,.20)),('Sandy_Silt',(.74,.65,.43)),('Reed_Deep',(.10,.31,.13)),('Ribbon_Green',(.18,.67,.24)),('Ribbon_Gold',(.68,.75,.18)),('Waterleaf_Teal',(.05,.56,.44)),('Red_Freshwater_Plant',(.73,.17,.14)),('Pink_Freshwater_Plant',(.90,.37,.25)),('Root_Brown',(.24,.25,.13)),('Relief_Worn',(.69,.60,.39))]
mats=[]
for name,c in pal:
    m=bpy.data.materials.new(name);m.diffuse_color=(*c,1);m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*c,1);m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.89;mats.append(m)
g={}
def add(name,v,f,mi):
    if name not in g:g[name]=[[],[],[]]
    V,F,M=g[name];o=len(V);V+=v;F.extend(tuple(i+o for i in p) for p in f);M.extend(mi if isinstance(mi,list) else [mi]*len(f))
def rings(name,levels,n,seed,colors,rough=.06,angle=0):
    rng=random.Random(seed);fact=[1+rng.uniform(-rough,rough) for i in range(n)];vs=[]
    for j,(x,y,z,a,b) in enumerate(levels):
        for i in range(n):
            t=angle+math.tau*i/n;vs.append((x+a*math.cos(t)*fact[i],y+b*math.sin(t)*fact[i],z))
    f=[tuple(range(n-1,-1,-1))];m=[colors[0]]
    for j in range(len(levels)-1):
        for i in range(n):
            k=(i+1)%n;f.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i));m.append(colors[(i+j)%len(colors)])
    f.append(tuple((len(levels)-1)*n+i for i in range(n)));m.append(colors[-1]);add(name,vs,f,m)
def box(name,c,d,mi,angle=0,k=.12):
    x,y,z=c;a,b,h=d[0]/2,d[1]/2,d[2];k=min(k,a*.5,b*.5);co,si=math.cos(angle),math.sin(angle)
    pl=[(-a+k,-b),(a-k,-b),(a,-b+k),(a,b-k),(a-k,b),(-a+k,b),(-a,b-k),(-a,-b+k)]
    v=[(x+u*co-v*si,y+u*si+v*co,z+t*h/2) for t in (-1,1) for u,v in pl];f=[tuple(range(7,-1,-1)),tuple(range(8,16))]+[(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)];add(name,v,f,mi)
def stone_column(name,x,y,z,h,r,seed,tilt=(0,0)):
    # Ancient tapered, subtly fluted shaft, integral base/head with broken cap.
    n=6 if FAR else 10;dx,dy=tilt
    levels=[(x,y,z,r*1.20,r*1.20),(x,y,z+.23,r*1.26,r*1.26),(x,y,z+.48,r,r),(x+dx*.45,y+dy*.45,z+h*.46,r*.83,r*.83),(x+dx,y+dy,z+h-.38,r*.79,r*.79),(x+dx,y+dy,z+h-.19,r*1.06,r*1.07),(x+dx,y+dy,z+h,r*.98,r*.98)]
    if FAR: levels=[levels[i] for i in (0,1,2,4,6)]
    rings(name,levels,n,seed,[0,1,0,13,1],.06,.09*seed)
# Broad weathered shelf, shallow curved court encircled by uneven ruin walls.
rings('SunlitNaturalBedrock',[(0,0,-.04,7.3,6.4),(.1,.1,.42,7.55,6.65),(.1,.25,.72,7.14,6.22)],10 if FAR else 16,102,[2,1,2,5],.035,.14)
rings('TerraceStoneCourt',[(0,.45,.58,5.7,4.75),(.1,.45,1.02,5.82,4.8),(.1,.55,1.25,5.62,4.63)],10 if FAR else 16,110,[1,0,1,5],.025,.18)
# Broken radial tiles excavated in actual crescent: source style hand-laid stone.
for i in range(7 if FAR else 11):
    a=math.pi*.08+math.pi*1.0*i/(6 if FAR else 10)
    x=4.23*math.cos(a);y=.5+3.47*math.sin(a)
    box('CourtyardWornSlabs',(x,y,1.27),(1.36,.65,.20),0 if i%4 else 1,a+math.pi/2,.19)
for j in range(3):
    box('SunkenStairApproach',(0,-4.6+.53*j,.63+.25*j),(4.4-.32*j,1.3,.49),1 if j==0 else 0,0,.28)
# Ancient sunburst mosaic embedded into an existing smooth stone terrace, non-interactive geometry.
for i in range(8 if FAR else 12):
    a=i*math.tau/(8 if FAR else 12)
    u=Vector((math.cos(a),math.sin(a),0));v=Vector((-math.sin(a),math.cos(a),0));c=Vector((0,-.2,1.25))
    v0=[tuple(c+u*.45-v*.11+Vector((0,0,-.08))),tuple(c+u*1.56-v*.24+Vector((0,0,-.08))),tuple(c+u*1.56+v*.24+Vector((0,0,-.08))),tuple(c+u*.45+v*.11+Vector((0,0,-.08)))]
    v1=[(x,y,z+.11) for x,y,z in v0];add('WeatheredSunMosaic',v0+v1,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],3 if i%3 else 4)
# Low curved back colonnade half wall, uneven masonry, real joints behind stone courses.
for i in range(6):
    a=math.pi*.13+i*math.pi*.74/5
    x=4.65*math.cos(a);y=.6+3.72*math.sin(a);h=[2.4,3.1,4,3.6,2.8,1.8][i]
    box('LowMasonryWall',(x,y,1.08+h/2),(2.18,.8,h+.16),1,a+math.pi/2,.20)
    box('LowMasonryWall',(x,y,1.1+h),(2.0,.95,.30),0,a+math.pi/2,.18)
    # two exposed relief faces on front of weathered wall
    ax= x-.39*math.cos(a);ay=y-.39*math.sin(a)
    box('ReliefPanels',(ax,ay,2.08),(1.02,.14,.64),13,a+math.pi/2,.12)
# Unique lopsided crown remaining, broad not gateway. Tall worn fluted shafts of different heights.
for i,(x,y,h,rad,tilt) in enumerate([(-3.9,1.8,9.55,.75,(-.17,.12)),(-1.75,3.15,11.85,.84,(.16,.05)),(1.15,3.18,7.62,.68,(.12,.18)),(3.75,2.14,4.9,.61,(-.12,.03))]):
    stone_column('RuinedPalaceColonnade',x,y,1.12,h,rad,35+i,tilt)
    box('ColumnPedestal',(x,y,1.40),(1.90,1.8,.54),1,0,.20)
    # Distinct exposed carved base band and upper capital shoulder, physically intersect shaft.
    for k,t in enumerate((.17,.76) if not FAR else (.17,)):
        z=1.12+h*t
        cx=x+tilt[0]*t;cy=y+tilt[1]*t;rr=rad*(1.05-.19*t)
        rings('CarvedColumnBands',[(cx,cy,z-.15,rr,rr),(cx,cy,z,rr*1.11,rr*1.11),(cx,cy,z+.14,rr,rr)],6 if FAR else 10,601+i*7+k,[3,13,1],.025)
    cx=x+tilt[0];cy=y+tilt[1];z=1.12+h
    box('CarvedColumnCapital',(cx,cy,z-.09),(rad*2.45,rad*2.36,.43),13,0,.18)
# One surviving short ornamental angled entablature piece joins rear columns, asymmetric damaged edges.
def beam(name,p,q,w,h,mi):
    p,q=Vector(p),Vector(q);axis=(q-p).normalized();u=axis.cross(Vector((0,0,1))).normalized();v=u.cross(axis).normalized()
    vs=[tuple(k+u*(s*w/2)+v*(t*h/2)) for k in (p,q) for s,t in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    add(name,vs,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],mi)
# Sloping masonry fragment is visibly grounded against left tall shafts and upper ruin, not free hovering.
beam('CollapsedEntablature',(-2.82,3.20,13.15),(-.95,3.20,12.94),1.58,.60,13)
beam('CollapsedEntablature',(-2.76,3.19,12.93),(-.94,3.19,12.73),1.35,.25,3)
beam('CollapsedEntablature',(-4.64,1.94,10.81),(-3.37,1.94,10.64),1.32,.48,1)
# Fallen massive segmented column along court edge with real floor contact, using stone beam joint.
beam('FallenColumn',(-3.75,-2.1,1.52),(-1.0,-1.2,1.62),.9,.82,1)
beam('FallenColumn',(-3.9,-2.13,1.52),(-3.53,-2.03,1.57),1.16,1.06,0)
# Slate collapse chunks attached to actual terrace floor.
for idx,(x,y,z,w,d,h,a) in enumerate([(-4.9,-2.0,.77,1.2,1.0,.63,.2),(-4.25,-2.55,1.12,.94,.8,.58,-.25),(3.5,-2.3,1.28,1.32,.91,.52,.35),(4.3,-1.7,1.02,1.3,1,.83,-.24),(1.7,2.1,1.43,1.12,.87,.45,.18),(-.9,1.75,1.47,.90,.82,.49,-.4)]):
    box('FallenRubble',(x,y,z),(w,d,h),0 if idx%2 else 1,a,.25)
# Separate colored freshwater vegetation clusters with genuinely rooted cross-section stems.
def ribbon(name,b,heading,height,bend,width,color,seed):
    '''Faceted thick tapered leaf, roots embedded; not camera-facing paper.'''
    x,y,z=b;co,si=math.cos(heading),math.sin(heading);u=Vector((co,si,0));v=Vector((-si,co,0));base=Vector(b)
    steps=3 if FAR else 5;vs=[]
    for k in range(steps+1):
        t=k/steps;c=base+u*(bend*t*t)+Vector((0,0,height*t));wd=width*(.38+.9*math.sin(math.pi*t)) if k<steps else .03
        # thickness slender but closed volume
        for d in (-1,1):
            for a in (-1,1):vs.append(tuple(c+v*(a*wd/2)+u*d*.045))
    fs=[(0,1,3,2),(steps*4,steps*4+2,steps*4+3,steps*4+1)]
    for j in range(steps):
        h=j*4;n=h+4;fs += [(h,h+1,n+1,n),(h+2,n+2,n+3,h+3),(h,n,n+2,h+2),(h+1,h+3,n+3,n+1)]
    add(name,vs,fs,color)
rng=random.Random(352)
patches=[(-5.45,.05,.55,4.1),(-4.85,3.05,.54,5.3),(4.75,.65,.65,4.4),(4.45,3.0,.56,5.0),(-2.8,4.55,.56,3.1),(2.5,4.5,.55,3.25),(5.65,-1.40,.4,2.8),(-5.5,-1.35,.49,2.9)]
for p,(x,y,z,h) in enumerate(patches):
    for j in range(3 if FAR else 7):
        a=rng.uniform(0,math.tau);bb=(x+rng.uniform(-.22,.22),y+rng.uniform(-.22,.22),z-.18)
        ribbon('LushFreshwaterRibbonBeds',bb,a,h*rng.uniform(.60,1.0),rng.uniform(.25,1.02),rng.uniform(.38,.69),[6,7,8,9][(j+p)%4],p*5+j)
# broad leaf whorls on low stalks, autumn red Ludwigia-like accents not coral species.
for n,(cx,cy,cz) in enumerate([(-5.28,-2.24,.50),(4.89,-2.23,.52),(-3.4,-3.42,1.04),(3.18,-3.58,1.0),(.95,3.24,1.0),(-4.6,3.0,.8),(4.3,2.8,.8)]):
    h=1.56 if n%2 else 1.92
    rings('ColorfulPlantStems',[(cx,cy,.24,.085,.085),(cx,cy,cz+h,.052,.052)],5,501+n,[12,6],.02)
    for j in range(4 if FAR else 7):
        t=.22+.78*j/(3 if FAR else 6);a=math.tau*j*.382+n
        v=Vector((math.cos(a),math.sin(a),.55));v.normalize();tip=Vector((cx,cy,cz+h*t))+v*(.8-.42*t)
        base=Vector((cx,cy,cz+h*t));side=Vector((-math.sin(a),math.cos(a),0))*(.20-.1*t)
        mid=base.lerp(tip,.52)+Vector((0,0,.09))
        # closed pointed leaf with ridge
        vs=[tuple(base),tuple(mid+side),tuple(tip),tuple(mid-side),tuple(mid+Vector((0,0,.05))),tuple(mid-Vector((0,0,.04)))]
        add('ColorfulFreshwaterLeaves',vs,[(0,1,4),(1,2,4),(2,3,4),(3,0,4),(1,0,5),(2,1,5),(3,2,5),(0,3,5)],10 if n%2 else 11)
# True source geometry only
root=bpy.data.objects.new('WestSunlitPalaceRuin_Root',None);bpy.context.collection.objects.link(root)
rows={}
for name,(v,f,m) in g.items():
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(v,[],f);mesh.update();ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob);ob.parent=root
    for b in mats:mesh.materials.append(b)
    for p,k in zip(mesh.polygons,m):p.material_index=k;p.use_smooth=False
    mesh.calc_loop_triangles();rows[name]={'tris':len(mesh.loop_triangles),'verts':len(mesh.vertices)}
verts=[v for V,_,_ in g.values() for v in V];rad=max(math.hypot(x,y) for x,y,z in verts);minz=min(z for x,y,z in verts);maxz=max(z for x,y,z in verts)
assert rad<=8.0 and minz>=-.041 and maxz<=15,(rad,minz,maxz)
assert max(x['tris'] for x in rows.values())<20000
stem='WestSunlit_PalaceRuins_'+TIER;bpy.context.preferences.filepaths.save_version=0
bpy.ops.object.select_all(action='SELECT');bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'models'/f'{stem}.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(BASE/'models'/f'{stem}.glb'),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT')
out={'tier':TIER,'source_radius':rad,'source_z_min':minz,'source_z_max':maxz,'triangles':sum(v['tris'] for v in rows.values()),'max_mesh_triangle':max(v['tris'] for v in rows.values()),'meshes':rows,'source_only':True,'native_verified':False,'candidate_world':[-170,-26.96,88],'yaw_degrees':33}
(BASE/'reports'/f'{stem}_source.json').write_text(json.dumps(out,indent=2));print('SOURCE_REPORT',out)
