"""Owner-authorized noncommercial original nonmusical large-creature ambient
SFX. Exact source, no claims of native sound registration or real species call.
No targeting, creature mechanics, fake warnings, loops or encounter changes."""
from pathlib import Path
import json,numpy as np
from build_owner_elevenlabs_sfx import sha,master,write_wave
ROOT=Path(__file__).resolve().parent/'audio_sources'/'elevenlabs_giant_sfx'
SPECS={'Wildlife.LargeDistantCall': {'stem': 'Giant_Fish_Distant_Call_elevenlabs.io', 'frames': 192000, 'fadeIn': 0.04, 'fadeOut': 0.14, 'targetPeak': -12.5}, 'Wildlife.LargeCloseBreath': {'stem': 'Giant_Fish_Close_Breath_elevenlabs.io', 'frames': 119040, 'fadeIn': 0.03, 'fadeOut': 0.12, 'targetPeak': -13.0}, 'Wildlife.LargePassingWater': {'stem': 'Giant_Fish_Passing_Water_elevenlabs.io', 'frames': 167040, 'fadeIn': 0.04, 'fadeOut': 0.12, 'targetPeak': -12.0}}
def build(root=ROOT):
 r=json.loads((root/'PROVENANCE.json').read_text());result={}
 for k,spec in SPECS.items():
  item=r['Sources'][k];mp3=root/item['Original']['File'];pcm=root/item['DecodedFloat32Stereo']['File']
  assert sha(mp3)==item['Original']['SHA256'] and mp3.stat().st_size==item['Original']['Bytes']
  assert sha(pcm)==item['DecodedFloat32Stereo']['SHA256'] and pcm.stat().st_size==8*spec['frames']
  result[k]=master(np.fromfile(pcm,dtype='<f4'),spec)[0]
 return result
