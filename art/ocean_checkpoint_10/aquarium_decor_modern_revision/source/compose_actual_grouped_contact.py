from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
import json,hashlib
D=Path(__file__).resolve().parents[1];p=D/'previews/ModernAquariumDecor_ActualRawLineup.png';im=Image.open(p).convert('RGB')
W=1750;H=785;out=Image.new('RGB',(W,H),'#112C3A');out.paste(im,(0,45));d=ImageDraw.Draw(out)
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',27);small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18)
d.text((25,8),'AQUARIUM  ·  OPTIONAL PAID DECOR',font=font,fill='#E9EEE7')
names=[('GLOW LAMP','Actual emissive marine floor sculpture'),('VIEWING BENCH','Sculpted modern wave seat · visual only'),('REEF CORAL','Original pink/amber plate & branch sculpture'),('RIVER PLANT','Lush broadleaf ceramic arrangement')]
for i,(n,s)in enumerate(names):
 x=18+i*438;d.text((x,708),n,font=font,fill='#EEF4EF');d.text((x,745),s,font=small,fill='#B5D6D5')
outp=D/'previews/ModernAquariumDecor_Actual_GroupedContact.png';out.save(outp,optimize=True)
r=json.load(open(D/'reports/ACTUAL_RAW_DECOR_RENDER_PROOF.json'));r['GroupedContactSHA256']=hashlib.sha256(outp.read_bytes()).hexdigest();r['GroupedContactActualOrderLeftToRight']=['Decor_GlowLamp','Decor_ViewingBench','Decor_ReefCoral','Decor_RiverPlant'];(D/'reports/ACTUAL_RAW_DECOR_RENDER_PROOF.json').write_text(json.dumps(r,indent=2)+'\n')
