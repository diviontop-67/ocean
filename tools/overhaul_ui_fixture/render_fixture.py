#!/usr/bin/env python3
"""Rasterize actual production GUI node tree from render_fixture.luau.
No invented screen layout; background is simple illustrative context, and
fonts are an installed geometric sans approximation of Roblox Gotham.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageFilter
import json,math,random,os
import numpy as np
ROOT=Path(__file__).resolve().parents[2]
OUT=Path(os.environ.get('TT_UI_FIXTURE_DIR') or ROOT/'_tmp_ui_preview').resolve()
D=json.loads((OUT/'widget_fixture.json').read_text())
FONT='/usr/share/fonts/truetype/artifacts/jost/Jost_400Regular.ttf'
BOLD='/usr/share/fonts/truetype/artifacts/jost/Jost_700Bold.ttf'
if not Path(FONT).exists():FONT='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';BOLD='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def font(size,bold=False):return ImageFont.truetype(BOLD if bold else FONT,max(7,round(size)))
def rgb(c):return tuple(max(0,min(255,round(a*255))) for a in c)
def prop(n,c):return next((v for v in n.get('Children',[]) if isinstance(v,dict) and v['ClassName']==c),{})
def children(n):return [v for v in n.get('Children',[]) if isinstance(v,dict)]
def rect_from(n,r):
 x,y,w,h=r;sz=n.get('Size',[0,100,0,100]);pos=n.get('Position',[0,0,0,0]);a=n.get('AnchorPoint',[0,0]);nw=sz[0]*w+sz[1];nh=sz[2]*h+sz[3]
 constraint=prop(n,'UIAspectRatioConstraint')
 if constraint and constraint.get('AspectRatio',0)>0:
  ratio=constraint['AspectRatio'];fitw=min(nw,nh*ratio);fith=min(nh,nw/ratio);nw,nh=fitw,fith
 return (x+pos[0]*w+pos[1]-a[0]*nw,y+pos[2]*h+pos[3]-a[1]*nh,nw,nh)
def intersection(a,b):
 x=max(a[0],b[0]);y=max(a[1],b[1]);r=min(a[0]+a[2],b[0]+b[2]);bot=min(a[1]+a[3],b[1]+b[3]);return (x,y,max(0,r-x),max(0,bot-y))
def collect(root,size,device_edges=False):
 nodes=[];counter=0;gui={'Frame','TextLabel','TextButton','TextBox','ScrollingFrame','ViewportFrame','ImageLabel','ImageButton'}
 def rotate_point(x,y,angle):
  a=math.radians(angle);c=math.cos(a);s=math.sin(a);return c*x-s*y,s*x+c*y
 def walk(n,parent,clip,vis,override=None,inherited_rot=0,offset=(0,0)):
  nonlocal counter
  if not n.get('Visible',True) or not n.get('Enabled',True) or not vis:return
  klass=n['ClassName'];r=override or (parent if klass=='ScreenGui' else rect_from(n,parent))
  x,y,w,h=r;cx,cy=x+w/2,y+h/2
  rx,ry=rotate_point(cx,cy,inherited_rot);rx+=offset[0];ry+=offset[1]
  # Ancestor Rotation rotates child centers around that ancestor's pivot,
  # not just the child's bitmap. Keep logical unrotated bounds for layout.
  visual=(rx-w/2,ry-h/2,w,h);angle=inherited_rot+n.get('Rotation',0)
  ux,uy=rotate_point(cx,cy,angle);child_offset=(rx-ux,ry-uy)
  if klass in gui and w>0 and h>0:
   counter+=1;nodes.append((n.get('ZIndex',1),counter,n,visual,clip,inherited_rot))
  elif klass!='ScreenGui':return
  a=math.radians(angle);cw=abs(math.cos(a))*w+abs(math.sin(a))*h;ch=abs(math.sin(a))*w+abs(math.cos(a))*h
  nc=intersection(clip,(rx-cw/2,ry-ch/2,cw,ch)) if n.get('ClipsDescendants') else clip
  layouts=prop(n,'UIListLayout');padding=prop(n,'UIPadding')
  if layouts:
   x,y,w,h=r
   def ud(key,axis):v=padding.get(key,[0,0]);return v[0]*axis+v[1]
   pl,pr,pt,pb=ud('PaddingLeft',w),ud('PaddingRight',w),ud('PaddingTop',h),ud('PaddingBottom',h)
   gapd=layouts.get('Padding',[0,0]);gap=gapd[0]*h+gapd[1];avail=(x+pl,y+pt,w-pl-pr,h-pt-pb);curr=avail[1]-n.get('CanvasPosition',[0,0])[1]
   kids=sorted([c for c in children(n) if c['ClassName'] in gui],key=lambda z:z.get('LayoutOrder',0))
   for ch in kids:
    _,_,cw,chh=rect_from(ch,avail);cr=(avail[0],curr,cw,chh);walk(ch,avail,nc,True,cr,angle,child_offset);curr+=chh+gap
  else:
   for ch in children(n):
    if ch['ClassName'] in gui:walk(ch,r,nc,True,None,angle,child_offset)
 walk(root,(0,0,*size) if device_edges else (4,36,size[0]-8,size[1]-48),(0,0,*size),True)
 return sorted(nodes,key=lambda z:(z[0],z[1]))
def background(w,h,aquarium=False):
 # Deliberately illustrative backdrop, not in-game screenshot.
 rng=random.Random(37);ys=np.linspace(0,1,h)[:,None];xs=np.linspace(-1,1,w)[None,:]
 if aquarium:
  top=np.array([117,201,193]);bot=np.array([34,94,100]);arr=np.tile((top[None,:]*(1-ys)+bot[None,:]*ys)[:,None,:],(1,w,1))
 else:
  top=np.array([30,142,157]);bot=np.array([7,45,66]);arr=np.tile((top[None,:]*(1-ys)+bot[None,:]*ys)[:,None,:],(1,w,1));depth=np.exp(-(((xs+.3)**2)*6))*((1-ys)**2)*30;arr+=depth[:,:,None]*np.array([.65,.97,.95])
 im=Image.fromarray(np.uint8(np.clip(arr,0,255))).convert('RGBA');d=ImageDraw.Draw(im,'RGBA')
 if aquarium:
  d.polygon([(0,h*.62),(w,h*.62),(w,h),(0,h)],fill=(49,94,95,210));d.line([(0,h*.62),(w,h*.62)],fill=(182,226,211,190),width=3)
  for k in range(3):
   cx=(k+.5)*w/3;tw=w*.24;th=h*.28;topa=h*.35
   d.rounded_rectangle((cx-tw/2,topa,cx+tw/2,topa+th),radius=13,fill=(72,163,170,170),outline=(195,241,223,170),width=3)
   d.rectangle((cx-tw/2,topa+th*.94,cx+tw/2,topa+th*1.28),fill=(35,95,108,255))
   for j in range(5):
    px=cx+rng.uniform(-.38,.38)*tw;py=topa+rng.uniform(.15,.8)*th;rw=max(5,tw*.055);d.ellipse((px-rw,py-rw*.45,px+rw,py+rw*.45),fill=(245,207,112,215));d.polygon([(px-rw,py),(px-1.6*rw,py-rw*.45),(px-1.6*rw,py+rw*.45)],fill=(245,207,112,215))
 else:
  beam=Image.new('RGBA',(w,h));b=ImageDraw.Draw(beam)
  for k in range(9):
   xx=rng.uniform(-w*.2,w);ww=rng.uniform(w*.04,w*.12);b.polygon([(xx,-10),(xx+ww,-10),(xx+w*.30+ww*1.9,h*.77),(xx+w*.26,h*.77)],fill=(169,255,232,rng.randint(5,20)))
  im=Image.alpha_composite(im,beam.filter(ImageFilter.GaussianBlur(max(3,w//100))));d=ImageDraw.Draw(im,'RGBA')
  for k in range(5):
   pts=[(0,h)]+[(j*w/14,h*(.72+.055*k)+rng.uniform(-.065,.07)*h) for j in range(15)]+[(w,h)];d.polygon(pts,fill=(14+5*k,53+5*k,68+2*k,130+k*18))
  for k in range(20):
   xx=rng.uniform(0,w);yy=rng.uniform(h*.22,h*.78);s=rng.uniform(2,8);d.ellipse((xx-s,yy-s*.45,xx+s,yy+s*.45),fill=(169,245,227,60));d.polygon([(xx-s,yy),(xx-1.7*s,yy-s*.4),(xx-1.7*s,yy+s*.4)],fill=(169,245,227,60))
  for k in range(38):
   xx=rng.uniform(0,w);yy=rng.uniform(h*.17,h*.83);r=rng.choice([1,2,3]);d.ellipse((xx-r,yy-r,xx+r,yy+r),outline=(164,237,231,65),width=1)
 return im
def text_lines(text,f,maxw,wrap):
 if not text:return []
 result=[]
 for part in text.split('\n'):
  if not wrap:
   while part and f.getlength(part)>maxw:part=part[:-1]
   result.append(part);continue
  words=part.split(' ');line=''
  for word in words:
   trial=(line+' '+word).strip()
   if f.getlength(trial)<=maxw:line=trial
   else:
    if line:result.append(line)
    line=word
    while line and f.getlength(line)>maxw:
     n=len(line)
     while n>1 and f.getlength(line[:n])>maxw:n-=1
     result.append(line[:n]);line=line[n:]
  result.append(line)
 return result
def draw_node(im,n,r,clip,parent_rot):
 x,y,w,h=r;ww=max(1,round(w));hh=max(1,round(h));xx=round(x);yy=round(y)
 if ww>3000 or hh>3000:return
 layer=Image.new('RGBA',(ww,hh));d=ImageDraw.Draw(layer);bg=n.get('BackgroundColor3',[1,1,1]);trans=n.get('BackgroundTransparency',0);corn=prop(n,'UICorner').get('CornerRadius',[0,0]);rad=min(ww/2,hh/2,max(0,round(corn[0]*min(ww,hh)+corn[1])));stroke=prop(n,'UIStroke');grad=prop(n,'UIGradient')
 if trans<1:
  if grad and isinstance(grad.get('Transparency'),list) and grad['Transparency']:
   # Exact production gradient rotation and opacity keypoints, used for
   # the edge-only screen feedback. Corner compositing naturally overlaps.
   radian=math.radians(grad.get('Rotation',0));dx,dy=math.cos(radian),math.sin(radian)
   axis=np.linspace(-.5,.5,ww)[None,:]*dx+np.linspace(-.5,.5,hh)[:,None]*dy
   axis=np.clip(.5+axis/max(1e-6,abs(dx)+abs(dy)),0,1)
   keys=grad['Transparency'];opacity=(1-trans)*(1-np.interp(axis,[k[0] for k in keys],[k[1] for k in keys]))
   colors=grad.get('Color') or [[0,1,1,1],[1,1,1,1]]
   pix=np.empty((hh,ww,4),dtype=np.uint8)
   for c in range(3):pix[:,:,c]=np.uint8(np.clip(np.interp(axis,[k[0] for k in colors],[k[c+1] for k in colors])*bg[c]*255,0,255))
   pix[:,:,3]=np.uint8(np.clip(opacity*255,0,255));layer.alpha_composite(Image.fromarray(pix,'RGBA'))
  elif grad and len(grad.get('Color',[]))>=2:
   a=np.array(grad['Color'][0][1:]);b=np.array(grad['Color'][-1][1:]);t=np.linspace(0,1,hh)[:,None];pix=np.tile(np.uint8(np.clip((a*(1-t)+b*t)*np.array(bg)*255,0,255))[:,None,:],(1,ww,1));g=Image.fromarray(pix).convert('RGBA');mask=Image.new('L',(ww,hh));ImageDraw.Draw(mask).rounded_rectangle((0,0,ww-1,hh-1),rad,fill=round((1-trans)*255));g.putalpha(mask);layer.alpha_composite(g)
  else:d.rounded_rectangle((0,0,ww-1,hh-1),rad,fill=(*rgb(bg),round((1-trans)*255)))
 if stroke:
  d.rounded_rectangle((0,0,ww-1,hh-1),rad,outline=(*rgb(stroke.get('Color',[0,0,0])),round((1-stroke.get('Transparency',0))*255)),width=max(1,round(stroke.get('Thickness',1))))
 if n['ClassName']=='ViewportFrame':
  source=None
  if n.get('Name','').startswith('FramePreview_'):
   model=n['Name'].split('_')[-1].split('-')[0]
   isolated=OUT/f'{model}_garage_isolated.png'
   source=isolated if isolated.exists() else ROOT/f'assets/models/submarine/previews/{model}_industrial_hero.png'
  elif n.get('Name','').startswith('SpeciesPreview_PEBBLEFIN'):
   source=ROOT/'assets/models/overhaul_creatures/Fish_Pebblefin_A/Fish_Pebblefin_A_Beauty.png'
  if source and source.exists():
   original=Image.open(source).convert('RGBA')
   if source.name.endswith('_garage_isolated.png'):
    original=original.crop(original.getchannel('A').getbbox());mx,my=(46,32) if n.get('MobileFraming') is True else (78,68);original.thumbnail((max(1,ww-mx),max(1,hh-my)),Image.Resampling.LANCZOS);layer.alpha_composite(original,((ww-original.width)//2,(hh-original.height)//2))
   else:
    original.thumbnail((ww,hh),Image.Resampling.LANCZOS);layer.alpha_composite(original,((ww-original.width)//2,(hh-original.height)//2))
   d=ImageDraw.Draw(layer)
   if ww>180:d.text((8,hh-22),'EXISTING MODEL ART • PENDING FINAL ART',font=font(10,True),fill=(242,245,232))
 if n['ClassName'] in ('TextLabel','TextButton','TextBox') and n.get('Text'):
  font_name=n.get('Font','');bold=any(w in font_name for w in ('Bold','Black','Heavy'));f=font(n.get('TextSize',14),bold)
  if n.get('TextScaled',False):
   # Approximate the actual TextScaled/size constraint using the local
   # fixture font, so small map labels do not falsely appear truncated.
   limits=prop(n,'UITextSizeConstraint');lo=max(7,round(limits.get('MinTextSize',7)));hi=max(lo,min(100,round(limits.get('MaxTextSize',100)),int(hh/1.10)))
   for point in range(hi,lo-1,-1):
    f=font(point,bold);fitted=text_lines(n['Text'],f,max(1,ww-2),n.get('TextWrapped',False))
    if n.get('TextWrapped',False):fits=len(fitted)*round(f.size*1.10)<=hh and all(f.getlength(line)<=ww-2 for line in fitted)
    else:fits=all(f.getlength(line)<=ww-2 for line in n['Text'].split('\n')) and len(fitted)*round(f.size*1.10)<=hh
    if fits:break
  lines=text_lines(n['Text'],f,max(1,ww-2),n.get('TextWrapped',False));lineh=round(f.size*1.10);maxlines=max(1,hh//lineh);lines=lines[:maxlines];total=len(lines)*lineh;ay=(hh-total)/2 if n.get('TextYAlignment','Center')=='Center' else 0
  for l in lines:
   lx=0 if n.get('TextXAlignment','Left')=='Left' else (ww-f.getlength(l))/2 if n.get('TextXAlignment')=='Center' else ww-f.getlength(l)
   stroke_alpha=n.get('TextStrokeTransparency',1);stroke_fill=(*rgb(n.get('TextStrokeColor3',[0,0,0])),round((1-stroke_alpha)*255));d.text((lx,ay),l,font=f,fill=(*rgb(n.get('TextColor3',[.1,.2,.3])),255),anchor='lt',stroke_width=(2 if f.size>=20 and stroke_alpha<.30 else 1) if stroke_alpha<.9 else 0,stroke_fill=stroke_fill);ay+=lineh
 rot=n.get('Rotation',0)+parent_rot
 if rot:
  old=layer.size;layer=layer.rotate(-rot,resample=Image.Resampling.BICUBIC,expand=True);xx-=round((layer.width-old[0])/2);yy-=round((layer.height-old[1])/2)
 c=intersection((xx,yy,layer.width,layer.height),clip);c=intersection(c,(0,0,*im.size));x0,y0,ww2,hh2=map(round,c)
 if ww2>0 and hh2>0:im.alpha_composite(layer.crop((x0-xx,y0-yy,x0-xx+ww2,y0-yy+hh2)),(x0,y0))
labels={'desktop_exploration':'01  /  Exploration','phone_capture':'02  /  Capture — mobile landscape','landscape_capture':'03  /  Capture — compact landscape','aquarium_register':'04  /  Owner aquarium & register','phone_aquarium':'05  /  Aquarium — mobile landscape','hangar_desktop':'06  /  Garage — one submarine','aquarium_build_phone':'07  /  Real room unlocks — landscape','neighbor_visit':'08  /  Read-only neighbor visit','aquarium_animals':'09  /  Actual specimen collection','daily_rewards':'10  /  Daily reward track','quest_log':'11  /  Expedition log','comfort_settings':'12  /  Camera & comfort','garage_manta':'13  /  Garage — MANTA role','garage_phone':'14  /  Garage — mobile landscape','crash_sink':'15  /  Actual crash state','crash_recovery':'16  /  Actual escrow decision','expedition_cargo':'16  /  Sealed expedition cargo','expansion_pad':'17  /  Explicit expansion purchase','reward_coin_confirmed':'18  /  Actual treasury receipt','reward_new_species':'19  /  New species discovery','reward_hull_damage':'20  /  Actual low health indication','merchant_frame_engineer':'21  /  Frame engineer','merchant_utility_specialist':'22  /  Utility specialist','merchant_gear_specialist':'23  /  Gear specialist','merchant_directory':'24  /  Merchant route directory'}
labels.update({'fish_index':'Discovery index','quick_access_mobile':'Quick access — landscape','map_full':'Ocean chart — actual world','map_mini':'Optional mini-map','map_landscape':'Ocean chart — compact landscape','garage_ability_tip':'Garage — actual signature ability','impact_normal':'25  /  Normal exploration — no impact','impact_shield':'26  /  Shield absorbs hit — cyan edges','impact_hull':'27  /  Actual health hit — red edges','impact_reduced':'28  /  Reduced effects — red edges','impact_fatal':'29  /  Fatal health hit — red edges'})
labels.update({'transient_garage_portrait':'Transient portrait safety check — not gameplay orientation','transient_capture_portrait':'Transient portrait safety check — not gameplay orientation','garage_short_landscape':'Garage — compact landscape','fish_index_mobile':'Discovery index — mobile landscape','aquarium_animals_mobile':'Specimen collection — mobile landscape','expedition_cargo_mobile':'Sealed cargo — mobile landscape'})
labels.update({'garage_640_landscape':'Garage — compact 640px landscape','garage_gup_mobile':'Garage — GUPPY mobile overview'})
for name in tuple(D):
 if name.endswith('_requirements'):labels[name]='Garage — actual unlock requirements'
for name,entry in D.items():
 w,h=entry['Size'];im=background(w,h,'aquarium' in name or 'neighbor' in name or 'hangar' in name or name=='reward_coin_confirmed' or name=='tutorial_01_board' or any(k in name for k in ('exhibit','collect','upgrade','complete')))
 if entry.get('WorldGuide'):
  # The actual UI emitted a concrete tutorial marker; world projection is
  # illustrative here because there is no live Roblox camera in the fixture.
  g=entry['WorldGuide'];cx=w//2;cy=round(h*.39);dd=ImageDraw.Draw(im,'RGBA');dd.rounded_rectangle((cx-88,cy-38,cx+88,cy-7),radius=12,fill=(10,44,54,230),outline=(231,193,111,255),width=2);label=g.get('Text','GO HERE');ff=font(14,True);dd.text((cx-ff.getlength(label)/2,cy-32),label,font=ff,fill=(247,227,169,255));dd.polygon([(cx-16,cy-2),(cx+16,cy-2),(cx,cy+17)],fill=(240,202,116,255),outline=(12,48,60,255))
 if entry.get('ImpactTree'):
  for _,__,node,r,clip,rot in collect(entry['ImpactTree'],entry['Size'],device_edges=True):draw_node(im,node,r,clip,rot)
 for _,__,node,r,clip,rot in collect(entry['Tree'],entry['Size']):draw_node(im,node,r,clip,rot)
 framed=Image.new('RGB',(w,h+64),(13,57,68));framed.paste(im.convert('RGB'),(0,37));d=ImageDraw.Draw(framed);title=labels.get(name,('FTUE  /  '+str(entry.get('Title','Tutorial'))) if name.startswith('tutorial_') else name.replace('_',' ').title());f=font(17,True);d.text((12,8),title,font=f,fill=(229,247,237));subtitle=('ACTUAL GUIDE TARGET • WORLD PROJECTION ILLUSTRATIVE' if entry.get('WorldGuide') else 'IMPLEMENTATION FIXTURE • NOT STUDIO') if w<700 else ('TEMPEST TIDE v1.2  /  SOURCE GUIDE TARGET — WORLD PROJECTION ILLUSTRATIVE' if entry.get('WorldGuide') else 'TEMPEST TIDE v1.2  /  HEADLESS SOURCE UI FIXTURE — NOT STUDIO')
 d.text((12,h+43),subtitle,font=font(11),fill=(184,224,218));framed.save(OUT/(name+'.png'),optimize=True)
# Two clear mobile/desktop pairs for sharing, not a tiny all-state montage.
for out,keys in [('exploration_and_capture',['desktop_exploration','phone_capture','landscape_capture']),('aquarium_and_hangar',['aquarium_register','phone_aquarium','hangar_desktop','aquarium_build_phone','neighbor_visit'])]:
 imgs=[]
 for key in keys:
  im=Image.open(OUT/(key+'.png')).convert('RGB');maxw=1200 if im.width>600 else 390;im.thumbnail((maxw,900),Image.Resampling.LANCZOS);imgs.append(im)
 if out=='exploration_and_capture':
  thumb,phone,land=imgs;W=max(thumb.width,phone.width+land.width+7);H=thumb.height+max(phone.height,land.height)+21;canvas=Image.new('RGB',(W+14,H),(8,43,53));canvas.paste(thumb,((W+14-thumb.width)//2,7));left=(W+14-phone.width-land.width-7)//2;canvas.paste(phone,(left,thumb.height+14));canvas.paste(land,(left+phone.width+7,thumb.height+14))
 else:
  a,b,c,d,e=imgs;W=max(a.width,c.width,e.width);R=max(b.width,d.width);canvas=Image.new('RGB',(W+R+28,a.height+c.height+e.height+28),(8,43,53));y=7
  for im in(a,c,e):canvas.paste(im,(7,y));y+=im.height+7
  canvas.paste(b,(W+14,7));canvas.paste(d,(W+14,b.height+14))
 canvas.save(OUT/(out+'.jpg'),quality=92,subsampling=0)
# Exact landscape collection views, no promoted portrait fallback.
collection_keys=['fish_index_mobile','aquarium_animals_mobile','expedition_cargo_mobile']
if all(key in D for key in collection_keys):
 cards=[Image.open(OUT/(key+'.png')).convert('RGB') for key in collection_keys]
 cw=max(im.width for im in cards);ch=max(im.height for im in cards);sheet=Image.new('RGB',(cw*2+21,ch*2+21),(8,43,53))
 sheet.paste(cards[0],(7,7));sheet.paste(cards[1],(cw+14,7));sheet.paste(cards[2],((sheet.width-cards[2].width)//2,ch+14));sheet.save(OUT/'collection_landscape.jpg',quality=94,subsampling=0)
print(f'Rendered {len(D)} source-driven GUI fixtures to {OUT}')

# FTUE storyboard, actual state/cue per frame, separate from gameplay preview.
thumbs=[]
for key in sorted(k for k in D if k.startswith('tutorial_')):
 im=Image.open(OUT/(key+'.png')).convert('RGB');im.thumbnail((504,475),Image.Resampling.LANCZOS);thumbs.append(im)
if thumbs:
 cellw,cellh=530,505;sheet=Image.new('RGB',(cellw*3,cellh*math.ceil(len(thumbs)/3)),(8,43,53))
 for i,im in enumerate(thumbs):sheet.paste(im,((i%3)*cellw+(cellw-im.width)//2,(i//3)*cellh+8))
 sheet.save(OUT/'tutorial_single_arrow_storyboard.jpg',quality=94,subsampling=0)
