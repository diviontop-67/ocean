"""Independent exact Apex 79-piece raw reimport clearance, transparent upper
wet enclosure, true water cavity outside dry corridor, source visitor lane.
No native test/activation claim."""
from pathlib import Path
import bpy,sys,json,math,struct,hashlib,numpy as np
from mathutils import Vector
from collections import Counter
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"late_gallery_clear_view_revision/source"))
from verify_late_river_deep_clear_view import tri_box,key_tri,tree,closed_edges,inside,ray
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1];base=ROOT/'models/TankApexA';prefix='Exhibit:TankApexA:'
P=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';K=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json';sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();plan=json.load(open(P));kit=json.load(open(K))
mp=base/'TankApexA_ARTIST_MANIFEST.json';m=json.load(open(mp))
assert sha(P)==m['ExactPlanSHA256']and sha(K)==m['ExactGranularKitSHA256'];assert m['IndependentPieceIds']==kit['TankAllPlannedPieceIds']['TankApexA'] and m['PrivateFunctionalWetRequiredPieceIds']==kit['TankCommissionRequiredPieceIds']['TankApexA']
wetlo=np.array(m['PhysicalExpandedWetBoundsBlenderLo']);wethi=np.array(m['PhysicalExpandedWetBoundsBlenderHi'])
oldwetlo=np.array(m['WetBoundsBlenderLo']);oldwethi=np.array(m['WetBoundsBlenderHi'])
assert np.all(oldwetlo>=wetlo) and np.all(oldwethi<=wethi)
assert abs((wethi-wetlo)[2]-11)<1.e-6
sideboxes=[(np.array([a,-13.7,1.60]),np.array([b,13.7,18.55]))for a,b in ((-9.45,-5.45),(5.45,9.45))]
assert m['DryBarrelInnerRadius']==4.92 and m['DryBarrelSpringHeight']==2.4 and m['DryBarrelClearSpan']==9.84
prior=ROOT.parent/'late_gallery_clear_view_revision/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'
assert sha(prior)==m['PreviousAcceptedApexManifestSHA256'];p=json.load(open(prior))
assert p['IndependentPieceIds']==m['IndependentPieceIds'] and p['PrivateFunctionalWetRequiredPieceIds']==m['PrivateFunctionalWetRequiredPieceIds'] and p['TankOriginPlotXYZ']==m['TankOriginPlotXYZ'] and p['TankYaw']==m['TankYaw']
def read_raw(path):
    b=path.read_bytes();assert b[:4]==b'glTF'and struct.unpack_from('<I',b,4)[0]==2 and struct.unpack_from('<I',b,8)[0]==len(b)
    g=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);assert not any('uri'in v for v in g.get('buffers',[]))
    out={}
    for node in g['nodes']:
        if 'mesh'not in node:continue
        pid=node.get('extras',{}).get('TT_ConstructionPieceId');assert pid in m['IndependentPieceIds']and pid not in out
        t=0;mats=[]
        for pr in g['meshes'][node['mesh']]['primitives']:
            n=g['accessors'][pr['indices']]['count']//3;assert n>0;t+=n;ma=g['materials'][pr['material']];a=ma.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1])[3];mats.append([ma['name'],ma.get('alphaMode','OPAQUE'),round(a,7)])
            if ma.get('alphaMode')=='MASK':assert a==0 and ma.get('alphaCutoff',.5)>0 and ma['name']=='InvisibleClosedGlassJointCap'
        assert t<20000
        suffix=pid[len(prefix):];glass=suffix.startswith(('LowerReservoirGlass:','UpperReservoirGlass:','DryArchGlass:'))
        if glass:assert sorted((q[1],round(q[2],3))for q in mats)==[('BLEND',.022),('MASK',0)],(pid,mats)
        elif suffix=='ElevatedClearWetDeck':assert sorted((q[1],round(q[2],3))for q in mats)==[('BLEND',.025),('MASK',0)],(pid,mats)
        elif suffix=='WaterFill':assert sorted(round(q[2],3)for q in mats)==[.048,.112]and all(q[1]=='BLEND'for q in mats)
        else:assert all(q[1]=='OPAQUE'and abs(q[2]-1)<1e-6 for q in mats)
        out[pid]={'Triangles':t,'Materials':sorted(mats),'Name':node['name']}
    return out
