"""Offline 2D projection of the actual native-shaped creature cue Parts from
`test_v12_creature_reaction_vfx.luau <geometry.json>`. No Blender/model work,
no Studio claim. Only imputed imagery is a clearly schematic creature outline
and underwater backdrop; all visible cue geometry/properties come from Luau.
"""
import argparse,json,math,subprocess
from functools import lru_cache
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter

def font(n,bold=False):
 p='/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if bold else '')+'.ttf'
 return ImageFont.truetype(p,n)

def unit(x):return x/(np.linalg.norm(x)+1e-12)
def v(x):return np.asarray(x,dtype=float)

@lru_cache(maxsize=8)
def bg(w,h):
 y,x=np.mgrid[0:h,0:w];a=np.clip(y/h,0,1);b=np.exp(-((x-w*.49)/(w*.56))**2-((y-h*.32)/(h*.7))**2)
 r=8+5*b-3*a;g=28+34*b-13*a;z=43+37*b-14*a
 return Image.fromarray(np.uint8(np.clip(np.stack([r,g,z],-1),0,255)),'RGB').convert('RGBA')

def context_for(rows,w,h):
 first=rows[0];origin=v(first['Origin']);pos=v(first['Position']);target=v(first['Target']);heading=target-origin
 if np.linalg.norm(heading)<.05:heading=np.array([0,0,-1.])
 f=unit(heading);up=np.array([0.,1.,0.]);side=unit(np.cross(f,up))
 if np.linalg.norm(side)<.1:side=np.array([1.,0.,0.])
 camera=unit(side*1.15+f*.42+up*.62);right=unit(np.cross(up,camera));viewup=unit(np.cross(camera,right))
 def xy(p):return np.array([np.dot(p-origin,right),-np.dot(p-origin,viewup)])
 coords=[xy(origin)]
 for row in rows:
  pos=v(row['Position']);target=v(row['Target']);coords.extend([xy(pos),xy(target)])
  length=row.get('Length',3)
  if row['Kind']!='Receipt': coords.extend([xy(pos+f*length*.48),xy(pos-f*length*.48)])
  for q in row['Parts']:
   cf=q['CFrame'];p=v(cf[:3]);mat=v(cf[3:]).reshape(3,3);size=v(q['Size']);z=mat[:,2];r=size[2]*.5
   if 'Block'in q['Shape']:coords.extend([xy(p-z*r),xy(p+z*r)])
   else:coords.extend([xy(p)+np.array([size.max()/2]*2),xy(p)-np.array([size.max()/2]*2)])
 points=np.array(coords);lo=points.min(axis=0);hi=points.max(axis=0);center=(lo+hi)/2;extent=np.maximum(hi-lo,np.array([2.8,2.2]));scale=min((w-112)/(extent[0]*1.16),(h-115)/(extent[1]*1.22));scale=min(scale,114*(h/398))
 return origin,f,camera,right,viewup,center,scale

