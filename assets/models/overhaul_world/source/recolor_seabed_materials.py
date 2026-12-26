"""Material-factor-only correction for the existing eight V1.2 floor GLBs.
No modeling/re-export, no geometry, UV, normals, indices, transforms, or textures
changed. Old material names deliberately retained to preserve import slots.
"""
from pathlib import Path
import argparse, copy, hashlib, json, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFont

PALETTES = {
 'SunlitShelf': {'TT_SandLight':'#C4BAA2','TT_Mint':'#C9BFA8','TT_Sand':'#B9AF98','TT_Cream':'#CDC2A8'},
 'Rootmaze': {'TT_Sand':'#ADA695','TT_Moss':'#A49D8D','TT_Stone':'#B2AA9A','TT_Cream':'#B7B0A0'},
 'DeepGrotto': {'TT_RockDark':'#64717C','TT_Rock':'#6E7B84','TT_Stone':'#75818A','TT_Violet':'#606E7B'},
 'SaltglassReach': {'TT_SandLight':'#D2C7B3','TT_Sand':'#C4BAA8','TT_Stone':'#CDC5B6','TT_Cream':'#D9CEB9'},
}
def rgb(h): return tuple(int(h[i:i+2],16)for i in (1,3,5))
def lin(c):
 x=c/255;return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
def srgb(x):return int(round(255*(12.92*x if x<=.0031308 else 1.055*x**(1/2.4)-.055)))
def sha(b):return hashlib.sha256(b).hexdigest()
def read_glb(p):
 data=p.read_bytes();assert len(data)>=20
 magic,version,length=struct.unpack_from('<4sII',data);assert magic==b'glTF' and version==2 and length==len(data)
 n,typ=struct.unpack_from('<I4s',data,12);assert typ==b'JSON';doc=json.loads(data[20:20+n])
 raw=data[20+n:];assert len(raw)>=8
 nb,tb=struct.unpack_from('<I4s',raw);assert tb==b'BIN\x00' and len(raw)==nb+8
 return data,doc,raw
def write_glb(doc,raw):
 data=json.dumps(doc,separators=(',',':'),ensure_ascii=True).encode();data+=b' '*((-len(data))%4)
 return struct.pack('<4sII',b'glTF',2,12+8+len(data)+len(raw))+struct.pack('<I4s',len(data),b'JSON')+data+raw
def extract(doc,raw,i):
 a=doc['accessors'][i];view=doc['bufferViews'][a['bufferView']];offset=8+view.get('byteOffset',0)+a.get('byteOffset',0)
 components={'SCALAR':1,'VEC3':3}[a['type']];dtype={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]
 size=np.dtype(dtype).itemsize;stride=view.get('byteStride',components*size)
 return np.ndarray((a['count'],components),dtype=dtype,buffer=raw,offset=offset,strides=(stride,size))
