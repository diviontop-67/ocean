"""Exact source-only modern aquarium shell geometry profile.
All coordinates x,z plot local, y vertical, existing revised 68x70 layout.
No gameplay, pricing, room or native changes here."""
import math,json,hashlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
PLAN=ROOT.parent/'aquarium_unified_plan/revised/reports'
LAYOUT_PATH=PLAN/'Unified_Aquarium_Audited_Loop_Candidate.json'
PIECES_PATH=PLAN/'Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
J=json.loads(LAYOUT_PATH.read_text());C=json.loads(PIECES_PATH.read_text())
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(LAYOUT_PATH)==C['ExactLayoutSHA256']=='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879'
assert sha(PIECES_PATH)=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
def smooth(t):
 t=min(1,max(0,t));return t*t*(3-2*t)
def roof(x,z):
 v=smooth((z+34)/29);q=smooth((z+5)/41)
 return 11.55+1.25*v+.15*q+(4.7+5.35*v-.40*q)*max(0,1-(abs(x)/34)**1.7)**1.22
B=J['ConstructionBays'];P=C['PieceRows'];W=C['WallSections'];D=J['Portals']
OWN_CATEGORIES={'OverheadFrameSection','RoofCladdingSection','IndividualStructuralPost','IndividualWallBeam','IndividualExteriorGlassPanel','IndividualOpaqueWallPanel','IndividualPortalFrame','IndividualSlidingDoorLeaf'}
OWN={k:v for k,v in P.items() if v['Category'] in OWN_CATEGORIES}
assert len(OWN)==327
# All adjacent roof meshes use identical global edge parameter samples, across
# T junctions and different bay widths. Include exact light mounts and broad
# roof color/crest boundaries. Source footprint edges never move.
def cuts(coords,step):
 a=sorted(set(round(v,8) for v in coords));out=[a[0]]
 for x,y in zip(a,a[1:]):
  n=max(1,math.ceil((y-x)/step));out.extend(round(x+(y-x)*i/n,8) for i in range(1,n+1))
 return out
def grid(low=False):
 xs=[-34,-32,-28,-4,-3,0,3,4,28,32,34]
 zs=[-34,-5,36]
 for b in B:
  x,z,X,Z=b['Rect'];xs.extend([x,X,(x+X)/2]);zs.extend([z,Z,(z+Z)/2])
 return cuts(xs,6.0 if low else 2.0),cuts(zs,7.1 if low else 2.5)
def subset(a,l,r):
 return sorted(set([l,r]+[v for v in a if l+1e-7<v<r-1e-7]))
def portal_closed_open(p,side):
 x,z=p['Center'];width=p['Width'];height=p.get('Height',6.4)
 s=-1 if side=='Left' else 1
 # door plane resides inside proposed wall strip, behind visible glass.
 n=-.115 if p['Axis']=='h' else .115
 if p['Id']=='Entry':n=.115
 loc=[x+s*width/4,.10,z+n] if p['Axis']=='h' else [x+n,.10,z+s*width/4]
 # The rear openings sit only four studs from the back facade. A lateral
 # slide would project beyond 68x70. Use high vertical slide into transom
 # for these two; same paid leaf ID and unchanged clear passage.
 delta=[0,height+.10,0] if p.get('RequiresBothWalkReady') else ([s*(width/2+.09),0,0] if p['Axis']=='h'else[0,0,s*(width/2+.09)])
 return loc,delta
FRAME_DROP=.32
FRAME_RAIL=.42
ROOF_THICK=.43
POST_WIDTH=.22
WALL_THICK=.16
GLASS_THICK=.105
HEADER_DROP=.38
PORTAL_CLEAR_OFFSET=.015
# Coarse proof of ideal roof minimum, exact sampled facets are checked after
# actual mesh construction. All authored roof supports reside above floor.
if __name__=='__main__':
 for n,r in J['Rooms'].items():
  x,z,X,Z=r['Rect'];mn=min(roof(x+(X-x)*i/80,z+(Z-z)*j/80) for i in range(81)for j in range(81))
  print(n,mn,mn-FRAME_DROP-r['RoofUndersideMin'])
  assert mn-FRAME_DROP>=r['RoofUndersideMin']
