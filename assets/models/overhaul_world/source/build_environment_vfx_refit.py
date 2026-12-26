"""Original V1.2 optical texture artwork. Procedural raster only, no models.

Organic weighted periodic cells, multiple nonhomogeneous scales and transparent
water interiors, luminous thin broken wave branches, soft shoreline foam,
actual ray gradient, cloud shelf and particle masks. Inspired by general
stylized clear-water/Feather-like visual principles, never sampled reference
pixels or third-party textures. All generated files local, IDs remain null.
"""
from pathlib import Path
import argparse, json, math, hashlib
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image, ImageDraw, ImageFont
TAU=math.tau

def periodic_noise(n,seed,sigma):
    r=np.random.default_rng(seed);x=gaussian_filter(r.standard_normal((n,n)),sigma,mode='wrap')
    return np.tanh((x-x.mean())/(x.std()+1e-12))*.5+.5

def warp_grid(n,seed):
    y,x=np.mgrid[0:n,0:n].astype(np.float32)/n
    w1=periodic_noise(n,seed+1,n*.045)-.5;w2=periodic_noise(n,seed+2,n*.047)-.5
    w3=periodic_noise(n,seed+3,n*.014)-.5;w4=periodic_noise(n,seed+4,n*.017)-.5
    u=(x+.043*np.sin(TAU*(2*y+.30*np.sin(TAU*x)))+.073*w1+.027*w3)%1
    v=(y+.039*np.cos(TAU*(2*x-.45*y))+.073*w2+.027*w4)%1
    return x,y,u,v

def irregular_cells(n,seed,cols=6,rows=5,warp=.8):
    x,y,u,v=warp_grid(n,seed)
    # Weighted jittered points with irregular vacancies and added micro-sites.
    # Periodic toroidal point distances avoid seams and regular hexagon cells.
    rng=np.random.default_rng(seed+45);points=[]
    for j in range(rows):
      for i in range(cols):
        if rng.random()<.16:continue
        points.append(((i+.5+rng.uniform(-.48,.48))/cols,(j+.5+rng.uniform(-.48,.48))/rows,rng.uniform(.81,1.25)))
    for _ in range(round(cols*rows*.16)):
      points.append((rng.random(),rng.random(),rng.uniform(.70,.94)))
    nearest=np.full((n,n),999.,dtype=np.float32);second=nearest.copy()
    u=(x+(u-x+.5)%1*warp-.5*warp)%1;v=(y+(v-y+.5)%1*warp-.5*warp)%1
    for px,py,weight in points:
        dx=np.abs(u-px);dx=np.minimum(dx,1-dx);dy=np.abs(v-py);dy=np.minimum(dy,1-dy)
        d=np.sqrt(dx*dx+dy*dy)/weight
        nextmin=np.minimum(nearest,d);second=np.minimum(second,np.maximum(nearest,d));nearest=nextmin
    return np.maximum(0,second-nearest),nearest

def smoothstep(a,b,x):
    p=np.clip((x-a)/(b-a),0,1);return p*p*(3-2*p)

def layer(edge,width):
    return np.exp(-((edge/width)**2))

def blend(a,b,m):
    return np.array(a)*(1-m[...,None])+np.array(b)*m[...,None]

def rgbimg(rgb,alpha=None):
    rgb=np.clip(rgb,0,255)
    if alpha is not None:return Image.fromarray(np.dstack((np.uint8(rgb),np.uint8(np.clip(alpha,0,1)*255))),'RGBA')
    return Image.fromarray(np.uint8(rgb),'RGB')

def white(alpha):
    return rgbimg(np.full((*alpha.shape,3),255),alpha)

