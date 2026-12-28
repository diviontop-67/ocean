"""Independent actual raw glTF pane material/geometry seam audit. Decode
every exact new pane primitive and triangle, verify invisible physical caps
and identical adjacent end geometry, no central opaque seam faces."""
from pathlib import Path
import hashlib,struct,json,math,numpy as np
from collections import Counter
R=Path(__file__).resolve().parents[1];A=R.parent/'starter_a_clear_view_revision'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
def read(path,expected):
    b=path.read_bytes();assert sha(path)==expected and b[:4]==b'glTF'
    n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);start=28+n;node=next(q for q in g['nodes']if 'mesh'in q);assert not any(x in node for x in ('matrix','translation','rotation','scale'))
    def acc(idx):
        a=g['accessors'][idx];v=g['bufferViews'][a['bufferView']];ct=a['componentType'];dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[ct];cols={'VEC3':3,'SCALAR':1}[a['type']];size=np.dtype(dt).itemsize
        return np.ndarray((a['count'],cols),dtype=dt,buffer=b,offset=start+v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',size*cols),size)).copy()
    data={}
    for pr in g['meshes'][node['mesh']]['primitives']:
        mat=g['materials'][pr['material']];alpha=mat['pbrMetallicRoughness']['baseColorFactor'][3];mode=mat['alphaMode']
        assert (mode=='MASK'and abs(alpha)<1e-9 and mat.get('alphaCutoff',.5)>0)or(mode=='BLEND'and abs(alpha-.022)<1.e-6)
        key='cap'if mode=='MASK'else'side';assert key not in data
        V=acc(pr['attributes']['POSITION']);ix=acc(pr['indices']).reshape(-1,3);data[key]=V[ix]
    assert set(data)=={'cap','side'}
    return node['extras']['TT_ConstructionPieceId'],data
def key(v):return tuple(int(z)for z in np.rint(v*100000))
def connected_groups(triangles):
    groups=[]
    for t in triangles:
        q=set(key(x)for x in t)
        found=[]
        for i,g in enumerate(groups):
            if len(g&q)>=2:found.append(i)
        if not found:groups.append(q)
        else:
            i=found[0];groups[i]|=q
            for j in reversed(found[1:]):groups[i]|=groups.pop(j)
    return groups
rows=[];total=0
for tid in ('TankStarterA','TankStarterB','TankStarterC','TankReefA','TankReefB','TankBrineA','TankBrineB'):
    if tid=='TankStarterA':
        root=A;mp=A/'STARTERA_ARTIST_MANIFEST.json';m=json.load(open(mp));pre='Exhibit:TankStarterA:Glass:'
    else:
        root=R;mp=R/'models'/tid/(tid+'_ARTIST_MANIFEST.json');m=json.load(open(mp));pre='Exhibit:'+tid+':GlassPanel:'
    for tier in ('Near','LOD1'):
        panes=[];end_counts=Counter();vis=cap=0
        for pid,q in sorted(m[tier]['Pieces'].items()):
            if not pid.startswith(pre):continue
            name,d=read(root/q['File'],q['SHA256']);assert name==pid
            alltri=np.concatenate([d['side'],d['cap']]);lo=float(alltri[:,:,1].min());hi=float(alltri[:,:,1].max())
            assert hi-lo>3.9
            # All visibly rendered side faces have actual vertical span.
            assert np.all(np.ptp(d['side'][:,:,1],axis=1)>hi-lo-.00001)
            vertical=d['cap'][np.ptp(d['cap'][:,:,1],axis=1)>1.e-6]
            flat=d['cap'][np.ptp(d['cap'][:,:,1],axis=1)<=1.e-6]
            assert len(vertical)==4 and all(abs(float(t[0,1])-lo)<1.e-5 or abs(float(t[0,1])-hi)<1.e-5 for t in flat)
            # Exactly two four-corner invisible shared end caps per pane.
            groups=connected_groups(vertical);assert len(groups)==2 and all(len(g)==4 for g in groups)
            for g in groups:
                assert not any(set(key(x)for x in t)<=g for t in d['side'])
                end_counts[tuple(sorted(g))]+=1
            edge=Counter()
            for t in alltri:
                T=[key(v)for v in t]
                for i in range(3):edge[tuple(sorted((T[i],T[(i+1)%3])))] +=1
            assert edge and all(k==2 for k in edge.values()),(pid,tier,'not watertight')
            vis+=len(d['side']);cap+=len(d['cap']);panes.append(pid)
        assert len(panes)==8 and len(end_counts)==8 and all(count==2 for count in end_counts.values()),(tid,tier,end_counts)
        rows.append({'TankId':tid,'Tier':tier,'ActualManifestSHA256':sha(mp),'ActualIndependentClearPaneCount':len(panes),'IdenticalClosedFlushSharedEndPairs':len(end_counts),'ActualVisibleAlphaPoint022Triangles':vis,'ActualInvisibleMaskCapTriangles':cap,'AllGlassEachWatertightRawTriangleEdges':True,'AllCapPlanesInvisibleAndNoBroadSideFaceMasked':True})
        total+=len(panes)
        print(tid,tier,'pane',len(panes),'exact flush seam pairs',len(end_counts),'visible triangles',vis,'invisible caps',cap,flush=True)
assert total==112
out=R/'reports/ACTUAL_SEAMLESS_GLASS_CAP_GEOMETRY_PROOF.json';out.write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ActualPanesDecoded':total,'ExactSharedPhysicalClosedSeams':True,'ActualRows':rows},indent=2)+'\n');print('TRUE FLUSH CAP RAW PROOF',sha(out),flush=True)
