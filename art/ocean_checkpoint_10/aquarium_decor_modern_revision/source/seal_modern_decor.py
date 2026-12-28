from pathlib import Path
import json,hashlib
R=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
q=R/'reports/MODERN_DECOR_ACTUAL_RAW_AND_SOCKET_PROOF.json';d=json.loads(q.read_text());assert d['ActualFreshGLBImports']==8 and d['ActualCandidateSocketFitChecks']==4608
v=R/'reports/ACTUAL_RAW_DECOR_RENDER_PROOF.json';vv=json.loads(v.read_text());contact=R/'previews/ModernAquariumDecor_Actual_GroupedContact.png';lineup=R/'previews/ModernAquariumDecor_ActualRawLineup.png';assert sha(contact)==vv['GroupedContactSHA256'] and sha(lineup)==vv['ActualRawRenderedPNG_SHA256']
allow=set();families={}
def add(p):
 p=Path(p);allow.add(str(p.relative_to(R)));return {'RelativePath':str(p.relative_to(R)),'SHA256':sha(p),'Bytes':p.stat().st_size}
for r in d['Rows']:
 k=r['ModelKey'];t=r['Tier'];s='_LOD1'if t=='LOD1'else'';D=R/'models'/k;a=D/(k+s+'_ArtistProof.json');m=json.loads(a.read_text());raw=R/m['RawGLB'];b=R/m['Blend']
 assert sha(raw)==r['ActualRawSHA256']==m['RawSHA256'] and sha(b)==m['BlendSHA256']
 for p in(raw,b,a):add(p)
 families.setdefault(k,{})[t]={'RelativeRawPath':m['RawGLB'],'RawSHA256':m['RawSHA256'],'BlendSHA256':m['BlendSHA256'],'ActualImportedTriangles':r['ActualImportedTriangles'],'ActualMaxSingleMeshTriangles':r['ActualMaximumMeshTriangles'],'ActualMaxHorizontalRadius':r['ActualMaxHorizontalRadius'],'ActualRobloxBoundsXYZ':r['ActualRobloxBoundsXYZ'],'ActualConnectedLeaves':r['ActualConnectedAllVisibleLeaves'],'NativeAssetId':None}
for p in sorted((R/'source').glob('*.py')):add(p)
for p in(q,v,contact,lineup,R/'README.md'):add(p)
manifest={'Schema':'TempestTideModernAquariumOptionalDecorSourceV1','VisualApprovedByRoot':True,'SourceOnly':True,'NativeVerified':False,'NoNativePublishOrPriceAuthority':True,'OptionalPaidFamilies':4,'ActualFreshGLBImports':8,'ActualRevisedSocketProofSHA256':sha(q),'ActualGroupedContactSHA256':sha(contact),'ExactCatalogPrices':d['PreservedOptionalPaidCatalogIDs'],'LegacyUnsafeSocketIDsRequireActualSameIDRelocationBeforeActivation':d['LegacyUnsafeSocketIDsRequireActualSameIDRelocationBeforeActivation'],'Families':families,'ActualFileAllowlist':[{'RelativePath':r,'SHA256':sha(R/r),'Bytes':(R/r).stat().st_size}for r in sorted(allow)]}
p=R/'MODERN_DECOR_ART_DELIVERY_MANIFEST.json';p.write_text(json.dumps(manifest,indent=2)+'\n');print('SEALED',len(allow),sha(p))
