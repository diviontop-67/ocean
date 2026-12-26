"""Original VFX offline compositing demonstrator. Not a Roblox engine recording.
Uses exact authored RGBA source images on a procedural flat test floor/plane.
No models, third-party images, or music. Output silent H264.
"""
from pathlib import Path
import argparse
import math
import subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFont

W,H,FPS,DURATION=896,504,15,12
Y,X=np.mgrid[0:H,0:W].astype(np.float32)
U=X/W; V=Y/H
rng=np.random.default_rng(27542)
noise=rng.uniform(0,1,(80,140))
noise=np.asarray(Image.fromarray(np.uint8(noise*255)).resize((W,H),Image.Resampling.BICUBIC))/255
title=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',26)
small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',14)
def lerp(a,b,k):return np.asarray(a,dtype=np.float32)+(np.asarray(b,dtype=np.float32)-a)*k[...,None]
def sample(tex,u,v,repeat=True):
    if repeat:
        ix=np.floor(u*tex.shape[1]).astype(np.int32)%tex.shape[1];iy=np.floor(v*tex.shape[0]).astype(np.int32)%tex.shape[0]
    else:
        ix=np.clip(np.floor(u*tex.shape[1]).astype(np.int32),0,tex.shape[1]-1)
        iy=np.clip(np.floor(v*tex.shape[0]).astype(np.int32),0,tex.shape[0]-1)
    return tex[iy,ix]
def over(base,rgba,alpha=1,tint=(1,1,1)):
    a=np.clip(rgba[...,3]*alpha,0,1)[...,None]
    return base*(1-a)+rgba[...,:3]*np.array(tint,dtype=np.float32)*a
def surface(t,storm,tex):
    horizon=.28 if storm else .19
    z=np.maximum(.045,V-horizon)
    # Perspective projection on fixed test plane, natural near/far cell scale.
    gu=(U-.5)*(.72/z)+.5+.021*t; gv=.39/z+.023*t
    wave=.016*np.sin(3.1*gu+ t*.88)+.012*np.sin(gv*6.0-t*.6)
    water=V>horizon
    sky=lerp([.31,.63,.76],[.76,.87,.84],np.clip(V/horizon,0,1)) if not storm else lerp([.07,.12,.19],[.30,.40,.44],np.clip(V/horizon,0,1))
    # Actual clear surface texture translucent windows over original sand.
    near=np.clip((V-horizon)/(1-horizon),0,1)
    coast=.17+.059*np.sin(V*4.4)+.015*np.sin(V*19)
    beach=np.clip((coast-U)*16+.5,0,1)
    shallowness=np.clip(1-(U-coast)*1.32,0,1)*near
    sand=lerp([.70,.66,.57],[.80,.76,.67],np.clip(noise*.62+.19,0,1))
    ocean=lerp([.035,.20,.29],[.20,.61,.58],shallowness)
    floor=lerp(ocean,sand,np.clip(shallowness*.86,0,1))
    if storm:floor=lerp([.045,.11,.17],[.13,.27,.30],near)
    ca=sample(tex['FX_CausticPattern'],gu*.93-t*.013,gv*.93+t*.010)
    floor=over(floor,ca,shallowness*.48*(.24 if storm else 1),(.85,1,.93))
    key='WaterSurface_Salt_Color' if storm else 'WaterSurface_Fresh_Color'
    floor=over(floor,sample(tex[key],gu+wave,gv-wave),.82 if storm else .70,(.54,.72,.80)if storm else (1,1,1))
    floor=over(floor,sample(tex['WaterSurface_CellOverlay'],gu*1.6-t*.018,gv*1.6+t*.012),.34 if storm else .43)
    mist=np.clip((V-horizon)/.14,0,1)
    floor=lerp([.29,.48,.54] if storm else [.32,.66,.69],floor,mist)
    out=np.where(water[...,None],floor,sky)
    if not storm:
        out=lerp(out,sand,beach*water*mist)
        foam=sample(tex['FX_ShoreFoam'],(V*2.4+t*.033)%1, np.clip(.50+(U-coast)*21,0,.999),False)
        out=over(out,foam,np.exp(-((U-coast)*24)**2)*water*mist)
    else:
        stormmask=sample(tex['FX_StormShelf'],np.mod(U*.95+.027*t,1),np.clip(V/(horizon+.05),0,.999),False)
        out=over(out,stormmask,(V<horizon+.08)*.98,(.45,.58,.68))
        # Original soft, tapered rain sprite in a fixed 45-particle demo pool.
        for j in range(45):
            phase=(j*.6180339+t*.94)%1
            xx=(j*.3171+.034*phase)%1; yy=phase*.92
            xa=max(0,int((xx-.03)*W));xb=min(W,int((xx+.03)*W+1));ya=max(0,int((yy-.067)*H));yb=min(H,int((yy+.067)*H+1))
            us,vs=U[ya:yb,xa:xb],V[ya:yb,xa:xb]
            q=sample(tex['FX_RainStreak'],(us-xx)*66+.5+(vs-yy)*7,(vs-yy)*8+.5,False)
            mask=(np.abs(us-xx+(vs-yy)*.106)<.010)&(np.abs(vs-yy)<.064)
            out[ya:yb,xa:xb]=over(out[ya:yb,xa:xb],q,mask*.27)
    return out
