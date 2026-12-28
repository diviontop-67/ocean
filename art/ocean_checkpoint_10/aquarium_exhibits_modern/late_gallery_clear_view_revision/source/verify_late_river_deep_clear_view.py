"""Independent fresh near/far actual GLB reimport; exact purchased piece union,
physical/glass enclosures, water and habitat depth/volume, source routes. No
native Roblox collision or gameplay claim. All coordinates actual mesh geometry.
"""
import bpy,sys,json,math,hashlib,struct,numpy as np
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import Counter
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1]
PLAN=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';KIT=WORK/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();PD=json.load(open(PLAN));KD=json.load(open(KIT))
def tri_box(ts,lo,hi):
    c=(lo+hi)/2;h=(hi-lo)/2;v=ts-c
    overlap=np.all((v.max(axis=1)>=-h-1e-7)&(v.min(axis=1)<=h+1e-7),axis=1);e=(v[:,1]-v[:,0],v[:,2]-v[:,1],v[:,0]-v[:,2]);axes=[np.cross(e[0],e[1])]
    for a in e:
        for ax in np.eye(3):axes.append(np.cross(a,ax))
    for a in axes:
        p=np.einsum('nki,ni->nk',v,a);r=np.sum(np.abs(a)*h,axis=1);overlap&=(p.max(axis=1)>=-r-1e-7)&(p.min(axis=1)<=r+1e-7)
    return int(np.sum(overlap))
def key_tri(ts):return Counter(tuple(sorted(tuple(int(v)for v in p)for p in t)) for t in np.rint(ts*100000).astype(np.int64))
def raw_meta(path,prefix):
    b=path.read_bytes();assert b[:4]==b'glTF' and struct.unpack_from('<I',b,4)[0]==2 and struct.unpack_from('<I',b,8)[0]==len(b)
    n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);assert not any('uri'in x for x in g.get('buffers',[]))and not any('uri'in x for x in g.get('images',[]))
    rows={}
    for node in g.get('nodes',[]):
        if 'mesh'not in node:continue
        pid=node.get('extras',{}).get('TT_ConstructionPieceId');assert pid and pid.startswith(prefix) and pid not in rows
        mats=[];total=0
        for p in g['meshes'][node['mesh']]['primitives']:
            assert p.get('mode',4)==4;cnt=g['accessors'][p['indices']]['count']//3;ma=g['materials'][p['material']];a=ma.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1])[3];mode=ma.get('alphaMode','OPAQUE')
            if mode=='MASK':assert a==0 and ma.get('alphaCutoff',.5)>0 and ma['name']=='InvisibleClosedGlassJointCap'
            assert cnt>0;total+=cnt;mats.append([ma['name'],mode,round(a,7)])
        assert total<20000
        suffix=pid[len(prefix):];transparent=suffix.startswith('GlassPanel:')or suffix=='WaterFill'
        assert all(((m[1]=='BLEND' or (m[1]=='MASK' and abs(m[2])<1.e-7 and m[0]=='InvisibleClosedGlassJointCap'))==transparent) for m in mats),(pid,mats)
        if suffix.startswith('GlassPanel:'):assert sorted((q[1],round(q[2],3))for q in mats)==[('BLEND',.022),('MASK',0)],(pid,mats)
        if suffix=='WaterFill':assert sorted(round(x[2],3)for x in mats)==[.048,.112],mats
        rows[pid]={'RawTriangles':total,'Materials':sorted(mats),'Object':node['name']}
    return rows
