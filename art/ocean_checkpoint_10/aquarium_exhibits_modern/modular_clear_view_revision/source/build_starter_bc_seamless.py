"""Original unified aquarium's eight actual individually purchasable ordinary
exhibits. Exact existing catalogue IDs, shape-specific continuous glazing,
clear separately owned water, authored independent wet boundaries. No prices,
baked fish, live gameplay, published asset IDs or native proxy assumptions.
"""
from pathlib import Path
import bpy,bmesh,math,json,hashlib,random,sys
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1]
PLAN=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
KIT=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(PLAN)=='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879'
assert sha(KIT)=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
PLAN_DATA=json.load(open(PLAN));CAT=json.load(open(KIT));TAU=2*math.pi
# Neutral source wet geometry (Blender X/Y horizontal, Z up).
# Every design has its own footprint/visual palette, not just the same box.
SPEC={
'TankStarterB':dict(shape='Capsule',half=[4.6,3.70],radius=3.70,halfstraight=.90,height=5.7,wet=[7.2,4.2],glass=.022,water=.048,label='River pearl obround',env='fresh',seed=139,body=(.055,.20,.22),trim=(.62,.73,.68),accent=(.46,.36,.17)),
'TankStarterC':dict(shape='Jewel',half=[4.39,3.10],height=5.7,wet=[7.2,4.2],glass=.022,water=.048,label='Eight-facet freshwater jewel',env='fresh',seed=231,body=(.13,.17,.31),trim=(.70,.78,.81),accent=(.22,.48,.57)),
'TankReefA':dict(shape='BowedPanorama',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Long convex freshwater viewing panorama',env='fresh',seed=337,body=(.036,.083,.155),trim=(.37,.53,.57),accent=(.68,.40,.12)),
'TankReefB':dict(shape='WingedPanorama',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Broad three-plane river lens',env='fresh',seed=439,body=(.14,.20,.18),trim=(.75,.70,.57),accent=(.22,.47,.38)),
'TankBrineA':dict(shape='OctagonalLagoon',half=[5.5,3.50],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Faceted marine lagoon',env='salt',seed=541,body=(.054,.19,.31),trim=(.66,.78,.81),accent=(.70,.39,.18)),
'TankBrineB':dict(shape='AsymmetricLagoon',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Asymmetric coral lagoon lens',env='salt',seed=643,body=(.075,.23,.27),trim=(.73,.77,.69),accent=(.65,.22,.28)),
'TankRiverA':dict(shape='Capsule',half=[9.05,4.65],radius=4.65,halfstraight=4.40,height=7.4,wet=[12.9,7.7],glass=.022,water=.048,label='Long flowing river capsule gallery',env='river',seed=747,body=(.12,.23,.15),trim=(.62,.70,.60),accent=(.51,.37,.18)),
'TankDeepA':dict(shape='DeepCircle',half=[8.20,8.20],radius=8.20,height=8.9,wet=[13.3,8.2],glass=.022,water=.048,label='Tall violet deep-water oculus',env='deep',seed=849,body=(.082,.084,.23),trim=(.53,.66,.78),accent=(.37,.26,.66)),
}
def line(a,b):return lambda t: ((1-t)*a[0]+t*b[0],(1-t)*a[1]+t*b[1])
def bez(a,b,c):return lambda t: ((1-t)**2*a[0]+2*(1-t)*t*b[0]+t*t*c[0],(1-t)**2*a[1]+2*(1-t)*t*b[1]+t*t*c[1])
def poly(points):
    return lambda t: line(points[min(int(t*(len(points)-1)),len(points)-2)],points[min(int(t*(len(points)-1))+1,len(points)-1)])(t*(len(points)-1)-min(int(t*(len(points)-1)),len(points)-2))
def seg_line(a,b):return ('LINE',line(a,b))
def seg_quad(a,b,c):return ('CURVE',bez(a,b,c))
def build_plan_segments(s):
    shape=s['shape'];rx,ry=s['half']
    # Counterclockwise; local +Y is the primary visiting/viewing side.
    if shape=='Capsule':
        r=s['radius'];q=s['halfstraight'];out=[]
        for i in range(3):
            a=-math.pi/2+i*math.pi/3;b=a+math.pi/3
            out.append(('ARC',lambda t,a=a,b=b,q=q,r=r:(q+r*math.cos(a+(b-a)*t),r*math.sin(a+(b-a)*t))))
        out.append(seg_line((q,r),(-q,r)))
        for i in range(3):
            a=math.pi/2+i*math.pi/3;b=a+math.pi/3
            out.append(('ARC',lambda t,a=a,b=b,q=q,r=r:(-q+r*math.cos(a+(b-a)*t),r*math.sin(a+(b-a)*t))))
        out.append(seg_line((-q,-r),(q,-r)));return out
    if shape=='DeepCircle':
        return [('ARC',lambda t,i=i,r=s['radius']:(r*math.cos(TAU*(i+t)/12),r*math.sin(TAU*(i+t)/12)))for i in range(12)]
    if shape=='Jewel':
        # Compact jewel-cut lens, all actual vertices inside old D9.2 proxy.
        p=[(-3.15,-3.10),(3.15,-3.10),(4.16,-1.73),(4.39,0),(4.16,1.73),(3.15,3.10),(-3.15,3.10),(-4.16,1.73),(-4.39,0),(-4.16,-1.73)]
        return [seg_line(p[0],p[1]),seg_line(p[1],p[2]),('FACET',poly(p[2:5])),seg_line(p[4],p[5]),seg_line(p[5],p[6]),seg_line(p[6],p[7]),('FACET',poly(p[7:10])),seg_line(p[9],p[0])]
    if shape=='BowedPanorama':
        p=[(-4.40,-3.18),(4.40,-3.18),(5.5,-2.53),(5.5,2.53),(4.40,3.04),(-4.40,3.04),(-5.5,2.53),(-5.5,-2.53)]
        return [seg_line(p[0],p[1]),seg_quad(p[1],(5.48,-3.18),p[2]),seg_line(p[2],p[3]),seg_quad(p[3],(5.48,3.04),p[4]),seg_quad(p[4],(0,4.16),p[5]),seg_quad(p[5],(-5.48,3.04),p[6]),seg_line(p[6],p[7]),seg_quad(p[7],(-5.48,-3.18),p[0])]
    if shape=='WingedPanorama':
        p=[(-4.36,-3.25),(4.36,-3.25),(5.5,-2.60),(5.5,2.61),(4.35,3.26),(-4.35,3.26),(-5.5,2.61),(-5.5,-2.60)]
        return [seg_quad(p[0],(0,-3.78),p[1]),seg_quad(p[1],(5.46,-3.25),p[2]),seg_line(p[2],p[3]),seg_quad(p[3],(5.45,3.25),p[4]),('FACET',poly([p[4],(2.80,3.60),(-2.80,3.60),p[5]])),seg_quad(p[5],(-5.45,3.25),p[6]),seg_line(p[6],p[7]),seg_quad(p[7],(-5.46,-3.25),p[0])]
    if shape=='OctagonalLagoon':
        p=[(-4.35,-3.50),(4.35,-3.50),(5.5,-2.35),(5.5,2.35),(4.35,3.50),(-4.35,3.50),(-5.5,2.35),(-5.5,-2.35)]
        return [seg_line(a,b)for a,b in zip(p,p[1:]+p[:1])]
    if shape=='AsymmetricLagoon':
        p=[(-4.50,-3.40),(4.10,-3.56),(5.5,-2.42),(5.5,2.61),(4.30,3.39),(-4.55,3.33),(-5.5,2.51),(-5.5,-2.45)]
        return [seg_line(p[0],p[1]),seg_line(p[1],p[2]),seg_line(p[2],p[3]),seg_line(p[3],p[4]),('FACET',poly([p[4],(1.6,3.60),(-2.1,3.54),p[5]])),seg_line(p[5],p[6]),seg_line(p[6],p[7]),seg_line(p[7],p[0])]
    raise ValueError(shape)
class Shape:
    def __init__(self,s,lod):
        self.s=s;self.lod=lod;self.segs=build_plan_segments(s)
    def subdiv(self,k):
        typ=self.segs[k][0]
        if typ=='LINE': return 1
        if typ=='FACET':return 2 if self.s['shape']=='Jewel' else 3
        if typ=='ARC':return (4 if self.lod else 8) if self.s['shape']!='DeepCircle' else (5 if self.lod else 10)
        return 4 if self.lod else 9
    def pt(self,k,t,shrink=0):
        x,y=self.segs[k][1](t);s=self.s
        if s['shape']=='Capsule':
            q=s['halfstraight'];r=s['radius']
            # Offset exact Minkowski capsule: scale semicircle radial vector,
            # not its independently measured straight center axis.
            c=max(-q,min(q,x))
            return (c+(x-c)*(r-shrink)/r,y*(r-shrink)/r)
        a,b=s['half'];return (x*(a-shrink)/a,y*(b-shrink)/b)
    def section(self,k,shrink=0):
        N=self.subdiv(k);return [self.pt(k,j/N,shrink)for j in range(N+1)]
    def full(self,shrink=0):
        return [p for k in range(len(self.segs)) for p in self.section(k,shrink)[:-1]]
    def seat(self,k,shrink=.09):
        # Tangent and normal at the exact independent pane joint.
        p=Vector(self.pt(k,0,shrink));a=Vector(self.pt((k-1)%len(self.segs),.997,shrink));b=Vector(self.pt(k,.003,shrink))
        t=(b-a).normalized();n=Vector((t.y,-t.x));return p,t,n

def mat(n,c,r=.52,metal=.03,alpha=1,emit=None):
    m=bpy.data.materials.new(n);m.use_nodes=True;m.diffuse_color=(*c,alpha);p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=r;p.inputs['Metallic'].default_value=metal;p.inputs['Alpha'].default_value=alpha
    if alpha<1:m.surface_render_method='BLENDED'
    if emit:p.inputs['Emission Color'].default_value=(*emit[0],1);p.inputs['Emission Strength'].default_value=emit[1]
    return m
def palette(s):
    salt=s['env']=='salt';deep=s['env']=='deep';river=s['env']=='river'
    return {
      'base':mat('ArchitecturalBodyCeramic',s['body'],.51,.08),
      'baseShadow':mat('ArchitecturalDeepSkirting',tuple(.56*x for x in s['body']),.58,.06),
      'rim':mat('PearlCastGlazingSupport',s['trim'],.43,.06),
      'accent':mat('SubtleCaseTrim',s['accent'],.43,.10),
      'navy':mat('NarrowGraphiteMullion',(.043,.10,.135),.49,.1),
      'light':mat('ActualSeparateBoughtTankLight',(.56,.91,.95),.33,.02,1,((.57,.96,1),1.12)),
      'glass':mat('ClearAqua_GlassPanel',(.60,.89,.96),.14,.01,s['glass']),
      'seam':mat('InvisibleFlushPaneCaps',(.60,.89,.96),.14,.01,0.0),
      'water':mat('ClearBlueWaterVolume',(.025,.27,.57),.18,.01,s['water']),
      'surface':mat('VisibleClearTintedWaterSurface',(.035,.34,.63),.18,.01,.112),
      'sand':mat('WarmPaleHabitatSubstrate',(.65,.55,.38)if not deep else(.20,.25,.35),.84),
      'sand2':mat('SubtleAdjacentSubstrate',(.55,.51,.36)if not deep else(.17,.21,.31),.86),
      'rock':mat('HabitatSlate',(.26,.36,.33)if not salt else(.52,.37,.27),.82),
      'rock2':mat('WarmRiverStone' if not salt else 'SeaReefStone',(.46,.37,.25)if not deep else(.21,.27,.44),.82),
      'plant':mat('UnderwaterLivingPlant',(.13,.43,.19)if not salt and not deep else(.64,.20,.25)if salt else(.19,.44,.50),.65),
      'plant2':mat('DistinctHabitatPlant',(.32,.47,.14)if not salt and not deep else(.77,.39,.15)if salt else(.35,.25,.62),.7),
      'plaque':mat('SoftIvoryIdentityPlaque',(.75,.82,.76),.49,.05),
    }
def build_one(tank,lod):
    bpy.ops.wm.read_factory_settings(use_empty=True);s=SPEC[tank];H=s['height'];shape=Shape(s,lod);p=palette(s)
    prefix=f'Exhibit:{tank}:';pieces={};wanted=[x.split(':',2)[-1]for x in CAT['TankAllPlannedPieceIds'][tank]]
    def basename(q):return 'Exhibit_'+tank+'_'+q.replace(':','_')
    def mesh(q,v,f,materials,role,inds=None):
        assert q in wanted and q not in pieces,(q,wanted)
        me=bpy.data.meshes.new(basename(q)+'_Mesh');me.from_pydata(v,[],f);me.update();ob=bpy.data.objects.new(basename(q),me);bpy.context.scene.collection.objects.link(ob)
        if not isinstance(materials,list):materials=[materials]
        for ma in materials:me.materials.append(ma)
        if inds:
            for poly,i in zip(me.polygons,inds):poly.material_index=i
        bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free();me.validate();me.update()
        ob['TT_ConstructionPieceId']=prefix+q;ob['TT_ArtistRole']=role;pieces[q]=(ob,role);return ob
    def full_solid(q,levels,ma,role,inds=None):
        contours=[shape.full(sh)for z,sh in levels];N=len(contours[0]);v=[(x,y,z)for (z,sh),pts in zip(levels,contours)for x,y in pts];f=[];mid=[]
        for k in range(len(levels)-1):
            for j in range(N):
                j2=(j+1)%N;f.append((k*N+j,k*N+j2,(k+1)*N+j2,(k+1)*N+j));mid.append(inds[k]if inds else 0)
        f.extend([tuple(reversed(range(N))),tuple((len(levels)-1)*N+j for j in range(N))]);mid.extend([0,inds[-1]if inds else 0])
        return mesh(q,v,f,ma,role,mid)
    def ring(q,z0,z1,inner,outer,ma,role,k=None):
        # The exact same contour endpoints are shared by adjacent individually
        # bought glass panels. All physical pieces are closed independent meshes.
        closed=k is None;fn=shape.full if closed else lambda sh:shape.section(k,sh);a=fn(inner);b=fn(outer);N=len(a);steps=N if closed else N-1
        v=[(x,y,z)for z,r in ((z0,a),(z0,b),(z1,a),(z1,b))for x,y in r];f=[]
        for j in range(steps):
            l=(j+1)%N;f.extend([(j,l,N+l,N+j),(2*N+j,3*N+j,3*N+l,2*N+l),(j,2*N+j,2*N+l,l),(N+j,N+l,3*N+l,3*N+j)])
        if not closed:f.extend([(0,N,3*N,2*N),(N-1,3*N-1,4*N-1,2*N-1)])
        if q.startswith('GlassPanel:'):
            assert not closed
            mi=[col for _ in range(steps)for col in(1,1,0,0)]+[1,1]
            # Identical flush enclosed physical seams, optically fully
            # invisible zero-alpha cap faces; broad viewing sides remain
            # genuinely transparent actual .022.
            return mesh(q,v,f,[ma,p['seam']],'IndependentFlushSeamlessClearGlazing',mi)
        return mesh(q,v,f,ma,role)
    def box(q,center,dim,ma,role,rot=0,bevel=.045):
        bpy.ops.mesh.primitive_cube_add(size=1,location=center);ob=bpy.context.object;ob.name=basename(q);ob.data.name=basename(q)+'_Mesh';ob.dimensions=dim;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);ob.rotation_euler.z=rot
        if bevel:
            mod=ob.modifiers.new('SeatedCastEdge','BEVEL');mod.width=bevel;mod.segments=1 if lod else 2;bpy.context.view_layer.objects.active=ob;bpy.ops.object.modifier_apply(modifier=mod.name)
        ob.data.materials.append(ma);ob['TT_ConstructionPieceId']=prefix+q;ob['TT_ArtistRole']=role;pieces[q]=(ob,role);return ob
    # Base one independently purchased manufactured pedestal per exact
    # catalogue. Multi-material surface bands, no unowned accessories.
    # Bottom at actual +.12 tank pivot minus .02 = plot slab y+.10.
    # Distinct sculpted pedestal profiles, coherent material language while
    # each exhibit has its own recognizable plinth massing.
    profiles={
      'TankStarterB': [(-.02,.18),(.035,0),(.13,0),(.20,.13),(.31,.20),(1.01,.25),(1.12,.06),(1.16,.065)],
      'TankStarterC': [(-.02,.12),(.04,0),(.18,0),(.34,.13),(.50,.30),(.91,.30),(1.12,.08),(1.16,.05)],
      'TankReefA': [(-.02,.24),(.045,0),(.15,0),(.24,.27),(.43,.38),(.79,.38),(1.095,.075),(1.16,.045)],
      'TankReefB': [(-.02,.10),(.04,0),(.16,.025),(.24,.17),(.37,.31),(.89,.26),(1.1,.06),(1.16,.065)],
      'TankBrineA': [(-.02,.18),(.04,0),(.20,0),(.33,.23),(.48,.34),(.88,.24),(1.09,.10),(1.16,.035)],
      'TankBrineB': [(-.02,.15),(.055,0),(.18,0),(.27,.13),(.46,.25),(.82,.19),(1.11,.07),(1.16,.06)],
      'TankRiverA': [(-.02,.25),(.05,0),(.16,0),(.26,.18),(.38,.25),(.88,.28),(1.10,.08),(1.16,.06)],
      'TankDeepA': [(-.02,.26),(.08,0),(.19,0),(.35,.16),(.47,.33),(.91,.37),(1.10,.09),(1.16,.055)],
    }
    full_solid('TankBase',profiles[tank],[p['base'],p['baseShadow'],p['rim'],p['accent']],'CompleteMoldedTankBase',[2,2,1,3,0,0,2,2])
    ring('BaseFrame',1.15,1.444,.17,.045,p['rim'],'SeatedLowerGlassFrame')
    ring('CrownFrame',H-.294,H,.16,.025,p['rim'],'SeatedUpperCrownFrame')
    for i in range(len(shape.segs)):
        ring(f'GlassPanel:{i+1:02}',1.396,H-.20,.15,.055,p['glass'],'IndividuallyBoughtClearGlazing',k=i)
    for i in range(len(shape.segs)):
        point,tan,n=shape.seat(i,.095);v=[]
        # Existing independently paid support IDs are now real short
        # perimeter clamps, no straight vertical bar across viewing glass.
        # Alternate upper/lower seats; all sit physically on the matching
        # integrated rim with a discreet visible tapered tip.
        upper=i%2==1
        w=.125 if tank.startswith('TankStarter') else .18 if tank.startswith('TankBrine') else .153
        h=.45 if tank.startswith('TankStarter')else .82
        if upper:
            levels=[(H-h,.043,w*.40),(H-h+.09,.043,w*.56),(H-.29,.052,w*.92),(H-.17,.054,w),(H-.10,.050,w*.85)]
        else:
            levels=[(1.19,.054,w*.92),(1.28,.055,w),(1.43,.052,w*.86),(1.54,.044,w*.53),(1.63,.040,w*.34)]
        for z,rad,tw in levels:
            # Closed tapered cast clamp, entirely within existing footprint.
            # At a chamfered/circular extremum only tangential width
            # adapts to exact available outside frame margin.
            lim=tw
            for qx,qy in (point+n*rad,point-n*rad):
                if abs(tan.x)>1e-8:lim=min(lim,max(.022,(s['half'][0]-abs(qx)-.002)/abs(tan.x)))
                if abs(tan.y)>1e-8:lim=min(lim,max(.022,(s['half'][1]-abs(qy)-.002)/abs(tan.y)))
            for dr,dt in ((-rad,-lim),(rad,-lim),(rad,lim),(-rad,lim)):
                q=point+n*dr+tan*dt;v.append((q.x,q.y,z))
        f=[(3,2,1,0)];mi=[0]
        for j in range(len(levels)-1):
            for k in range(4):
                l=(k+1)%4;f.append((j*4+k,j*4+l,(j+1)*4+l,(j+1)*4+k));mi.append(1 if j==1 and k==1 else 0)
        i0=(len(levels)-1)*4;f.append(tuple(i0+j for j in range(4)));mi.append(0)
        mesh(f'Mullion:{i+1:02}',v,f,[p['rim'],p['accent']],'IndependentSeatedPerimeterClamp',mi)
    # One real paid continuous perimeter light, fitted just above actual
    # wet prism, independently visible after owning crown and light.
    ring('TankLight',H-.215,H-.135,.205,.165,p['light'],'SeparatelyBoughtPerimeterGlowLight')
    full_solid('WaterFill',[(1.151,.20),(1.420,.17),(1.447,.163),(H-.213,.163),(H-.196,.163)],[p['water'],p['surface']],'SeparateWatertightWaterFillVolume',[0,0,0,0,1])
    # Actual service unit and genuine plaque are attached to pedestal
    # front/rear within the conservative outer footprint.
    rear=min(shape.full(.18),key=lambda q:q[1]);fr=max(shape.full(.18),key=lambda q:q[1]);cx=s['half'][0]
    box('LifeSupportUnit',(rear[0]*.18,rear[1]+.18,.69),(1.22,.33,.66),p['navy'],'RealIndividuallyBoughtLifeSupportHousing',0,.055)
    box('IdentityPlaque',(fr[0]*.18,fr[1]-.16,.72),(1.56,.26,.48),p['plaque'],'BlankDynamicIdentityPlaque',0,.045)
    # Two distinct shallow substrate leaves with shared exact center seam.
    def clip_half(poly,sign):
        out=[]
        for a,b in zip(poly,poly[1:]+poly[:1]):
            IA=sign*a[0]>=-1e-9;IB=sign*b[0]>=-1e-9
            if IA:out.append(a)
            if IA!=IB:
                t=-a[0]/(b[0]-a[0]);out.append((0,(1-t)*a[1]+t*b[1]))
        clean=[]
        for v in out:
            if not clean or math.dist(v,clean[-1])>1e-7:clean.append(v)
        if len(clean)>1 and math.dist(clean[0],clean[-1])<1e-7:clean.pop()
        return clean
    for i,sign in enumerate((-1,1),1):
        q=clip_half(shape.full(.24),sign);N=len(q);v=[(x,y,z)for z in (1.14,1.401)for x,y in q];f=[tuple(reversed(range(N))),tuple(N+j for j in range(N))]
        for j in range(N):k=(j+1)%N;f.append((j,k,N+k,N+j))
        mesh(f'SubstratePanel:{i:02}',v,f,p['sand' if i==1 else 'sand2'],'IndependentShallowSubstrateLeaf')
    # Botanical habitat remains along the rear wall **beyond the real
    # rectangular swimming prism**, not inside the usable fish-space.
    # Choose exact safe band from wet half-depth and actual broad rear face.
    wet_y=s['wet'][1]/2;outer_y=s['half'][1]
    # Use actual generated water polygon rear boundary at each habitat's
    # lateral envelope, not an overall depth AABB (panoramas are asymmetric).
    qp=shape.full(.163)
    def rear_bound(x):
        ys=[]
        for a,b in zip(qp,qp[1:]+qp[:1]):
            if abs(a[0]-b[0])<1e-8:
                if abs(x-a[0])<1e-6:ys.extend([a[1],b[1]])
            elif min(a[0],b[0])-1e-8<=x<=max(a[0],b[0])+1e-8:
                f=(x-a[0])/(b[0]-a[0]);ys.append(a[1]+f*(b[1]-a[1]))
        return min(ys)
    space=min(-rear_bound(x)-wet_y for x in (-2.12,-1.6,0,1.6,2.12))-.035
    assert space>.28,(tank,space)
    # Curve/hull shape limits much of back edge at far lateral x, so
    # center specimens close to x=0, outside wet half-depth.
    rock_y=-(wet_y+space*.51);plant_y=-(wet_y+space*.55)
    # Narrowest allowable band in medium panes remains .80+ stud.
    radial=min(.36,space*.24);xpos=min(1.54,s['half'][0]*.28)
    def rock(i,x,y,rz,ma):
        q=f'HabitatRock:{i:02}';bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if lod else 2,radius=1,location=(x,y,1.39+rz*.75));ob=bpy.context.object;ob.name=basename(q);ob.data.name=basename(q)+'_Mesh'
        for vx in ob.data.vertices:
            a,b,c=vx.co;g=1+.12*math.sin((4.8 if s['env']=='salt' else 9.1)*a+3.2*b+s['seed']+i)+.04*math.cos(5.2*c);vx.co=(a*(.55 if s['env']=='fresh' else .78 if s['env']=='river' else .61 if s['env']=='salt' else .80)*g,b*radial*g,max(1.39-ob.location.z,c*rz*g))
        ob.data.materials.append(ma);ob['TT_ConstructionPieceId']=prefix+q;ob['TT_ArtistRole']='IndividualHabitatStone';pieces[q]=(ob,'IndividualHabitatStone')
    rock(1,-xpos,rock_y,.38 if s['env']!='deep' else .62,p['rock'])
    rock(2,xpos,rock_y,.32 if s['env']!='deep' else .48,p['rock2'])
    def leaf(v,f,base,az,L,spread,w,N):
        B=Vector(base);axis=Vector((math.cos(az),math.sin(az),0));tangent=Vector((-math.sin(az),math.cos(az),0));off=len(v)
        for j in range(N+1):
            t=j/N;C=B+axis*(spread*t*t)+Vector((0,0,L*t-.11*L*t*t));W=max(.012,w*(.2+.8*math.sin(math.pi*t))*(1-.6*t));th=.018*(1-.5*t)
            for a,b in ((-W,-th),(W,-th),(W,th),(-W,th)):v.append(tuple(C+tangent*a+axis*b))
        for j in range(N):
            for i in range(4):k=(i+1)%4;f.append((off+j*4+i,off+j*4+k,off+(j+1)*4+k,off+(j+1)*4+i))
        f.extend([tuple(off+i for i in (3,2,1,0)),tuple(off+N*4+i for i in range(4))])
    def plant(i,x,y,ma):
        q=f'HabitatPlant:{i:02}';rng=random.Random(s['seed']+i);v=[];f=[];N=3 if lod else 6
        # Height profile and plant morphology genuinely vary per habitat;
        # all art stays the same tight rear margin, no intrusion.
        # Distinct real botanical forms vary by aquarium ecology and shape.
        # Reef fans have broad blades in the X/Z plane (not narrow Y-band
        # clipped sticks), true separate branching marine coral, river
        # ribbon stems, and deep broad plumes. Keep actual radial Y extents
        # explicitly inside the certified spare rear water band.
        def branch(a,b,w0,w1,sides=6):
            A=Vector(a);B=Vector(b);d=B-A
            if d.length<1e-4:return
            z=d.normalized();axis=z.cross(Vector((0,1,0)))
            if axis.length<1e-4:axis=z.cross(Vector((1,0,0)))
            axis.normalize();other=z.cross(axis);off=len(v)
            for C,r in ((A,w0),(B,w1)):
                for j in range(sides):
                    th=TAU*j/sides;u=C+r*(axis*math.cos(th)+other*math.sin(th));v.append(tuple(u))
            for j in range(sides):
                h=(j+1)%sides;f.append((off+j,off+h,off+sides+h,off+sides+j))
            f.extend([tuple(off+j for j in reversed(range(sides))),tuple(off+sides+j for j in range(sides))])
        count=5 if lod else 7
        if tank=='TankBrineA':
            # Original branching sea-fan coral, flattened rear-safe morphology.
            for k in range(4 if lod else 6):
                tx=x+(k-(3 if not lod else 2))*.14;root=(x,y,1.39);mid=(tx,y,1.88+rng.uniform(-.08,.13));tip=(tx+rng.uniform(-.24,.24),y,2.42+rng.uniform(-.1,.25))
                rr=min(.055,space*.10);branch(root,mid,rr,.04);branch(mid,tip,.04,.017)
                branch(mid,(tx+rng.choice((-1,1))*.24,y,mid[2]+.31),.03,.014)
        elif tank=='TankBrineB':
            # Soft frond anemone-like botanical tuft; visible broad curved tips.
            for k in range(count):
                az=(math.pi*.5 if k%2 else -math.pi*.5)+rng.uniform(-.10,.10)
                leaf(v,f,(x+(k-count*.5)*.075,y,1.39),az,rng.uniform(.75,1.52),space*.12,min(.31,.38*space),N)
        elif tank=='TankReefB':
            # Original whorled midwater stems with broad pairs of blades.
            rr=min(.035,space*.075)
            for k in range(3 if lod else 4):
                tx=x+(k-1.5)*.17;h=2.45+rng.uniform(-.12,.48)
                branch((tx,y,1.39),(tx,y,h),rr,.019)
                for j in range(2 if lod else 3):
                    z=1.65+j*.24
                    for sn in (-1,1):
                        leaf(v,f,(tx+sn*.03,y,z),sn*math.pi*.5,.43+(.1 if j==0 else 0),space*.07,min(.25,.38*space),N)
        elif tank in ('TankReefA','TankStarterC','TankDeepA'):
            h={'TankReefA':(1.35,2.15),'TankStarterC':(.75,1.47),'TankDeepA':(1.75,2.85)}[tank]
            for k in range(count):
                az=(math.pi*.5 if k%2 else -math.pi*.5)+rng.uniform(-.075,.075)
                leaf(v,f,(x+(k-(count-1)*.5)*.14,y,1.39),az,rng.uniform(*h),space*.105,min(.35 if tank!='TankStarterC' else .26,.50*space),N)
        else:
            h=(1.65,2.65)if s['env']=='river' else(1.18,1.80)
            for k in range(count):
                az=TAU*k/count+rng.uniform(-.13,.13)
                leaf(v,f,(x,y,1.39),az,rng.uniform(*h),min(.24,space*.145)*rng.uniform(.72,1),min(.18,space*.12)*rng.uniform(.72,1),N)
        mesh(q,v,f,ma,'IndividuallyBoughtDistinctBotanicalHabitat')
    plant(1,-xpos*.42,plant_y,p['plant']);plant(2,xpos*.44,plant_y,p['plant2'])
    assert set(pieces)==set(wanted),(tank,set(wanted)-set(pieces),set(pieces)-set(wanted))
    bpy.context.view_layer.update()
    OUT=ROOT/'models'/tank;OUT.mkdir(parents=True,exist_ok=True);tier='LOD1'if lod else'Near';folder=OUT/tier;folder.mkdir(exist_ok=True)
    if not lod:
        bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(tank+'_EditableMaster.blend')))
    def export(objs,path):
        bpy.ops.object.select_all(action='DESELECT')
        for ob in objs:ob.select_set(True)
        bpy.context.view_layer.objects.active=objs[0]
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False,export_extras=True)
        return {'File':str(path.relative_to(ROOT)),'SHA256':sha(path),'Bytes':path.stat().st_size}
    out={}
    for q in wanted:
        ob,role=pieces[q];ob.data.calc_loop_triangles();V=[ob.matrix_world@v.co for v in ob.data.vertices];lo=[min(x[i]for x in V)for i in range(3)];hi=[max(x[i]for x in V)for i in range(3)];l=len(ob.data.loop_triangles);r=max(math.hypot(x.x,x.y)for x in V);assert l<20000 and l>0 and lo[2]>=-.0202 and hi[2]<=H+.0002
        assert max(abs(lo[0]),abs(hi[0]))<=s['half'][0]+.0002 and max(abs(lo[1]),abs(hi[1]))<=s['half'][1]+.0002,(tank,q,lo,hi)
        if tank in ('TankStarterB','TankStarterC','TankDeepA'):assert r<=(8.20 if tank=='TankDeepA' else 4.6)+.0002,(q,r)
        row={'PieceId':prefix+q,'Role':role,'Triangles':l,'BoundsBlender':[lo,hi],'MaxHorizontalRadius':r,'ActualObject':ob.name,'Materials':[m.name for m in ob.data.materials]};row.update(export([ob],folder/(basename(q)+('_LOD1' if lod else '')+'.glb')));out[prefix+q]=row
    assembled=export([pieces[q][0]for q in wanted],folder/(tank+'_Assembled_ProofOnly'+('_LOD1'if lod else '')+'.glb'))
    print('ACTUAL MODULAR',tank,tier,len(out),sum(x['Triangles']for x in out.values()),assembled['SHA256'],flush=True)
    return {'Pieces':out,'AssembledProofOnly':assembled,'Triangles':sum(x['Triangles']for x in out.values()),'MaxLeafTriangles':max(x['Triangles']for x in out.values())}
