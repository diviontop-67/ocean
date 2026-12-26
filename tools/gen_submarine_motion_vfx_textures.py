#!/usr/bin/env python3
"""Original procedural translucent VFX sprites for Tempest Tide.
No copied images, third-party assets, models or Roblox publishing. The alpha
art is neutral white / lightly blue tinted so one sprite works across regions.
"""
from pathlib import Path
import hashlib,json
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/models/overhaul_world/vfx_textures'
N=256;y,x=np.mgrid[0:N,0:N].astype(np.float64);x=(x-N*.5)/(N*.5);y=(y-N*.5)/(N*.5)
RNG=np.random.default_rng(72611)
def g(v,s):return np.exp(-.5*(v/s)**2)
def circ(a,b):return np.arctan2(np.sin(a-b),np.cos(a-b))
def sprite(rgb,alpha):
    a=np.clip(alpha,0,1)
    arr=np.empty((N,N,4),np.uint8)
    arr[:,:,:3]=np.clip(rgb,0,255).astype(np.uint8)
    arr[:,:,3]=np.rint(a*255).astype(np.uint8)
    return Image.fromarray(arr,'RGBA')
# Bubble: a thin irregular refractive meniscus, darker-clear centre (almost
# alpha zero), pronounced off-axis soft glint and lower reflected rim.
angle=np.arctan2(y,x)
rad=np.sqrt((x/.97)**2+(y/1.015)**2)
boundary=.707+.009*np.sin(angle*3+.64)+.005*np.cos(angle*5)
rim=g(rad-boundary,.020)*(.20+.36*g(circ(angle,-2.18),.95)+.18*g(circ(angle,.78),.75))
fine=g(rad-boundary+.017,.009)*(.13+.47*g(circ(angle,-2.20),.38))
inner=g(rad-boundary+.074,.029)*(.08+.27*g(circ(angle,.91),.59))
glint=np.exp(-.5*((x+.38)/.085)**2-.5*((y+.49)/.028)**2)*.80
catch=np.exp(-.5*((x-.40)/.037)**2-.5*((y-.48)/.052)**2)*.30
halo=g(rad-boundary,.051)*.075
body=.022*np.exp(-((x*.9)**2+(y*.9)**2)/.33)*(rad<boundary)
alpha=np.maximum.reduce([rim,fine,inner,glint,catch,halo,body])
edge=np.clip((.93-rad)/.09,0,1);alpha*=edge
bubble_rgb=np.zeros((N,N,3))+np.array([204,237,241])
bubble_rgb+=(1-0.13*np.clip(rad/.85,0,1))[...,None]*np.array([30,12,10])
bubble=sprite(bubble_rgb,alpha)
# Surface wake: delicate broken elliptical meniscus and two receding ripple
# ridges. Transparent centre & margins, not a white solid disc.
wy=y/.72;wx=x/.93;rr=np.sqrt(wx*wx+wy*wy);theta=np.arctan2(wy,wx)
noise=.62+.18*np.sin(theta*6+2)+.13*np.cos(theta*11-.4)+.07*np.sin(theta*17+1.2)
r1=.56+.014*np.sin(theta*5)
r2=.75+.021*np.sin(theta*8+.2)
outer=g(rr-r2,.025)*(.14+.25*noise)*(.4+.6*g(circ(theta,1.23),1.03))
primary=g(rr-r1,.029)*(.38+.43*noise)
inner=g(rr-(.40+.018*np.cos(theta*5)),.020)*.16*(.35+.65*noise)
foam=np.zeros_like(rr)
for k in range(34):
    q=RNG.uniform(-np.pi,np.pi);r=.54+RNG.normal(0,.035)
    sx=.93*r*np.cos(q);sy=.72*r*np.sin(q)
    foam+=RNG.uniform(.09,.36)*np.exp(-.5*((x-sx)/RNG.uniform(.010,.021))**2-.5*((y-sy)/RNG.uniform(.009,.015))**2)
wake_alpha=np.clip(np.maximum.reduce([outer,primary,inner,np.minimum(foam,.55)])*np.clip((.99-rr)/.11,0,1),0,1)
wake_rgb=np.zeros((N,N,3))+np.array([211,239,236])+np.clip(primary[...,None],0,1)*np.array([35,12,16])
wake=sprite(wake_rgb,wake_alpha)
files={}
for name,img in [('FX_SubBubble_Rim',bubble),('FX_SubWake_Ripple',wake)]:
    p=OUT/(name+'.png');img.save(p,optimize=True);raw=p.read_bytes();a=np.array(img)[:,:,3]
    assert a[0].max()==a[-1].max()==a[:,0].max()==a[:,-1].max()==0
    assert 0<a[N//2,N//2]<20 if name=='FX_SubBubble_Rim' else a[N//2,N//2]<10
    files[name]={'File':p.name,'SHA256':hashlib.sha256(raw).hexdigest(),'Size':[N,N],'Bytes':len(raw),'RobloxAssetId':None,'TemplatePath':'TempestTide.V12.Templates.VFX.'+name,'AlphaCoveragePercent':round(float((a>10).mean()*100),2)}
(OUT/'submarine_motion_vfx_manifest.json').write_text(json.dumps({'Version':'1.2','Authoring':'Original procedural RGBA; no borrowed images; verified native import required, source-free fallback remains.','Source':'tools/gen_submarine_motion_vfx_textures.py','Files':files},indent=2)+'\n')
print(json.dumps(files,indent=2))