def raw_import(path,expect,prefix,lo,hi,manifest):
    assert sha(path)==expect;raw=raw_meta(path,prefix)
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update();got={}
    for ob in [x for x in bpy.context.scene.objects if x.type=='MESH']:
        pid=ob.get('TT_ConstructionPieceId');assert pid in raw and pid not in got,(path,pid,ob.name)
        V=np.array([tuple(ob.matrix_world@v.co)for v in ob.data.vertices],dtype=np.float64);ob.data.calc_loop_triangles();ts=V[np.array([tuple(t.vertices)for t in ob.data.loop_triangles],dtype=np.int64)]
        assert len(ts)==raw[pid]['RawTriangles'] and np.isfinite(V).all()
        areas=np.linalg.norm(np.cross(ts[:,1]-ts[:,0],ts[:,2]-ts[:,0]),axis=1)
        assert np.all(areas>1.e-10),(pid,'degenerate',np.min(areas))
        amin=V.min(axis=0);amax=V.max(axis=0);half=manifest['OuterHalfBlenderXY']
        assert min(amin[2]+.0202,manifest['Height']+.0002-amax[2])>=0
        assert max(abs(amin[0]),abs(amax[0]))<=half[0]+.0002 and max(abs(amin[1]),abs(amax[1]))<=half[1]+.0002
        r=float(np.sqrt(np.sum(V[:,:2]**2,axis=1)).max())
        hit=tri_box(ts,lo,hi);assert hit==0,(pid,'wet actual interior triangle hit',hit)
        if pid[len(prefix):].startswith('GlassPanel:'):
            # Analytically exact geometric closure caps are invisible in
            # actual imported material, not just manifest declarations.
            inv=vis=0
            for poly in ob.data.polygons:
                ma=ob.data.materials[poly.material_index];nodes=ma.node_tree.nodes;alpha=0. if ma.name.startswith('InvisibleClosedGlassJointCap') else next(n for n in nodes if n.type=='BSDF_PRINCIPLED').inputs['Alpha'].default_value
                if alpha<1.e-6:inv+=1
                elif abs(alpha-.022)<1.e-6:vis+=1
                else:raise AssertionError((pid,alpha))
                vv=[ob.matrix_world@ob.data.vertices[i].co for i in poly.vertices]
                if max(v.z for v in vv)-min(v.z for v in vv)<1.e-6:assert alpha<1.e-6,(pid,'visible horizontal cap')
            assert inv>0 and vis>0,(pid,inv,vis)
        if pid[len(prefix):].startswith('Mullion:'):
            assert amax[2]-amin[2]<.37,(pid,'tall mullion remains',amin,amax)
            assert amax[2]<=1.65 or amin[2]>=manifest['Height']-.50,(pid,'opaque mid glass obstruction',amin,amax)
        got[pid]={'Triangles':len(ts),'TriangleKey':key_tri(ts),'Geometry':ts,'V':V,'Bounds':[amin.tolist(),amax.tolist()],'Radius':r,'Raw':raw[pid],'WetInteriorTriangleHits':hit}
    assert set(got)==set(raw)
    return got
def tree(ts):
    vs=[tuple(x)for t in ts for x in t];fs=[(i*3,i*3+1,i*3+2)for i in range(len(ts))];return BVHTree.FromPolygons(vs,fs,all_triangles=True)
def ray(b,p,d,maxd=100):
    q,normal,idx,dist=b.ray_cast(Vector(p),Vector(d),maxd);assert q is not None and dist>=0,(p,d);return np.array(q),dist
def closed_edges(ts):
    counts=Counter()
    for t in np.rint(ts*100000).astype(np.int64):
        for i in range(3):counts[tuple(sorted((tuple(t[i-1]),tuple(t[i]))))]+=1
    return len(counts),sum(v!=2 for v in counts.values())
def inside(b,p):
    votes=[]
    for d in (Vector((1,.213,.071)).normalized(),Vector((-.161,1,.107)).normalized(),Vector((.171,-.255,1)).normalized()):
        q=Vector(p);n=0
        for _ in range(64):
            h=b.ray_cast(q,d,100)
            if h[0]is None:break
            n+=1;q=h[0]+d*.00012
        votes.append(n%2==1)
    return sum(votes)>=2
def hull2(points):
    a=sorted(set((round(float(x),5),round(float(y),5))for x,y in points))
    def cross(o,p,q):return (p[0]-o[0])*(q[1]-o[1])-(p[1]-o[1])*(q[0]-o[0])
    l=[]
    for p in a:
        while len(l)>=2 and cross(l[-2],l[-1],p)<=0:l.pop()
        l.append(p)
    u=[]
    for p in reversed(a):
        while len(u)>=2 and cross(u[-2],u[-1],p)<=0:u.pop()
        u.append(p)
    return l[:-1]+u[:-1]
def pseg(p,a,b):
    p=np.array(p);a=np.array(a);b=np.array(b);d=b-a;t=np.clip(np.dot(p-a,d)/max(1e-12,np.dot(d,d)),0,1);return float(np.linalg.norm(p-(a+t*d)))
def intersect(a,b,c,d):
    A=np.array(a);B=np.array(b);C=np.array(c);D=np.array(d)
    def cross(u,v):return float(u[0]*v[1]-u[1]*v[0])
    u=B-A;v=D-C;k=cross(u,v)
    if abs(k)<1e-10:return False
    t=cross(C-A,v)/k;s=cross(C-A,u)/k;return -1e-8<=t<=1+1e-8 and -1e-8<=s<=1+1e-8
def seg_dist(a,b,c,d):
    if intersect(a,b,c,d):return 0.0
    return min(pseg(a,c,d),pseg(b,c,d),pseg(c,a,b),pseg(d,a,b))