def floor_image(doc,raw,width=408,height=225):
 points=[]
 for m in doc['meshes']:
  for p in m['primitives']:
   points.append(extract(doc,raw,p['attributes']['POSITION']))
 vertices=np.concatenate(points);x0,z0=np.min(vertices[:,(0,2)],axis=0);x1,z1=np.max(vertices[:,(0,2)],axis=0)
 s=min((width-18)/(x1-x0),(height-16)/(z1-z0));cx=(x0+x1)/2;cz=(z0+z1)/2
 faces=[]
 for m in doc['meshes']:
  for p in m['primitives']:
   v=extract(doc,raw,p['attributes']['POSITION']);ii=extract(doc,raw,p['indices']).reshape(-1,3)
   base=np.array([srgb(x)for x in doc['materials'][p['material']]['pbrMetallicRoughness']['baseColorFactor'][:3]])
   for face in ii:
    tri=v[face];normal=np.cross(tri[1]-tri[0],tri[2]-tri[0]);norm=np.linalg.norm(normal)
    if norm<1e-8: continue
    normal/=norm
    # Shading at actual face orientation, not artificial recolor overlay.
    light=np.array([.30,.93,.20]);shade=.90+.10*abs(np.dot(normal,light))
    xy=[(width/2+(x-cx)*s,height/2+(z-cz)*s)for x,y,z in tri]
    faces.append((float(tri[:,1].mean()),xy,tuple(np.clip(base*shade,0,255).astype(int))))
 im=Image.new('RGB',(width,height),(14,29,38));draw=ImageDraw.Draw(im)
 for _,xy,col in sorted(faces,key=lambda row:row[0]):draw.polygon(xy,fill=col)
 return im
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--input',type=Path,required=True);ap.add_argument('--out',type=Path,required=True);a=ap.parse_args()
 a.out.mkdir(parents=True,exist_ok=True);models=a.out/'models';models.mkdir(exist_ok=True)
 report={'Version':'V12-Seabed-Material-Refit','Policy':'Same existing GLB geometry/BIN, only PBR baseColorFactor fields changed. Local candidate; not published.','Assets':{},'PaletteHex':PALETTES}
 preview=[]
 for biome,pal in PALETTES.items():
  for suffix in ('','_LOD1'):
   key='HabitatFloor_'+biome+suffix;src=a.input/(key+'.glb');orig,doc,raw=read_glb(src)
   revised=copy.deepcopy(doc);materials={}
   assert set(m['name']for m in revised['materials'])==set(pal),f'unexpected material slots {key}'
   for ma in revised['materials']:
    pbr=ma['pbrMetallicRoughness'];old=pbr['baseColorFactor'];assert len(old)==4 and old[3]==1 and 'baseColorTexture' not in pbr
    new=[lin(v)for v in rgb(pal[ma['name']])]+[1]
    materials[ma['name']]={'BeforeSRGB':'#%02X%02X%02X'%tuple(srgb(x)for x in old[:3]),'AfterSRGB':pal[ma['name']]}
    pbr['baseColorFactor']=new
   out=write_glb(revised,raw);p=models/(key+'.glb');p.write_bytes(out)
   fresh,j,binary=read_glb(p);assert binary==raw and sha(raw)==sha(binary)
   reverted=copy.deepcopy(j)
   for old,new in zip(doc['materials'],reverted['materials']):new['pbrMetallicRoughness']['baseColorFactor']=old['pbrMetallicRoughness']['baseColorFactor']
   assert reverted==doc, 'other GLB JSON property changed'
   assert j['accessors']==doc['accessors'] and j['meshes']==doc['meshes'] and j['nodes']==doc['nodes']
   tris=sum(j['accessors'][pr['indices']]['count']//3 for m in j['meshes']for pr in m['primitives'])
   report['Assets'][key]={'File':str(p.relative_to(a.out)),'SourceSHA256':sha(orig),'OutputSHA256':sha(fresh),'IdenticalBinaryChunkSHA256':sha(raw),'GeometryBytesPreserved':True,'ExactAllOtherJSONPreserved':True,'Triangles':tris,'Materials':materials,'UVAccessors':sum('TEXCOORD_0'in pr['attributes']for m in j['meshes']for pr in m['primitives']),'RobloxAssetId':None}
   if not suffix:preview.append((biome,floor_image(doc,raw),floor_image(j,binary)))
 (a.out/'seabed_material_refit_manifest.json').write_text(json.dumps(report,indent=2)+'\n')
 # Actual triangles + original/recolored PBR factors; no newly authored geometry.
 sheet=Image.new('RGB',(940,1120),(12,28,40));d=ImageDraw.Draw(sheet)
 head=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',27)
 sub=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
 d.text((18,13),'TEMPEST TIDE  /  SEABED PALETTE REFINEMENT',font=head,fill=(215,248,246))
 d.text((18,48),'Actual existing floor triangle raster · original vs revised PBR factor · no geometry changes',font=sub,fill=(157,194,201))
 d.text((63,79),'BEFORE',font=head,fill=(240,207,153));d.text((522,79),'AFTER',font=head,fill=(203,241,231))
 for idx,(name,old,new) in enumerate(preview):
  y=116+idx*248;d.text((22,y),name,font=sub,fill=(220,238,238));sheet.paste(old,(25,y+22));sheet.paste(new,(500,y+22))
 sheet.save(a.out/'Seabed_Actual_Geometry_Palette_Comparison.png')
 print('Verified',len(report['Assets']),'existing material-only GLBs; exact geometry/all other JSON preserved')
if __name__=='__main__':main()
