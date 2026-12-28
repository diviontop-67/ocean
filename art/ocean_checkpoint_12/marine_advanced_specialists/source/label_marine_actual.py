"""Conservative display derivative: real rendered pixels plus labels only.
Source exact raw image retained; no generative changes."""
import json,hashlib
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageFilter
P=Path(__file__).resolve().parents[1];R=P/'previews';src=R/'MarineAdvanced_ActualRawContact.png';out=R/'MarineAdvanced_ActualLabeledContact.png';im=Image.open(src).convert('RGB')
# Native renderer lacks OIDN. Mild median noise reduction only, no added geometry.
im=im.filter(ImageFilter.MedianFilter(3));d=ImageDraw.Draw(im)
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',27)
sm=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',21)
for text,x,y in [('Hammerhead Shark',367,348),('Leopard Shark',1073,348),('Manta Ray',367,701),('Bluefin Tuna',1073,701),('Barracuda',367,1040),('Grouper',1073,1040),('Seahorse',720,1350)]:
 box=d.textbbox((0,0),text,font=font);d.text((x-(box[2]-box[0])*.5,y),text,fill=(232,245,250),font=font)
d.text((30,28),'MARINE COLLECTION  •  7 ORIGINAL MODEL FAMILIES',font=sm,fill=(140,200,217));d.text((30,1402),'Actual Blender source render  •  Review scales differ  •  Not native Studio',font=sm,fill=(156,195,205))
im.save(out,optimize=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
(P/'reports'/'MarineAdvanced_ActualLabeledContactProof.json').write_text(json.dumps({'ActualRawRenderSHA256':sha(src),'LabeledContactSHA256':sha(out),'PixelOperation':'Non-generative 3px median noise removal and added typography only; original true source geometry render retained','NativeStudioVerified':False},indent=2)+'\n')
print(out.name,sha(out))
