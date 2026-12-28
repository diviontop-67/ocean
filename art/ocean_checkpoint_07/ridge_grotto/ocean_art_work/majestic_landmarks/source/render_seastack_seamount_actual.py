"""Genuine exact raw source previews, actual mesh/material depth/alpha.
No Studio or native art activation."""
from pathlib import Path
import sys,json
ROOT=Path(__file__).resolve().parents[1];S=ROOT.parents[1]
sys.path.insert(0,str(S/'ocean_art_work/aquarium_river_deep/source'))
from fast_render_actual import render
rows=[]
for key,views in [
 ('Habitat_SeaStackRidge_A',[
   ('Hero',(9,16,-49),(0,7.2,0),50,False),
   ('Opposite',(-24,16,42),(0,7.0,0),50,False)]),
 ('Habitat_SeamountGrotto_A',[
   ('Hero',(21,28,-66),(0,14,1),50,False),
   ('Recess',(2,9,-23),(1,6.5,1),68,True)])]:
 for tag,eye,target,fov,interior in views:
  rows.append(render(ROOT/'models'/(key+'.glb'),ROOT/'previews'/(key+'_'+tag+'_Actual.png'),eye,target,fov,interior))
(ROOT/'reports/SEA_STACK_SEAMOUNT_ACTUAL_RENDER_MANIFEST.json').write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'Rows':rows},indent=2)+'\n')
