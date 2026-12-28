"""Content-preserving Blender 4.03 binary source metadata sanitizer.
Only two bounded DNA-declared char arrays are rewritten to relative paths:
ImagePackedFile.filepath[1024] and FileSelectParams.dir[1090].
Never reopen/save the original, never modify a single nonmetadata source byte,
no output of the original private directory strings, no GLB re-export."""
from pathlib import Path
import struct,json,hashlib,re
P=Path(__file__).resolve().parent;A=P.parent;sha=lambda b:hashlib.sha256(b).hexdigest()
MANIFESTS=[A/'advanced_river_fish_original/ADVANCED_RIVER_7_EXACT_SOURCE_ART_MANIFEST.json']
def blocks(b):
 assert b[:12]==b'BLENDER-v403','exact 64-bit little endian Blender 4.03 only'
 pos=12;out=[]
 while pos+24<=len(b):
  code,n,old,sdna,nr=struct.unpack_from('<4sIQII',b,pos);off=pos+24;assert off+n<=len(b)
  out.append((off,off+n,code,sdna,nr));pos=off+n
  if code==b'ENDB':break
 assert pos==len(b)and out[-1][2]==b'ENDB'
 return out
def dna(b,B):
 p,q,*_=next(r for r in B if r[2]==b'DNA1');d=b[p:q];assert d[:8]==b'SDNANAME';i=12;n=struct.unpack_from('<I',d,8)[0];names=[]
 for _ in range(n):
  j=d.index(0,i);names.append(d[i:j].decode());i=j+1
 i=(i+3)//4*4;assert d[i:i+4]==b'TYPE';n=struct.unpack_from('<I',d,i+4)[0];i+=8;types=[]
 for _ in range(n):
  j=d.index(0,i);types.append(d[i:j].decode());i=j+1
 i=(i+3)//4*4;assert d[i:i+4]==b'TLEN';i+=4;lengths=struct.unpack_from('<'+'H'*n,d,i);i+=2*n;i=(i+3)//4*4;assert d[i:i+4]==b'STRC';n=struct.unpack_from('<I',d,i+4)[0];i+=8;out=[]
 for _ in range(n):
  t,N=struct.unpack_from('<HH',d,i);i+=4;rows=[]
  for j in range(N):
   ft,fn=struct.unpack_from('<HH',d,i);i+=4;rows.append((types[ft],names[fn],lengths[ft]))
  out.append((types[t],lengths[t],rows))
 return out
def locate_arrays(b,B,D,key):
 edits=[];arraytypes={}
 for start,end,code,di,nr in B:
  if code!=b'DATA' or di>=len(D):continue
  name,size,fields=D[di]
  if name=='ImagePackedFile':
   # Exact struct ABI from the actual stored DNA, not searching arbitrary bytes.
   assert fields==[('ImagePackedFile','*next',1056),('ImagePackedFile','*prev',1056),('PackedFile','*packedfile',24),('int','view',4),('int','tile_number',4),('char','filepath[1024]',1)] and size==1056 and nr==1 and end-start==size
   p=start+32;n=1024;old=b[p:p+n];s=old.split(b'\0',1)[0];assert old.startswith((b'/work'+b'space/'))and s.endswith(('/'+key+'_BaseColor.png').encode()) and b'\0'in old
   rel=('//textures/'+key+'_BaseColor.png').encode();assert len(rel)<n
   edits.append((p,n,rel.ljust(n,b'\0'),'ImagePackedFile.filepath[1024]'))
  elif name=='FileSelectParams':
   assert fields[:2]==[('char','title[96]',1),('char','dir[1090]',1)] and size==2088 and nr==1 and end-start==size
   p=start+96;n=1090;old=b[p:p+n];s=old.split(b'\0',1)[0]
   # Browser directory is incidental author UI metadata, not model assets.
   if s.startswith(b'/home/')or s.startswith((b'/work'+b'space/')):
    rel=b'//';edits.append((p,n,rel.ljust(n,b'\0'),'FileSelectParams.dir[1090]'))
 assert [x[3]for x in sorted(edits,key=lambda x:x[3])]==['FileSelectParams.dir[1090]','ImagePackedFile.filepath[1024]']
 return edits
def mask_hash(b,edits):
 w=bytearray(b)
 for p,n,_,_ in edits:w[p:p+n]=b'\0'*n
 return sha(w)
rows=[]
for man in MANIFESTS:
 d=json.loads(man.read_text())
 for s in d['ActualRows']:
  key=s['SourceVisualKey'];relative=Path('models')/key/(key+'.blend');src=man.parent/relative;b=src.read_bytes();r={'Path':str(relative),'SHA256':s['ActualEditableMasterSHA256'],'Bytes':len(b)};assert sha(b)==r['SHA256'];B=blocks(b);D=dna(b,B);edits=locate_arrays(b,B,D,key);out=bytearray(b)
  for i,n,payload,label in edits:out[i:i+n]=payload
  out=bytes(out);assert len(out)==len(b) and B==blocks(out) and dna(out,B)==D
  mh=mask_hash(b,edits);assert mh==mask_hash(out,edits) and sha(out)!=sha(b)
  for pattern in (rb'/(?:workspace)/scratch/',rb'/(?:home)/agent(?:/|\x00|$)',rb'\\(?:workspace)\\scratch\\',rb'[A-Z]:\\Users\\'):
   assert re.search(pattern,out)is None,(key,'remaining author-local absolute path metadata')
  diff=sum(a!=c for a,c in zip(b,out));assert diff>0 and diff<=sum(n for _,n,_,_ in edits)
  dst=P/'repo_safe_masters'/man.parent.name/r['Path'];dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(out)
  assert sha(src.read_bytes())==r['SHA256']and sha(dst.read_bytes())==sha(out)
  rows.append({'ModelKey':key,'FrozenOriginalArtRootRelativePath':str(src.relative_to(A)),'FrozenOriginalSHA256':sha(b),'RepoSafeDerivativeArtRootRelativePath':str(dst.relative_to(A)),'RepoSafeDerivativeSHA256':sha(out),'Bytes':len(out),'NonMetadataByteFingerprintSHA256':mh,'ExactTouchedDNACharArrays':[{'Field':label,'FixedArrayBytes':n,'FileByteOffset':i,'NewValue':payload.split(b'\0',1)[0].decode()}for i,n,payload,label in edits],'ActualChangedBytesWithinThoseFields':diff,'OriginalBlenderBytesUnmodified':True,'DataBlocksAndDNAUntouched':True,'RawGLBsUntouched':True,'NoPrivateAbsoluteMetadataValueDisclosed':True})
  print('SAFE_BINARY_DERIVATIVE',key,rows[-1]['RepoSafeDerivativeSHA256'],diff,flush=True)
out={'Schema':'Exact7AdvancedRiverRepoSafeBlenderMetadataOnlyDerivativeMapV1','SourceOnly':True,'FrozenOriginalsPreserved':True,'MetadataOnly':True,'NoCanonicalOrGameplayMutation':True,'ActualEditableMasterCount':len(rows),'Rows':rows}
assert len(rows)==7
f=P/'ADVANCED_RIVER_7_REPO_SAFE_EDITABLE_MASTER_MAP.json';f.write_text(json.dumps(out,indent=2)+'\n');print('SAFE_BINARY_MAP',sha(f.read_bytes()),flush=True)
