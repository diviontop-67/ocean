"""Apply original scene full source art visual-clearance intervals to actual normal-flight camera candidates. No source gameplay changes."""
import json
from pathlib import Path
P=Path(__file__).resolve().parent
ns={'__file__':str(P/'plan_majestic_review_cameras.py')}
exec((P/'plan_majestic_review_cameras.py').read_text().split("hero={")[0],ns)
f=P/'colossal_scale_camera_source_candidates.json'
d=json.loads(f.read_text());clear=ns['clear'];segment=ns['segment'];a=[]
for q in d['ActualNativeShapedSourceCameraCandidates']:
 # Carrier actual visual hull reserve covers approved raw + camera separate clearance.
 # Route remains canonical tested and actual all-yaw gameplay hull is unchanged.
 if clear(q['Actor'],13.4,6.6)and clear(q['Camera'],.78,.78)and segment(q['Camera'],q['Focus'],.40,.40):a.append(q)
d['ActualConservativeVisualArtClearanceCandidates']=a;f.write_text(json.dumps(d,indent=2));print("actual full visual KRAKEN camera candidates",len(a),"of",len(d['ActualNativeShapedSourceCameraCandidates']))
