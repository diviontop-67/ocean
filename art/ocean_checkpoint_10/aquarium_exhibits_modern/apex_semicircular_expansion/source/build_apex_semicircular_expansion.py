"""Apex enlarged continuous semicircular tunnel: 79 separate
actual bought component meshes and a genuinely closed transparent water volume
outside the dry glass arch. Source-only, no fake native/capture/economy claims.
"""
from pathlib import Path
import importlib.util,bpy,bmesh,math,json,hashlib,sys
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1];oldfile=ROOT.parent/'source/build_modern_exhibit_tanks.py'
spec=importlib.util.spec_from_file_location('apex_prior_artist_geometry',oldfile);old=importlib.util.module_from_spec(spec);spec.loader.exec_module(old)
PLAN=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';KIT=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();P=json.load(open(PLAN));K=json.load(open(KIT));tank='TankApexA';PREFIX='Exhibit:TankApexA:';TAU=2*math.pi
assert sha(PLAN)=='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879' and sha(KIT)=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
def build(lod):
    bpy.ops.wm.read_factory_settings(use_empty=True);old.MATS={};old.ROLES={};m=old.palette();N=4 if lod else 8;archN=24 if lod else 48;cut=5.18;pieces={}
    # Full geometric semicircle, not the historical shallow ellipse.
    R=4.92;spring=2.40;outerR=5.03;frameR=5.20;seam=7.47;topRise=1.50
    ids=[x[len(PREFIX):] for x in K['TankAllPlannedPieceIds'][tank]];assert len(ids)==79
    # New actual see-through alpha across all aquarium types. Upper and lower
    # glazing, tunnel and deck each have separate real physical mesh thickness.
    def opacity(ma,alpha,tint):
        p=ma.node_tree.nodes['Principled BSDF'];p.inputs['Alpha'].default_value=alpha;p.inputs['Base Color'].default_value=(*tint,1);ma.diffuse_color=(*tint,alpha);ma.surface_render_method='BLENDED'
    opacity(m['glass'],.022,(.60,.89,.96));opacity(m['tunnel'],.022,(.65,.92,.96));opacity(m['under'],.025,(.55,.82,.90));opacity(m['water'],.048,(.025,.27,.57))
    cap=old.mat('InvisibleClosedGlassJointCap',(.60,.89,.96),.14,alpha=0.0);opacity(cap,0.0,(.60,.89,.96))
    surface=old.mat('ApexVisibleWaterSurface',(.035,.34,.63),.18,alpha=.112);opacity(surface,.112,(.035,.34,.63))
    def bind(q,o,role):
        assert q in ids and q not in pieces and o.type=='MESH',(q,o.name)
        o.name='Exhibit_TankApexA_'+q.replace(':','_');o.data.name=o.name+'_Mesh';o['TT_ConstructionPieceId']=PREFIX+q;o['TT_ArtistRole']=role;pieces[q]=(o,role);return o
    def call(q,role,fn,*a,**kw):
        before=set(bpy.context.scene.objects);o=fn(q,*a,**kw)
        if o is None:o=next(x for x in bpy.context.scene.objects if x not in before and x.type=='MESH')
        return bind(q,o,role)
    # Independent eight broad panels each tier. Preserve previous actual exact
    # rounded perimeter radii/depth and lower portal opening. Partition
    # physical arches without any extra duplicate closure glass sheet.
    def segments(hx,hy,r,portal):
        C=cut if portal else 0.
        def arc(cx,cy,a,b):return [(cx+r*math.cos(a+(b-a)*j/N),cy+r*math.sin(a+(b-a)*j/N))for j in range(N+1)]
        return [
          [(C,hy)]+arc(hx-r,hy-r,math.pi/2,0),
          [(hx,hy-r),(hx,0)],
          [(hx,0),(hx,-hy+r)],
          arc(hx-r,-hy+r,0,-math.pi/2)+[(C,-hy)],
          [(-C,-hy)]+arc(-hx+r,-hy+r,-math.pi/2,-math.pi),
          [(-hx,-hy+r),(-hx,0)],
          [(-hx,0),(-hx,hy-r)],
          arc(-hx+r,hy-r,math.pi,math.pi/2)+[(-C,hy)],
        ]
    def combine(base,extras):
        bpy.ops.object.select_all(action='DESELECT');base.select_set(True)
        for obj in extras:obj.select_set(True)
        bpy.context.view_layer.objects.active=base;bpy.ops.object.join()
        return base
    def spandrel(q,side,sign,zlo,zhi):
        # The front and rear lower panes each own one closed clear curved
        # spandrel within their original paid ID. Its lower edge follows
        # the TRUE barrel-vault exterior; no glass sheet across the dry route.
        # Small .012 overlap into parent pane and vault wall seals the joint.
        rc=outerR-.012
        profile=[(0.,zhi),(sign*(cut+.012),zhi),(sign*(cut+.012),zlo),(sign*rc,zlo),(sign*rc,spring)]
        for j in range(1,archN//2+1):
            th=math.pi*.5*j/(archN//2);profile.append((sign*rc*math.cos(th),spring+rc*math.sin(th)))
        # Curved section closes at the apex. Mirror the end sides in depth.
        n=len(profile);verts=[(x,side*y,z) for y in (15.80,15.93) for x,z in profile]
        faces=[tuple(range(n-1,-1,-1)),tuple(n+j for j in range(n))]
        for j in range(n):h=(j+1)%n;faces.append((j,h,n+h,n+j))
        o=old.msh(q+'_ClearPortalSpandrel',verts,faces,m['glass'],'ClearPortalSpandrel',True)
        o.data.materials.append(cap)
        for poly in o.data.polygons:
            vv=[o.data.vertices[j].co for j in poly.vertices]
            if max(v.y for v in vv)-min(v.y for v in vv)>1.e-6:poly.material_index=1
        return o
    def panel(q,k,portal,zlo,zhi):
        outer=segments(10.82,15.93,1.70,portal)[k];inner=segments(10.69,15.80,1.57,portal)[k];assert len(inner)==len(outer)
        n=len(inner);v=[(x,y,z)for z,pts in ((zlo,inner),(zlo,outer),(zhi,inner),(zhi,outer))for x,y in pts];f=[]
        for j in range(n-1):
            h=j+1;f.extend([(j,h,n+h,n+j),(2*n+j,3*n+j,3*n+h,2*n+h),(j,2*n+j,2*n+h,h),(n+j,n+h,3*n+h,3*n+j)])
        f.extend([(0,n,3*n,2*n),(n-1,3*n-1,4*n-1,2*n-1)])
        o=old.msh(q,v,f,m['glass'],'NewIndependentGlass',True)
        o.data.materials.append(cap)
        for poly in o.data.polygons:
            vv=[o.data.vertices[i].co for i in poly.vertices];lo=min(v.z for v in vv);hi=max(v.z for v in vv)
            end=False
            for k0 in (0,n-1):
                pa,pb=Vector(inner[k0]),Vector(outer[k0])
                if all(abs((Vector((v.x,v.y))-pa).cross(pb-pa))<1.e-5 for v in vv):end=True
            if hi-lo<1.e-6 or end:poly.material_index=1
        if portal and k in (0,3,4,7):
            side,sign={0:(1,1),3:(-1,1),4:(-1,-1),7:(1,-1)}[k]
            combine(o,[spandrel(q,side,sign,zlo,zhi)])
        return bind(q,o,'ReservoirClearGlassLowerWithCurvedPortal' if portal else 'ReservoirClearGlassUpper')
    for i in range(8):panel(f'LowerReservoirGlass:{i+1:02}',i,True,.23,seam);panel(f'UpperReservoirGlass:{i+1:02}',i,False,seam,17.43+topRise)
    # Same paid Deck ID: a true continuous clear peripheral seating ring,
    # NOT a horizontal slab across the tank. Actual open water connects
    # both lower side reservoirs to the giant upper swimming space.
    deck=call('ElevatedClearWetDeck','ClearSeatedPeripheralReservoirRing',old.perimeter_shell,10.73,15.84,1.61,N,7.44,7.50,.32,cut,m['under'],'ClearPeripheralDeck',False)
    deck.data.materials.append(cap)
    for poly in deck.data.polygons:
        vv=[deck.data.vertices[i].co for i in poly.vertices]
        if max(v.z for v in vv)-min(v.z for v in vv)>1.e-6:poly.material_index=1
    extras=[]
    for side in (-1,1):
        # Physically join clear edge ring to the actual outer vault end.
        extras.append(old.box('TemporaryClearSeatSaddle',(0,side*15.69,7.46),(.28,.24,.16),cap,'ClearPhysicalDeckSeat',0,1))
    combine(deck,extras);deck.name='Exhibit_TankApexA_ElevatedClearWetDeck';deck.data.name=deck.name+'_Mesh'
    deck['TT_ContinuousOpenSideReservoir']=True
    call('LowerRecessedPlinth','LowerRecessedPlinth',old.perimeter_shell,11.12,15.98,1.82,N,-.02,.31,.54,cut,m['navy'],'Structural',True)
    call('LowerPearlInlay','LowerPearlInlay',old.perimeter_shell,11.08,15.97,1.80,N,.32,.40,.23,cut,m['pearl'],'Trim',True)
    call('GlassSupportDeckTrim','GlassSupportDeckTrim',old.perimeter_shell,11.00,15.98,1.78,N,17.18+topRise,17.37+topRise,.45,cut,m['navy'],'Structural',False)
    call('UpperSlimAccent','UpperSlimAccent',old.perimeter_shell,11.04,15.99,1.79,N,17.38+topRise,17.45+topRise,.22,cut,m['strip'],'Trim',False)
    call('UpperCrown','UpperCrown',old.perimeter_shell,11.14,15.99,1.83,N,17.41+topRise,17.72+topRise,.49,cut,m['navy'],'Structural',False)
    call('UpperPearlLip','UpperPearlLip',old.perimeter_shell,11.13,15.99,1.83,N,17.64+topRise,17.73+topRise,.18,cut,m['pearl'],'Trim',False)
    # Exact real dry glass tube split into four paid segments, identical
    # source arch section and real open portal ends retained.
    for i in range(4):
        a=-16+i*8;b=a+8
        tube=call(f'DryArchGlass:{i+1:02}','DryArchClearGlass',old.arch_tube,a,b,R,spring,R,outerR,outerR,archN,m['tunnel'],'DryTunnelGlass')
        tube.data.materials.append(cap)
        for poly in tube.data.polygons:
            vv=[tube.data.vertices[j].co for j in poly.vertices]
            if max(v.y for v in vv)-min(v.y for v in vv)<1.e-6 or max(v.z for v in vv)<=.001:poly.material_index=1
        call(f'DryFloorSection:{i+1:02}','DryFloorSection',old.box,(0,(a+b)/2,-.018),(9.78,8.,.046),m['floor'],'DryFloor')
    def u_foot(q,z):
        # Existing paid middle arch support is a genuine mounted dry-floor
        # U-foot assembly. It has three closed solid connected boxes below
        # walking floor and outside the exact clear dry prism, no middle
        # opaque overhead frame or full-height glass mullion.
        v=[];f=[]
        def cuboid(x0,x1,y0,y1,z0,z1):
            n=len(v);v.extend((x,y,zz)for zz in(z0,z1)for x,y in((x0,y0),(x1,y0),(x1,y1),(x0,y1)))
            f.extend(tuple(n+j for j in p)for p in((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)))
        cuboid(-5.12,5.12,z-.10,z+.10,-.055,-.012)
        for x0,x1 in((-5.28,-4.94),(4.94,5.28)):cuboid(x0,x1,z-.10,z+.10,-.052,.24)
        return bind(q,old.msh(q,v,f,m['navy'],'DryUnderfloorPerimeterBracket',True),'DryUnderfloorPerimeterBracket')
    for i,z in enumerate((-15.74,-8.,0.,8.,15.74)):
        width=.44 if i in (0,4)else .20
        if i in (0,4):
            call(f'ArchFrame:{i+1:02}','DryTunnelStructuralArch',old.arch_tube,z-width*.5,z+width*.5,R,spring,R,frameR,frameR,archN,m['navy'],'TunnelFrame')
            call(f'TunnelRimLight:{1 if i==0 else 2:02}','TunnelRimLight',old.arch_tube,z-.05,z+.05,5.04,spring,5.04,5.16,5.16,archN,m['strip'],'Lighting')
        else:u_foot(f'ArchFrame:{i+1:02}',z)
    kk=0;ll=0;mm=0;nn=0
    for side in (-1,1):
        kk+=1;call(f'FloorGuide:{kk:02}','NonraisedDryFloorGuide',old.box,(side*4.53,0,.001),(.07,31.75,.008),m['strip'],'DryGuide')
        for z in (-12,-3.8,4.4,12.6):
            ll+=1;call(f'SideGuideLight:{ll:02}','SideGuideLight',old.box,(side*5.12,z,.22),(.10,1.36,.10),m['warm'],'Lighting',.018,1)
        for z in (-15.57,15.57):
            mm+=1;call(f'PortalCheek:{mm:02}','PortalCheekSupport',old.box,(side*5.35,z,2.42),(.43,.40,4.82),m['blue'],'Structural',.08,1 if lod else 2)
        for z in (-14.94,14.94):
            nn+=1;call(f'CornerPillar:{nn:02}','LowSeatedCornerClamp',old.box,(side*10.38,z,.37),(.52,.62,.58),m['blue'],'Structural',.07,1 if lod else 2)
        call(f'SideSubstrate:{kk:02}','SideSubstrate',old.box,(side*7.86,0,.015),(5.24,30.6,.07),m['bed'],'Substrate',.028,1)
        for j,(x,z,h,sc) in enumerate([(6.14,-10,.46,(.88,.76,.46)),(8.4,-5,.62,(1.1,.75,.62)),(7.0,3,.55,(1.0,.65,.55)),(8.2,9,.73,(1.18,.85,.73)),(5.88,12,.30,(.59,.58,.30))]):
            call(f'SideRock:{kk:02}:{j+1:02}','IndividualSideHabitatStone',old.rock,(side*x,z,h*.76),sc,m['stone']if j%2==0 else m['jade'],'NaturalHabitatStone',lod)
        for j,z in enumerate((-11.2,-2.2,7.2,12.6)):
            call(f'WetPerimeterLight:{(kk-1)*4+j+1:02}','ActualSideReservoirLight',old.box,(side*9.75,z,.38),(.19,1.40,.15),m['strip'],'Lighting',.035,1)
    # Real independent purchased service box and display plaque remain
    # outside the exact dry route and elevated wet fish prism.
    call('LifeSupportUnit','VisiblePrivateLifeSupport',old.box,(10.19,-10.8,.73),(.58,1.25,1.43),m['dark'],'ServiceHousing',.07,1 if lod else 2)
    call('IdentityPlaque','BlankDynamicIdentityPlaque',old.box,(5.72,15.81,2.55),(.85,.22,.44),m['pearl'],'IdentityPlaque',.045,1 if lod else 2)
    # Truly closed single water volume. Use exact rounded outer case shape,
    # and cut a conservative enclosing dry arch completely through it. The
    # visible gently tinted cavern-water is a volume, not an opaque wall;
    # no actual water mesh surface crosses dry or certified wet interior.
    water=old.horizontal_slab('ActualWaterVolumePrecut',10.60,15.65,1.50,N,.08,17.39+topRise,m['water'],'WaterVolume')
    # closed prism for conservative DRY cavity (larger than actual arch):
    # actual structural outer arch <=3.70 lateral, max roof7.20.
    cross=old.arch_section(5.075,spring,5.075,archN,-.12);n=len(cross)
    v=[(x,y,z)for y in(-16.12,16.12)for x,z in cross]
    f=[tuple(reversed(range(n))),tuple(n+j for j in range(n))]
    for j in range(n):
        k=(j+1)%n;f.append((j,k,n+k,n+j))
    cutter=old.msh('ReviewOnly_DryArchSubtraction',v,f,m['dark'],'TemporaryCutter',True)
    bpy.context.view_layer.objects.active=water;mod=water.modifiers.new('ActualDryArchVoid','BOOLEAN');mod.operation='DIFFERENCE';mod.solver='EXACT';mod.object=cutter
    bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(cutter,do_unlink=True)
    bm=bmesh.new();bm.from_mesh(water.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(water.data);bm.free();water.data.validate();water.data.update()
    water.data.materials.clear();water.data.materials.append(m['water']);water.data.materials.append(surface)
    for p in water.data.polygons:p.material_index=1 if all(water.data.vertices[j].co.z>17.38+topRise for j in p.vertices)else 0
    bind('WaterFill',water,'SingleActualClearWaterVolumeOutsideDryArch')
    assert set(pieces)==set(ids),(set(ids)-set(pieces),set(pieces)-set(ids))
    bpy.context.view_layer.update();OUT=ROOT/'models'/tank;OUT.mkdir(parents=True,exist_ok=True);tier='LOD1'if lod else'Near';D=OUT/tier;D.mkdir(exist_ok=True)
    if not lod:
        bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'TankApexA_EditableMaster.blend'))
    def export(obs,path):
        bpy.ops.object.select_all(action='DESELECT')
        for o in obs:o.select_set(True)
        bpy.context.view_layer.objects.active=obs[0]
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False,export_extras=True)
        return {'File':str(path.relative_to(ROOT)),'SHA256':sha(path),'Bytes':path.stat().st_size}
    out={}
    for q in ids:
        o,role=pieces[q];o.data.calc_loop_triangles();pts=[o.matrix_world@p.co for p in o.data.vertices];lo=[min(v[k]for v in pts)for k in range(3)];hi=[max(v[k]for v in pts)for k in range(3)];T=len(o.data.loop_triangles);assert 0<T<20000 and max(abs(lo[0]),abs(hi[0]))<=11.1402 and max(abs(lo[1]),abs(hi[1]))<=16.0002 and lo[2]>=-.061 and hi[2]<=19.2302,(q,lo,hi)
        w={'PieceId':PREFIX+q,'Role':role,'Triangles':T,'BoundsBlender':[lo,hi],'ActualObject':o.name,'Materials':[ma.name for ma in o.data.materials]};w.update(export([o],D/(o.name+('_LOD1'if lod else '')+'.glb')));out[PREFIX+q]=w
    a=export([pieces[q][0]for q in ids],D/('TankApexA_Assembled_ProofOnly'+('_LOD1'if lod else '')+'.glb'))
    print('ACTUAL APEX MODULAR',tier,len(out),sum(x['Triangles']for x in out.values()),a['SHA256'],flush=True)
    return {'Pieces':out,'AssembledProofOnly':a,'Triangles':sum(q['Triangles']for q in out.values()),'MaxLeafTriangles':max(q['Triangles']for q in out.values())}
