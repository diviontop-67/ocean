"""Read-only verification of immutable additive art checkpoints, excluding native admission."""
import hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
CHECKS=(
 ('ocean_checkpoint_02','208cdbffee92da1479bc4a4476aa365c0a4571eb72c6c9d15b396a7edfb6cfaf',150,15,38,12552),
 ('ocean_checkpoint_03','7b98d335a47338a5818ccc1c764affe71c5e62863e5cd9af52bddb8bb287db87',103,12,23,8316),
 ('ocean_checkpoint_04','db7d4ccd6999572902a40236f014dc2c4028680ae375e40294a2f45f969c9a0a',158,11,28,5794),
)
for name,pin,count,families,glbs,max_mesh in CHECKS:
 art=ROOT/'art'/name
 raw=(art/'MANIFEST.json').read_bytes();assert hashlib.sha256(raw).hexdigest()==pin,name
 manifest=json.loads(raw)
 assert len(manifest['completedModelFamilies'])==len(set(manifest['completedModelFamilies']))==families
 rows={r['path']:r for r in manifest['files']};assert len(rows)==count==len(manifest['files'])
 assert {p.relative_to(art).as_posix() for p in art.rglob('*') if p.is_file()}==set(rows)|{'README.md','MANIFEST.json'}
 measured=[]
 for rel,row in rows.items():
  p=art/rel;assert p.is_file() and p.resolve().is_relative_to(art.resolve())
  data=p.read_bytes();assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'],rel
  if p.suffix!='.glb':continue
  assert struct.unpack_from('<4sII',data)==(b'glTF',2,len(data))
  size,kind=struct.unpack_from('<I4s',data,12);assert kind==b'JSON'
  j=json.loads(data[20:20+size]);cs=[]
  for mesh in j['meshes']:
   n=0
   for prim in mesh['primitives']:
    assert prim.get('mode',4)==4
    c=j['accessors'][prim.get('indices',prim['attributes']['POSITION'])]['count'];assert c%3==0;n+=c//3
   cs.append(n)
  assert cs and 0<max(cs)<20000
  assert (sum(cs),max(cs),len(cs))==(row['triangles'],row.get('maxMeshTriangles',row.get('maxIndividualMeshTriangles')),row['meshes'])
  assert all('uri' not in x or x['uri'].startswith('data:') for x in j.get('buffers',[])+j.get('images',[]))
  measured.append(max(cs))
 assert len(measured)==glbs and max(measured)==max_mesh
 print(f'PASS {name}: {families} distinct families, {glbs} GLBs, {count} immutable files, max {max_mesh} triangles per mesh')
