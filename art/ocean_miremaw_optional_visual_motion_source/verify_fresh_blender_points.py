#!/usr/bin/env python3
"""Compare actual fresh Blender evaluated vertex positions to decoded raw animation."""
import json, hashlib, numpy as np
from build_and_verify_idle_glide import P,read_bytes,setup_deform,decode_clip,eval_curve
A=np.load(P/'reports/FRESH_BLENDER_MOTION_RAW_POINTS.npz');rec=json.loads((P/'reports/FRESH_BLENDER_MOTION_READER_INTERMEDIATE.json').read_text()); total=0;mx=0
for row in rec['Rows']:
 t=row['Tier'];f=P/'raw'/f'Miremaw_OriginalVisual_{t}_OptionalIdleSlowGlide.glb';assert hashlib.sha256(f.read_bytes()).hexdigest()==row['DerivativeSHA256'];j,d=read_bytes(f.read_bytes());parts,df=setup_deform(j,d)
 for a in row['SelectedOptionalActions']:
  short='VisualIdleHover' if 'VisualIdleHover' in a['ActionName'] else 'VisualSlowGlide';cur=decode_clip(j,d,'Creature_Miremaw_A_'+short);m=0;n=0
  for fr in a['ActualFrames']:
   raw=df(*eval_curve(cur,fr/30));
   for o,r in zip(row['ActualMeshes'],raw):
    w=A[f'{t}_{short}_{fr}_{o["Name"]}'];e=r[:,[0,2,1]].copy();e[:,1]*=-1;assert w.shape==e.shape;err=float(np.max(np.linalg.norm(w-e,axis=1)));m=max(m,err);n+=len(w)
  assert m<2e-5;a['MaxActualBlenderSkinnedVertexPositionErrorStud']=m;a['TotalComparedVertexPositions']=n;total+=n;mx=max(mx,m)
rec['OriginalMeshAndRigPoseParity']=True;rec['NativeStudioVerified']=False;rec['GameplayActivated']=False;rec['TotalActualComparedVertexPositions']=total;rec['MaxActualVertexDeviationStud']=mx
(P/'reports/ACTUAL_FRESH_BLENDER_MIREMAW_OPTIONAL_MOTION_PARITY.json').write_text(json.dumps(rec,indent=2)+'\n');print('FRESH MOTION EXACT',total,mx)
