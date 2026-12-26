"""Raster proof of actual serialized OverhaulUIMapView native-shaped tree.
No invented map art/coordinates, no Roblox screenshot/GPU test. Uses local
font substitute and explicit UIAspectRatioConstraint-resolved fixture rects.
"""
import argparse,json,math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops
import numpy as np
FONT='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
BOLD='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
TEXT_FIT=[]
def col(c,a=255):
    if not isinstance(c,list)or len(c)!=3:return (0,0,0,a)
    return tuple(int(round(max(0,min(1,float(v)))*255))for v in c)+(a,)
def prop(n,kind):
    return next((c for c in n.get('Children',[])if c['ClassName']==kind),{})
def tmpfont(n,size=None):
    return ImageFont.truetype(BOLD if any(k in n.get('Font','') for k in ('Bold','Black'))else FONT,max(6,int(size or n.get('TextSize',13))))
def word_wrap(draw,txt,f,w):
    out=[]
    for row in txt.split('\n'):
        line=''
        for token in row.split():
            test=(line+' '+token).strip()
            if not line or draw.textlength(test,font=f)<=w:line=test
            else:out.append(line);line=token
        out.append(line)
    return '\n'.join(out)
def transform_center(x,y,ancestors):
    for c,theta in reversed(ancestors):
        if theta:
            dx,dy=x-c[0],y-c[1];r=math.radians(theta)
            x=c[0]+dx*math.cos(r)-dy*math.sin(r);y=c[1]+dx*math.sin(r)+dy*math.cos(r)
    return x,y
def flatten(root):
    nodes=[];seq=0
    def rec(n,ancestor,clips,visible):
        nonlocal seq
        kind=n['ClassName'];valid=kind in ('Frame','TextLabel','TextButton')
        if not valid:return
        visible=visible and n.get('Visible',True)
        if not visible:return
        r=n['Rect'];center=(r['X']+r['W']/2,r['Y']+r['H']/2)
        own=n.get('Rotation',0);actual_center=transform_center(*center,ancestor)
        total=own+sum(a[1]for a in ancestor)
        seq+=1;nodes.append((n.get('ZIndex',1),seq,n,actual_center,total,list(clips)))
        nc=clips+[r]if n.get('ClipsDescendants')else clips
        for ch in n.get('Children',[]):rec(ch,ancestor+[(center,own)],nc,visible)
    rec(root,[],[],True);return sorted(nodes,key=lambda x:(x[0],x[1]))
def raster(root):
    W,H=int(root['Rect']['W']),int(root['Rect']['H']);scene=Image.new('RGBA',(W,H),(9,24,35,255))
    for _,_,n,center,angle,clips in flatten(root):
        r=n['Rect'];w=max(1,int(round(r['W'])));h=max(1,int(round(r['H'])))
        if r['W']<=0 or r['H']<=0:continue
        # Fixture rect has actual aspect-ratio calculation, no external map.
        im=Image.new('RGBA',(w,h),(0,0,0,0));d=ImageDraw.Draw(im)
        corner=prop(n,'UICorner').get('CornerRadius',[0,0]);rad=int(max(0,min(w/2,h/2,corner[0]*min(w,h)+corner[1])))
        alpha=round(255*(1-n.get('BackgroundTransparency',0)))
        gradient=prop(n,'UIGradient')
        if alpha>0:
            keys=gradient.get('Color')
            if keys and len(keys)>=2:
                base=np.array(col(keys[0][1])[:3]);end=np.array(col(keys[-1][1])[:3])
                vals=np.linspace(0,1,h)[:,None,None];a=np.broadcast_to((base+(end-base)*vals).astype(np.uint8),(h,w,3))
                img=Image.fromarray(a.copy(),'RGB').convert('RGBA')
                mask=Image.new('L',(w,h));ImageDraw.Draw(mask).rounded_rectangle((0,0,w-1,h-1),rad,fill=alpha);img.putalpha(mask);im.alpha_composite(img)
            else:d.rounded_rectangle((0,0,w-1,h-1),rad,fill=col(n.get('BackgroundColor3'),alpha))
        stroke=prop(n,'UIStroke')
        if stroke:
            s_alpha=round(255*(1-stroke.get('Transparency',0)))
            if s_alpha:d.rounded_rectangle((0,0,w-1,h-1),rad,outline=col(stroke.get('Color'),s_alpha),width=max(1,round(stroke.get('Thickness',1))))
        text=n.get('Text','')
        if text:
            stroke_alpha=round(255*(1-n.get('TextStrokeTransparency',1)))
            stroke_width=1 if stroke_alpha>70 else 0
            f=tmpfont(n);original=text
            if n.get('TextScaled'):
                # Match the actual UI constraint and measure real substitute-font
                # glyph extents (including stroke), never estimate via characters.
                size_rule=prop(n,'UITextSizeConstraint')
                low=max(1,int(size_rule.get('MinTextSize',1)));high=max(low,int(size_rule.get('MaxTextSize',100)))
                fit=False
                for size in range(high,low-1,-1):
                    trial=tmpfont(n,size)
                    shown=word_wrap(d,original,trial,max(w-2*stroke_width,1)) if n.get('TextWrapped')else original
                    q=d.multiline_textbbox((0,0),shown,font=trial,spacing=2,stroke_width=stroke_width)
                    f,text=trial,shown
                    if q[2]-q[0]<=w and q[3]-q[1]<=h:
                        fit=True;break
                TEXT_FIT.append({'Name':n['Name'],'Text':original,'RectPx':[w,h],'NativeConstraint':[low,high],'SubstituteFontPx':size,'Fits':fit,'GlyphBBoxPx':[q[2]-q[0],q[3]-q[1]]})
            elif n.get('TextWrapped'):text=word_wrap(d,text,f,max(w-2*stroke_width,1))
            b=d.multiline_textbbox((0,0),text,font=f,spacing=2,stroke_width=stroke_width);tw,th=b[2]-b[0],b[3]-b[1]
            ax=n.get('TextXAlignment','Center');ay=n.get('TextYAlignment','Center')
            px=0 if ax=='Left'else w-tw if ax=='Right'else (w-tw)/2
            py=0 if ay=='Top'else h-th if ay=='Bottom'else (h-th)/2
            d.multiline_text((px-b[0],py-b[1]),text,font=f,fill=col(n.get('TextColor3')),spacing=2,align=ax.lower(),stroke_width=stroke_width,stroke_fill=col(n.get('TextStrokeColor3'),stroke_alpha))
        if angle:im=im.rotate(-angle,resample=Image.Resampling.BICUBIC,expand=True)
        x=int(round(center[0]-im.width/2));y=int(round(center[1]-im.height/2))
        layer=Image.new('RGBA',scene.size);layer.alpha_composite(im,(x,y))
        if clips:
            left=max(0,max(r['X']for r in clips));top=max(0,max(r['Y']for r in clips));right=min(W,min(r['X']+r['W']for r in clips));bottom=min(H,min(r['Y']+r['H']for r in clips))
            mask=Image.new('L',scene.size);ImageDraw.Draw(mask).rectangle((int(left),int(top),int(right),int(bottom)),fill=255)
            layer.putalpha(ImageChops.multiply(layer.getchannel('A'),mask))
        scene.alpha_composite(layer)
    return scene.convert('RGB')
