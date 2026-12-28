"""Actual earlier retained palm support audit, read-only prior GLB/source."""
from pathlib import Path
import sys,json,hashlib
import numpy as np
P=Path(__file__).resolve().parents[1];A=P.parent;B=A/'island_village_refit';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import fresh,bvh_from_tris,yhit
m=json.loads((A/'island_public_market_completion/reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json').read_text());f=B/'models/StormglassIslandBase.glb';t,nn,p=fresh(f);floor=t[(t[:,:,1].min(axis=1)>=-.005)&(t[:,:,1].max(axis=1)<=.0651)];tree=bvh_from_tris(floor);results=[]
for r in m['ActualGLBPlacements']:
 if r['Tag']!='NativePalm':continue
 x,y,z=r['PositionNormalizedRobloxXYZ'];h=yhit(tree,x,z,.085,-1);results.append({'OldExactNativeArtRoot':[x,y,z],'PreviousActualGroundYAtRoot':h,'ExistingRootHasActualGroundSupport':h is not None})
print('ACTUAL_OLD_PALM_SUPPORT',results)
(P/'reports'/'ACTUAL_PREEXISTING_PALM_GROUND_SUPPORT_AUDIT.json').write_text(json.dumps(results,indent=2)+'\n')