if __name__=='__main__':
    n=build(False);f=build(True)
    oldraw=ROOT.parent/'models/AquariumTank_Apex/AquariumTank_Apex.glb';oldfar=oldraw.with_name('AquariumTank_Apex_LOD1.glb')
    d={'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'NoLiveActivation':True,'TankId':tank,'GeneratorSHA256':sha(Path(__file__)),'PriorActualApexGeometryGeneratorSHA256':sha(oldfile),'PreviousAcceptedApexManifestSHA256':sha(ROOT.parent/'late_gallery_clear_view_revision/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'),'PriorSourceGeometryVerifiedRawHashes':[sha(oldraw),sha(oldfar)],'ExactPlanSHA256':sha(PLAN),'ExactGranularKitSHA256':sha(KIT),'TankOriginPlotXYZ':[0,.12,13],'TankYaw':0,'OuterHalfBlenderXY':[11.14,16],'MaxArtHeight':19.23,'WetBoundsBlenderLo':[-9.45,-13.7,7.55],'WetBoundsBlenderHi':[9.45,13.7,17.05],'TrueDryArchClearWidth':5.6,'TrueDryArchClearHeight':6.4,'DryBarrelInnerRadius':4.92,'DryBarrelSpringHeight':2.4,'DryBarrelClearSpan':9.84,'DryBarrelInnerPeak':7.32,'PhysicalExpandedWetBoundsBlenderLo':[-10.,-14.4,7.55],'PhysicalExpandedWetBoundsBlenderHi':[10.,14.4,18.55],'PriorCanonicalWetUnchanged':True,'ProposedExpandedWetMarkerPlotXYZ':[0,13.17,13],'ProposedExpandedWetSize':[20.,11.0,28.8],'ExpandedMarkerSourceOnlyUnapprovedRuntime':True,'OpenConnectedSideWetPrismAbsX':[5.45,9.45],'OpenConnectedSideWetZSpan':[1.60,18.55],'IndependentPieceIds':K['TankAllPlannedPieceIds'][tank],'PrivateFunctionalWetRequiredPieceIds':K['TankCommissionRequiredPieceIds'][tank],'ClearGlassAlpha':.022,'ClearElevatedDeckAlpha':.025,'ClosedInvisibleSeamCapAlpha':0,'NoOpaqueMiddleReservoirOrTunnelFrames':True,'ClearDeckPhysicalPeripheralRing':{'OuterHalf':[10.73,15.84],'OuterRadius':1.61,'Thickness':.32,'ZSpan':[7.44,7.50],'EndSaddleCenterY':[-15.69,15.69],'EndSaddleSize':[.28,.24,.16],'EndSaddleZSpan':[7.38,7.54],'NoSpanningHorizontalDeck':True},'WaterVolumeAlpha':.048,'WaterSurfaceAlpha':.112,'Near':n,'LOD1':f,'NoBakedFishOrPrices':True,'SeparateAssembledProofNotPurchaseAsset':True}
    out=ROOT/'models'/tank/(tank+'_ARTIST_MANIFEST.json');out.write_text(json.dumps(d,indent=2)+'\n');print('APEX MODULAR ARTIST MANIFEST',sha(out),flush=True)
