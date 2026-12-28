"""Independent expected plot-local transform map solely for inspecting the
actual fully-purchased artist scene. 884 actual paid visual groups exactly
map the source catalog. No runtime/native binding or economy change."""
from pathlib import Path
import hashlib,json,struct,math
import numpy as np
P=Path(__file__).resolve().parent;A=P.parent;H=A/'aquarium_unified_shell_entrance_final';I=A/'aquarium_unified_interior';R=A/'aquarium_exhibits_modern';Q=A/'aquarium_unified_plan/revised/reports';get=lambda p:json.loads(Path(p).read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();plan=Q/'Unified_Aquarium_Granular_Purchase_Kit_Proposal.json';layout=Q/'Unified_Aquarium_Audited_Loop_Candidate.json';cat=get(plan);assert len(cat['PieceRows'])==884 and cat['ExactLayoutSHA256']==sha(layout);rows={}
def mat(n):
 if 'matrix'in n:return np.array(n['matrix'],float).reshape(4,4).T
 x,y,z,w=n.get('rotation',[0,0,0,1]);r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
 m=np.eye(4);m[:3,:3]=r@np.diag(n.get('scale',[1,1,1]));m[:3,3]=n.get('translation',[0,0,0]);return m
def trs(p,y,s=1):
 a=math.radians(y);M=np.array([[math.cos(a)*s,0,math.sin(a)*s,p[0]],[0,s,0,p[1]],[-math.sin(a)*s,0,math.cos(a)*s,p[2]],[0,0,0,1.]])
 return M
def add(id,f,h,m,kind,rec={}):
 assert id in cat['PieceRows'] and id not in rows and f.is_file()and sha(f)==h,(id,f);rows[id]={'PieceId':id,'Kind':kind,'ExactRawSourcePath':str(f.relative_to(A)),'ExactRawSHA256':h,'ExactPlotLocalNativeXYZMatrix':np.array(m).tolist(),**rec}
# Actual approved open portal model proof captures exact source artist
# transforms, including all moving leaves' documented OPEN positions.
sh=H/'reports/UNIFIED_SHELL_Near_ACTUAL_MODEL_LEDGER.json';sd=get(sh);sf=H/'delivery/UnifiedModernAquariumShell_AssemblyProofOnly.glb';b=sf.read_bytes();j=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);snode={}
def visit(i,W):
 n=j['nodes'][i];M=W@mat(n);id=n.get('extras',{}).get('PieceId')
 if id:assert id not in snode and 'mesh'in n;snode[id]=(n,M)
 for k in n.get('children',[]):visit(k,M)
for i in j['scenes'][j.get('scene',0)]['nodes']:visit(i,np.eye(4))
assert set(snode)==set(sd['Rows'])and len(snode)==327
for id,r in sd['Rows'].items():
 n,m=snode[id];assert n['name']==r['AssetKey'];add(id,H/r['RelativeRawPath'],r['RawSHA256'],m,'ActualShellOpenArtistPose',{'ExactSourceShellCategory':r['Category'],'SourceRawTriangles':r['SourceTriangles']})
fb=I/'reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json';fd=get(fb);assert fd['LayoutSHA256']==sha(layout)
for r in fd['Pieces']:
 a=fd['RawMeshes'][r['NearAssetKey']];f=(I/a['Path']).resolve();add(r['PieceId'],f,r['NearSHA256'],trs(r['PlacementPlotLocalXYZ'],r['YawDegrees'],r['Scale']),'ActualIndividuallyPaidFloor',{'RectXZ':r['RectXZ'],'FloorCategory':r['Category'],'SourceRawTriangles':a['AuthorTriangles']})
ib=I/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';it=get(ib);assert it['LayoutSHA256']==sha(layout)
for r in it['Pieces']:
 a=it['RawMeshes'][r['NearAssetKey']];f=(I/a['RelativeFile']).resolve();add(r['PieceId'],f,r['NearSHA256'],trs(r['PlacementPlotLocalXYZ'],r['YawDegrees'],r['Scale']),'ActualIndividuallyPaidFixture',{'SourceRawTriangles':a['Triangles']})
fs=[R/'starter_a_clear_view_revision/STARTERA_ARTIST_MANIFEST.json']+sorted((R/'modular_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'))+sorted((R/'late_gallery_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'));fs=[f for f in fs if f.parent.name!='TankApexA']+[R/'apex_semicircular_expansion/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'];assert len(fs)==10;tankMan=[]
for f in fs:
 d=get(f);root=f.parent if d['TankId']=='TankStarterA'else f.parents[2];M=trs(d['TankOriginPlotXYZ'],d['TankYaw']);tankMan.append({'TankId':d['TankId'],'ExactManifestSHA256':sha(f)})
 for id,r in d['Near']['Pieces'].items():add(id,root/r['File'],r['SHA256'],M,'ActualIndividuallyPaidExhibitPart',{'ExactTankId':d['TankId'],'SourceRawTriangles':r['Triangles']})
assert set(rows)==set(cat['PieceRows'])
counts={k:sum(v['Kind']==k for v in rows.values())for k in set(v['Kind']for v in rows.values())};assert sorted(counts.values())==[47,160,327,350]
out={'Schema':'ActualArtist884ExpectedRawPlotPlacementWitnessV1','ExactSourceCatalogSHA256':sha(plan),'ExactSourceLayoutSHA256':sha(layout),'ExactActualApprovedShellRawSHA256':sha(sf),'ExactShellLedgerSHA256':sha(sh),'ExactFloorBindingSHA256':sha(fb),'ExactFixtureBindingSHA256':sha(ib),'ExactAllTenTankManifestHashes':tankMan,'ActualExpectedGroupsByFamily':counts,'ExactExpectedPaidGroupCount':884,'ExpectedRows':rows,'NoNativeOrEconomyActivation':True}
f=P/'EXPECTED_EXPANDED_APEX_884_ARTIST_SOURCE_PLACEMENTS.json';f.write_text(json.dumps(out,indent=2)+'\n');print('EXPECTED_ACTUAL_884',counts,sha(f))
