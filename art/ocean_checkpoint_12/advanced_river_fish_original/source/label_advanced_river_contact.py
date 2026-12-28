"""Single true model contact: exact unscaled pixel crops from one actual
fresh render, compact row spacing and simple labels; no generated artwork."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import json,hashlib
R=Path(__file__).resolve().parents[1];p=R/'preview/AdvancedRiver7_Actual_Source_Raw.png';m=p.with_suffix('.json');data=json.loads(m.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();assert sha(p)==data['ExactActualRenderSHA256']
src=Image.open(p).convert('RGB');w,h=src.size;rows=data['ActualSevenModelRows'];groups=[rows[:4],rows[4:]];rects=[]
for group in groups:
 lo=max(0,min(r['ActualProjectedBoundsPixels'][1]for r in group)-25);hi=min(h,max(r['ActualProjectedBoundsPixels'][3]for r in group)+26);rects.append((0,lo,w,hi))
header=112;footer=52;rowgap=20;H=header+sum(y1-y0+footer for _,y0,_,y1 in rects)+rowgap
out=Image.new('RGB',(w,H),(8,22,32));d=ImageDraw.Draw(out)
B='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';F='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';title=ImageFont.truetype(B,46);label=ImageFont.truetype(B,31);small=ImageFont.truetype(F,23)
d.text((38,14),'ADVANCED RIVER • SEVEN DISTINCT FISH',font=title,fill=(244,242,231));d.text((41,68),'Actual original model renders • individually framed • 3 skinned LODs each • not Roblox Studio',font=small,fill=(163,196,203))
offset=header;layout=[]
for i,(rect,group)in enumerate(zip(rects,groups)):
 im=src.crop(rect);out.paste(im,(0,offset));layout.append({'ActualUnscaledSourceCropPixels':rect,'DestinationOriginPixels':[0,offset]})
 labelY=offset+im.height+8
 for row in group:
  x0,y0,x1,y1=row['ActualProjectedBoundsPixels'];name=row['DisplayName'];xx=(x0+x1)//2;textw=d.textbbox((0,0),name,font=label)[2];d.text((xx-textw//2,labelY),name,font=label,fill=(244,242,231))
 offset+=im.height+footer+(rowgap if i==0 else 0)
assert offset==H
outp=R/'preview/AdvancedRiver7_Actual_Contact.png';out.save(outp);outp.with_suffix('.json').write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'RawSourceRenderSHA256':sha(p),'ExactRawMetadataSHA256':sha(m),'OnlyLabelAndUnscaledSourceRowPixelComposition':True,'ExactSourceRowCropAndPlacement':layout,'ExactContactSHA256':sha(outp),'ActualSevenModelRows':rows},indent=2)+'\n');print('ADVANCED RIVER CONTACT',sha(outp))
