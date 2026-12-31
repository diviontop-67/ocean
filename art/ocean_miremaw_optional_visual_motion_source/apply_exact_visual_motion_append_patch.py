#!/usr/bin/env python3
"""Reconstruct exact optional visual-source variant from authorized immutable GLBs.
Standard library only. No runtime modification. Never overrides an existing file.
"""
import argparse,base64,hashlib,json,struct
from pathlib import Path
H=lambda b:hashlib.sha256(b).hexdigest()

def decode(b):
 assert b[:4]==b'glTF' and struct.unpack_from('<I',b,8)[0]==len(b)
 l,k=struct.unpack_from('<II',b,12);assert k==0x4e4f534a;j=json.loads(b[20:20+l]);n,k=struct.unpack_from('<II',b,20+l);assert k==0x004e4942;return j,b[28+l:28+l+n][:j['buffers'][0]['byteLength']]
def encode(j,d):
 js=json.dumps(j,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode();js+=b' '*((-len(js))%4);d+=b'\0'*((-len(d))%4)
 return struct.pack('<4sII',b'glTF',2,28+len(js)+len(d))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(d),0x004e4942)+d

def main():
 p=argparse.ArgumentParser();p.add_argument('--source-dir',type=Path,required=True);p.add_argument('--dest-dir',type=Path);args=p.parse_args();patch=json.loads((Path(__file__).resolve().parent/'EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json').read_text());out=[]
 for tier,row in patch['Rows'].items():
  src=args.source_dir/row['OriginalFilename'];orig=src.read_bytes();assert H(orig)==row['OriginalSHA256'],f'Unexpected authorized source: {src.name}'
  j,d=decode(orig);b=row['BaseCounts'];assert (len(j['bufferViews']),len(j['accessors']),len(j['animations']),len(d))==(b['BufferViews'],b['Accessors'],b['Animations'],b['BINBytes'])
  j['bufferViews']+=row['AppendBufferViews'];j['accessors']+=row['AppendAccessors'];j['animations']+=row['AppendAnimations'];d+=base64.b64decode(row['AppendBINBase64'],validate=True);j['buffers'][0]['byteLength']=len(d);der=encode(j,d);assert H(der)==row['DerivedSHA256'];out.append((row['DerivedFilename'],der));print(tier,len(der),H(der))
 if args.dest_dir:
  args.dest_dir.mkdir(parents=True,exist_ok=True)
  for f,b in out:
   p=args.dest_dir/f
   if p.exists():assert p.read_bytes()==b
   else:
    with p.open('xb') as fd:fd.write(b)
if __name__=='__main__':main()