def panel(row,w=650,h=398,context=None):
 im=bg(w,h);pos=v(row['Position']);target=v(row['Target']);origin,f,camera,right,viewup,center,scale=context or context_for([row],w,h)
 length=row.get('Length',3)
 def xy(p):return np.array([np.dot(p-origin,right),-np.dot(p-origin,viewup)])
 def project(p):return tuple((xy(p)-center)*scale+np.array([w*.50,h*.53]))
 # Schematic creature-volume outline: explicitly not authored ship/fish art.
 schem=Image.new('RGBA',(w,h));d=ImageDraw.Draw(schem)
 if row['Kind']!='Receipt':
  at=np.array(project(pos));nose=np.array(project(pos+f*length*.48));tail=np.array(project(pos-f*length*.48));axis=unit(nose-tail);perp=np.array([-axis[1],axis[0]])
  if np.linalg.norm(axis)<.05:axis=np.array([1.,0.]);perp=np.array([0.,1.])
  elong=np.linalg.norm(nose-tail)*.5;wide=max(9,min(elong*.42,50));bodypts=[]
  for theta in np.linspace(0,math.tau,48):bodypts.append(tuple(at+axis*elong*.78*math.cos(theta)+perp*wide*.68*math.sin(theta)*(1+.18*math.cos(theta))))
  d.polygon(bodypts,fill=(9,36,48,150),outline=(60,115,129,150),width=1)
  fin=[tuple(at-axis*elong*.68),tuple(at-axis*elong*.98+perp*wide*.62),tuple(at-axis*elong*.94-perp*wide*.62)]
  d.polygon(fin,fill=(9,36,48,150),outline=(60,115,129,120))
  # A faint nose tick denotes direction, not a model or target reticle.
  d.line([tuple(at+axis*elong*.63-perp*4),tuple(at+axis*elong*.63+perp*4)],fill=(76,131,140,110),width=2)
  if np.linalg.norm(target-pos)>.4:
   x,y=project(target);r=max(6,min(10,scale*.22));d.rounded_rectangle((x-r*1.8,y-r,x+r*1.8,y+r),radius=int(r*.5),fill=(12,52,66,120),outline=(93,145,153,155),width=1)
 im=Image.alpha_composite(im,schem)
 # Actual source cue projected: sort by depth, draw soft Neon glow separately
 # (illustrative bloom approximation, not added geometry).
 core=Image.new('RGBA',(w,h));glow=Image.new('RGBA',(w,h));dc=ImageDraw.Draw(core);dg=ImageDraw.Draw(glow)
 ordered=sorted(row['Parts'],key=lambda q:np.dot(v(q['CFrame'][:3])-origin,camera))
 for q in ordered:
  cf=q['CFrame'];pos3=v(cf[:3]);mat=v(cf[3:]).reshape(3,3);size=v(q['Size']);col=tuple(int(np.clip(x,0,1)*255)for x in q['RGB']);op=q['Opacity'];rgba=(*col,int(255*op));grgba=(*col,int(160*op))
  neon='Neon'in q['Material']
  if 'Block'in q['Shape']:
   axis=mat[:,2];a=project(pos3-axis*size[2]/2);b=project(pos3+axis*size[2]/2);width=max(1,round(scale*max(size[0],size[1])))
   dc.line([a,b],fill=rgba,width=width)
   if neon:dg.line([a,b],fill=grgba,width=max(3,width*4))
  else:
   x,y=project(pos3);r=max(1.5,scale*size[0]/2);ry=max(1.5,scale*size[1]/2);bb=(x-r,y-ry,x+r,y+ry)
   dc.ellipse(bb,fill=rgba)
   if neon:dg.ellipse((x-r*1.5,y-ry*1.5,x+r*1.5,y+ry*1.5),fill=grgba)
 glow=glow.filter(ImageFilter.GaussianBlur(5.0));im=Image.alpha_composite(im,glow);im=Image.alpha_composite(im,core)
 d=ImageDraw.Draw(im);d.rounded_rectangle((10,10,w-10,h-10),radius=12,outline=(58,109,124,190),width=1)
 # Visible title/metadata only, not in-game HUD.
 title=row['Label'].replace('MIREMAW','Miremaw').replace('DARTFIN','Dartfin').replace('BRISTLEBACK','Bristleback').replace('NEEDLEFIN','Needlefin').replace('ANCHORJAW','Anchorjaw').replace('GLOWGILL','Glowgill')
 d.text((24,19),title,font=font(25 if h<500 else 35,True),fill=(232,249,250,255))
 if 'Time' in row:d.text((w-235,24),f"{row['Mode']} · {row['Time']:0.2f}s",font=font(18,True),fill=(159,222,226,255))
 parts=len(row['Parts']);r=row.get('Radius',0);meta=f'{parts} pooled visual parts' + (f' · exact {r:g}-stud boundary' if r else '')
 d.text((25,h-47),meta,font=font(15),fill=(166,208,216,255))
 d.text((25,h-28),'Schematic silhouette · actual cue geometry',font=font(12),fill=(119,166,178,255))
 return im.convert('RGB')

def sheet(rows,out,title):
 cols=2;w,h=650,398;gap=14;top=104;nr=math.ceil(len(rows)/cols);canvas=Image.new('RGB',(cols*w+(cols+1)*gap,top+nr*(h+gap)+gap),(7,19,30));d=ImageDraw.Draw(canvas)
 d.text((20,18),title,font=font(35,True),fill=(235,249,250));d.text((22,61),'Offline preview of actual Luau part geometry · not a Studio screenshot',font=font(18),fill=(160,207,217));
 for i,r in enumerate(rows):canvas.paste(panel(r,w,h),(gap+(i%cols)*(w+gap),top+(i//cols)*(h+gap)))
 canvas.save(out,optimize=True)

def video(sequences,out):
 w,h,fps=1280,720,20
 cmd=['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r',str(fps),'-i','-','-an','-c:v','libx264','-preset','fast','-crf','19','-pix_fmt','yuv420p','-movflags','+faststart',str(out)]
 proc=subprocess.Popen(cmd,stdin=subprocess.PIPE);count=0
 try:
  for seq in sequences:
   rows=seq['Frames'];ctx=context_for(rows,w,h)
   for row in rows:
    im=panel(row,w,h,ctx);proc.stdin.write(im.tobytes());count+=1
   print('Video sequence',seq['Label'],len(rows),'frames',flush=True)
 finally:
  if proc.stdin:proc.stdin.close()
  rc=proc.wait()
  if rc:raise RuntimeError(f'ffmpeg exit {rc}')
 print(f'Silent offline MP4 {count} frames/{fps} fps, {count/fps:.2f}s: {out}',flush=True)

def main():
 p=argparse.ArgumentParser();p.add_argument('--geometry',required=True);p.add_argument('--out',required=True);p.add_argument('--video',action='store_true');a=p.parse_args();o=Path(a.out);o.mkdir(parents=True,exist_ok=True);data=json.loads(Path(a.geometry).read_text());rows=data['Frames']
 sheet(rows[:6],o/'Creature_VFX_01_Attack_Tells.png','TEMPEST TIDE · fish attack warning and movement')
 sheet(rows[6:10]+rows[15:17],o/'Creature_VFX_02_Hold_Escape.png','TEMPEST TIDE · grip, escape and retreat')
 sheet(rows[10:15]+rows[17:],o/'Creature_VFX_03_Miremaw_Capture.png','TEMPEST TIDE · giant encounter and sealed specimen')
 print('Three offline geometry previews:',o,flush=True)
 to_video=data.get('Sequences')
 if a.video and to_video:video(to_video,o/'Tempest_Tide_Creature_VFX_Silent_Offline.mp4')
if __name__=='__main__':main()
