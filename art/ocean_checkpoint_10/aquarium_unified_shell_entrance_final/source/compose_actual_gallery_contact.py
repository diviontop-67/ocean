"""One private visual contact of actual source render files, no new scene,
no fake screenshots. Original full-resolution views remain separate."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import json,hashlib
ROOT=Path(__file__).resolve().parents[1];P=ROOT/'previews';R=ROOT/'reports'
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
views=[('Exterior','Unified exterior · actual architecture source'),('Section','Six connected galleries · actual final cutaway')]
W=1920;H=840;canvas=Image.new('RGB',(W,H),'#102A3A');d=ImageDraw.Draw(canvas)
fonts=Path('/usr/share/fonts/truetype/dejavu')
font=ImageFont.truetype(str(fonts/'DejaVuSans-Bold.ttf'),31);small=ImageFont.truetype(str(fonts/'DejaVuSans.ttf'),20)
d.text((28,20),'AQUARIUM · Unified Modern Museum',font=font,fill='#EEF1E8')
d.text((32,62),'Actual Blender source renders · each permanent component separately purchased in the design',font=small,fill='#B9D3D9')
rows=[]
for i,(k,label)in enumerate(views):
 jp=R/f'ActualPreview_{k}.json';a=json.loads(jp.read_text());p=ROOT/a['RenderedPNGRelative'];assert sha(p)==a['RenderedPNGSHA256']
 im=Image.open(p).convert('RGB');im.thumbnail((914,670),Image.Resampling.LANCZOS);x=28+i*944;y=102
 canvas.paste(im,(x+(914-im.width)//2,y+(670-im.height)//2))
 d.text((x+8,788),label,font=small,fill='#EEF1E8')
 rows.append({'Stage':k,'SourcePNGRelative':str(p.relative_to(ROOT)),'SourcePNGSHA256':sha(p),'ActualShellSourceSHA256':a['ShellSourceSHA256']})
out=P/'UnifiedAquarium_Actual_ExteriorAndGalleryContact.png';canvas.save(out,optimize=True)
(R/'ActualCombinedGalleryContactProof.json').write_text(json.dumps({'ActualSourceRenderedViews':rows,'ContactPNGSHA256':sha(out),'NoNewGeometryOrNativeScreenshot':True},indent=2)+'\n')
print(out,sha(out))
