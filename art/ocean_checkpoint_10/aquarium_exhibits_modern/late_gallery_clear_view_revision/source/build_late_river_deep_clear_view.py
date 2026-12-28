"""Distinct architectural higher-gallery revision of actual individually purchasable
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
'TankReefA':dict(shape='BowedPanorama',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Long convex freshwater viewing panorama',env='fresh',seed=337,body=(.014,.048,.072),trim=(.035,.19,.23),accent=(.53,.27,.065)),
'TankReefB':dict(shape='WingedPanorama',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Broad three-plane river lens',env='fresh',seed=439,body=(.068,.095,.047),trim=(.16,.24,.085),accent=(.49,.32,.11)),
'TankBrineA':dict(shape='OctagonalLagoon',half=[5.5,3.50],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Faceted marine lagoon',env='salt',seed=541,body=(.015,.042,.081),trim=(.026,.102,.145),accent=(.035,.43,.48)),
'TankBrineB':dict(shape='AsymmetricLagoon',half=[5.5,3.60],height=6.8,wet=[9.6,5.2],glass=.022,water=.048,label='Asymmetric coral lagoon lens',env='salt',seed=643,body=(.074,.028,.11),trim=(.18,.048,.22),accent=(.57,.15,.19)),
'TankRiverA':dict(shape='Capsule',half=[9.05,4.65],radius=4.65,halfstraight=4.40,height=7.4,wet=[12.9,7.7],glass=.022,water=.048,label='Long flowing river capsule gallery',env='river',seed=747,body=(.055,.18,.065),trim=(.14,.35,.17),accent=(.53,.32,.10)),
'TankDeepA':dict(shape='DeepCircle',half=[8.20,8.20],radius=8.20,height=8.9,wet=[13.3,8.2],glass=.022,water=.048,label='Tall violet deep-water oculus',env='deep',seed=849,body=(.045,.032,.14),trim=(.14,.095,.40),accent=(.38,.21,.74)),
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
        p=[(-4.45,-3.35),(4.45,-3.35),(5.5,-2.53),(5.5,2.40),(4.73,2.94),(-4.73,2.94),(-5.5,2.40),(-5.5,-2.53)]
        return [seg_line(p[0],p[1]),seg_quad(p[1],(5.48,-3.35),p[2]),seg_line(p[2],p[3]),seg_quad(p[3],(5.48,2.94),p[4]),seg_quad(p[4],(0,4.26),p[5]),seg_quad(p[5],(-5.48,2.94),p[6]),seg_line(p[6],p[7]),seg_quad(p[7],(-5.48,-3.35),p[0])]
    if shape=='WingedPanorama':
        p=[(-4.36,-3.25),(4.36,-3.25),(5.5,-2.60),(5.5,2.61),(4.35,3.26),(-4.35,3.26),(-5.5,2.61),(-5.5,-2.60)]
        return [seg_quad(p[0],(0,-3.78),p[1]),seg_quad(p[1],(5.46,-3.25),p[2]),seg_line(p[2],p[3]),seg_quad(p[3],(5.45,3.25),p[4]),('FACET',poly([p[4],(2.80,3.60),(-2.80,3.60),p[5]])),seg_quad(p[5],(-5.45,3.25),p[6]),seg_line(p[6],p[7]),seg_quad(p[7],(-5.46,-3.25),p[0])]
    if shape=='OctagonalLagoon':
        p=[(-4.02,-3.50),(4.02,-3.50),(5.5,-2.52),(5.5,2.52),(4.02,3.50),(-4.02,3.50),(-5.5,2.52),(-5.5,-2.52)]
        return [seg_line(a,b)for a,b in zip(p,p[1:]+p[:1])]
    if shape=='AsymmetricLagoon':
        p=[(-4.65,-3.33),(4.10,-3.56),(5.5,-2.60),(5.5,2.68),(4.42,2.98),(-4.60,3.50),(-5.5,2.53),(-5.5,-2.43)]
        return [seg_line(p[0],p[1]),seg_line(p[1],p[2]),seg_line(p[2],p[3]),seg_line(p[3],p[4]),('FACET',poly([p[4],(1.6,3.47),(-2.1,3.60),p[5]])),seg_line(p[5],p[6]),seg_line(p[6],p[7]),seg_line(p[7],p[0])]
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
      'glassCap':mat('InvisibleClosedGlassJointCap',(0.60,.89,.96),.14,.01,0.0),
      'water':mat('ClearBlueWaterVolume',(.025,.27,.57),.18,.01,s['water']),
      'surface':mat('VisibleClearTintedWaterSurface',(.035,.34,.63),.18,.01,.112),
      'sand':mat('HabitatBedMain',(.30,.20,.090)if river else(.33,.22,.14)if salt else(.23,.25,.12)if not deep else(.085,.08,.17),.84),
      'sand2':mat('HabitatBedSecondary',(.19,.16,.056)if river else(.25,.14,.080)if salt else(.13,.18,.08)if not deep else(.058,.07,.15),.86),
      'sand3':mat('HabitatBedWarmPatch',(.43,.32,.115)if river else(.48,.32,.14)if salt else(.33,.31,.11)if not deep else(.18,.10,.29),.87),
      'sand4':mat('HabitatBedSlatePatch',(.15,.16,.085)if river else(.15,.13,.15)if salt else(.078,.13,.07)if not deep else(.040,.045,.11),.88),
      'rock':mat('HabitatSlate',(.11,.15,.12)if not salt and not deep else(.29,.13,.09)if salt else(.045,.073,.19),.82),
      'rock2':mat('WarmRiverStone' if not salt else 'SeaReefStone',(.24,.16,.075)if not salt and not deep else(.38,.21,.11)if salt else(.14,.13,.32),.82),
      'rock3':mat('HabitatMineralRidge',(.29,.27,.12)if not salt and not deep else(.53,.26,.09)if salt else(.19,.25,.48),.81),
      'plant':mat('UnderwaterLivingPlant',(.025,.35,.072)if not salt and not deep else(.67,.078,.14)if salt else(.045,.43,.58),.65,emit=((.045,.43,.58),.28)if deep else None),
      'plant2':mat('DistinctHabitatPlant',(.22,.55,.046)if not salt and not deep else(.86,.26,.035)if salt else(.36,.08,.68),.7,emit=((.36,.08,.68),.31)if deep else None),
      'plant3':mat('HabitatNewGrowthAccent',(.48,.67,.06)if not salt and not deep else(.92,.35,.36)if salt else(.18,.80,.72),.67,emit=((.18,.80,.72),.48)if deep else None),
      'plant4':mat('HabitatRootShadow',(.022,.16,.04)if not salt and not deep else(.34,.048,.11)if salt else(.12,.12,.38),.73),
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
        contours=[shape.full(sh)for z,sh in levels];N=len(contours[0]);v=[(x,y,z(x,y)if callable(z)else z)for (z,sh),pts in zip(levels,contours)for x,y in pts];f=[];mid=[]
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
            # Keep every independently purchased solid panel watertight.
            # Its full-height inner/outer visible faces stay exact .022;
            # seam endcaps and enclosed top/bottom geometrical caps are
            # actual BLEND alpha 0, removing additive vertical seams.
            ids=[v for _ in range(steps) for v in (1,1,0,0)]
            if not closed:ids.extend((1,1))
            assert len(ids)==len(f)
            return mesh(q,v,f,[ma,p['glassCap']],role,ids)
        return mesh(q,v,f,ma,role)
    def box(q,center,dim,ma,role,rot=0,bevel=.045):
        bpy.ops.mesh.primitive_cube_add(size=1,location=center);ob=bpy.context.object;ob.name=basename(q);ob.data.name=basename(q)+'_Mesh';ob.dimensions=dim;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);ob.rotation_euler.z=rot
        if bevel:
            mod=ob.modifiers.new('SeatedCastEdge','BEVEL');mod.width=bevel;mod.segments=1 if lod else 2;bpy.context.view_layer.objects.active=ob;bpy.ops.object.modifier_apply(modifier=mod.name)
        ob.data.materials.append(ma);ob['TT_ConstructionPieceId']=prefix+q;ob['TT_ArtistRole']=role;pieces[q]=(ob,role);return ob
    def profile_ring(q,levels,materials,roles,face_materials):
        N=len(shape.full());v=[]
        for z,sh in levels:
            v.extend((x,y,z(x,y)if callable(z)else z)for x,y in shape.full(sh))
        f=[];mi=[]
        for k in range(len(levels)):
            nk=(k+1)%len(levels)
            for j in range(N):
                j2=(j+1)%N;f.append((k*N+j,k*N+j2,nk*N+j2,nk*N+j));mi.append(face_materials[k])
        return mesh(q,v,f,materials,roles,mi)
    sx,sy=s['half']
    def frontness(x,y):return max(.15,(y/sy+1)*.5)
    def wave(x,y):return math.cos((x/sx)*math.pi*.5)
    # Actual profile-specific sculpted fascia. Level ordering and declared
    # outer footprint remain fixed; cap always covers the pane top.
    btm={
      'TankReefA':lambda x,y:H-.30-.46*wave(x,y)*frontness(x,y),
      'TankReefB':lambda x,y:H-.30-.45*(abs(x)/sx)**1.55,
      'TankBrineA':lambda x,y:H-.66,
      'TankBrineB':lambda x,y:H-.34-.46*((x/sx+1)*.5),
      'TankRiverA':lambda x,y:H-.29-.50*(abs(x)/sx)**1.8,
      'TankDeepA':lambda x,y:H-.73-.14*math.cos(math.atan2(y,x)*6.0),
    }[tank]
    top_step={
      'TankReefA':.12,'TankReefB':.09,'TankBrineA':.16,
      'TankBrineB':.11,'TankRiverA':.12,'TankDeepA':.15
    }[tank]
    # Keep true UV-like smooth shape through the bow and broad current fascia;
    # outer band extends below rim only beyond the exact full swim prism.
    def crown():
        lo=lambda x,y:btm(x,y)+.055
        rib=lambda x,y:btm(x,y)+.12
        # This is a closed single integral crown, with lower sweep and narrow
        # contrasting trim molded into face (not a duplicated free fixture).
        return profile_ring('CrownFrame',[(H-.24,.17),(H-.055,.17),(H,.13),(H,.025),(H-top_step,.018),(rib,.027),(lo,.079),(H-.22,.145)],
             [p['rim'],p['navy'],p['accent'],p['baseShadow']], 'DistinctSculptedGlazingCrown', [1,0,2,0,0,2,1,3])

    # Base one independently purchased manufactured pedestal per exact
    # catalogue. Multi-material surface bands, no unowned accessories.
    # Bottom at actual +.12 tank pivot minus .02 = plot slab y+.10.
    # Distinct sculpted pedestal profiles, coherent material language while
    # each exhibit has its own recognizable plinth massing.
    profiles={
      'TankReefA': [(-.02,.25),(.055,.04),(.18,.012),(.30,.13),(.42,.28),(lambda x,y:.55+.12*wave(x,y)*frontness(x,y),.37),(lambda x,y:.69+.12*wave(x,y)*frontness(x,y),.33),(.95,.23),(1.12,.065),(1.16,.045)],
      'TankReefB': [(-.02,.12),(.06,0),(.19,.025),(.24,.054),(.33,.24),(.45,.30),(.78,.30),(.98,.17),(1.08,.065),(1.16,.065)],
      'TankBrineA': [(-.02,.17),(.055,0),(.19,0),(.22,.02),(.38,.15),(.48,.30),(.87,.30),(.97,.12),(1.11,.045),(1.16,.035)],
      'TankBrineB': [(-.02,.21),(.045,.015),(.16,.015),(.29,.24),(.40,.30),(lambda x,y:.57+.12*x/sx,.35),(lambda x,y:.76+.12*x/sx,.29),(1.02,.15),(1.11,.075),(1.16,.055)],
      'TankRiverA': [(-.02,.25),(.05,0),(.17,0),(.255,.11),(.37,.26),(lambda x,y:.54+.13*(abs(x)/sx),.33),(.84,.23),(.95,.19),(1.10,.075),(1.16,.06)],
      'TankDeepA': [(-.02,.26),(.08,0),(.20,.025),(.28,.055),(.42,.27),(.53,.35),(.88,.35),(.99,.15),(1.10,.055),(1.16,.055)],
    }
    bands={'TankReefA':[1,0,0,2,0,1,3,0,2,2],
           'TankReefB':[0,1,2,0,1,0,3,2,0,0],
           'TankBrineA':[1,0,2,1,0,0,3,2,1,1],
           'TankBrineB':[0,3,1,0,1,3,0,1,2,1],
           'TankRiverA':[1,0,1,3,0,2,0,1,2,0],
           'TankDeepA':[1,0,3,2,1,0,3,2,0,0]}
    full_solid('TankBase',profiles[tank],[p['base'],p['baseShadow'],p['rim'],p['accent']],'DistinctIntegratedAquariumPlinth',bands[tank])
    profile_ring('BaseFrame',[(1.145,.17),(1.437,.17),(1.444,.085),(1.424,.028),(1.26,.027),(1.176,.045)],[p['rim'],p['accent'],p['navy']],'DistinctSeatedLowerGlazingFrame',[0,1,0,0,1,2])
    crown()
    for i in range(len(shape.segs)):
        ring(f'GlassPanel:{i+1:02}',1.396,H-.20,.15,.055,p['glass'],'IndividuallyBoughtClearGlazing',k=i)
    for i in range(len(shape.segs)):
        point,tan,n=shape.seat(i,.095);v=[]
        w={'TankReefA':.105,'TankReefB':.17,'TankBrineA':.205,'TankBrineB':.19,'TankRiverA':.14,'TankDeepA':.235}[tank]
        rad0=.055
        # Thick dark faceted corner mounts or radial ribs. Keep exact box
        # boundaries even at corners and do not project through the glazing.
        def fitwidth(rad,tw):
            lim=tw
            for qx,qy in (point+n*rad,point-n*rad):
                if abs(tan.x)>1e-8:lim=min(lim,max(.022,(sx-abs(qx)-.002)/abs(tan.x)))
                if abs(tan.y)>1e-8:lim=min(lim,max(.022,(sy-abs(qy)-.002)/abs(tan.y)))
            if tank=='TankDeepA':lim=min(lim,.21)
            return lim
        # Same paid Mullion ID now a short perimeter-seated clamp,
        # never an opaque vertical line across the viewing prism. Alternate
        # lower/upper seated pieces to avoid a row of repetitive long ribs.
        levels=([(1.35,.047,w*.76),(1.43,.053,w*.96),(1.53,.050,w*.84),(1.64,.041,w*.61)] if i%2==0 else [(H-.49,.039,w*.61),(H-.38,.048,w*.90),(H-.26,.052,w*.95),(H-.15,.045,w*.74)])
        for z,rad,tw in levels:
            tw=fitwidth(rad,tw)
            for a,b in ((-rad,-tw),(rad,-tw),(rad,tw),(-rad,tw)):
                q=point+n*a+tan*b;v.append((q.x,q.y,z))
        f=[(3,2,1,0)];mi=[0]
        for j in range(len(levels)-1):
            for k in range(4):
                l=(k+1)%4;f.append((j*4+k,j*4+l,(j+1)*4+l,(j+1)*4+k));mi.append(1 if (j==1 and k==1)else 0)
        i0=(len(levels)-1)*4;f.append(tuple(i0+j for j in range(4)));mi.append(0)
        mesh(f'Mullion:{i+1:02}',v,f,[p['navy'],p['accent']],'IndependentPerimeterSeatedGlassClamp',mi)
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
        q=clip_half(shape.full(.24),sign);N=len(q);mid=tuple(sum(v[k]for v in q)/N for k in range(2));rr=random.Random(s['seed']+i*13)
        v=[(x,y,1.14)for x,y in q];f=[tuple(reversed(range(N)))];mi=[0]
        # Broad independent color patches and subtly uneven sand level;
        # all top coordinates below 1.401, preserving the actual swim bottom.
        fractions=(1,.69,.35)if not lod else(1,.51)
        for j,fraction in enumerate(fractions):
            for k,(x,y)in enumerate(q):
                xx=mid[0]+(x-mid[0])*fraction;yy=mid[1]+(y-mid[1])*fraction
                zz=1.396 if j==0 else 1.355+rr.random()*.046
                v.append((xx,yy,zz))
        for j in range(len(fractions)):
            for k in range(N):
                l=(k+1)%N;f.append((j*N+k,j*N+l,(j+1)*N+l,(j+1)*N+k))
                w=.5+.25*math.cos((k/N)*TAU*2+i)+.23*math.sin((k/N)*TAU*3+j*1.4)
                mi.append(0 if j==0 else 2 if w>.71 else 3 if w<.27 else 1 if w<.46 else 0)
        center=len(v);v.append((mid[0],mid[1],1.37))
        a0=len(fractions)*N
        for k in range(N):f.append((a0+k,a0+(k+1)%N,center));mi.append(1 if k%3==0 else 0)
        mesh(f'SubstratePanel:{i:02}',v,f,[p['sand'],p['sand2'],p['sand3'],p['sand4']],'IntegralVariedShallowHabitatBed',mi)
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
    habmax=4.27 if s['env'] in ('fresh','salt') else 5.55 if s['env']=='river' else 6.04
    space=min(-rear_bound(x)-wet_y for x in (-habmax,-habmax*.72,-habmax*.4,0,habmax*.4,habmax*.72,habmax))-.045
    assert space>.28,(tank,space)
    # Curve/hull shape limits much of back edge at far lateral x, so
    # center specimens close to x=0, outside wet half-depth.
    rock_y=-(wet_y+space*.52);plant_y=-(wet_y+space*.53)
    # Narrowest allowable band in medium panes remains .80+ stud.
    radial=min(.78,space*.32);xpos=2.15 if s['env']in ('fresh','salt') else 2.82 if s['env']=='river' else 3.05
    rockHalf=2.04 if s['env']in ('fresh','salt') else 2.62 if s['env']=='river' else 2.83
    def rock(i,x,y,rz,ma):
        # One independently purchased sculpted geological stone ridge. Long
        # natural uneven top and broad attached strata visually fill rear
        # habitat, with a thin actual Y footprint wholly outside the swim box.
        # A continuous closed mesh, not several unowned hidden decor items.
        q=f'HabitatRock:{i:02}';rr=random.Random(s['seed']+i*93)
        L=(4.14 if tank=='TankRiverA' and i==1 else rockHalf*(1 if i==1 else .95));N=10 if lod else 22;v=[];f=[];mi=[]
        height={'fresh':(1.37,1.55),'salt':(1.26,1.54),'river':(1.48,1.95),'deep':(3.0,3.8)}[s['env']][i-1]
        for j in range(N+1):
            t=j/N;arc=max(.18,math.sin(math.pi*t)**.63);w=radial*(.61+.39*arc)*rr.uniform(.84,1.04)
            h=height*(.27+.73*arc)*(.81+.18*math.sin(t*TAU*2.0+i))*rr.uniform(.77,1.22);xx=x+L*(2*t-1);by=y+.028*math.sin(t*TAU)
            # pronounced vertical prism strata, varied erosion and actual
            # natural ridge contour visible in face-on habitat view.
            pts=[(by-w,1.39),(by-w*.82,1.39+h*.43),(by-w*.46,1.39+h),(by+w*.34,1.39+h*rr.uniform(.73,.96)),(by+w*.83,1.39+h*.49),(by+w,1.39)]
            v.extend((7.12+(dy-y),xx-x,z) if tank=='TankRiverA' and i==2 else (xx,dy,z) for dy,z in pts)
        f.append(tuple(reversed(range(6))));mi.append(0)
        for j in range(N):
            for k in range(6):
                l=(k+1)%6;f.append((j*6+k,j*6+l,(j+1)*6+l,(j+1)*6+k));mi.append(2 if k==2 and (j//2+i)%3==0 else 1 if (k in(1,2,3) and (j//3+i)%2)else 0)
        f.append(tuple(N*6+i for i in range(6)));mi.append(0)
        mesh(q,v,f,[ma,p['rock2']if i==1 else p['rock'],p['rock3']], 'IndividualLongSculptedHabitatRockTerrace',mi)
    rock(1,0 if tank=='TankRiverA' else -xpos,rock_y,.38,p['rock'])
    rock(2,xpos,rock_y,.32,p['rock2'])
    def leaf(v,f,base,az,L,spread,w,N):
        B=Vector(base);axis=Vector((math.cos(az),math.sin(az),0));tangent=Vector((-math.sin(az),math.cos(az),0));off=len(v)
        for j in range(N+1):
            t=j/N;C=B+axis*(spread*t*t)+Vector((0,0,L*t-.11*L*t*t));W=max(.012,w*(.2+.8*math.sin(math.pi*t))*(1-.6*t));th=.018*(1-.5*t)
            for a,b in ((-W,-th),(W,-th),(W,th),(-W,th)):v.append(tuple(C+tangent*a+axis*b))
        for j in range(N):
            for i in range(4):k=(i+1)%4;f.append((off+j*4+i,off+j*4+k,off+(j+1)*4+k,off+(j+1)*4+i))
        f.extend([tuple(off+i for i in (3,2,1,0)),tuple(off+N*4+i for i in range(4))])
    def plant(i,x,y,ma):
        q=f'HabitatPlant:{i:02}';rng=random.Random(s['seed']+i);v=[];f=[];mi=[];N=3 if lod else 6
        def color_since(n,idx):mi.extend([idx]*(len(f)-n))
        def L(base,az,ht,spread,width,idx):
            n=len(f);leaf(v,f,base,az,ht,spread,width,N);color_since(n,idx)
        def branch(a,b,w0,w1,idx=0,sides=6):
            A=Vector(a);B=Vector(b);d=B-A
            if d.length<1e-4:return
            z=d.normalized();axis=z.cross(Vector((0,1,0)))
            if axis.length<1e-4:axis=z.cross(Vector((1,0,0)))
            axis.normalize();other=z.cross(axis);off=len(v)
            for C,r in ((A,w0),(B,w1)):
                for j in range(sides):
                    th=TAU*j/sides;u=C+r*(axis*math.cos(th)+other*math.sin(th));v.append(tuple(u))
            n=len(f)
            for j in range(sides):
                h=(j+1)%sides;f.append((off+j,off+h,off+sides+h,off+sides+j))
            f.extend([tuple(off+j for j in reversed(range(sides))),tuple(off+sides+j for j in range(sides))]);color_since(n,idx)
        span=rockHalf*(.89 if i==1 else .87)
        width=min(.23,.37*space)
        rr=min(.052,space*.11)
        roots=13 if lod else 24
        def rootx(k,n):return x+span*(2*k/max(1,n-1)-1)+rng.uniform(-.036,.036)
        # Adjacent color variants are integrated within each real bought
        # habitat cluster, no extra objects or invisible purchase bypass.
        if tank=='TankBrineA':
            # Dense varied sea-fan coral forest: 6 rooted main branches per
            # half, forked from actual rocky terraces; taper and growth tips.
            count=5 if lod else 8
            for k in range(count):
                tx=rootx(k,count);height=rng.uniform(1.55,2.76);root=(tx,y,1.39)
                mid=(tx+rng.uniform(-.13,.13),y,1.39+height*.48)
                tip=(tx+rng.uniform(-.16,.16),y,1.39+height)
                branch(root,mid,rr,.040,3);branch(mid,tip,.040,.020,0)
                for h in range(2 if lod else 4):
                    frac=.27+.16*h
                    origin=tuple((1-frac)*root[c]+frac*tip[c]for c in range(3))
                    sg=-1 if h%2 else 1
                    shoulder=(origin[0]+sg*rng.uniform(.13,.23),y,origin[2]+height*.20)
                    end=(shoulder[0]+sg*rng.uniform(.08,.22),y,shoulder[2]+height*.19)
                    branch(origin,shoulder,.026,.021,0);branch(shoulder,end,.021,.011,2)
                    branch(shoulder,(shoulder[0]-sg*.12,y,shoulder[2]+height*.25),.017,.009,1)
        elif tank=='TankBrineB':
            # Thick wavy soft-coral plumes and broad translucent-looking
            # blades rooted along the lagoon arch. Warm rose/gold tones.
            for k in range(roots):
                tx=rootx(k,roots);height=rng.uniform(.84,2.76)*(.76+.24*math.sin(k*.72)**2)
                for j in range(2 if lod else 3):
                    angle=(-math.pi*.5 if j%2 else math.pi*.5)+rng.uniform(-.12,.12)
                    L((tx+(j-1)*.05,y,1.39),angle,height*rng.uniform(.68,1.05),space*.1,width*rng.uniform(.67,1.14),(k+j)%3)
        elif tank=='TankReefA':
            # Broad rooted eelgrass and fern group terraces, alternating
            # unequal leaves, lively bright tips and smaller lower shoots.
            for k in range(roots):
                tx=rootx(k,roots);ht=rng.uniform(1.35,3.02)*(.72+.28*math.sin(k*.53)**2)
                for j in range(2 if lod else 3):
                    az=(math.pi*.5 if j%2 else -math.pi*.5)+rng.uniform(-.10,.10)
                    L((tx+(j-1)*.055,y,1.39),az,ht*rng.uniform(.6,1.0),space*.11,width*rng.uniform(.73,1.16),(k+j)%3)
                if k%3==0:L((tx,y,1.40),math.pi*.5,.77,space*.10,width,2)
        elif tank=='TankReefB':
            # Long whorled stems with paired broad leaf whorls and varied
            # height. Branches rooted separately, visibly unlike ribbon fans.
            count=10 if lod else 17
            for k in range(count):
                tx=rootx(k,count);ht=rng.uniform(1.65,3.0);branch((tx,y,1.39),(tx,y,1.39+ht),rr*.66,.017,3)
                for j in range(4 if lod else 6):
                    z=1.51+ht*(j+1)/(8 if not lod else 6)
                    for sg in (-1,1):
                        L((tx+sg*.035,y,z),sg*math.pi*.5,.37+rng.uniform(.01,.24),space*.072,width*.85,(k+j)%3)
        elif tank=='TankRiverA':
            # More vivid wide actual freshwater reed/ribbon foliage.
            # Physical broad leaves unfold parallel to the real curved
            # rear or end bank, preserving exact full center swim prism.
            # Long rear rock and plant ID spans the actual straight
            # capsule back; separate end bank ID retains its own scope.
            side=i==2;count=11 if lod else 20
            for k in range(count):
                tx=7.12 if side else (-3.95+7.90*k/(count-1)+rng.uniform(-.035,.035))
                yy=(-2.04+4.08*k/(count-1))if side else y
                ht=rng.uniform(1.45,3.90)*(.82+.18*math.sin(k*.57)**2)
                az=(0 if k%2 else math.pi)if side else (math.pi*.5 if k%2 else -math.pi*.5)
                # Blade spread only perpendicular to the bank by a very
                # small safe amount. Wide silhouette lies ALONG bank.
                L((tx,yy,1.39),az,ht*.95,space*.055,rng.uniform(.19,.27),k%2)
                L((tx+.02,yy,1.39),az+math.pi,ht*.74,space*.046,rng.uniform(.22,.32),1 if k%3 else 2)
                if not lod or k%3==0:
                    L((tx-.025,yy,1.397),az,ht*.46,space*.028,rng.uniform(.23,.34),2 if k%4==0 else 0)
                # Intermittent darker woody branching, visible between
                # rooted leaf clusters, not many skinny upright rods.
                if k%4==0:
                    if side:
                        h=(tx+.05,yy+.24,2.44);tip=(h[0]+.035,h[1]+.31,2.80)
                    else:
                        h=(tx+.29,yy,2.49);tip=(h[0]+.38,h[1],2.83)
                    branch((tx,yy,1.39),h,rr*.95,.031,3);branch(h,tip,.031,.014,3)
                    L(h,az+math.pi,.76,space*.04,.19,1)
        elif tank=='TankDeepA':
            # Distinct high bioluminescent side-crescent gardens: grouped
            # full-bodied curved ribbon foliage, bright teal/mint and
            # violet accents, not uniform upright thin glowing picks.
            # Two actual purchased plant IDs, exact water/central clearance.
            sg=-1 if i==1 else 1;count=11 if lod else 18
            for k in range(count):
                tx=sg*(7.13+.065*math.sin(k*.94));yy=-2.18+4.36*k/(count-1)
                ht=rng.uniform(2.1,5.15)*(.69+.31*math.sin((k+2)*.63)**2)
                az=0 if k%2 else math.pi
                L((tx,yy,1.39),az,ht*.98,.075,rng.uniform(.235,.36),k%3)
                L((tx+sg*.025,yy,1.39),az+math.pi,ht*.68,.06,rng.uniform(.26,.38),(k+1)%3)
                if not lod or k%3==0:
                    L((tx-sg*.018,yy,1.395),az,ht*.40,.04,rng.uniform(.285,.40),2 if k%3==0 else 1)
                if k%4==0:
                    h=(tx+sg*.025,yy+.17,1.39+ht*.50);tip=(h[0],h[1]+.16,1.39+ht*.68)
                    branch((tx,yy,1.39),h,rr*.86,.026,3);branch(h,tip,.026,.013,2);L(h,az,.78,.045,.23,2)
        else:raise ValueError(tank)
        assert len(mi)==len(f)
        mesh(q,v,f,[ma,p['plant2']if i==1 else p['plant'],p['plant3'],p['rock2']if tank=='TankRiverA' else p['plant4']],'IndividualDenseRootedHabitatColony',mi)
    plant(1,0 if tank=='TankRiverA' else -xpos*.97,plant_y,p['plant']);plant(2,xpos*.97,plant_y,p['plant2'])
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
    data={'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'NoLiveActivation':True,'NativeAssetIds':None,'GeneratorSHA256':sha(Path(__file__)),'ExactPlanSHA256':sha(PLAN),'ExactGranularKitSHA256':sha(KIT),'TankId':tank,'Shape':s['shape'],'DesignLabel':s['label'],'TankOriginPlotXYZ':[pl['Center'][0],.12,pl['Center'][1]],'TankYaw':pl['Yaw'],'OuterHalfBlenderXY':s['half'],'Height':s['height'],'WetBoundsBlenderLo':[-s['wet'][0]/2,-s['wet'][1]/2,1.45],'WetBoundsBlenderHi':[s['wet'][0]/2,s['wet'][1]/2,s['height']-.25],'IndependentPieceIds':CAT['TankAllPlannedPieceIds'][tank],'PrivateFunctionalWetRequiredPieceIds':CAT['TankCommissionRequiredPieceIds'][tank],'ClearGlassAlpha':s['glass'],'ClosedInvisibleSeamCapAlpha':0,'NoOpaqueFullHeightMullions':True,'ClearWaterVolumeAlpha':s['water'],'WaterSurfaceAlpha':.112,'Near':a,'LOD1':b,'NoBakedSpecimensOrPrices':True,'SeparateAssembledProofNotPurchaseAsset':True}
    path=ROOT/'models'/tank/(tank+'_ARTIST_MANIFEST.json');path.write_text(json.dumps(data,indent=2)+'\n');print('TANK ARTIST MANIFEST',tank,sha(path),flush=True)
if __name__=='__main__':
    for key in sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else ['TankRiverA','TankDeepA']:
        assert key in ('TankRiverA','TankDeepA'),key
        run(key)