def create_surface(n=512):
    e,d=irregular_cells(n,713103,6,5,1)
    f,_d=irregular_cells(n,713181,12,10,.65)
    light=periodic_noise(n,774,n*.047)
    slow=periodic_noise(n,775,n*.10)
    granular=periodic_noise(n,776,n*.012)
    fineMod=.26+.68*periodic_noise(n,777,n*.027)
    branch=smoothstep(.21,.68,light*.57+granular*.43)
    broad=layer(e,.032)
    core=layer(e,.0051)*(.24+.76*branch)
    halo=layer(e,.016)*(.28+.43*light)
    offset=np.roll(np.roll(layer(e,.026),8,axis=0),-6,axis=1)
    offset2=np.roll(np.roll(layer(e,.009),13,axis=0),-9,axis=1)
    micro=layer(f,.0032)*fineMod*(.35+.45*granular)
    darkCell=np.clip(.46*slow+.26*light+.17*(1-smoothstep(.03,.14,d)),0,1)
    def make(dark,body,shadow,glow,hot):
        rgb=blend(dark,body,np.clip(.20+.65*slow+.15*light,0,1))
        rgb=blend(rgb,shadow,np.clip(.44*offset+.17*offset2,0,.61))
        rgb=blend(rgb,glow,np.clip(broad*.39+halo*.27,0,.64))
        rgb=blend(rgb,hot,np.clip(core*.92+micro*.20,0,.93))
        # Transparent interior cell windows retain visible seabed/shallow reef.
        a=np.clip(.13+.13*darkCell+.13*offset+.28*broad+.31*core+.06*micro,0,.84)
        return rgbimg(rgb,a)
    fresh=make([11,108,124],[51,202,184],[5,73,111],[91,227,216],[230,255,246])
    salt=make([7,68,130],[35,162,203],[7,52,100],[77,206,233],[222,250,255])
    overlay=np.clip(.43*core+.24*halo+.33*micro+.04*layer(f,.012),0,.66)
    return fresh,salt,white(overlay)

def caustics(n,seed,fine=False):
    if fine:
      e,_=irregular_cells(n,seed,10,8,.8)
      a=layer(e,.006)*(.25+.75*periodic_noise(n,seed+8,n*.033))*.48
      a+=layer(e,.015)*.11
    else:
      e,_=irregular_cells(n,seed,6,5,1)
      # Broad penumbra and fractured bright primary branches.
      w=periodic_noise(n,seed+4,n*.045);micro=periodic_noise(n,seed+9,n*.013)
      core=layer(e,.0068)*(.30+.70*smoothstep(.21,.64,.63*w+.37*micro))
      a=.18*layer(e,.025)+.76*core
    return white(np.clip(a,0,.90))