def run(tank):
    a=build_one(tank,False);b=build_one(tank,True);s=SPEC[tank];pl=PLAN_DATA['TankPlans'][tank]
    data={'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'NoLiveActivation':True,'NativeAssetIds':None,'GeneratorSHA256':sha(Path(__file__)),'ExactPlanSHA256':sha(PLAN),'ExactGranularKitSHA256':sha(KIT),'TankId':tank,'Shape':s['shape'],'DesignLabel':s['label'],'TankOriginPlotXYZ':[pl['Center'][0],.12,pl['Center'][1]],'TankYaw':pl['Yaw'],'OuterHalfBlenderXY':s['half'],'Height':s['height'],'WetBoundsBlenderLo':[-s['wet'][0]/2,-s['wet'][1]/2,1.45],'WetBoundsBlenderHi':[s['wet'][0]/2,s['wet'][1]/2,s['height']-.25],'IndependentPieceIds':CAT['TankAllPlannedPieceIds'][tank],'PrivateFunctionalWetRequiredPieceIds':CAT['TankCommissionRequiredPieceIds'][tank],'ClearGlassAlpha':s['glass'],'InvisibleFlushPaneCapAlpha':0.0,'NoOpaqueMiddleViewingFaceSupports':True,'ClearWaterVolumeAlpha':s['water'],'WaterSurfaceAlpha':.112,'Near':a,'LOD1':b,'NoBakedSpecimensOrPrices':True,'SeparateAssembledProofNotPurchaseAsset':True}
    path=ROOT/'models'/tank/(tank+'_ARTIST_MANIFEST.json');path.write_text(json.dumps(data,indent=2)+'\n');print('TANK ARTIST MANIFEST',tank,sha(path),flush=True)
if __name__=='__main__':
    keys=('TankStarterB', 'TankStarterC')
    for key in sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else keys:
        assert key in keys,key
        run(key)
