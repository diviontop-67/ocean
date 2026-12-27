"""Verify the immutable authored GLB checkpoint and strict individual mesh cap."""
import hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/'art/ocean_checkpoint'
raw=(ART/'MANIFEST.json').read_bytes()
assert hashlib.sha256(raw).hexdigest()=='1d9974a313b869cb2828ced5851b9f76aa51c8c179aea73def363ecee23fb943'
m=json.loads(raw)
rows={x['path']:x for x in m['files']}
assert len(rows)==139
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
assert glbs==95
print('PASS 95 exact authored checkpoint GLBs; all 139 manifest files, strict mesh cap and original staged metadata')