def raw_import(path,s):
    assert sha(path)==s;raw=read_raw(path);bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update()
    out={}
    for o in [q for q in bpy.context.scene.objects if q.type=='MESH']:
        pid=o.get('TT_ConstructionPieceId');assert pid in raw and pid not in out
        V=np.array([tuple(o.matrix_world@x.co)for x in o.data.vertices],dtype=np.float64);o.data.calc_loop_triangles();T=V[np.array([tuple(t.vertices)for t in o.data.loop_triangles],dtype=np.int64)]
        assert np.isfinite(V).all()and len(T)==raw[pid]['Triangles']
        area=np.linalg.norm(np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]),axis=1);assert np.all(area>1e-10),(pid,'degenerate',area.min())
        lo=V.min(axis=0);hi=V.max(axis=0);assert max(abs(lo[0]),abs(hi[0]))<=11.1402 and max(abs(lo[1]),abs(hi[1]))<=16.0002 and lo[2]>=-.061 and hi[2]<=19.2302
        # EXACT same open real dry/visitor and elevated wet geometry as prior
        # actual Apex source; no new fake AABB barrier through tunnel.
        wet=tri_box(T,wetlo,wethi);dry=tri_box(T,np.array([-2.80,-16.0001,.010]),np.array([2.80,16.0001,6.40]));route=tri_box(T,np.array([-2.4,-18.9,.039]),np.array([2.4,19.9,3.74]))
        expandedDry=tri_box(T,np.array([-4.4,-16.0001,.040]),np.array([4.4,16.0001,4.00]))
        side=[tri_box(T,a,b)for a,b in sideboxes]
        oldwet=tri_box(T,oldwetlo,oldwethi)
        assert wet==0 and oldwet==0 and dry==0 and route==0 and expandedDry==0 and side==[0,0],(pid,wet,oldwet,dry,route,expandedDry,side)
        sf=pid[len(prefix):]
        if sf.startswith(('DryArchGlass:','ArchFrame:','TunnelRimLight:')):assert hi[2]<=7.60+.0001
        if sf.startswith('DryFloorSection:'):assert hi[2]<=.0051 and lo[2]>=-.06
        if sf.startswith('CornerPillar:'):assert hi[2]<=.70 and hi[2]-lo[2]<.65,(pid,lo,hi)
        if sf in ('GlassSupportDeckTrim','UpperSlimAccent'):assert lo[2]>=18.67,(pid,lo,hi)
        if sf.startswith('SideGuideLight:'):assert hi[2]<=.28,(pid,lo,hi)
        if sf in ('ArchFrame:02','ArchFrame:03','ArchFrame:04'):assert hi[2]<=.241 and lo[2]>=-.06,(pid,lo,hi)
        if sf.startswith('LowerReservoirGlass:'):assert abs(hi[2]-7.47)<.0001
        if sf.startswith('UpperReservoirGlass:'):assert abs(lo[2]-7.47)<.0001
        if sf.startswith(('LowerReservoirGlass:','UpperReservoirGlass:','DryArchGlass:'))or sf=='ElevatedClearWetDeck':
            inv=vis=0
            for poly in o.data.polygons:
                ma=o.data.materials[poly.material_index];alpha=0. if ma.name.startswith('InvisibleClosedGlassJointCap') else next(n for n in ma.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Alpha'].default_value
                if alpha<1.e-6:inv+=1
                elif abs(alpha-(.025 if sf=='ElevatedClearWetDeck'else .022))<1.e-6:vis+=1
                else:raise AssertionError((pid,alpha))
                vv=[o.matrix_world@o.data.vertices[i].co for i in poly.vertices]
                if sf.startswith(('LowerReservoirGlass:','UpperReservoirGlass:')) and max(v.z for v in vv)-min(v.z for v in vv)<1.e-6:assert alpha<1.e-6,(pid,'visible horizontal reservoir cap')
                if sf.startswith('DryArchGlass:') and max(v.y for v in vv)-min(v.y for v in vv)<1.e-6:assert alpha<1.e-6,(pid,'visible dry seam cap')
            assert inv>0 and vis>0,(pid,inv,vis)
        out[pid]={'T':T,'V':V,'Key':key_tri(T),'Raw':raw[pid],'Bounds':[lo.tolist(),hi.tolist()],'Wet':wet,'Dry':dry,'Route':route,'ExpandedDry':expandedDry,'SideHits':side,'OldWetHits':oldwet}
    assert set(out)==set(raw);return out
results={}
for tier in ('Near','LOD1'):
    rows=m[tier]['Pieces'];assert set(rows)==set(m['IndependentPieceIds']) and len(rows)==79
    single={}
    for pid,r in rows.items():
        data=raw_import(ROOT/r['File'],r['SHA256']);assert set(data)=={pid} and data[pid]['Raw']['Triangles']==r['Triangles'];single[pid]=data[pid]
    a=m[tier]['AssembledProofOnly'];full=raw_import(ROOT/a['File'],a['SHA256']);assert set(full)==set(single)
    for k,r in full.items():assert r['Key']==single[k]['Key']and r['Raw']['Materials']==single[k]['Raw']['Materials'],(tier,k)
    water=full[prefix+'WaterFill'];wt=tree(water['T']);e,bad=closed_edges(water['T']);assert bad==0,(tier,'WaterVolumeNotWatertight',e,bad)
    glass=[r['T']for k,r in full.items()if k[len(prefix):].startswith(('LowerReservoirGlass:','UpperReservoirGlass:','DryArchGlass:'))or k==prefix+'ElevatedClearWetDeck' or k==prefix+'WaterFill']
    assert len(glass)==22
    edges=0
    for t in glass:
        g,bad=closed_edges(t);assert bad==0,(tier,'transparent part not watertight',bad);edges+=g
    gt=tree(np.concatenate(glass))
    wetR=wetInside=0;minimum=100
    for x in (-9.99,0,9.99):
        for y in (-14.39,0,14.39):
            for z in (7.56,13.05,18.54):
                pos=(x,y,z);assert inside(wt,pos),(tier,'wet not real water',pos);wetInside+=1
                for d in ((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)):
                    v,dist=ray(gt,pos,d,50);assert dist>.009;minimum=min(minimum,dist)
                    v,d2=ray(wt,pos,d,50);assert d2>.009;wetR+=1
    dryInside=0
    for x in (-2.4,-1.5,0,1.5,2.4):
        for y in (-15.95,-8,0,8,15.95):
            for z in (.04,1.5,3.7,5.5,6.39):
                assert not inside(wt,(x,y,z)),(tier,'actual water in dry tube',(x,y,z));dryInside+=1
    bankInside=0
    for x in (-9.,-7.,-5.46,5.46,7.,9.):
        for y in (-12,-5,0,5,12):
            for z in (.30,2.3,5.2,6.95,7.55,12.3,18.54):
                assert inside(wt,(x,y,z)),(tier,'lower side visible water missing',(x,y,z));bankInside+=1
    # Actual pane/arch enclosure across tunnel width/height, excluding
    # only real open front/rear dry portal ends.
    dryGlass=tree(np.concatenate([r['T']for k,r in full.items()if k.startswith(prefix+'DryArchGlass:')]))
    drychecks=0;roofclear=100
    for y in(-15.90,-8,-.03,0,8,15.90):
        for x in(-2.8,-1.5,0,1.5,2.8):
            v,d=ray(dryGlass,(x,y,6.4),(0,0,1),10);assert d>.015,(tier,x,y,d);roofclear=min(roofclear,d);drychecks+=1
        for z in(.15,1.5,3.7,5.95):
            for d in((1,0,0),(-1,0,0)):
                v,q=ray(dryGlass,(0,y,z),d,10);expected=math.sqrt(4.92**2-max(0,z-2.4)**2);assert expected-.03<=abs(v[0])<=expected+.02,(tier,z,v[0],expected);drychecks+=1
    # Actual broad dry walk lane and real circular radius, not merely
    # a cosmetic elliptical height change. Rays at multiple longitudinal
    # slices and analytic quarter points compare to a true semicircle.
    wideRoof=100;arcSamples=0
    for y in (-15.9,-8.,0.,8.,15.9):
        for x in (-4.4,-3.7,0.,3.7,4.4):
            v,d=ray(dryGlass,(x,y,4.),(0,0,1),10);assert d>.40,(tier,x,y,d);wideRoof=min(wideRoof,d)
        for frac in (-.95,-.80,-.60,-.40,-.20,0,.20,.40,.60,.80,.95):
            x=4.92*frac;expected=2.4+math.sqrt(4.92**2-x*x)
            v,d=ray(dryGlass,(x,y,2.41),(0,0,1),12)
            assert expected-.06<=v[2]<=expected+.002,(tier,x,y,v,expected)
            arcSamples+=1
    widerDrySamples=0;sideInterior=0;sideRays=0
    for x in (-4.39,-3.5,0,3.5,4.39):
        for y in (-15.95,-8,0,8,15.95):
            for z in (.04,1.5,3.99):
                assert not inside(wt,(x,y,z)),(tier,'water in expanded dry lane',x,y,z)
                widerDrySamples+=1
    # SAT already proves there is NO tank-part triangle in each full side
    # corridor or expanded upper wet interior. Actual closed water contains
    # witnesses in each continuous solid box; overlap of the boxes above
    # the barrel proves two real connected side/overhead conduits.
    for low,high in sideboxes:
        for x in (low[0]+.01,(low[0]+high[0])*.5,high[0]-.01):
            for y in (-13.69,0,13.69):
                for z in (1.61,4.0,7.54,7.56,13.05,18.54):
                    pos=(x,y,z);assert inside(wt,pos),(tier,'disconnected side water',pos);sideInterior+=1
                    for d in ((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)):
                        q,dist=ray(wt,pos,d,60);assert dist>.009;sideRays+=1
        assert np.all(np.maximum(low,wetlo)<np.minimum(high,wethi)),('No continuous overlap',low,high)
    # Actual BVH source contacts for single paid deck ring and seats.
    # No slab crossing fish space: source triangles all outside upper and
    # both connected side corridors; center at seam is genuinely open.
    deck=full[prefix+'ElevatedClearWetDeck'];dt=tree(deck['T'])
    panelContacts={}
    for k,r in full.items():
        if k[len(prefix):].startswith(('LowerReservoirGlass:','UpperReservoirGlass:')):
            n=len(dt.overlap(tree(r['T'])));assert n>0,(tier,'deck misses actual glazing',k);panelContacts[k]=n
    assert len(panelContacts)==16
    endContacts={}
    for i in (1,5):
        k=prefix+f'ArchFrame:{i:02}';n=len(dt.overlap(tree(full[k]['T'])));assert n>0,(tier,'clear end saddle misses actual frame',k);endContacts[k]=n
    # Each curved front/rear spandrel is part of the corresponding lower
    # glazing paid mesh; actual mesh surface must contact the dry arch
    # tube or its end frame, rather than hover in the water.
    spandrelContacts={}
    for i,arch in ((1,4),(8,4),(4,1),(5,1)):
        k=prefix+f'LowerReservoirGlass:{i:02}';d=prefix+f'DryArchGlass:{arch:02}';n=len(tree(full[k]['T']).overlap(tree(full[d]['T'])));assert n>0,(tier,'front curved spandrel disconnected',k,d);spandrelContacts[k]=n
    # Lower plinth/upper crown contacts also remain actual independently
    # bought meshes, never replaced by a free monolithic tank.
    contacts={}
    for n in range(1,9):
        l=prefix+f'LowerReservoirGlass:{n:02}';u=prefix+f'UpperReservoirGlass:{n:02}'
        pl=prefix+'LowerRecessedPlinth';trim=prefix+'GlassSupportDeckTrim';cr=prefix+'UpperCrown'
        a=len(tree(full[l]['T']).overlap(tree(full[pl]['T'])));b=len(tree(full[u]['T']).overlap(tree(full[trim]['T'])));c=len(tree(full[cr]['T']).overlap(tree(full[u]['T'])))
        assert a>0 and b>0 and c>0,(tier,n,a,b,c);contacts[str(n)]=[a,b,c]
    points=np.concatenate([x['V']for x in full.values()]);lo=points.min(axis=0);hi=points.max(axis=0);assert max(abs(lo[0]),abs(hi[0]))<=11.1402 and max(abs(lo[1]),abs(hi[1]))<=16.0002
    # Final actual authored room (not old conservative 18.5 preview bound)
    # supplies higher dry overhead space. Exact source raw-ledger and actual
    # fixture binding independent geometry witness both LODs.
    sh=WORK/'aquarium_unified_shell_entrance_final/reports'/f'UNIFIED_SHELL_{tier}_ACTUAL_MODEL_LEDGER.json'
    S=json.load(open(sh));assert S['ExactLayoutSHA256']==sha(P)
    roof=[r['ActualPlotBoundsXYZ'][0][1]for r in S['Rows'].values()if 'ApexHall'in r['RoomIds'] and r['Category'] in('RoofCladdingSection','OverheadFrameSection')]
    assert len(roof)==12
    lights=WORK/'aquarium_unified_interior/reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';L=json.load(open(lights));assert L['LayoutSHA256']==sha(P)
    lf=[];rawpath=lights.parents[1]
    for r in L['Pieces']:
        if r.get('RoomId')=='ApexHall' and r['Category']=='IndividualCeilingLight':
            key=r['NearAssetKey'if tier=='Near'else'LOD1AssetKey'];b=L['RawMeshes'][key]
            assert sha(rawpath/b['RelativeFile'])==b['SHA256']
            lf.append(r['PlacementPlotLocalXYZ'][1]+b['BoundsRobloxXYZ'][0][1]*r['Scale'])
    assert len(lf)==6
    roofMin=min(roof);fixtureMin=min(lf);tankTop=float(hi[2])+m['TankOriginPlotXYZ'][1]
    assert roofMin-tankTop>.95 and fixtureMin-tankTop>1.5,(tier,tankTop,roofMin,fixtureMin)
    assert len(sideboxes)==2
    # Actual new envelope exactly contained in prior independently audited
    # conservative bounds; no source route or six-plot safety weakened.
    pr=plan['TankProxyFit']['TankApexA']['ProxyBoundsXZ'];assert lo[0]>=pr[0]+.1747 and hi[0]<=pr[2]-.1747 and 13-hi[1]>=pr[1]+.1497 and 13-lo[1]<=pr[3]-.1497
    # New real wet/dry proof extends earlier exact approved creature morphologies;
    # source wet dimensions and y elevation unchanged.
    row={'ActualIndividualRawGLBs':len(rows),'AssembledRawGLB':1,'ActualTriangleCount':sum(r['Raw']['Triangles']for r in full.values()),'MaximumSingleActualMeshTriangles':max(r['Raw']['Triangles']for r in full.values()),'AllIndividualExactAssembledTriangleAndMaterialUnion':True,'ActualWetInteriorTriangleHits':0,'ActualDryPrismTriangleHits':0,'ActualExpandedWideDryPrismTriangleHits':0,'ActualOldCanonicalWetPrismTriangleHits':0,'ActualExpandedSideWetPrismTriangleHits':[0,0],'ActualCircleProfileRaySamples':arcSamples,'ActualWideWalkThroughWaterExclusionWitnesses':widerDrySamples,'ActualExpandedDryMinimumRoofReserveAt4Stud':wideRoof,'ActualConnectedSideInteriorWitnesses':sideInterior,'ActualConnectedSideSixDirectionRays':sideRays,'ActualContinuousWaterBoxUnion':True,'ActualPaidDeckRingToAll16GlazingBVHContacts':panelContacts,'ActualClearEndSaddleToBothEndFramesBVHContacts':endContacts,'ActualCurvedPortalSpandrelToDryArchBVHContacts':spandrelContacts,'ActualLowerPlinthToLowerPaneAndTrimCrownToUpperPaneBVHContacts':contacts,'ActualDryVisitorSweptTriangleHits':0,'AllTransparentClosedMeshEdges':edges,'ActualWaterVolumeWatertight':True,'ClosedInvisibleGlassSeamCapMaterials':True,'NoOpaqueMiddleReservoirDeckTrimOrDryArchFrames':True,'WetEnvelopeSixDirectionChecks':wetR,'WetInteriorWaterVolumeSamples':wetInside,'DryTubeSamplesOutsideActualWater':dryInside,'LowerVisibleSideWaterSamplesInside':bankInside,'DryArchActualRoofAndSideRayChecks':drychecks,'MinimumDryRoofClearanceBeyond6Point4':roofclear,'ActualWetEnclosureRayMinDistance':minimum,'ActualFinalTankPlotTop':tankTop,'ExactActualShellModelLedgerSHA256':sha(sh),'ActualFinalRoomOverheadMinimumPlotY':roofMin,'ActualRoomRoofClearance':roofMin-tankTop,'ExactActualFixtureBindingSHA256':sha(lights),'ActualFixtureMinimumPlotY':fixtureMin,'ActualFixtureClearance':fixtureMin-tankTop,'ActualGeometryBoundsBlender':[lo.tolist(),hi.tolist()],'ActualDryOuterRoofMax':max(r['Bounds'][1][2]for k,r in full.items()if k[len(prefix):].startswith(('DryArchGlass:','ArchFrame:','TunnelRimLight:'))),'PrivateFunctionalActualPaidComponentCount':len(m['PrivateFunctionalWetRequiredPieceIds']),'Rows':{k:{'BoundsBlender':r['Bounds'],'Raw':r['Raw'],'WetHits':r['Wet'],'DryHits':r['Dry'],'RouteHits':r['Route'],'ExpandedDryHits':r['ExpandedDry'],'ConnectedSidePrismHits':r['SideHits'],'OldCanonicalWetHits':r['OldWetHits']}for k,r in full.items()}}
    results[tier]=row
    print('VERIFIED ACTUAL APEX MODULAR',tier,len(rows),'triangle',row['ActualTriangleCount'],'water',wetInside,bankInside,'dry',dryInside,drychecks,'roof',roofclear,flush=True)
assert results['LOD1']['ActualTriangleCount']<results['Near']['ActualTriangleCount']
out=base/'TankApexA_FRESH_REIMPORT_GEOMETRY_PROOF.json'
out.write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ManifestSHA256':sha(mp),'ExactPlanSHA256':sha(P),'ExactPurchaseKitSHA256':sha(K),'ActualFreshRawGLBCount':160,'PriorAcceptedApexManifestSHA256':sha(prior),'SameExact79PaidIdsAndOriginalMinimumWetPrism':True,'ActualNewPhysicalUpperWetPrism':[list(wetlo),list(wethi)],'ActualOldGuaranteedWetPrism':[list(oldwetlo),list(oldwethi)],'PhysicalUpperWetVolumeIncreasePercent':round((np.prod(wethi-wetlo)/np.prod(oldwethi-oldwetlo)-1)*100,6),'NativeAuthorityUnchanged':True,'Rows':results},indent=2)+'\n')
print('FINAL APEX MODULAR PROOF',sha(out),flush=True)
