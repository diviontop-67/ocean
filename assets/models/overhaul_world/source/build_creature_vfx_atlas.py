#!/usr/bin/env python3
"""Deterministic original Tempest Tide cosmetic flipbooks, no external art.

4x4 frames, 128px cells with transparent gutters. Each output is a neutral
white/pearl transparency mask for runtime palette tint, not a hit-volume
visualization or proof of gameplay. Authoring / preview only; no upload.
"""
from __future__ import annotations
import argparse, hashlib, json, math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

CELL=128
GRID=4
FRAMES=GRID*GRID
SS=256
GUTTER=7
TAU=math.tau
DEFAULT=Path(__file__).resolve().parents[1]/"creature_vfx_textures"

axis=(np.arange(SS,dtype=np.float64)+.5)/SS*2-1
X,Y=np.meshgrid(axis,axis)
R=np.hypot(X,Y)
A=np.arctan2(Y,X)
EDGE=np.clip((.90-R)/.10,0,1)
def smooth(x):
    q=np.clip(x,0,1)
    return q*q*(3-2*q)
def gauss(x,s): return np.exp(-.5*(x/s)**2)
# Seeded 3D value fields: coherent organic eddies, not a visible periodic
# grid. Positions are advected and the random volume is smooth in time.
rng=np.random.default_rng(913725)
NOISE=rng.uniform(-1,1,(32,64,64))
def value_noise(x,y,z,f):
    x=x*f+22.31;y=y*f+22.71;z=z*f*.23+12.41
    ix=np.floor(x).astype(np.int64);iy=np.floor(y).astype(np.int64);iz=math.floor(z)
    u=smooth(x-ix);v=smooth(y-iy);w=smooth(z-iz)
    ix=ix%64;iy=iy%64;iz%=32
    def layer(k):
        a=NOISE[k,iy,ix];b=NOISE[k,iy,(ix+1)%64]
        c=NOISE[k,(iy+1)%64,ix];d=NOISE[k,(iy+1)%64,(ix+1)%64]
        return (a*(1-u)+b*u)*(1-v)+(c*(1-u)+d*u)*v
    return layer(iz)*(1-w)+layer((iz+1)%32)*w

def spectrum(x,y,t):
    wx=x+.22*value_noise(x,y,t,5);wy=y+.22*value_noise(x+4,y-5,t,5)
    return (.56*value_noise(wx,wy,t,5)+.27*value_noise(wx+6,wy-5,t,10)+
            .12*value_noise(wx-5,wy+4,t,19)+.05*value_noise(wx,wy,t,37))

def ripple(t):
    r=.17+.62*t
    # Irregular crescent bands, bright inner rim, soft outer halo.
    wav=.024*(np.sin(7*A+.9*t)+.55*np.sin(17*A-1.8*t))*(.45+.55*t)
    dist=R-(r+wav)
    angular=.62+.38*smooth((np.sin(A*5+.7)+np.cos(A*11-1.8*t)+1.5)/3)
    crest=gauss(dist,.020)*angular
    halo=gauss(dist,.061)*.28
    interior=gauss(R-(r*.74+.007),.016)*(.13+.10*np.cos(9*A-3*t))
    # Tiny luminous ripples riding the outside edge; not a collision marker.
    fleck=np.zeros_like(R)
    for k in range(12):
        angle=k*TAU/12+.09*math.sin(k*3.11)+.18*t
        rr=r+.035+(.020+.045*(k%3)/2)*t
        px,py=rr*math.cos(angle),rr*math.sin(angle)
        d=np.hypot(X-px,Y-py)
        fleck=np.maximum(fleck,gauss(d,.009+.006*(k%3))*((k%4+1)/4))
    envelope=smooth(t/.10)*smooth((1-t)/.34)
    alpha=np.clip((crest*.86+halo+interior+fleck*.62)*envelope*EDGE,0,.95)
    pearl=np.clip(.66+.33*crest+.15*fleck,0,1)
    return alpha,pearl

