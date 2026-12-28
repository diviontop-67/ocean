"""Original Tempest Tide classic-clothing UV atlases, source candidates only.
Face rectangles follow Roblox Creator Hub public classic clothing template.
No native content IDs, external textures, or marketplace publishing.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import hashlib,json
ROOT=Path(__file__).resolve().parent.parent
OUT=ROOT/'textures'
OUT.mkdir(exist_ok=True)
TORSO={'up':(231,8,128,64),'right':(165,74,64,128),'front':(231,74,128,128),'left':(361,74,64,128),'back':(427,74,128,128),'down':(231,204,128,64)}
RIGHT={'left':(19,355,64,128),'back':(85,355,64,128),'right':(151,355,64,128),'front':(217,355,64,128),'up':(217,289,64,64),'down':(217,485,64,64)}
LEFT={'front':(308,355,64,128),'left':(374,355,64,128),'back':(440,355,64,128),'right':(506,355,64,128),'up':(308,289,64,64),'down':(308,485,64,64)}
PALETTES={
'ResearchKeeper':dict(shirt='#e8dbc2',shade='#c7b79b',vest='#526555',vestshade='#3d4c42',edge='#293d35',metal='#e9c98c',accent='#86b7b0',pants='#384344',pantslight='#4e5a59',pantsdark='#283234',boot='#463726',sole='#241d18'),
'ServiceKeeper':dict(shirt='#527081',shade='#3b5668',vest='#956743',vestshade='#785037',edge='#4f3529',metal='#d6b27d',accent='#d6935b',pants='#625b4b',pantslight='#78705b',pantsdark='#4a453a',boot='#3d3632',sole='#26221f')}
def canvas(w,h,color=None):
 return Image.new('RGBA',(w,h),color if color else (0,0,0,0))
def face(atlas,coords,paint):
 x,y,w,h=coords; im=canvas(w,h);p=ImageDraw.Draw(im);paint(p,w,h);atlas.paste(im,(x,y))
def rect(d,b,c):d.rectangle(b,fill=c)
def line(d,points,c,width=1):d.line(points,fill=c,width=width)
def poly(d,points,c):d.polygon(points,fill=c)
def front_shirt(d,w,h,p,kind):
 rect(d,(0,0,w-1,h-1),p['shirt'])
 rect(d,(0,0,12,127),p['vestshade']);rect(d,(115,0,127,127),p['vestshade'])
 if kind=='ResearchKeeper':
  poly(d,[(13,0),(43,0),(64,40),(64,127),(13,127)],p['vest'])
  poly(d,[(85,0),(114,0),(114,127),(65,127),(65,40)],p['vest'])
  poly(d,[(44,0),(64,23),(84,0),(73,29),(64,40),(55,29)],p['shade'])
  line(d,[(43,0),(64,40),(85,0)],p['edge'],3)
  line(d,[(64,40),(64,126)],p['edge'],3)
  for y in (53,72,91,110):d.ellipse((61,y,67,y+6),fill=p['metal'])
  rect(d,(79,56,105,60),p['edge']);rect(d,(81,61,103,77),p['vestshade'])
  rect(d,(85,61,99,64),p['accent']);line(d,[(22,91),(44,91),(44,113),(22,113),(22,91)],p['edge'],2)
 else:
  poly(d,[(16,0),(29,0),(40,22),(38,40),(15,40)],p['vestshade'])
  poly(d,[(99,0),(112,0),(113,40),(90,40),(88,22)],p['vestshade'])
  rect(d,(12,36,115,127),p['vest']);rect(d,(12,36,115,41),p['edge'])
  for x in (22,101):d.ellipse((x-5,39,x+5,49),fill=p['metal'])
  rect(d,(36,69,91,102),p['vestshade']);rect(d,(36,69,91,73),p['edge']);line(d,[(63,74),(63,101)],p['edge'],2)
  rect(d,(45,66,51,83),p['accent']);rect(d,(74,64,83,80),p['metal'])
  line(d,[(17,116),(109,116)],p['edge'],2)
def shirt_face(d,w,h,p,kind,name):
 if name=='front':front_shirt(d,w,h,p,kind);return
 if name in ('up','down'):
  rect(d,(0,0,w-1,h-1),p['vestshade'] if name=='down' else p['shirt'])
  if name=='up':
   rect(d,(0,0,24,h-1),p['vestshade']);rect(d,(w-25,0,w-1,h-1),p['vestshade'])
  return
 rect(d,(0,0,w-1,h-1),p['vest'])
 if kind=='ResearchKeeper':
  rect(d,(0,0,w-1,5),p['shirt']);line(d,[(0,115),(w-1,115)],p['edge'],2)
  if name=='back':line(d,[(64,8),(64,114)],p['vestshade'],2)
 else:
  rect(d,(0,0,w-1,34),p['shirt']);rect(d,(0,35,w-1,39),p['edge'])
  if name=='back':
   poly(d,[(14,0),(26,0),(90,40),(73,40)],p['vestshade']);poly(d,[(102,0),(114,0),(55,40),(39,40)],p['vestshade'])
   line(d,[(0,87),(w-1,87)],p['vestshade'],2)
def sleeve(d,w,h,p,kind,name):
 rect(d,(0,0,w-1,h-1),p['shirt'])
 if name=='down':
  rect(d,(0,0,w-1,h-1),(0,0,0,0));return
 if name=='up':return
 rect(d,(0,h-29,w-1,h-18),p['shade']);line(d,[(0,h-30),(w-1,h-30)],p['edge'],2)
 rect(d,(0,h-17,w-1,h-1),(0,0,0,0))
 line(d,[(6,4),(6,h-31)],p['shade'],1)
 if name=='front' and kind=='ServiceKeeper':
  rect(d,(43,h-25,51,h-19),p['metal'])
def waist(d,w,h,p,kind,name):
 if name=='down':rect(d,(0,0,w-1,h-1),p['pantsdark']);return
 if name=='up':return
 rect(d,(0,h-24,w-1,h-1),p['pants'])
 rect(d,(0,h-24,w-1,h-19),p['boot'])
 if name=='front':
  rect(d,(w//2-9,h-25,w//2+9,h-17),p['metal']);rect(d,(w//2-5,h-23,w//2+5,h-19),p['edge'])
def trouser(d,w,h,p,kind,name):
 rect(d,(0,0,w-1,h-1),p['pants'])
 if name=='up':return
 if name=='down':rect(d,(0,0,w-1,h-1),p['sole']);return
 rect(d,(0,h-23,w-1,h-1),p['boot'])
 rect(d,(0,h-5,w-1,h-1),p['sole'])
 line(d,[(5,3),(5,h-24)],p['pantsdark'],2)
 if name=='front':
  line(d,[(12,7),(w-10,7)],p['pantslight'],2)
  if kind=='ServiceKeeper':
   rect(d,(17,41,48,66),p['pantsdark']);rect(d,(17,41,48,46),p['pantslight'])
  else:line(d,[(w//2,19),(w//2,95)],p['pantslight'],1)
 if name=='back':
  rect(d,(14,11,49,34),p['pantsdark']);line(d,[(17,16),(46,16)],p['pantslight'],1)
files=[]
for role,p in PALETTES.items():
 for piece in ['Shirt','Pants']:
  atlas=canvas(585,559)
  for n,r in TORSO.items():
   fn=shirt_face if piece=='Shirt' else waist
   face(atlas,r,lambda d,w,h,n=n:fn(d,w,h,p,role,n))
  for group in [RIGHT,LEFT]:
   for n,r in group.items():
    fn=sleeve if piece=='Shirt' else trouser
    face(atlas,r,lambda d,w,h,n=n:fn(d,w,h,p,role,n))
  path=OUT/(role+'_'+piece+'.png');atlas.save(path,optimize=True)
  mask=Image.new('1',atlas.size,0); dr=ImageDraw.Draw(mask)
  for x,y,w,h in list(TORSO.values())+list(RIGHT.values())+list(LEFT.values()):dr.rectangle((x,y,x+w-1,y+h-1),fill=1)
  for a,m in zip(atlas.getchannel('A').get_flattened_data(),mask.get_flattened_data()):
   assert not a or m
  with Image.open(path) as im:assert im.size==(585,559) and im.mode=='RGBA'
  files.append(dict(path=str(path.relative_to(ROOT)),role=role,kind=piece,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size,NativeVerified=False))
(ROOT/'WARDROBE_MANIFEST.json').write_text(json.dumps(dict(status='Original classic UV texture candidates, no live native IDs, native R6 avatar fitting pending',official_reference='https://create.roblox.com/docs/avatar/classic-clothing',files=files),indent=2)+'\n')
print('Created',len(files),'original 585x559 RGBA UV files; exact face-mask/format verified.')
