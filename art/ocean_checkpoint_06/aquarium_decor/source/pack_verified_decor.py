"""Pack only explicit source/art/actual preview proof records covered by
DECOR_ART_MANIFEST. Never includes old drafts, caches or unsupported asset IDs."""
from pathlib import Path
import hashlib,json,zipfile
ROOT=Path(__file__).resolve().parents[1];manifest=ROOT/'DECOR_ART_MANIFEST.json';m=json.loads(manifest.read_text());assert m['SourceOnly'] and not m['NativeVerified'] and not m['NativePublished']
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
rows={}
def walk(x):
 if isinstance(x,dict):
  if all(k in x for k in ('Path','SHA256','Bytes')):
   p=ROOT/x['Path'];assert p.resolve().is_relative_to(ROOT.resolve()) and p.is_file() and sha(p)==x['SHA256'] and p.stat().st_size==x['Bytes'];rows[x['Path']]=p
  for q in x.values():walk(q)
 elif isinstance(x,list):
  for q in x:walk(q)
walk(m);rows[manifest.name]=manifest
assert sum(p.suffix=='.glb'for p in rows.values())==8 and sum(p.suffix=='.blend'for p in rows.values())==4
out=ROOT.parent/'AquariumDecor_ActualVerified_SourceOnly.zip'
with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6)as z:
 for k,p in sorted(rows.items()):z.write(p,'aquarium_decor/'+k)
with zipfile.ZipFile(out) as z:assert z.testzip() is None and len(z.namelist())==len(rows)
print('VERIFIED SOURCE PACK',out,out.stat().st_size,sha(out),len(rows),'files')
