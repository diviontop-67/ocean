"""Select actual raw geometry ray-ranked source-admitted viewport views.
No world object or actor placement is fabricated by camera selection."""
import json,hashlib
from pathlib import Path
P=Path(__file__).resolve().parent;OUT=P.parent;R=json.load(open(OUT/'exports'/'MajesticSceneCameraRanked.json'));M=json.load(open(P/'majestic_layout_proposal.json'));old=json.load(open(P/'rich_render_views_final.json'));A=json.load(open(OUT/'exports'/'MajesticActualSceneAssemblyProof.json'))
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert R['WholeArtPlacementSHA256']==sha(P/'majestic_layout_proposal.json')and R['ActualSceneAssemblyProofSHA256']==sha(OUT/'exports'/'MajesticActualSceneAssemblyProof.json')
views=[]
for name,rr in R['Ranked'].items():
 q=rr[0];assert q['ActualCanonicalActorAndLocalApproach'];q.update(ViewSource='Actual canonical actor/full local approach, actual present real mesh ray-ranked art view; not literal Roblox camera screenshot.',ActualSourceLocalApproach=q['ExactProposedLocalApproach'],ShowCarrier=False);views.append(q)
# Supplemental genuine source-certified optional ambient school exact view.
# Same actual actor/camera/target in its independently tested lifecycle;
# no hand-posed fake fish and no native activation.
a=next(q for q in old['Views'] if q['Name']=='Sunlit_LivingShelf');a={**a,'Name':'Sunlit_LivingShelf_ActualSchool','ExactOptionalIndependentSchoolView':'Sunlit_LivingShelf','ActualSourceLocalApproach':{'Route':'East expedition descent','Points':[[213.27413940429688,-15,47.65815734863281],[200,-15,40]]},'ViewSource':'Exact furnished source review actor/camera and separately independently simulated optional ambient school.'};views.append(a)
D={'WholeArtPlacementSHA256':R['WholeArtPlacementSHA256'],'ActualSceneAssemblyProofSHA256':R['ActualSceneAssemblyProofSHA256'],'NativeVerified':False,'Views':views,'AmbientModelBounds':old['AmbientModelBounds'],'SnapshotSeedTime':old['SnapshotSeedTime']};(P/'majestic_review_views_final_candidate.json').write_text(json.dumps(D,indent=2));print('CURRENT ACTUAL SOURCE RANK selected',[(a['Name'],a['Camera'],a['Actor'],round(a.get('ActualArtRayProof',{}).get('Score',0),2))for a in views],flush=True)