def silt(t):
    # Compact underwater suspended particles blooming from center, following
    # a curved plume rather than opaque smoke sheet. Different spatial scales
    # and following soft billows give motion without rotating a stock sprite.
    bloom=.28+.74*smooth(t)
    field=np.zeros_like(R)
    for k in range(7):
        angle=k*TAU/7+.24*math.sin(k*2.173)+.45*t
        rr=bloom*(.22+.19*(k%3))
        cx=math.cos(angle)*rr
        cy=math.sin(angle)*rr-.17*t
        xx=(X-cx);yy=(Y-cy)
        c,s=math.cos(angle),math.sin(angle)
        major=xx*c+yy*s;minor=-xx*s+yy*c
        sigma=bloom*(.34+.064*(k%3))
        field+=np.exp(-.5*((major/(sigma*1.1))**2+(minor/(sigma*.74))**2))*(.72+.13*(k%2))
    noise=spectrum((X+.09*t)/max(.34,bloom),(Y-.11*t)/max(.34,bloom),t)
    density=smooth(np.clip((field*(.80+.76*noise)-.15)/1.9,0,1))
    feather=EDGE*smooth((.92-R)/.25)
    envelope=smooth(t/.14)*smooth((1-t)/.38)
    # Visible, layered, but intentionally translucent enough to see warning
    # boundary and fish silhouettes through mud in real gameplay.
    alpha=np.clip(density*(.48+.21*noise)*feather*envelope,0,.57)
    pearl=np.clip(.62+.38*noise+.22*density,.46,.98)
    return alpha,pearl

def star(px,py,r,t,angle):
    xx,yy=X-px,Y-py
    c,s=math.cos(angle),math.sin(angle)
    u,v=xx*c+yy*s,-xx*s+yy*c
    needle=np.maximum(gauss(u,r*.083)*gauss(v,r*.53),gauss(v,r*.083)*gauss(u,r*.53))
    diagonal=.42*np.maximum(gauss((u+v)*.707,r*.07)*gauss((u-v)*.707,r*.37),gauss((u-v)*.707,r*.07)*gauss((u+v)*.707,r*.37))
    flare=.31*gauss(np.hypot(u,v),r*.18)
    return np.clip(needle+diagonal+flare,0,1)*smooth(t/.10)*smooth((1-t)/.34)

def secured(t):
    # Refined crystalline reward glints, airy concentric pearl ring.
    # Never render before actual durable confirmed owner receipt.
    ring=.20+.60*t
    wave=gauss(R-ring,.012)*(.42+.16*np.cos(7*A-.7*t))
    core=star(0,0,.28+.12*math.sin(math.pi*t),t,.14)
    outside=np.zeros_like(R)
    for k in range(5):
        angle=k*TAU/5+.31
        dist=(.21+.45*t)*(.72+.13*(k%3))
        sz=.12+.055*(k%3)
        local=star(math.cos(angle)*dist,math.sin(angle)*dist,sz,t,.12+angle)
        outside=np.maximum(outside,local*(.63+.07*(k%4)))
    bubble=gauss(R-(ring+.055),.035)*.075
    envelope=smooth(t/.1)*smooth((1-t)/.36)
    alpha=np.clip((core+outside+wave*envelope+bubble*envelope)*EDGE,0,.95)
    pearl=np.clip(.70+.33*np.maximum(core,outside),0,1)
    return alpha,pearl

SPECS={
    "FX_CreatureWarningRipple":(ripple,7,"Decorative water shock-ring inside/around existing trusted telegraph; never replace exact danger boundary."),
    "FX_CreatureSiltWake":(silt,7,"Translucent underwater silt for accepted MudBurst/escape reaction; not a new attack, damage or visibility authority."),
    "FX_CaptureSecuredGlint":(secured,6,"Brief pearl sparkle only after actually persisted owner specimen receipt; no claimed-phase reward confetti."),
}
def frame(render,t):
    alpha,pearl=render(t)
    # White/pearl neutral RGB allows runtime region warning/confirmation
    # color, with no premultiplied black fringe.
    tone=np.rint(pearl*255).astype(np.uint8)
    pixels=np.stack([tone,tone,tone,np.rint(np.clip(alpha,0,1)*255).astype(np.uint8)],axis=-1)
    im=Image.fromarray(pixels,"RGBA").resize((CELL,CELL),Image.Resampling.LANCZOS)
    arr=np.asarray(im).copy()
    arr[:,:,3]=np.minimum(arr[:,:,3],145 if render is silt else 242)
    arr[:GUTTER,:,3]=0;arr[-GUTTER:,:,3]=0
    arr[:,:GUTTER,3]=0;arr[:,-GUTTER:,3]=0
    # Stable transparent background RGB prevents accidental black halo.
    arr[arr[:,:,3]==0,:3]=255
    return Image.fromarray(arr,"RGBA")

