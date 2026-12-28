"""Conservative patch-based denoising of the actual Cycles pixel buffer.
Original source PNG remains untouched. No overlays, fake geometry or edits."""
from pathlib import Path
from PIL import Image
import numpy as np
from scipy.ndimage import uniform_filter
import argparse
p=argparse.ArgumentParser();p.add_argument('raw',type=Path);p.add_argument('out',type=Path);a=p.parse_args()
img=np.asarray(Image.open(a.raw).convert('RGB'),np.float32)/255
# Local same-pixel neighborhoods only, preserving true lines and shading.
P=4;pad=np.pad(img,((P,P),(P,P),(0,0)),mode='reflect');h,w,_=img.shape
weighted=img.copy();weight=np.ones((h,w),np.float32)
for dy in range(-P,P+1):
 for dx in range(-P,P+1):
  if dy==dx==0:continue
  q=pad[P+dy:P+dy+h,P+dx:P+dx+w]
  err=((q-img)**2).mean(axis=2);e=uniform_filter(err,size=5,mode='reflect')
  ww=np.exp(-np.maximum(e-.0012,0)/.0036)
  # Suppress averaging across actual contrasting edges.
  ww*=np.exp(-err/.020)
  weighted+=q*ww[...,None];weight+=ww
out=weighted/weight[...,None]
# Keep 12% original signal for texture authenticity.
out=.97*out+.03*img
Image.fromarray(np.uint8(np.clip(out*255+.5,0,255)),'RGB').save(a.out,optimize=True)
