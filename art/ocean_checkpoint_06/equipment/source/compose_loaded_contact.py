from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
OUT=Path(__file__).resolve().parent.parent
p=OUT/'delivery'/'loaded_previews';images=[('GUPPY_01','Bubble + Bubble'),('MANTA_02','Sonic + Bubble'),('TORTOISE_03','Tether + Sonic'),('KRAKEN_04','Arc + Arc')]
w,h=740,570
im=Image.new('RGB',(2*w+36,2*h+96),'#102630');d=ImageDraw.Draw(im)
bold=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',31);small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',22);top=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',36)
d.text((22,18),'ACTUAL FANTASY COSMETIC DUAL-SLOT ART FIT',font=top,fill='#dcecf0');d.text((22,60),'Actual original meshes, exact existing slot origins, visual-only preview — not Studio',font=small,fill='#a1c5cf')
for i,(n,label)in enumerate(images):
 x=18+(i%2)*w;y=96+(i//2)*h
 a=Image.open(p/(n+'_ActualLoaded_Render.png')).convert('RGB');a.thumbnail((w-16,h-54),Image.Resampling.LANCZOS);im.paste(a,(x+(w-a.width)//2,y))
 d.text((x+12,y+h-50),n.replace('_','-')+'  •  '+label,font=bold,fill='#dcecf0')
im.save(OUT/'delivery'/'Actual_Equipment_Installed_Contact.png',optimize=True)
