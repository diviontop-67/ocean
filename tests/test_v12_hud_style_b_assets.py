"""Original source-only Style B exact atlas and editable vector provenance."""
from pathlib import Path
from PIL import Image
import hashlib, json, xml.etree.ElementTree as ET
from collections import defaultdict
ROOT=Path(__file__).resolve().parents[1];ATLAS=ROOT/'assets/ui/hud_style_b'
KEYS={'Aim', 'SonicDisruptor', 'Coin', 'Weapon1', 'Health', 'Sonar', 'LookStick', 'BubbleRepeater', 'Fish', 'Inventory', 'RollLeft', 'Sub', 'Index', 'Home', 'ArcLance', 'Up', 'ReLevel', 'Grab', 'Merchant', 'More', 'Close', 'RollRight', 'Upgrade', 'Claw', 'MoveStick', 'Settings', 'TetherHarpoon', 'Dock', 'Map', 'Ability', 'Quest', 'Net', 'Weapon2', 'AttackFist', 'SkillFish', 'Down', 'Shield', 'Cargo'}
# These are exact original local source assets, never native upload IDs.
def sha(data):return hashlib.sha256(data).hexdigest()
m=json.loads((ATLAS/'atlas_manifest.json').read_text())
assert m['SchemaVersion']==1 and m['SourceOnly'] is True and m['NativePublished'] is False and m['NativeVerified'] is False
assert m['Pixels']=='RGBA8 straight alpha' and m['TileSize']==128 and m['Gutter']==4
assert set(m['Icons'])==KEYS and len(KEYS)==38 and [p['Index'] for p in m['Pages']]==[1,2]
assert {p.relative_to(ATLAS).as_posix() for p in ATLAS.rglob('*') if p.is_file()}=={'atlas_manifest.json','HudAtlas1.png','HudAtlas2.png'}|{'source_svg/'+k+'.svg' for k in KEYS}
pages={};seen=set();packed=rgba=0
for p in m['Pages']:
    assert p['AssetId'] is None and p['PNG']==f'HudAtlas{p["Index"]}.png' and p['Width']==680 and p['Height']==544
    file=ATLAS/p['PNG'];assert sha(file.read_bytes())==p['PNG_SHA256']
    im=Image.open(file);assert im.format=='PNG' and im.mode=='RGBA' and im.size==(680,544);im.load()
    data=im.tobytes();assert len(data)==p['RGBABytes']==680*544*4 and sha(data)==p['RGBA_SHA256'];pages[p['Index']]=im
    packed+=p['PackedBytes'];rgba+=len(data)
assert packed==332887 and rgba==2959360
for k,r in m['Icons'].items():
    assert r['AssetId'] is None and r['W']==r['H']==128 and r['Page'] in pages and r['Source']
    x,y=r['X'],r['Y'];assert x in range(4,680,136) and y in range(4,544,136) and x+132<=680 and y+132<=544
    assert (r['Page'],x,y) not in seen;seen.add((r['Page'],x,y))
    im=pages[r['Page']];crop=im.crop((x,y,x+128,y+128));assert sha(crop.tobytes())==r['RgbaSHA256'] and crop.getextrema()[3]==(0,255)
    for box in ((x-4,y-4,x+132,y),(x-4,y+128,x+132,y+132),(x-4,y,x,y+128),(x+128,y,x+132,y+128)):
        assert im.crop(box).getextrema()[3]==(0,0),k
    svg=(ATLAS/'source_svg'/f'{k}.svg').read_bytes();assert sha(svg)==r['SvgSHA256'];assert ET.fromstring(svg).tag.endswith('svg')
    # No external images/scripts or asset URI embedded in editable art.
    root=ET.fromstring(svg)
    for n in root.iter():
        assert not n.tag.endswith(('script','image','foreignObject'))
        assert all('rbxassetid://' not in v and 'http://' not in v and 'https://' not in v for v in n.attrib.values())
aliases=defaultdict(set)
for k,r in m['Icons'].items():aliases[r['RgbaSHA256']].add(k)
assert len(seen)==38 and len(aliases)==36 and {frozenset(v) for v in aliases.values() if len(v)>1}=={frozenset({'Grab','Claw'}),frozenset({'Cargo','Inventory'})}
print('Style B exact 38 SVG/PNG cells (36 distinct art designs + two exact intentional aliases), both 680×544 RGBA pages, transparent gutters, no native IDs PASS')
