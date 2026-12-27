#!/usr/bin/env python3
"""Generate non-activating static ocean art edition data from exact authored GLB bytes.

All vertex bounds are recomputed from raw POSITION bytes and actual glTF node
translations. All canonical and scenic art retains exact identity-rotation
unit-scale nodes. The separately approved noncollidable fauna edition has three
original rigid yaw-rotated foundation-stone leaves per variant; preserve their
exact local basis as a separate verified representation (no generic transforms). Optional author root is explicit for not-yet-archived originals.
No native asset ID, asset fetch, upload, or runtime template change.
"""
import argparse, hashlib, json, math, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'docs/overhaul/OCEAN_STATIC_ART_SOURCES.json'
FAUNA = ROOT / 'docs/overhaul/OCEAN_STATIC_DECORATIVE_FAUNA_SOURCES.json'
OUTPUT = ROOT / 'src/overhaul_world/OceanStaticArtManifest.luau'
sha = lambda b: hashlib.sha256(b).hexdigest()
meta = json.loads(SOURCE.read_text())
assert meta['SchemaVersion'] == 1
fauna = json.loads(FAUNA.read_text())
assert fauna['SchemaVersion']==1 and fauna['SourceBase']==meta['SourceBase']
assert len(fauna['Rows'])==4 and {r['Key'] for r in fauna['Rows']}=={'Habitat_GiantClam_A','Habitat_SpongeChimneys_A'}
assert all(r['Policy']=='DecorativeNoncollidableCandidate' for r in fauna['Rows'])
assert not {r['Key']for r in fauna['Rows']}&{r['Key']for r in meta['Rows']}
from world_geometry_provenance import verify_world_geometry
verify_world_geometry(ROOT/'src/overhaul_world/WorldConfig.luau',meta['CanonicalWorldSHA256'])
assert sha((ROOT/'src/overhaul_world/WorldArtBounds.luau').read_bytes()) == meta['HistoricalArtBoundsSHA256']

def lua(v):
    if v is None: return 'nil'
    if isinstance(v,bool): return 'true' if v else 'false'
    if isinstance(v,str): return json.dumps(v,ensure_ascii=True)
    if isinstance(v,int): return str(v)
    if isinstance(v,float):
        assert math.isfinite(v)
        return format(v,'.10g')
    if isinstance(v,list): return '{'+','.join(lua(x) for x in v)+'}'
    if isinstance(v,dict): return '{'+','.join('['+lua(k)+']='+lua(x) for k,x in sorted(v.items()))+'}'
    raise TypeError(type(v))

def merge(a,b):
    return [min(a[i],b[i]) if i<3 else max(a[i],b[i]) for i in range(6)] if a else list(b)

def read(raw, policy):
    assert len(raw)>=28 and struct.unpack_from('<III',raw)==(0x46546c67,2,len(raw))
    n,typ=struct.unpack_from('<II',raw,12)
    assert typ==0x4e4f534a
    d=json.loads(raw[20:20+n]);p=20+n;n,typ=struct.unpack_from('<II',raw,p)
    assert typ==0x004e4942;b=memoryview(raw)[p+8:p+8+n]
    assert not d.get('skins') and not d.get('animations'), 'Static art only'
    assert all('uri'not in v for v in d.get('buffers',[]))
    assert all('bufferView'in v and 'uri'not in v for v in d.get('images',[]))
    def position(i,offset,yaw):
        a=d['accessors'][i];view=d['bufferViews'][a['bufferView']]
        assert a['componentType']==5126 and a['type']=='VEC3'and not a.get('sparse')
        count=a['count'];assert count>0
        stride=view.get('byteStride',12);start=view.get('byteOffset',0)+a.get('byteOffset',0)
        assert stride>=12 and start>=0 and start+(count-1)*stride+12<=len(b)
        lo=[math.inf]*3;hi=[-math.inf]*3;rootlo=[math.inf]*3;roothi=[-math.inf]*3
        c,s=math.cos(yaw),math.sin(yaw)
        for k in range(count):
            x=struct.unpack_from('<fff',b,start+k*stride)
            assert all(math.isfinite(v)for v in x)
            for j,v in enumerate(x):lo[j]=min(lo[j],v);hi[j]=max(hi[j],v)
            if yaw!=0:
                world=(c*x[0]+s*x[2]+offset[0],x[1]+offset[1],-s*x[0]+c*x[2]+offset[2])
                for j,v in enumerate(world):rootlo[j]=min(rootlo[j],v);roothi[j]=max(roothi[j],v)
        # Independently verify glTF accessor metadata, not just trust the declared bounds.
        assert max(abs(lo[i]-a['min'][i])for i in range(3))<1e-5
        assert max(abs(hi[i]-a['max'][i])for i in range(3))<1e-5
        world=[lo[i]+offset[i]for i in range(3)]+[hi[i]+offset[i]for i in range(3)] if yaw==0 else rootlo+roothi
        return world, lo+hi
    nodes={};visited=set();total=0;primitives=0;full=None
    def rec(i,parent,parent_yaw):
        nonlocal total,primitives,full
        assert i not in visited;visited.add(i);node=d['nodes'][i]
        q=node.get('rotation',[0,0,0,1]);assert 'matrix'not in node and node.get('scale',[1,1,1])==[1,1,1],node.get('name')
        yaw=0.
        if q!=[0,0,0,1]:
            # Only the measured optional owner fauna's exact foundation stones.
            # All other canonical source models keep original strict identity.
            assert policy=='DecorativeNoncollidableCandidate' and node.get('name')in {'NaturalFoundationStone_1','NaturalFoundationStone_2','NaturalFoundationStone_3'} and not node.get('children') and 'mesh'in node
            assert len(q)==4 and all(math.isfinite(v)for v in q)and abs(q[0])<1e-7 and abs(q[2])<1e-7 and abs(sum(v*v for v in q)-1)<1e-6
            yaw=2*math.atan2(q[1],q[3])
        assert parent_yaw==0, 'Reviewed static edition has no rotated parent hierarchy'
        t=node.get('translation',[0,0,0]);assert len(t)==3 and all(math.isfinite(v)for v in t)
        offset=[parent[j]+t[j]for j in range(3)]
        if 'mesh'in node:
            key=node['name'];assert key not in nodes
            parts=[];local_parts=[];local_bounds=None;tris=0;bounds=None
            for p in d['meshes'][node['mesh']]['primitives']:
                assert p.get('mode',4)==4 and 'indices'in p
                pp,local=position(p['attributes']['POSITION'],offset,yaw);n=d['accessors'][p['indices']]['count'];assert n%3==0 and n>0
                bounds=merge(bounds,pp);parts.append(pp);local_bounds=merge(local_bounds,local);local_parts.append(local);tris+=n//3
            assert tris>0 and tris<=20000
            nodes[key]={'Bounds':bounds,'PrimitiveBounds':parts,'Triangles':tris}
            if yaw!=0:nodes[key]['SourceBasis']={'Yaw':yaw,'Translation':offset,'LocalBounds':local_bounds,'PrimitiveLocalBounds':local_parts}
            total+=tris;primitives+=len(parts);full=merge(full,bounds)
        for child in node.get('children',[]):rec(child,offset,yaw)
    for i in d['scenes'][d.get('scene',0)]['nodes']:rec(i,[0,0,0],0)
    assert len(visited)==len(d['nodes']) and full and nodes
    return {'Bounds':full,'Nodes':nodes,'NodeCount':len(nodes),'PrimitiveCount':primitives,
            'Triangles':total,'LargestMeshTriangles':max(x['Triangles']for x in nodes.values()),'EmbeddedImages':len(d.get('images',[]))}