def metadata(path,key,role,grid,static_of=None):
    im=Image.open(path)
    result={"File":path.name,"SHA256":hashlib.sha256(path.read_bytes()).hexdigest(),
            "Size":list(im.size),"Mode":im.mode,"Bytes":path.stat().st_size,
            "RobloxAssetId":None,"TemplatePath":f"TempestTide.V12.Templates.VFX.{key}",
            "Role":role,"Grid":[grid,grid],"FrameCount":grid*grid,"CellPx":CELL,"GutterPx":GUTTER,
            "ColorSpace":"Straight alpha RGBA / neutral RGB mask",
            "DecodedRGBABytes":im.width*im.height*4}
    if static_of:result["StaticFrom"]=static_of
    return result

def tint(im,color):
    a=np.asarray(im).copy()
    a[:,:,:3]=np.rint(a[:,:,:3].astype(float)*np.array(color)[None,None,:]/255).astype(np.uint8)
    return Image.fromarray(a,"RGBA")

def preview(outputs):
    canvas=Image.new("RGBA",(1050,585),(11,28,39,255));d=ImageDraw.Draw(canvas)
    d.text((24,17),"TEMPEST TIDE / ORIGINAL CREATURE VFX ATLAS",fill=(206,247,245))
    d.text((24,37),"Straight-alpha flipbooks | actual frame samples | procedural original",fill=(124,174,179))
    palette=[(255,172,77),(166,171,116),(126,242,211)]
    for row,(key,frames) in enumerate(outputs.items()):
        y=72+165*row;d.rounded_rectangle((20,y,1030,y+153),radius=12,fill=(20,43,53),outline=(42,77,86),width=1)
        d.text((34,y+10),key,fill=(202,227,229))
        for col,i in enumerate((2,4,6,8,10,13)):
            px=140+145*col
            d.rounded_rectangle((px,y+27,px+124,y+151),radius=5,fill=(10,28,37),outline=(35,61,68))
            sample=tint(frames[i],palette[row]).resize((124,124),Image.Resampling.LANCZOS)
            canvas.alpha_composite(sample,(px,y+27))
            d.text((px+6,y+31),f"{i+1:02}",fill=(106,142,147))
    return canvas.convert("RGB")

def build(out):
    out.mkdir(parents=True,exist_ok=True)
    files={};all_frames={}
    for key,(render,static,role) in SPECS.items():
        frames=[frame(render,i/(FRAMES-1)) for i in range(FRAMES)]
        atlas=Image.new("RGBA",(CELL*GRID,CELL*GRID),(255,255,255,0))
        for i,im in enumerate(frames):atlas.paste(im,((i%GRID)*CELL,(i//GRID)*CELL))
        name=key+"_4x4"
        path=out/(name+".png");atlas.save(path,optimize=True)
        files[name]=metadata(path,name,role,GRID)
        static_name=key+"_Static";path2=out/(static_name+".png")
        frames[static].save(path2,optimize=True)
        files[static_name]=metadata(path2,static_name,role,1,{"Atlas":name,"Frame":static})
        all_frames[key]=frames
    contact=out/"CreatureVFX_Contact.png";preview(all_frames).save(contact,optimize=True)
    manifest={"Version":"1.2","Authoring":"Original deterministic analytic shapes and turbulence; no third-party images, model assets or copied effects.",
              "Publication":"Local source PNG only; no Roblox IDs assigned; verified approved templates required before native use.",
              "Rights":"Original project-authored asset source, not a declaration that the project is public domain.",
              "Files":files,"Preview":{"File":contact.name,"SHA256":hashlib.sha256(contact.read_bytes()).hexdigest()},
              "TotalDecodedRGBABytes":sum(v["DecodedRGBABytes"] for v in files.values())}
    (out/"creature_vfx_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("Generated",len(files),"original textures. Decoded RGBA:",manifest["TotalDecodedRGBABytes"],"bytes")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--out",type=Path,default=DEFAULT);a=p.parse_args();build(a.out)
