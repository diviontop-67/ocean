"""Exact source raw GLB candidate envelopes; no active scene change."""
from pathlib import Path
import sys,json,hashlib,math,numpy as np
ROOT=Path(__file__).resolve().parents[1];D=ROOT/'ocean_art_work/majestic_landmarks';O=ROOT/'ocean_import_readiness'
sys.path.insert(0,str(ROOT/'ocean_art_work/aquarium_river_deep/source'))
from raster_actual_rooms import read_glb,digest
M=json.load(open(D/'reports/SEA_STACK_SEAMOUNT_ART_MANIFEST.json'))
positions={'Habitat_SeaStackRidge_A':([40,-26.96,183],-165,'SunlitShelf',['Court_07_Part1']),'Habitat_SeamountGrotto_A':([-57,-124.96,552],-50,'DeepGrotto',[])}
rows=[]
for k,(pos,yaw,zone,replaced)in positions.items():
 a=math.radians(yaw);R=np.array([[math.cos(a),0,math.sin(a)],[0,1,0],[-math.sin(a),0,math.cos(a)]])
 variants=[];allv=[]
 for x in M['Rows']:
  if x['Key']!=k:continue
  f=D/'models'/x['File'];assert digest(f)==x['SHA256'];tri,nor,ids,material=read_glb(f);v=tri.reshape(-1,3);allv.append(v)
  assert np.max(abs(np.array([v.min(0),v.max(0)])-np.array(x['Bounds'])))<.001
  w=v@R.T+pos;variants.append({'Tier':x['Tier'],'SHA256':x['SHA256'],'ActualWorldAABB':[w.min(0).tolist(),w.max(0).tolist()],'LocalAABB':[v.min(0).tolist(),v.max(0).tolist()],'ActualTriangleCount':len(tri)})
 v=np.concatenate(allv);lo=v.min(0);hi=v.max(0)
 c=np.array([[x,y,z]for x in[lo[0],hi[0]]for y in[lo[1],hi[1]]for z in[lo[2],hi[2]]]);world=c@R.T+pos
 rows.append({'Id':k,'Position':pos,'YawDeg':yaw,'Scale':1,'Zone':zone,'ProspectiveReplacementOnly':replaced,'LocalBounds':[lo.tolist(),hi.tolist()],'WorldOBBVertices':world.tolist(),'WorldOBBBroadAABB':[world.min(0).tolist(),world.max(0).tolist()],'ActualSourceVariants':variants,'NativeVerified':False})
result={'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'ExactCurrentArtManifestSHA256':digest(D/'reports/SEA_STACK_SEAMOUNT_ART_MANIFEST.json'),'ProspectiveOnly':True,'Candidates':rows}
f=O/'SeaStackSeamountCandidateGeometry.json';f.write_text(json.dumps(result,indent=2)+'\n');print(digest(f))
