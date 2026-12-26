#!/usr/bin/env python3
"""Rasterizes the actual native GUI shape properties exported by
test_v12_illustrated_icon_art. Original source-derived art, not an engine
screenshot, and no external artwork/assets. Pixel samples are true 24/44px."""
import argparse,json,math
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageFilter
import numpy as np

def rgb(v):
    return tuple(max(0,min(255,round(x*255))) for x in v)

def icon(rows,size):
    S=5; canvas=Image.new("RGBA",(size*S,size*S))
    for p in rows:
        w=max(1,round(p["Size"][0]*size*S)); h=max(1,round(p["Size"][1]*size*S))
        stroke=p.get("Stroke");pad=round((stroke["Thickness"] if stroke else 0)*S)+4
        sz=(w+2*pad,h+2*pad)
        mask=Image.new("L",sz);b=(pad,pad,pad+w-1,pad+h-1)
        rad=min(w/2,h/2,p.get("Radius",0)*min(w,h))
        ImageDraw.Draw(mask).rounded_rectangle(b,rad,fill=255)
        part=Image.new("RGBA",sz)
        if stroke:
            half=max(1,round(stroke["Thickness"]*S*.5));outer=mask.filter(ImageFilter.MaxFilter(half*2+1));ink=Image.new("RGBA",sz,rgb(stroke["Color"])+(255,));ink.putalpha(outer);part.alpha_composite(ink)
        gradient=p.get("Gradient");base=np.asarray(p["Color"],float)
        if gradient:
            yy,xx=np.mgrid[0:sz[1],0:sz[0]];ang=math.radians(gradient["Rotation"])
            a=(xx-(sz[0]-1)/2)/max(1,w);b0=(yy-(sz[1]-1)/2)/max(1,h)
            t=np.clip(.5+(a*math.cos(ang)+b0*math.sin(ang))/max(1e-8,abs(math.cos(ang))+abs(math.sin(ang))),0,1)
            keys=np.array(gradient["Keys"]);arr=np.empty((sz[1],sz[0],4),np.uint8)
            for k in range(3):arr[:,:,k]=np.uint8(np.clip(np.interp(t,keys[:,0],keys[:,k+1])*base[k]*255,0,255))
            arr[:,:,3]=np.array(mask);fill=Image.fromarray(arr,"RGBA")
        else:
            fill=Image.new("RGBA",sz,rgb(p["Color"])+(255,));fill.putalpha(mask)
        part.alpha_composite(fill)
        if p["Rotation"]:
            part=part.rotate(-p["Rotation"],expand=True,resample=Image.Resampling.BICUBIC)
        ax,ay=p["Anchor"]
        cx=p["Position"][0]*size*S+(0.5-ax)*w;cy=p["Position"][1]*size*S+(0.5-ay)*h
        canvas.alpha_composite(part,(round(cx-part.width/2),round(cy-part.height/2)))
    return canvas.resize((size,size),Image.Resampling.LANCZOS)

def main():
    ap=argparse.ArgumentParser();ap.add_argument("--nodes",required=True);ap.add_argument("--output",required=True);ap.add_argument("--all",action="store_true");args=ap.parse_args()
    doc=json.loads(Path(args.nodes).read_text());icons=doc["Icons"]
    names=["Hull","Shield","Cargo","Sonar","Map","Grab","Net","Fish","Index","Upgrade",
           "Merchant","Quest","Coin","Sub","Build","Settings","Hangar","Supplies","Calendar","Award"]
    if args.all:names+=sorted(set(icons)-set(names))
    labels={"Hull":"HULL / HEALTH","Grab":"CAPTURE CLAW","Net":"CAPTURE NET","Index":"FISH INDEX","Sub":"SUBMARINE","Sonar":"SONAR","Upgrade":"UPGRADE"}
    width=960;cols=5;cw=176;ch=130;rows=math.ceil(len(names)/cols);h=93+rows*ch+42
    im=Image.new("RGBA",(width,h),(8,22,31,255));d=ImageDraw.Draw(im)
    family=Path("/usr/share/fonts/truetype/artifacts/jost/Jost_700Bold.ttf")
    fallback="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    font=lambda px:ImageFont.truetype(str(family) if family.exists()else fallback,px)
    d.rounded_rectangle((20,15,width-20,73),radius=12,fill=(22,48,60),outline=(47,92,102),width=2)
    d.text((35,20),"TEMPEST TIDE   /   ILLUSTRATED ICONS",font=font(25),fill=(243,249,236),stroke_width=1,stroke_fill=(7,21,30))
    d.text((37,47),"Original native UI art • scaled for tiny HUDs • dark outlines + color coding",font=font(14),fill=(174,215,211))
    colors=[(42,87,104),(59,67,107),(89,63,52),(36,91,78),(47,76,119)]
    for idx,key in enumerate(names):
        x=27+(idx%cols)*182;y=90+(idx//cols)*ch
        accent=colors[idx%len(colors)]
        d.rounded_rectangle((x,y,x+cw,y+ch-8),radius=10,fill=(22,40,52),outline=(46,80,91),width=1)
        d.rounded_rectangle((x+7,y+6,x+106,y+91),radius=12,fill=accent,outline=(9,20,30),width=3)
        art44=icon(icons[key],44)
        im.alpha_composite(art44.resize((80,80),Image.Resampling.LANCZOS),(x+16,y+8))
        d.rounded_rectangle((x+112,y+13,x+167,y+62),radius=7,fill=(32,76,85),outline=(9,20,30),width=2)
        im.alpha_composite(icon(icons[key],24),(x+127,y+25))
        d.text((x+124,y+66),"24 px",font=font(11),fill=(167,207,202))
        label=labels.get(key,key.replace("TetherHarpoon","TETHER").replace("SonicDisruptor","SONIC").replace("BubbleRepeater","BUBBLES").upper())
        d.text((x+cw/2,y+104),label,anchor="mm",font=font(16),fill=(244,246,235),stroke_width=1,stroke_fill=(7,16,25))
    d.text((28,h-31),"44 px artwork enlarged at left • 24 px at right • actual GUI nodes rasterized offline; not Roblox Studio",font=font(13),fill=(155,195,194))
    im.convert("RGB").save(args.output,quality=94 if args.output.endswith(".jpg")else 90)
    print("Wrote",args.output,"size",im.size,"icons",len(names))

if __name__=="__main__":main()
