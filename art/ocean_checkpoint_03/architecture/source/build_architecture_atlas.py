"""Original deterministic broad-color stylized architectural PBR atlas."""
from pathlib import Path
import json, numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'textures';OUT.mkdir(exist_ok=True)
S=256; rng=np.random.default_rng(771642)
yy,xx=np.mgrid[0:S,0:S]/(S-1)
TILES=[
 ('sandstone',(180,151,107),.85,'sand'),('limestone',(191,187,164),.83,'limestone'),
 ('darkslate',(68,88,105),.87,'slate'),('patina',(69,126,124),.79,'stone'),
 ('wood',(101,73,47),.86,'wood'),('woodpale',(144,111,76),.86,'wood'),
 ('sand',(154,141,114),.93,'sand'),('moss',(84,116,63),.93,'moss'),
 ('root',(76,67,46),.92,'wood'),('basalt',(43,58,80),.84,'slate'),
 ('bluecrystal',(33,139,240),.23,'crystal'),('cyancrystal',(37,202,226),.22,'crystal'),
 ('violetcrystal',(124,92,198),.29,'crystal'),('coral',(218,106,122),.83,'coral'),
 ('seagreen',(80,157,113),.83,'moss'),('inlay',(74,164,184),.58,'stone')]
def noise(size):
 a=(rng.random((size,size))*255).astype(np.uint8)
 return np.asarray(Image.fromarray(a).resize((S,S),Image.Resampling.BICUBIC),dtype=float)/255-.5
def pack(arr,path): Image.fromarray(np.clip(arr,0,255).astype(np.uint8)).save(path,optimize=True)
base=np.zeros((S*4,S*4,3));normal=base.copy();rough=np.zeros((S*4,S*4));em=base.copy();mask=rough.copy()
for i,(name,color,r,kind) in enumerate(TILES):
 n=noise(8);n2=noise(30);n3=noise(90);macro=noise(3)
 if kind=='wood':
  flow=xx+.017*np.sin(yy*7.7+4*macro)+.011*n
  line=np.sin(flow*87+1.2*n2);height=.3*n+.13*line+.04*n3
  var=12*macro+5*n+3.7*line+1.7*n2
 elif kind=='sand':
  line=np.sin((yy+.035*n)*16+1.8*xx);height=.26*n+.055*n2+.065*line;var=16*macro+8*n+3*line+1.7*n2
 elif kind=='crystal':
  line=np.sin((xx*.56+yy*.91+.06*n)*20);height=.11*n+.035*line;var=14*macro+6*n+2.9*line
 elif kind=='slate':
  line=np.sin((yy+.03*n)*22+xx*.9);height=.32*n+.065*n2+.068*line;var=13*macro+9*n+2.3*line
 elif kind=='coral':
  height=.20*n+.09*n2;var=13*macro+6*n+2*n2
 else:
  height=.24*n+.07*n2+.025*n3;var=14*macro+6*n+2*n2
 dy,dx=np.gradient(height);normals=np.stack([-dx*2.8,-dy*2.8,np.ones_like(dx)],axis=2);normals/=np.linalg.norm(normals,axis=2,keepdims=True)
 tile=np.array(color)[None,None,:]+var[:,:,None];j,k=divmod(i,4);sl=(slice(j*S,(j+1)*S),slice(k*S,(k+1)*S))
 base[sl]=tile;normal[sl]=(normals*.5+.5)*255;rough[sl]=255*np.clip(r+.04*n+.012*n2,0,1)
 if kind=='crystal':
  weights=np.clip(.75+.18*(line*.5+.5)+.12*n,.64,1);em[sl]=np.array(color)[None,None,:]*weights[:,:,None];mask[sl]=weights*255
orm=np.stack([np.full_like(rough,255),rough,np.zeros_like(rough)],axis=2)
for key,array in [('BaseColor',base),('Normal',normal),('Roughness',rough),('ORM',orm),('Emissive',em),('RobloxEmissiveMask',mask),('Metalness',np.zeros_like(rough))]:
 file=OUT/f'ArchitectureAtlas_{key}.png';pack(array,file)
 small=np.asarray(Image.open(file).resize((512,512),Image.Resampling.LANCZOS),dtype=float)
 if key=='Normal':
  a=small/255*2-1;a/=np.maximum(1e-8,np.linalg.norm(a,axis=2,keepdims=True));small=(a*.5+.5)*255
 pack(small,OUT/f'ArchitectureAtlas512_{key}.png')
meta={'Resolution':1024,'LODResolution':512,'OriginalProcedural':True,'NormalConvention':'OpenGL +Y','MaterialTiles':{name:[i%4,i//4]for i,(name,*_)in enumerate(TILES)},'PublishedIds':None}
(OUT/'AtlasLayout.json').write_text(json.dumps(meta,indent=2)+'\n');print('ATLAS',len(TILES),'materials')