def main():
    p=argparse.ArgumentParser();p.add_argument('--fixture',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
    source=json.loads(a.fixture.read_text());a.out.mkdir(parents=True,exist_ok=True)
    imgs={};reports={}
    for k,v in source.items():
        TEXT_FIT.clear();imgs[k]=raster(v);reports[k]=TEXT_FIT.copy()
    (a.out/'Map_Scaled_Text_Fit.json').write_text(json.dumps(reports,indent=2)+'\n')
    for k,i in imgs.items():i.save(a.out/('Map_'+k+'_ActualSource.png'))
    desktop,mobile,landscape,mini=(imgs[x] for x in ('Desktop','Mobile','Landscape','Mini'))
    width=max(980,desktop.width+mobile.width+84)
    top=107
    bottom=top+max(desktop.height,mobile.height)+42
    tiny=imgs.get('TinyLandscape');height=bottom+max(landscape.height,mini.height,tiny.height if tiny else 0)+68
    sheet=Image.new('RGB',(width,height),(10,23,34));d=ImageDraw.Draw(sheet)
    title=ImageFont.truetype(BOLD,26);sub=ImageFont.truetype(FONT,15)
    d.text((18,15),'TEMPEST TIDE  /  NAVIGATION CHART',font=title,fill=(222,245,239))
    d.text((18,49),'Actual source-driven GUI widget tree · true world geography · no visible waypoint sidebar · offline raster',font=sub,fill=(156,193,197))
    d.text((20,83),'FULL CHART  /  DESKTOP',font=sub,fill=(222,245,239));sheet.paste(desktop,(18,top))
    mobile_x=desktop.width+48
    d.text((mobile_x,83),'FULL CHART  /  MOBILE',font=sub,fill=(222,245,239));sheet.paste(mobile,(mobile_x,top))
    d.text((18,bottom-25),'844 × 390 / LANDSCAPE',font=sub,fill=(222,245,239));sheet.paste(landscape,(18,bottom))
    tiny_x=landscape.width+46
    if tiny:
        d.text((tiny_x,bottom-25),'720 × 320 / COMPACT',font=sub,fill=(222,245,239));sheet.paste(tiny,(tiny_x,bottom))
    mini_x=max((tiny_x+tiny.width+36)if tiny else (landscape.width+56),desktop.width+48)
    d.text((mini_x,bottom-25),'OPTIONAL MINI CHART',font=sub,fill=(222,245,239));sheet.paste(mini,(mini_x,bottom))
    d.text((18,height-39),'Hidden by default. Click/tap open water to mark; double-click/tap near the yellow pin to clear.',font=sub,fill=(176,212,210))
    sheet.save(a.out/'Navigation_Chart_Actual_Source_Contact.png')
if __name__=='__main__':main()
