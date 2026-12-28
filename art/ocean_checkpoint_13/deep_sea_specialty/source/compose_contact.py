"""One labeled group from the actual Blender contact, with fixed non-generative
noise cleanup; no generated animal pixels or relative-size claim."""
from pathlib import Path
import subprocess,json,hashlib,struct
from PIL import Image,ImageDraw,ImageFont
R=Path(__file__).resolve().parents[1];p=R/'reports/ACTUAL_DEEP_WATER_SIX_CONTACT_SOURCE_PROOF.json';d=json.loads(p.read_text());source=R/d['RawContactImageRelative']
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(source)==d['RawContactImageSHA256']
tmp=R/'previews/.Actual_Denoise_Work.png';f='format=gbrp,nlmeans=s=4:p=5:r=11,format=rgb24'
subprocess.run(['ffmpeg','-y','-v','error','-threads','1','-filter_threads','1','-i',str(source),'-vf',f,'-frames:v','1','-map_metadata','-1',str(tmp)],check=True)
raw=Image.open(tmp).convert('RGB');tmp.unlink();assert raw.size==tuple(d['ActualResolution'])
W,H=1750,1224;out=Image.new('RGB',(W,H),'#0D2638');draw=ImageDraw.Draw(out)
fd=Path('/usr/share/fonts/truetype/dejavu');title=ImageFont.truetype(str(fd/'DejaVuSans-Bold.ttf'),46);medium=ImageFont.truetype(str(fd/'DejaVuSans-Bold.ttf'),30);small=ImageFont.truetype(str(fd/'DejaVuSans.ttf'),20)
draw.text((36,18),'DEEP WATER FISH',font=title,fill='#ECF5F3');draw.text((38,77),'Six original 3D models · actual imported source artwork · scaled individually for inspection',font=small,fill='#A8D3D6')
# Each cell is the actual rendered model's geometry crop. No artificial
# silhouette or edit except bounded source crop and uniform image scale.
names=[]
for i,r in enumerate(d['ActualFreshNearRawModels']):
 x=38+(i%3)*565;y=126+(i//3)*527
 b=r['ActualProjectedBoundingBoxPixels'];crop=raw.crop((max(0,b[0]-13),max(0,b[1]-13),min(raw.width,b[2]+13),min(raw.height,b[3]+13)))
 # Preserve rectangular source background in each actual render panel.
 card=Image.new('RGB',(540,455),raw.getpixel((1,1)));crop.thumbnail((515,440),Image.Resampling.LANCZOS);card.paste(crop,((540-crop.width)//2,(455-crop.height)//2))
 out.paste(card,(x,y));name=r['DisplayName'];names.append(name)
 tw=draw.textbbox((0,0),name,font=medium);tx=x+(540-(tw[2]-tw[0]))//2;draw.text((tx,y+468),name,font=medium,fill='#E9F1EC')
 sci=r['ScientificName'];sw=draw.textbbox((0,0),sci,font=small);draw.text((x+(540-(sw[2]-sw[0]))//2,y+504),sci,font=small,fill='#A9C4C8')
 # Validate all label bounding boxes and source card containment.
 assert x+540<=W and y+520<=H
q=R/'previews/DeepWaterSix_ActualGroupedContact.png';out.save(q,optimize=True)
for path in (source,q):
 b=path.read_bytes();i=8;types=[]
 while i<len(b):n,t=struct.unpack_from('>I4s',b,i);types.append(t);i+=n+12
 assert i==len(b)and not set(types)&{b'tEXt',b'zTXt',b'iTXt',b'eXIf',b'tIME'}
(R/'reports/ACTUAL_DEEP_WATER_SIX_GROUPED_CONTACT_PROOF.json').write_text(json.dumps({'SourceRawActualRenderSHA256':sha(source),'ActualSourceContactProofSHA256':sha(p),'GroupedContactSHA256':sha(q),'OriginalSixActualSpecies':names,'NonGenerativeNoiseFilter':f,'NoNativeScreenshotOrSizeOrSpawnClaim':True},indent=2)+'\n')
print(q,sha(q))