def shore(n=512,h=128):
    e,_=irregular_cells(n,83542,14,10,1)
    e=e[n//2-h//2:n//2+h//2]
    y,x=np.mgrid[0:h,0:n].astype(float);u=x/n;v=y/h
    slow=periodic_noise(n,83543,n*.022)[n//2-h//2:n//2+h//2]
    fine=periodic_noise(n,83544,n*.005)[n//2-h//2:n//2+h//2]
    # v=0 landward, v=1 outward. Pulled, lace-like curling foam.
    mid=.42+.080*np.sin(TAU*(2*u+.17*np.sin(TAU*u)))+.040*np.sin(TAU*(5*u+.3))
    d=v-mid
    primary=np.exp(-(d/.05)**2)*(.50+.48*slow)
    lace=np.exp(-((d-.075)/.13)**2)*layer(e,.010)*(.30+.70*fine)
    thin=np.exp(-((d+.10)/.045)**2)*layer(e,.013)*.60
    shallow=np.exp(-((d-.06)/.28)**2)*(.32+.15*slow)
    # Smooth margins, no square borders. Side periodic with subtle end taper.
    fade=smoothstep(0,.11,v)*(1-smoothstep(.83,1,v))*(.42+.58*smoothstep(0,.09,u)*(1-smoothstep(.91,1,u)))
    a=np.clip((.10*shallow+.48*primary+.49*lace+.20*thin)*fade,0,.82)
    col=blend(np.tile(np.array([92,225,218]),(h,n,1)),[242,255,251],np.clip(primary*.95+lace*.80+thin*.45,0,1))
    return rgbimg(col,a)

def godray(w=256,h=128):
    # Beam TextureMode.Stretch: U follows attachment0 -> attachment1,
    # V is soft transverse falloff; no repeating rectangular texture ends.
    v,u=np.mgrid[0:h,0:w].astype(float);u/=w-1;v=2*v/(h-1)-1
    sh=.07*np.sin(TAU*(1.5*u+.13))+.028*np.sin(TAU*3*u)
    cross=np.exp(-((v-sh)/(.52+.09*np.sin(TAU*u)))**4)
    edge=smoothstep(0,.11,u)*(1-smoothstep(.75,1,u))
    strata=.77+.15*np.cos(TAU*(u*1.5-v*.23))+.08*np.sin(TAU*(u*4.5+v*.51))
    return white(np.clip(cross*edge*np.clip(strata,.48,1)*.94,0,.95))

def bubble(n=128):
    y,x=np.mgrid[0:n,0:n].astype(float);x=2*x/(n-1)-1;y=2*y/(n-1)-1
    r=np.sqrt((x*1.03)**2+(y*.97)**2);theta=np.arctan2(y,x)
    ring=np.exp(-((r-.72)/.083)**2)
    shine=(.42+.46*(.5+.5*np.cos(theta+2.30)))
    glint=np.exp(-(((x+.41)/.14)**2+((y+.42)/.08)**2))
    underside=np.exp(-(((x-.36)/.20)**2+((y-.49)/.10)**2))*.33
    haze=np.exp(-((r-.62)/.18)**2)*.08
    a=np.clip(ring*shine*.73+.62*glint+underside+haze,0,.88)
    col=blend(np.tile([137,224,245],(n,n,1)),[246,255,255],np.clip(glint+shine*.45,0,1))
    return rgbimg(col,a)
def mote(n=64):
    y,x=np.mgrid[0:n,0:n].astype(float);x=2*x/(n-1)-1;y=2*y/(n-1)-1
    a=np.exp(-((1.6*x+.15*y)**2+(1.8*y)**2)*3)
    a*=.70+.30*periodic_noise(n,463,n*.07)
    return white(np.clip(a*.75,0,.75))
def rain(w=64,h=128):
    y,x=np.mgrid[0:h,0:w].astype(float);u=2*x/(w-1)-1;v=y/(h-1)
    line=np.exp(-((u-.05*np.sin(TAU*v))/ (.092+.06*v))**2)
    a=line*smoothstep(.01,.22,v)*(1-smoothstep(.68,.99,v))
    return rgbimg(np.tile([198,232,246],(h,w,1)),np.clip(.83*a,0,.83))
def stormbank(w=512,h=256):
    # Multiple low-frequency cloud fields plus small billowing edge detail.
    # Pure generated alpha; no photos/3D assets/reference pixels.
    yy,xx=np.mgrid[0:h,0:w].astype(float);u=xx/(w-1);v=yy/(h-1)
    b=periodic_noise(w,94001,22)[w//2-h//2:w//2+h//2]
    mid=periodic_noise(w,94002,9)[w//2-h//2:w//2+h//2]
    fine=periodic_noise(w,94003,3)[w//2-h//2:w//2+h//2]
    profile=.25-.08*np.sin(TAU*(u*2+.12))-.07*np.sin(TAU*(u*4.3+.1))+.12*(b-.5)+.06*(mid-.5)
    lower=.81+.045*np.sin(TAU*(u*3.5+.1))+.045*(b-.5)
    interior=smoothstep(profile-.09,profile+.145,v)*(1-smoothstep(lower-.09,lower+.12,v))
    edge=smoothstep(0,.21,u)*(1-smoothstep(.79,1,u))
    density=np.clip(.42+.4*b+.21*mid+.08*fine,0,1)
    a=np.clip(interior*edge*density*.91,0,.92)
    upper=(1-smoothstep(profile+.04,.75,v))
    col=blend(np.tile([40,67,88],(h,w,1)),[137,167,183],np.clip(upper*.54+(b-.5)*.26+(.10*mid),0,.72))
    return rgbimg(col,a)

def save(path,im):
    im.save(path,optimize=True)
def display(im,size):
    im=im.resize(size,Image.Resampling.LANCZOS).convert('RGBA')
    bg=Image.new('RGBA',size,(18,47,58,255))
    q=np.array(bg);yy,xx=np.mgrid[0:size[1],0:size[0]]
    q[:,:,:3]+=((xx//18+yy//18)%2)[...,None].astype(np.uint8)*10
    return Image.alpha_composite(Image.fromarray(q),im).convert('RGB')
def previews(out,preview):
    preview.mkdir(parents=True,exist_ok=True)
    keys=['WaterSurface_Fresh_Color','WaterSurface_Salt_Color','WaterSurface_CellOverlay','FX_CausticPattern','FX_CausticFine','FX_ShoreFoam','FX_GodRay_Gradient','FX_StormShelf','FX_AquaBubble','FX_WaterMote','FX_RainStreak']
    sheet=Image.new('RGB',(1440,1160),(15,30,40));d=ImageDraw.Draw(sheet)
    f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',21)
    head=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',32)
    d.text((28,30),'TEMPEST TIDE  /  ORIGINAL WATER OPTICS & VFX',font=head,fill=(226,248,249))
    d.text((28,76),'Actual procedural RGBA textures on a dark alpha checker · offline asset inspection',font=f,fill=(143,197,207))
    xy=[(24,128),(500,128),(976,128),(24,546),(500,546),(976,546),(24,869),(330,869),(746,869),(976,869),(1208,869)]
    dims=[(442,370),(442,370),(442,370),(442,277),(442,277),(442,277),(284,200),(394,200),(210,200),(210,200),(210,200)]
    for k,(x,y),sz in zip(keys,xy,dims):
        im=Image.open(out/(k+'.png'));im.thumbnail(sz,Image.Resampling.LANCZOS)
        pane=display(im,im.size)
        sheet.paste(pane,(x+(sz[0]-im.width)//2,y+(sz[1]-im.height)//2))
        d.text((x,y+sz[1]+7),k.replace('WaterSurface_','Water ').replace('FX_',''),font=f,fill=(214,242,243))
    sheet.save(preview/'Water_Optics_Asset_Contact.png')
    # Demonstrate water alpha and phase flow on a purely 2D test substrate.
    # This is actual source texture compositing, NOT a Roblox screenshot.
    n=512;Y,X=np.mgrid[0:n,0:n].astype(float)
    grain=periodic_noise(n,6655,1.9);coarse=periodic_noise(n,6656,22)
    sand=blend(np.array([178,169,146]),np.array([205,194,171]),np.clip(.67*coarse+.32*grain,0,1))
    # Simulated low-dimensional floor material (not a new art model).
    substrate=rgbimg(sand).convert('RGBA')
    images={k:Image.open(out/(k+'.png')).convert('RGBA').resize((n,n),Image.Resampling.LANCZOS) for k in keys[:5]}
    def rotated(k,dx,dy,opacity,tint=None):
        p=np.array(images[k]);p=np.roll(np.roll(p,dy,0),dx,1)
        if tint is not None:p[:,:,:3]=(p[:,:,:3].astype(float)*np.array(tint)[None,None,:]).astype(np.uint8)
        p[:,:,3]=np.uint8(p[:,:,3].astype(float)*opacity)
        return Image.fromarray(p)
    def composite(t,mode):
        if mode=='Top down clear':
            base=substrate.copy()
            base=Image.alpha_composite(base,rotated('FX_CausticPattern',int(13*t),int(8*t),.46,[.86,1,.93]))
            base=Image.alpha_composite(base,rotated('FX_CausticFine',-int(9*t),int(5*t),.19,[.69,.98,1]))
            base=Image.alpha_composite(base,Image.new('RGBA',(n,n),(8,142,154,65)))
            base=Image.alpha_composite(base,rotated('WaterSurface_Fresh_Color',int(7*t),int(4*t),.67))
            return Image.alpha_composite(base,rotated('WaterSurface_CellOverlay',-int(8*t),-int(5*t),.39))
        if mode=='Grazing salt':
            base=Image.alpha_composite(substrate,Image.new('RGBA',(n,n),(9,92,155,180)))
            base=Image.alpha_composite(base,rotated('WaterSurface_Salt_Color',int(8*t),int(5*t),.91))
            return Image.alpha_composite(base,rotated('WaterSurface_CellOverlay',-int(7*t),int(6*t),.48))
        base=Image.new('RGBA',(n,n),(25,70,89,255))
        base=Image.alpha_composite(base,rotated('WaterSurface_Salt_Color',int(16*t),int(10*t),.95,[.64,.76,.80]))
        return Image.alpha_composite(base,rotated('WaterSurface_CellOverlay',-int(15*t),int(8*t),.43,[.66,.82,.86]))
    modes=('Top down clear','Grazing salt','Storm surface')
    frame=Image.new('RGB',(1536,600),(17,35,44));d=ImageDraw.Draw(frame)
    d.text((24,14),'WATER ALPHA / FRESNEL APPROXIMATION  ·  ACTUAL TEXTURE COMPOSITE',font=head,fill=(225,244,247))
    for i,mode in enumerate(modes):
        frame.paste(composite(0,mode).convert('RGB'),(i*n,66));d.text((i*n+18,64),mode,font=f,fill=(255,255,255),stroke_width=2,stroke_fill=(20,53,64))
    frame.save(preview/'Water_Clarity_Offline_Comparison.png')
    frames=[]
    for i in range(36):
        fr=Image.new('RGB',(960,360),(16,38,46));D=ImageDraw.Draw(fr)
        D.text((12,9),'Offline texture phase preview · not a Roblox render',font=f,fill=(215,239,246))
        for k,mode in enumerate(modes):
            fr.paste(composite(i/12,mode).convert('RGB').resize((320,320),Image.Resampling.LANCZOS),(k*320,40))
        frames.append(fr)
    frames[0].save(preview/'Water_Optics_Phase_Preview.gif',save_all=True,append_images=frames[1:],duration=83,loop=0,optimize=True)

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',required=True,type=Path);ap.add_argument('--preview',required=True,type=Path);a=ap.parse_args()
    a.out.mkdir(parents=True,exist_ok=True)
    fresh,salt,overlay=create_surface()
    images={'WaterSurface_Fresh_Color':fresh,'WaterSurface_Salt_Color':salt,'WaterSurface_CellOverlay':overlay,
            'FX_CausticPattern':caustics(256,77031),'FX_CausticFine':caustics(256,77032,True),'FX_ShoreFoam':shore(),
            'FX_GodRay_Gradient':godray(),'FX_StormShelf':stormbank(),'FX_AquaBubble':bubble(),'FX_WaterMote':mote(),'FX_RainStreak':rain()}
    purposes={'WaterSurface_Fresh_Color':'Clear turquoise freshwater cells, translucent windows','WaterSurface_Salt_Color':'Blue saltwater cells, translucent windows',
       'WaterSurface_CellOverlay':'Thin irregular moving bright branch accents','FX_CausticPattern':'Coarse irregular world-space caustic mask','FX_CausticFine':'Second finer counterflow caustic mask (desktop)',
       'FX_ShoreFoam':'Soft shore-edge turquoise lace, transparent ends','FX_GodRay_Gradient':'Horizontal U-aligned stretched soft beam','FX_StormShelf':'Distant accepted storm cloud shelf card',
       'FX_AquaBubble':'Thin translucent rim bubble','FX_WaterMote':'Soft water particulate sprite','FX_RainStreak':'Soft tapered precipitation streak'}
    manifest={'Version':'1.2','Publication':'Original procedural source textures; no Roblox upload ID until actual import. No third-party reference pixels.','Generator':'source/build_environment_vfx_refit.py','Files':{}}
    for k,im in images.items():
        p=a.out/(k+'.png');save(p,im)
        manifest['Files'][k]={'File':p.name,'SHA256':hashlib.sha256(p.read_bytes()).hexdigest(),'Size':list(im.size),'Mode':im.mode,'Bytes':p.stat().st_size,'RobloxAssetId':None,
                              'TemplatePath':'TempestTide.V12.Templates.VFX.'+k,'Purpose':purposes[k]}
    (a.out/'vfx_manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    previews(a.out,a.preview)
if __name__=='__main__':main()