def route_for(t):
    return {'TankRiverA':'RiverView','TankDeepA':'DeepView'}.get(t,t[4:])
def verify(tank):
    base=ROOT/'models'/tank;mp=base/(tank+'_ARTIST_MANIFEST.json');m=json.load(open(mp));prefix='Exhibit:'+tank+':';H=m['Height'];lo=np.array(m['WetBoundsBlenderLo']);hi=np.array(m['WetBoundsBlenderHi']);pr=PD['TankPlans'][tank]
    assert sha(PLAN)==m['ExactPlanSHA256']and sha(KIT)==m['ExactGranularKitSHA256']
    assert m['IndependentPieceIds']==KD['TankAllPlannedPieceIds'][tank]and m['PrivateFunctionalWetRequiredPieceIds']==KD['TankCommissionRequiredPieceIds'][tank]
    assert m['TankOriginPlotXYZ']==[pr['Center'][0],.12,pr['Center'][1]]and m['TankYaw']==pr['Yaw']
    results={}
    for tier in ('Near','LOD1'):
        rows=m[tier]['Pieces'];assert set(rows)==set(m['IndependentPieceIds'])
        individuals={}
        for pid,row in rows.items():
            q=raw_import(ROOT/row['File'],row['SHA256'],prefix,lo,hi,m);assert set(q)=={pid}and q[pid]['Triangles']==row['Triangles'];individuals[pid]=q[pid]
        a=m[tier]['AssembledProofOnly'];allmesh=raw_import(ROOT/a['File'],a['SHA256'],prefix,lo,hi,m);assert set(allmesh)==set(individuals)
        for pid,r in allmesh.items():assert r['TriangleKey']==individuals[pid]['TriangleKey'] and r['Raw']['Materials']==individuals[pid]['Raw']['Materials'],(tank,tier,pid)
        water=allmesh[prefix+'WaterFill'];wt=tree(water['Geometry'])
        glasspieces=[r for pid,r in allmesh.items()if pid.startswith(prefix+'GlassPanel:')]
        manifold=[]
        for r in glasspieces+[water]:
            edges,bad=closed_edges(r['Geometry']);assert bad==0,(tank,tier,r['Raw']['Object'],bad,edges);manifold.append(edges)
        gt=tree(np.concatenate([r['Geometry']for r in glasspieces]))
        private=m['PrivateFunctionalWetRequiredPieceIds'];pt=tree(np.concatenate([allmesh[pid]['Geometry']for pid in private if pid!=prefix+'WaterFill']))
        rad=0;minClear=100
        for z in [lo[2]+.001,(lo[2]+hi[2])*.5,hi[2]-.001]:
            for i in range(128):
                q=i*math.tau/128;d=(math.cos(q),math.sin(q),0)
                loc,dist=ray(gt,(0,0,z),d);assert not (lo[0]+1e-5<=loc[0]<=hi[0]-1e-5 and lo[1]+1e-5<=loc[1]<=hi[1]-1e-5),(tank,tier,loc)
                rad+=1
        wc=pc=0
        for x in (lo[0]+.001,0,hi[0]-.001):
            for y in (lo[1]+.001,0,hi[1]-.001):
                for z in (lo[2]+.001,(lo[2]+hi[2])*.5,hi[2]-.001):
                    for d in ((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)):
                        pos=(x,y,z);v,dist=ray(wt,pos,d);assert dist>.0004,(tank,dist)
                        if d[2]>0:assert abs(v[2]-(H-.196))<.002
                        elif d[2]<0:assert abs(v[2]-1.151)<.002
                        else:
                            axis=0 if d[0] else 1; assert v[axis]>=hi[axis]-.00002 or v[axis]<=lo[axis]+.00002,(tank,tier,pos,d,v)
                        wc+=1
                        if d[2]>0:zv=v
                        else:
                            zv,dd=ray(pt,pos,d);assert dd>.0004
                            if d[2]<0:assert 1.14<=zv[2]<=1.445
                            else:minClear=min(minClear,dd)
                        pc+=1
        botanical=0;bad=[]
        for pid,r in allmesh.items():
            if 'HabitatRock:'not in pid and 'HabitatPlant:'not in pid:continue
            for v in r['V']:
                botanical+=1
                if not inside(wt,v):bad.append([pid,list(v)])
        assert not bad,(tank,tier,'botanical outside closed actual water',bad[:4])
        # Exact actual physical footprint is a strict subset of already audited
        # conservative plan proxy. Additionally measure actual own route vs
        # convex enclosing horizontal silhouette from actual reimported vertices.
        pts=np.concatenate([x['V']for x in allmesh.values()]);r=float(np.sqrt(np.sum(pts[:,:2]**2,axis=1)).max())
        if tank.startswith('TankStarter') or tank=='TankDeepA':assert r<=(4.6 if tank.startswith('TankStarter')else 8.2)+.0002
        ang=math.radians(pr['Yaw']);c,s=math.cos(ang),math.sin(ang);qx=pr['Center'][0]+c*pts[:,0]-s*pts[:,1];qz=pr['Center'][1]-s*pts[:,0]-c*pts[:,1];q=np.stack([qx,qz],axis=1)
        bounds=PD['TankProxyFit'][tank]['ProxyBoundsXZ'];assert q[:,0].min()>=bounds[0]+.1747 and q[:,1].min()>=bounds[1]+.1497 and q[:,0].max()<=bounds[2]-.1747 and q[:,1].max()<=bounds[3]-.1497,(tank,q.min(axis=0),q.max(axis=0),bounds)
        route=PD['Routes'][route_for(tank)];hull=hull2(q)
        mind=min(seg_dist(a,b,c,d)for a,b in zip(route[:-1],route[1:])for c,d in zip(hull,hull[1:]+hull[:1]))
        avatar=PD['RouteClearance'][route_for(tank)]['ConservativeAvatarRadius'];residual=mind-avatar;assert residual>.22,(tank,tier,mind,avatar)
        floor=allmesh[prefix+'TankBase']['Bounds'][0][2]+.12;assert abs(floor-.10)<1.e-5
        result={'IndividualActualGLBs':len(rows),'ActualAssembledRawGLB':1,'ActualTriangles':sum(x['Triangles']for x in allmesh.values()),'ActualMaxMeshTriangles':max(x['Triangles']for x in allmesh.values()),'WetInteriorActualTriangleHits':sum(x['WetInteriorTriangleHits']for x in allmesh.values()),'EveryPieceMatchesAssembledTriangleGeometryAndMaterials':True,'ActualTransparentClosedPanelCapAndSeams':True,'NoOpaqueMiddleViewingMullions':True,'GlassAndWaterClosedActualTriangleEdges':sum(manifold),'GlassDirectionalRayChecks':rad,'WaterEnclosureRayChecks':wc,'PrivateFunctionalEnclosureRayChecks':pc,'BotanicalActualVerticesInsideWater':botanical,'ActualMinPrivateHorizontalRayDistance':minClear,'MaxActualHorizontalRadius':r,'ActualFloorContactPlotY':floor,'ActualProofOfPriorProxySubset':True,'ExistingExactOwnRoute':route_for(tank),'ActualOwnRouteResidualAfterYawIndependentAvatar':residual,'ActualRawPlotBoundsXZ':[q.min(axis=0).tolist(),q.max(axis=0).tolist()],'RowCount':len(rows),'Rows':{k:{a:b for a,b in x.items()if a not in ('Geometry','TriangleKey','V')}for k,x in allmesh.items()}}
        results[tier]=result
        print('VERIFIED MODULAR',tank,tier,len(rows),'tri',result['ActualTriangles'],'wet',result['WetInteriorActualTriangleHits'],'rays',rad+wc+pc,'botanical',botanical,'route',residual,flush=True)
    assert results['Near']['ActualMaxMeshTriangles']<20000 and results['LOD1']['ActualMaxMeshTriangles']<20000 and results['LOD1']['ActualTriangles']<results['Near']['ActualTriangles']
    pose=WORK/'aquarium_planning/EXHIBIT_CURRENT_MESH_CLEARANCE.json';assert json.load(open(pose))['ConservativeFailures'] in ([],0)
    proof={'SourceOnly':True,'NativeStudioVerified':False,'ManifestSHA256':sha(mp),'ActualFreshRawGLBs':sum(r['IndividualActualGLBs']+1 for r in results.values()),'LogicalTankId':tank,'ExactPlanSHA256':sha(PLAN),'ExactPurchaseKitSHA256':sha(KIT),'ActualExistingWeightedFishPoseWetPrismProofSHA256':sha(pose),'NoWetOrDryAuthorityChanges':True,'Rows':results}
    out=base/(tank+'_FRESH_REIMPORT_GEOMETRY_PROOF.json');out.write_text(json.dumps(proof,indent=2)+'\n');print('FINAL MODULAR PROOF',tank,sha(out),flush=True)
if __name__=='__main__':
    for tank in sys.argv[sys.argv.index('--')+1:]:verify(tank)