p=argparse.ArgumentParser()
p.add_argument('--author-root',type=Path)
p.add_argument('--check',action='store_true')
args=p.parse_args()
data={};count=0;authoring=0
for row in meta['Rows']+fauna['Rows']:
    file=ROOT/row['Path']
    if not file.is_file():
        assert args.author_root and row['AuthoringFallback'], f'Missing exact raw source {row["Path"]}'
        file=args.author_root/row['AuthoringFallback'];authoring+=1
    raw=file.read_bytes()
    assert len(raw)==row['Bytes']and sha(raw)==row['SHA256'],row['NativeName']
    a=read(raw,row["Policy"])
    assert a['NodeCount']==row['Meshes'] and a['Triangles']==row['Triangles'],row['NativeName']
    a.update(Key=row['Key'],Tier=row['Tier'],NativeName=row['NativeName'],Policy=row['Policy'],SourcePath=row['Path'],SourceSHA256=row['SHA256'],Bytes=row['Bytes'])
    # EditionDigest is individual, not the whole catalog: unchanged native
    # templates keep exact source identity if another model is later revised.
    a['EditionDigest']=sha(json.dumps(a,sort_keys=True,separators=(',',':')).encode())
    assert row['Tier']not in data.setdefault(row['Key'],{})
    data[row['Key']][row['Tier']]=a;count+=1
assert len(data)==41 and count==81
assert sum(1 for v in data.values() if 'LOD1' in v)==40
assert [k for k,v in data.items() if 'LOD1'not in v]==['StormglassIslandBase']
m={'SchemaVersion':1,'SourceBase':meta['SourceBase'],'WorldConfigSHA256':meta['CanonicalWorldSHA256'],
   'LegacyBoundsSHA256':meta['HistoricalArtBoundsSHA256'],'SourceLedgerSHA256':sha(SOURCE.read_bytes()),
   'DecorativeFaunaLedgerSHA256':sha(FAUNA.read_bytes()),'FamilyCount':41,'VariantCount':81,'Entries':data}
m['ManifestDigest']=sha(json.dumps(m,sort_keys=True,separators=(',',':')).encode())
header='--!nonstrict\n-- GENERATED from exact raw static GLBs. Deliberately server-only, stage-only. No native activation.\nreturn '
text=header+lua(m)+'\n'
if args.check:assert OUTPUT.read_text()==text,'Static art generated source mismatch'
else:OUTPUT.write_text(text)
print('Static ocean exact data',len(data),'families',count,'variants',sum(x['NodeCount']for k in data.values()for x in k.values()),'mesh nodes',sum(x['PrimitiveCount']for k in data.values()for x in k.values()),'primitive rows', 'bytes',len(text.encode()),'manifest',m['ManifestDigest'],'explicit external author source',authoring)
