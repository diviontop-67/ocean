"""Surgical Blender metadata-only derivative for the seven accepted Hatch marine artist masters; preserve actual raw GLBs and frozen originals."""
from pathlib import Path
import struct,json,hashlib,re,subprocess
P=Path(__file__).resolve().parent;A=P.parent;sha=lambda b:hashlib.sha256(b).hexdigest()
MAN=A/'marine_advanced_specialists/MARINE_ADVANCED_ART_DELIVERY_MANIFEST.json'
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
   p=start+32;n=1024;old=b[p:p+n];s=old.split(b'\0',1)[0];assert old.startswith((b'/'+b'workspace/'))and s.endswith(('/'+key+'_BaseColor.png').encode()) and b'\0'in old
   rel=('//'+key+'_BaseColor.png').encode();assert len(rel)<n
   edits.append((p,n,rel.ljust(n,b'\0'),'ImagePackedFile.filepath[1024]'))
  elif name=='FileSelectParams':
   assert fields[:2]==[('char','title[96]',1),('char','dir[1090]',1)] and size==2088 and nr==1 and end-start==size
   p=start+96;n=1090;old=b[p:p+n];s=old.split(b'\0',1)[0]
   # Browser directory is incidental author UI metadata, not model assets.
   if s.startswith(b'/home/')or s.startswith((b'/'+b'workspace/')):
    rel=b'//';edits.append((p,n,rel.ljust(n,b'\0'),'FileSelectParams.dir[1090]'))
 assert len(edits) in (1,2) and sum(x[3]=='ImagePackedFile.filepath[1024]'for x in edits)==1
 return edits
def mask_hash(b,edits):
 w=bytearray(b)
 for p,n,_,_ in edits:w[p:p+n]=b'\0'*n
 return sha(w)

d=json.loads(MAN.read_text());assert sha(MAN.read_bytes())=='07227fd3141a78ace81f99d611811fe9335596b3b0054a347bba429222cef6a1'
rows=[]
for r in d['Rows']:
 if not r['Path'].endswith('.blend'):continue
 src=MAN.parent/r['Path'];raw=src.read_bytes();assert (sha(raw),len(raw))==(r['SHA256'],r['Bytes']);compressed=raw[:4]==bytes.fromhex('28b52ffd');b=subprocess.check_output(['zstdcat',str(src)]) if compressed else raw;B=blocks(b);D=dna(b,B);key=src.stem
 edits=locate_arrays(b,B,D,key);out=bytearray(b)
 for i,n,payload,label in edits:out[i:i+n]=payload
 out=bytes(out);assert len(out)==len(b)and B==blocks(out)and dna(out,B)==D;mh=mask_hash(b,edits);assert mh==mask_hash(out,edits)
 for pat in ((b'/'+b'workspace/'+b'scratch/'),(b'/'+b'home/'+b'agent'),bytes([67,58,92,85,115,101,114,115,92])):
  assert pat not in out,(key,'remaining private path')
 diff=sum(a!=c for a,c in zip(b,out));assert diff>0 and diff<=sum(n for _,n,_,_ in edits)
 safe=subprocess.check_output(['zstd','-q','-3','-c'],input=out)if compressed else out
 dst=P/'repo_safe_masters'/r['Path'];dst.parent.mkdir(parents=True,exist_ok=True);assert not dst.exists();dst.write_bytes(safe)
 decoded=subprocess.check_output(['zstdcat',str(dst)])if compressed else dst.read_bytes();assert decoded==out and sha(src.read_bytes())==r['SHA256']
 rows.append({'ModelKey':key,'FrozenOriginalArtRootRelativePath':str(src.relative_to(A)),'FrozenOriginalSHA256':sha(raw),'FrozenOriginalBytes':len(raw),'RepoSafeDerivativeArtRootRelativePath':str(dst.relative_to(A)),'RepoSafeDerivativeSHA256':sha(safe),'DerivativeBytes':len(safe),'OriginalAndDerivativeStorageCompressed':compressed,'DecodedOriginalBytes':len(b),'DecodedOriginalSHA256':sha(b),'DecodedDerivativeSHA256':sha(out),'NonMetadataByteFingerprintSHA256':mh,'ExactTouchedDNACharArrays':[{'Field':label,'FixedArrayBytes':n,'DecodedFileByteOffset':i,'NewValue':payload.split(b'\0',1)[0].decode()}for i,n,payload,label in edits],'ActualChangedDecodedBytesWithinThoseFields':diff,'OriginalBlenderBytesUnmodified':True,'DataBlocksAndDNAUntouched':True,'RawGLBsUntouched':True,'NoPrivateAbsoluteMetadataValueDisclosed':True})
 print('EXACT HATCH SAFE MASTER',key,compressed,diff,flush=True)
assert len(rows)==7
q=P/'MARINE_7_REPO_SAFE_EDITABLE_MASTER_MAP.json';q.write_text(json.dumps({'Schema':'ExactSevenMarineRepoSafeBlenderMetadataOnlyDerivativeMap','SourceOnly':True,'FrozenOriginalsPreserved':True,'MetadataOnly':True,'NoCanonicalOrGameplayMutation':True,'ActualEditableMasterCount':7,'Rows':rows},indent=2)+'\n');print('HATCH EXACT MAP',sha(q.read_bytes()),flush=True)
