from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import hashlib,json
R=Path(__file__).resolve().parents[1]
pairs=[('SunkenTerrace','SUNKEN TERRACE'),('RootmazeMonolith','ROOTMAZE MONOLITH'),('SaltglassShrine','DROWNED SHRINE'),('SunkenSkiff','SUNKEN SKIFF'),('DeepGeode','LUMINOUS GEODE'),('FallenStela','FALLEN STELA'),('BrokenPedestal','BROKEN PEDESTAL')]
raw=json.loads((R/'architecture_binary_report.json').read_text())['Models']
font='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';sub='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
canvas=Image.new('RGB',(1800,930),(8,20,30));d=ImageDraw.Draw(canvas)
d.text((40,24),'TEMPEST TIDE  |  UNDERSEA LANDMARKS',font=ImageFont.truetype(font,35),fill=(222,240,250))
d.text((42,70),'Actual Blender renders  •  original models  •  proposed locations, not in-engine screenshots',font=ImageFont.truetype(sub,20),fill=(137,183,198))
for i,(name,label)in enumerate(pairs):
 key='Landmark_'+name+'_A';im=Image.open(R/'previews'/(key+'_Hero.png')).convert('RGB');im.thumbnail((420,305),Image.Resampling.LANCZOS)
 col=i%4;row=i//4;x=24+col*444;y=116+row*395
 canvas.paste(im,(x+(430-im.width)//2,y+7));d.rectangle((x,y,x+430,y+378),outline=(45,78,92),width=2)
 d.text((x+12,y+327),label,font=ImageFont.truetype(font,17),fill=(223,242,243))
 d.text((x+12,y+352),f"{raw[key]['Triangles']:,} / {raw[key+'_LOD1']['Triangles']:,} tris",font=ImageFont.truetype(sub,16),fill=(109,192,212))
canvas.save(R/'previews/Final_Architecture_Hero_Atlas.jpg',quality=92)
files=sorted([p for p in R.glob('*.json') if p.is_file()]+[R/'README.md']+
 [p for p in (R/'models').iterdir()if p.suffix in ('.glb','.blend','.json')]+
 [p for p in (R/'textures').iterdir()if p.suffix in ('.png','.json')]+
 [p for p in (R/'source').iterdir()if p.suffix in ('.py','.luau')]+
 list((R/'previews').glob('*_Hero.png'))+[R/'previews/Final_Architecture_Hero_Atlas.jpg'])
assert len(list((R/'models').glob('*.glb')))==14 and len(list((R/'previews').glob('*_Hero.png')))==7
names=[str(p.relative_to(R))for p in files]
(R/'CANONICAL_FILES.txt').write_text('\n'.join(names)+'\n')
(R/'SHA256SUMS.txt').write_text('\n'.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+n for p,n in zip(files,names))+'\n')
print(len(files),'canonical files',sum(p.stat().st_size for p in files),'bytes')
