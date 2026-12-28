"""Surgical metadata-only derivatives of seven frozen original masters and
one portable verification helper. No source raw model/geometry is rewritten."""
import ast,hashlib,json,os
from pathlib import Path
D=Path(__file__).resolve().parent;A=D.parent;R=A/'open_ocean_fish_helm';manifest=R/'reports/HELM_MARINE_FISH_FINAL_DELIVERY_MANIFEST.json';M=json.load(open(manifest))
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
H=lambda b:hashlib.sha256(b).hexdigest()
assert sha(manifest)=='4cb73455feea7172b9f481bfcd12f60c1076d2c1920e5f90dc2b4a49ca57880e'
rows=[];replace={}
for f in M['ActualFamilies']:
 key=f['ActualVisualAssetKey'];orig=A/f['EditableNearBlend']['PathRelativeOceanArtWork'];data=orig.read_bytes();assert H(data)==f['EditableNearBlend']['SHA256']and data.startswith(b'BLENDER')
 dst=D/'repo_safe_masters/models'/key/(key+'.blend');dst.parent.mkdir(parents=True,exist_ok=True)
 out=bytearray(data);ranges=[]
 for name in ('BaseColor','ORM'):
  fn=key+'_'+name+'.png';old=os.fsencode(orig.parent/'textures'/fn);new=('//textures/'+fn).encode()
  assert len(old)>len(new) and data.count(old+b'\x00')==1,(key,name)
  at=data.index(old+b'\x00');assert out[at:at+len(old)]==old
  out[at:at+len(old)]=new+b'\x00'*(len(old)-len(new));ranges.append({'Offset':at,'ByteLength':len(old),'RepoRelativeImagePath':new.decode(),'OriginalPathDigestOnly':H(old)})
 # Every nonmetadata byte identical, fixed file length, original untouched.
 masked0=bytearray(data);masked1=bytearray(out)
 for r in ranges:
  i,n=r['Offset'],r['ByteLength'];masked0[i:i+n]=b'\0'*n;masked1[i:i+n]=b'\0'*n
 assert masked0==masked1 and len(data)==len(out)
 dst.write_bytes(out);assert sha(orig)==H(data)and sha(dst)==H(out)
 row={'ModelKey':key,'FrozenOriginalArtRootRelativePath':str(orig.relative_to(A)),'FrozenOriginalSHA256':H(data),'FrozenOriginalBytes':len(data),'RepoSafeDerivativeArtRootRelativePath':str(dst.relative_to(A)),'RepoSafeDerivativeSHA256':H(out),'DerivativeBytes':len(out),'ExactlyTwoMetadataRanges':ranges,'NonMetadataByteFingerprintSHA256':H(masked0),'ActualByteLengthPreserved':True,'AllNonMetadataBytesExactlyIdentical':True}
 rows.append(row);replace[str(orig.relative_to(A))]={'SourcePathRelativeOceanArtWork':str(dst.relative_to(A)),'OriginalSHA256':H(data),'ReplacementSHA256':H(out),'ReplacementBytes':len(out),'Scope':'Two packed image path metadata strings only'}
 assert sha(orig)==row['FrozenOriginalSHA256']
# Equivalent source verification helper: explicit environment override for
# scratch reproducibility or nearest ancestor repository src. Fail closed
# immediately on wrong source, including if override is explicitly supplied.
orig=R/'source/verify_native_motion.py';raw=orig.read_text();tree=ast.parse(raw)
assign=next(n for n in tree.body if isinstance(n,ast.Assign)and any(isinstance(t,ast.Name)and t.id=='RUNTIME'for t in n.targets))
oldline=raw.splitlines()[assign.lineno-1];expected=M['CurrentRuntimeMotionSourceSHA256'];assert 'RUNTIME=Path(' in oldline and expected=='c9ee877de0c80b6f7b79c56cd80028dbf223236bae05663195dbce5c373b1a7a'
new='''import os
EXPECTED_RUNTIME_SOURCE_SHA256 = "'''+expected+'''"
def resolve_runtime_source():
 override=os.environ.get("TT_CREATURE_MOTION_SOURCE")
 if override:
  p=Path(override).expanduser()
  if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=EXPECTED_RUNTIME_SOURCE_SHA256:
   raise RuntimeError("Explicit CreatureMotion source does not match the exact certified hash")
  return p.resolve()
 for parent in Path(__file__).resolve().parents:
  p=parent/"src/subcapture/CreatureMotion.luau"
  if p.is_file():
   if hashlib.sha256(p.read_bytes()).hexdigest()!=EXPECTED_RUNTIME_SOURCE_SHA256:
    raise RuntimeError("Nearest repository CreatureMotion source does not match the exact certified hash")
   return p
 raise RuntimeError("Exact CreatureMotion source absent; set TT_CREATURE_MOTION_SOURCE to the certified source file")
RUNTIME=resolve_runtime_source()
'''
out=raw.replace(oldline,new.rstrip('\n'),1);newtree=ast.parse(out)
def trimmed(nodes,after):
 z=[]
 for n in nodes:
  if isinstance(n,ast.Assign)and any(isinstance(t,ast.Name)and t.id in {'RUNTIME','EXPECTED_RUNTIME_SOURCE_SHA256'}for t in n.targets):continue
  if after and isinstance(n,ast.Import)and len(n.names)==1 and n.names[0].name=='os':continue
  if after and isinstance(n,ast.FunctionDef)and n.name=='resolve_runtime_source':continue
  z.append(ast.dump(n,include_attributes=False))
 return z
assert trimmed(tree.body,False)==trimmed(newtree.body,True)
dst=D/'repo_safe_helpers/source/verify_native_motion.py';dst.parent.mkdir(parents=True,exist_ok=True);dst.write_text(out)
hrow={'FrozenOriginalArtRootRelativePath':str(orig.relative_to(A)),'FrozenOriginalSHA256':sha(orig),'RepoSafeDerivativeArtRootRelativePath':str(dst.relative_to(A)),'RepoSafeDerivativeSHA256':sha(dst),'DerivativeBytes':dst.stat().st_size,'AllMotionCalculationAndValidationASTExactlyIdentical':True,'ExactCurrentRuntimeSourceSHA256':expected,'PortableNearestRepositoryLookupOrExplicitHashCheckedOverride':True,'WrongHashFailsClosed':True}
replace[str(orig.relative_to(A))]={'SourcePathRelativeOceanArtWork':str(dst.relative_to(A)),'OriginalSHA256':sha(orig),'ReplacementSHA256':sha(dst),'ReplacementBytes':dst.stat().st_size,'Scope':'Portable runtime source lookup only; all motion/validation AST exact; current source hash pinned'}
assert len(rows)==7 and len(replace)==8
q=D/'MARINE_7_HELM_REPO_SAFE_DERIVATIVE_MAP.json';q.write_text(json.dumps({'Schema':'ExactMarineHelmRepoSafeMetadataDerivativeMap','SourceOnly':True,'FrozenOriginalsPreserved':True,'MetadataOnly':True,'NoGeometryOrGameplayMutation':True,'ExactFrozenArtistManifestSHA256':sha(manifest),'ActualEditableMasterCount':7,'Rows':rows,'PortableVerifierHelper':hrow,'ReplacementMapping':replace},indent=2)+'\n')
print('EXACT SURGICAL 7 MASTER + 1 HELPER MAP',sha(q),len(rows),len(replace))
