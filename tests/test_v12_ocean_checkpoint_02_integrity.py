"""Verify the immutable authored GLB checkpoint and strict individual mesh cap."""
import hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/'art/ocean_checkpoint_02'
raw=(ART/'MANIFEST.json').read_bytes()
assert hashlib.sha256(raw).hexdigest()=='208cdbffee92da1479bc4a4476aa365c0a4571eb72c6c9d15b396a7edfb6cfaf'
m=json.loads(raw)
rows={x['path']:x for x in m['files']}
assert len(rows)==150
assert len(m["completedModelFamilies"])==15
assert {p.relative_to(ART).as_posix() for p in ART.rglob('*') if p.is_file()}==set(rows)|{'README.md','MANIFEST.json'}
glbs=0
for rel,row in rows.items():
 p=ART/rel
 assert p.resolve().is_relative_to(ART.resolve()) and p.is_file()
 data=p.read_bytes()
 assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'],rel
 if p.suffix.lower()!='.glb':continue
 glbs+=1
 magic,v,total=struct.unpack_from('<4sII',data)
 assert (magic,v,total)==(b'glTF',2,len(data))
 size,kind=struct.unpack_from('<I4s',data,12)
 assert kind==b'JSON'
 j=json.loads(data[20:20+size]);counts=[]
 for mesh in j['meshes']:
  n=0
  for prim in mesh['primitives']:
   assert prim.get('mode',4)==4
   count=j['accessors'][prim.get('indices',prim['attributes']['POSITION'])]['count']
   assert count%3==0
   n+=count//3
  counts.append(n)
 assert counts and max(counts)<20000
 assert (sum(counts),max(counts),len(counts))==(row['triangles'],row['maxMeshTriangles'],row['meshes'])
 assert all('uri' not in x or x['uri'].startswith('data:') for x in j.get('buffers',[])+j.get('images',[]))
assert glbs==38
print('PASS 38 revised authored GLBs, 15 model families, all 150 manifest files, strict mesh cap and original staged metadata')