def underwater(t,tex):
    floorline=.60; shallow=np.clip((V-floorline)/(1-floorline),0,1)
    bg=lerp([.09,.44,.48],[.015,.11,.19],np.clip(V*.85,0,1))
    floor=lerp([.46,.45,.40],[.61,.59,.52],np.clip(noise*.46+.31,0,1))
    z=np.maximum(V-floorline+.03,.03)
    gu=(U-.5)*.43/z+.5;gv=.18/z
    horizonfade=np.clip(shallow*4,0,1)
    floor=over(floor,sample(tex['FX_CausticPattern'],gu+t*.025,gv+t*.018),horizonfade*.8,(.80,1,.92))
    floor=over(floor,sample(tex['FX_CausticFine'],gu*1.6-t*.016,gv*1.6+t*.01),horizonfade*.38,(.74,.96,.98))
    bg=lerp(bg,floor,horizonfade*.91)
    # Distinct gradient ray texture stretched along refracted directions.
    for i in range(6):
        x=.10+i*.14; along=np.clip((V-.015)/.83,0,.999)
        center=x+along*.28+math.sin(t*.42+i*.53)*.009
        width=.018+along*.082
        trans=(U-center)/width+.5
        ray=sample(tex['FX_GodRay_Gradient'],along,np.clip(trans,0,.999),False)
        alpha=(np.abs(trans-.5)<.5)*(V<.86)*(.28+.035*math.sin(i+t*.7))*(1-along*.74)
        bg=over(bg,ray,alpha,(.66,.96,.92))
    for i in range(17):
        y=(i*.371-t*.045)%1;x=(i*.618+math.sin(t*.3+i)*.011)%1
        size=.012 if i%3==0 else .016
        xa=max(0,int((x-size/2)*W));xb=min(W,int((x+size/2)*W+1));ya=max(0,int((y-size/2)*H));yb=min(H,int((y+size/2)*H+1))
        us,vs=U[ya:yb,xa:xb],V[ya:yb,xa:xb]
        q=sample(tex['FX_AquaBubble' if i%3==0 else 'FX_WaterMote'],(us-x)/size+.5,(vs-y)/size+.5,False)
        bg[ya:yb,xa:xb]=over(bg[ya:yb,xa:xb],q,(np.abs(us-x)<size/2)&(np.abs(vs-y)<size/2))
    wav=sample(tex['WaterSurface_CellOverlay'],U*3+t*.03,V*9+t*.01)
    bg=over(bg,wav,np.clip(1-V/.13,0,1)*.55)
    return bg
def main():
    p=argparse.ArgumentParser();p.add_argument('--textures',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args();a.out.parent.mkdir(parents=True,exist_ok=True)
    keys=['WaterSurface_Fresh_Color','WaterSurface_Salt_Color','WaterSurface_CellOverlay','FX_CausticPattern','FX_CausticFine','FX_ShoreFoam','FX_GodRay_Gradient','FX_StormShelf','FX_RainStreak','FX_AquaBubble','FX_WaterMote']
    tex={key:np.asarray(Image.open(a.textures/(key+'.png')).convert('RGBA'),dtype=np.float32)/255 for key in keys}
    ff=subprocess.Popen(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-an','-c:v','libx264','-preset','fast','-crf','19','-pix_fmt','yuv420p','-movflags','+faststart',str(a.out)],stdin=subprocess.PIPE)
    for i in range(FPS*DURATION):
        t=i/FPS
        if t<4: frame=surface(t,False,tex);caption='01  /  Clear shoreline and flowing water cells'
        elif t<8: frame=underwater(t-4,tex);caption='02  /  Subsurface sunlight, drifting particles and caustics'
        else: frame=surface(t-8,True,tex);caption='03  /  Approaching storm, moving cells and soft rain'
        im=Image.fromarray(np.uint8(np.clip(frame,0,1)*255),'RGB');d=ImageDraw.Draw(im)
        d.rectangle((0,0,W,63),fill=(12,30,39));d.text((16,7),caption,font=title,fill=(211,248,247))
        d.text((17,39),'TEMPEST TIDE  /  Actual original VFX textures on offline test surfaces · not Roblox Studio footage',font=small,fill=(160,207,210))
        if i in (2*FPS,6*FPS,10*FPS):im.save(a.out.with_name(f'Optics_Demo_{i//FPS}.jpg'),quality=96)
        ff.stdin.write(im.tobytes())
    ff.stdin.close();assert ff.wait()==0
if __name__=='__main__':main()
