"""Fast C++ raster actual raw GLB source geometry and materials.
Real geometry, depth, shadow alpha, honest native limitations."""
from pathlib import Path
import subprocess,tempfile,struct,json,sys
from PIL import Image
import numpy as np
from raster_actual_rooms import read_glb,digest,ROOT,MODEL,PRE
BIN=ROOT/'reports/raster_mesh_cpu'
def render(file,out,eye,target,fov,interior=False,size=(1100,760),ss=2):
 first=digest(file);tri,nor,idx,materials=read_glb(file)
 m=np.array([np.concatenate([c,[a],e])for c,a,e in materials],np.float32)
 packed=np.ascontiguousarray(np.concatenate([tri.reshape(-1,9),nor.reshape(-1,9),m[idx]],axis=1),np.dtype('<f4'))
 with tempfile.TemporaryDirectory(dir=ROOT/'reports',prefix='mesh_preview_')as tmp:
  pin=Path(tmp)/'tri.bin';pout=Path(tmp)/'img.ppm';pin.write_bytes(struct.pack('<I',len(tri))+packed.tobytes())
  subprocess.run([str(BIN),str(pin),str(pout)]+[str(x)for x in (*eye,*target,fov,size[0]*ss,size[1]*ss,int(interior))],check=True)
  im=Image.open(pout);im=im.resize(size,Image.Resampling.LANCZOS);im.save(out)
 assert digest(file)==first
 row={'SourceGLB':file.name,'SHA256':first,'ActualSourceTriangles':len(tri),'Rendering':'Exact raw glTF source render, actual source geometry/materials; directional soft-shadow depth raster; no Studio/native material verification','Mode':'Interior'if interior else'Exterior','Image':out.name,'ImageSHA256':digest(out),'Resolution':size}
 print('ACTUAL',row,flush=True);return row
if __name__=='__main__':
 rows=[]
 for key in ('AquariumRoom_RiverGallery','AquariumRoom_DeepDome','AquariumLocked_RiverGallery','AquariumLocked_DeepDome'):
  side=-1 if'River'in key else 1
  eye=(side*39,28,-46)if'Room'in key else(side*35,30,-47);tar=(0,4.5,1)if'Room'in key else(0,0,2)
  rows.append(render(MODEL/(key+'.glb'),PRE/(key+'_Exterior_Actual.png'),eye,tar,48))
  if'Room'in key:rows.append(render(MODEL/(key+'.glb'),PRE/(key+'_Interior_Actual.png'),(side*-3.8,3.35,-17.4),(0,4.0,5.4),75,True))
 (ROOT/'reports/RIVER_DEEP_ACTUAL_RENDER_MANIFEST.json').write_text(json.dumps({'NativeVerified':False,'SourceOnly':True,'Rows':rows},indent=2)+'\n')
