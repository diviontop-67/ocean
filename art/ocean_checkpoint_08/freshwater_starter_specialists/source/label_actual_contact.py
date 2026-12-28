"""Label/crop only existing rendered GLB pixels. No generated fish imagery."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import json
P=Path(__file__).resolve().parents[1];R=P/'previews';doc=json.loads((P/'reports/STARTER_SPECIALIST_PREVIEW_ORIGINS.json').read_text());im=Image.open(R/'StarterSpecialists_ActualRawContact.png').convert('RGB');W,H=im.size;ow=doc['Camera']['OrthographicWidth'];assert (W,H)==(1600,1140)
FONT='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=ImageFont.truetype(FONT,32);small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',17);title=ImageFont.truetype(FONT,38)
names=['Glass Catfish','Anchor Catfish','Hillstream Loach','Goldfish','Koi'];w=760;h=400
canvas=Image.new('RGB',(2*w+108,3*(h+66)+160),(14,34,44));draw=ImageDraw.Draw(canvas);draw.text((54,23),'Freshwater starter collection',font=title,fill=(236,246,248));draw.text((56,73),'Actual procedural 3D models • original geometry • normalized presentation sizes',font=small,fill=(180,208,219))
for i,(name,r)in enumerate(zip(names,doc['Rows'])):
 x,y=r['GridCenterXY'];cx=round(W/2+x*W/ow);cy=round(H/2-y*W/ow);x0=max(0,min(W-w,cx-w//2));y0,y1=([(0,385),(0,385),(390,790),(390,790),(810,H)])[i];crop0=im.crop((x0,y0,x0+w,y1));crop=Image.new("RGB",(w,h),im.getpixel((10,10)));crop.paste(crop0,(0,(h-crop0.height)//2));
 # All actual rendered body pixels preserved unaltered, no rescaling.
 card=Image.new('RGB',(w,h+66),(24,47,58));card.paste(crop,(0,0));dr=ImageDraw.Draw(card);b=dr.textbbox((0,0),name,font=f);dr.text(((w-(b[2]-b[0]))/2,h+14),name,font=f,fill=(239,249,251));card.save(R/('Actual_'+name.replace(' ','')+'.png'))
 loc=(54+(i%2)*(w+0),114+(i//2)*(h+66));loc=(54+w//2,loc[1])if i==4 else loc;canvas.paste(card,loc)
draw=ImageDraw.Draw(canvas);draw.text((54,canvas.height-35),'Blender reimport of actual exported near GLBs • not Roblox Studio footage',font=small,fill=(169,199,211));canvas.save(R/'StarterSpecialists_ActualContact.png')
