"""Actual independent geometry-only fresh reimport (separate from renders)."""
from pathlib import Path
import sys,json
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P))
from verify_render_aquarium_decor import import_asset
ROOT=P.parent;rows=[]
for path in sorted((ROOT/'models').glob('*/*.glb')):
 proof,models=import_asset(path);rows.append(proof)
 print('ACTUAL GEOMETRY VERIFIED',proof['Key'],proof['Triangles'],proof['Radius'],flush=True)
assert len(rows)==8
(ROOT/'ACTUAL_DECOR_REIMPORT_GEOMETRY.json').write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'Rows':rows},indent=2)+'\n')
