"""Create the isolated exact art transfer receipt; no shared repo/push."""
from pathlib import Path
import json,hashlib
P=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
floor=json.loads((P/'reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json').read_text())
fix=json.loads((P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json').read_text())
fproof=json.loads((P/'reports/UNIFIED_FLOOR_ACTUAL_GEOMETRY_PROOF.json').read_text())
iproof=json.loads((P/'reports/UNIFIED_INTERIOR_FIXTURES_ACTUAL_PROOF.json').read_text())
shell=json.loads((P/'reports/UNIFIED_LIGHT_ACTUAL_SHELL_FIT.json').read_text())
services=json.loads((P/'reports/UNIFIED_FINAL_SHELL_SERVICE_ATTACHMENT_PROOF.json').read_text())
assert floor['TotalPaidFloorPlacements']==160 and fix['ExactPieceCount']==47
assert fproof['BindingSHA256']==sha(P/'reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json')
assert iproof['BindingSHA256']==sha(P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json')
assert shell['FixtureBindingSHA256']==iproof['BindingSHA256']==services['FixtureBindingSHA256'] and shell['ActualShellSourceSHA256']==services['ActualShellSHA256']
files=[]
for key,row in floor['RawMeshes'].items():
 q=(P/row['Path']).resolve();assert sha(q)==row['SHA256']
 if row.get('HistoricalReused'):continue
 files.append(q)
 if not key.endswith('_LOD1'):files.append(q.with_suffix('.blend'))
for key,row in fix['RawMeshes'].items():
 q=P/row['RelativeFile'];assert sha(q)==row['SHA256'];files.append(q)
 if not key.endswith('_LOD1'):files.append(q.with_suffix('.blend'))
assert len(set(files))==228
files += [P/'UNIFIED_INTERIOR_ART_README.md']
files += [P/'source'/n for n in ('build_floor_extension.py','verify_unified_floor.py','build_interior_fixtures.py','verify_interior_fixtures.py','verify_light_actual_shell_fit.py','verify_actual_final_shell_services.py','render_fixture_review.py','seal_delivery.py')]
files += [P/'reports'/n for n in ('UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json','UNIFIED_FLOOR_ACTUAL_GEOMETRY_PROOF.json','UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json','UNIFIED_INTERIOR_FIXTURES_ACTUAL_PROOF.json','UNIFIED_LIGHT_ACTUAL_SHELL_FIT.json','UNIFIED_FINAL_SHELL_SERVICE_ATTACHMENT_PROOF.json')]
# Actual current raw model review only; exclude superseded partial lobby
# render whose service geometry belonged to the earlier draft binding.
v=P/'reports'/'UNIFIED_FIXTURE_ACTUAL_REVIEW_PROOF.json'
d=json.loads(v.read_text())
assert d['FixtureBindingSHA256']==iproof['BindingSHA256']
assert {r['Kind'] for r in d['Views']}=={'Header','Service','Lights','Signs'}
by={r['PieceId']:r for r in fix['Pieces']}
for row in d['Views']:
 q=P/row['RelativeFile'];assert sha(q)==row['SHA256']
 assert all(by[x['PieceId']]['NearSHA256']==x['RawSHA256']for x in row['ActualSources'])
 files.append(q)
files.append(v)
rows=[{'RelativeFile':str(q.relative_to(P)),'SHA256':sha(q),'Bytes':q.stat().st_size}for q in sorted(set(files))]
assert len(rows)==len(set(r['RelativeFile']for r in rows))
d={'Schema':'TempestTideUnifiedInteriorSourceArtDeliveryV1','SourceOnly':True,'NativeVerified':False,'NoGameplayOrPublication':True,'FinalVisualSystems':6,'Revision':'Root accepted final sculptural 6 light families, bold colored 6 gallery plaques, exact curved reception and build console, floor system and arrival identity; prior plain luminaire/sign variants historical and excluded.','ExactPaidPlacementCount':207,'NewReusableAssetFamilies':76,'NewRawGLBs':152,'EditableMasters':76,'HistoricalStarterPlacementsReused':30,
 'FullFloorActualChecks':fproof['Checks'],'FixtureActualChecks':iproof['Checks'],'ActualRoofTriangleFitSamples':shell['ActualFixtureTriangleSamples'],'ActualShellSHA256ForLatestFit':shell['ActualShellSourceSHA256'],
 'Files':rows}
(P/'UNIFIED_INTERIOR_SOURCE_DELIVERY_MANIFEST.json').write_text(json.dumps(d,indent=2)+'\n')
print('SEALED',len(rows),'files',sum(r['Bytes']for r in rows),'bytes',sha(P/'UNIFIED_INTERIOR_SOURCE_DELIVERY_MANIFEST.json'))
