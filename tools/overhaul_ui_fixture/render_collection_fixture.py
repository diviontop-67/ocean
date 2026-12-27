#!/usr/bin/env python3
"""Offline raster of actual collection/gallery view widget fixture.

Run the Lune collection test with an output JSON path, then give this script
that path and an output directory. Reuses the existing source UI rasterizer's
layout/painting functions, with no writes to the game's shared previews.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import argparse, hashlib, io, json

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('fixture', type=Path)
parser.add_argument('output', type=Path)
parser.add_argument('--art-dir', type=Path, help='Original source <CANONICAL_ID>.png illustrations; no live IDs or Studio import.')
parser.add_argument('--extension-art-dir', type=Path, help='Explicit optional source-only Zebra card manifest; no change to original seven art checks.')
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
out = args.output.resolve()
out.mkdir(parents=True, exist_ok=True)
# Existing visualization source has a separate batch-materialization suffix.
# Load only definitions and redirect its fixture path; do not run that batch.
source = Path(__file__).with_name('render_fixture.py').read_text()
head, sep, _ = source.partition('labels=')
if not sep:
    raise RuntimeError('Shared GUI rasterizer layout changed; inspect adapter.')
head = head.replace('ROOT=Path(__file__).resolve().parents[2]', f'ROOT=Path({str(root)!r})')
head = head.replace("OUT=Path(os.environ.get('TT_UI_FIXTURE_DIR') or ROOT/'_tmp_ui_preview').resolve()", f'OUT=Path({str(out)!r})')
head = head.replace("D=json.loads((OUT/'widget_fixture.json').read_text())", f'D=json.loads(Path({str(args.fixture.resolve())!r}).read_text())')
# The production theme uses GothamBlack. Map this heavy weight to the
# installed bold raster approximation, not to a misleading thin regular face.
if "'Black' in n.get('Font','')" not in head:
    head = head.replace("'Bold' in n.get('Font','')", "any(w in n.get('Font','') for w in ('Bold','Black','Heavy'))")
ns = {'__file__': str(Path(__file__).with_name('render_fixture.py'))}
exec(compile(head, 'shared_source_ui_rasterizer', 'exec'), ns)
CANONICAL = {'PEBBLEFIN', 'DARTFIN', 'BRISTLEBACK', 'NEEDLEFIN', 'ANCHORJAW', 'GLOWGILL', 'MIREMAW'}
EXTENSION = {'ZEBRAANGELFISH'}
verified_art = {}
def load_art(directory, allowed, extension=False):
    manifest = json.loads((directory / 'artwork_manifest.json').read_text())
    if manifest.get('SchemaVersion') != 1 or manifest.get('SourceOnly') is not True or manifest.get('NativePublished') is not False:
        raise RuntimeError('Unknown original artwork manifest schema')
    if set(manifest.get('Cards', {})) != allowed:
        raise RuntimeError('Incomplete or unexpected exact artwork roster')
    if extension and manifest.get('Status') != 'StagedDefaultDisabledExtension':
        raise RuntimeError('Extension artwork is not a source-only staged original')
    for key, row in manifest['Cards'].items():
        if key in verified_art or row.get('File') != key + '.png' or row.get('RobloxImageId') is not None:
            raise RuntimeError(f'Invalid artwork species/path: {key}')
        raw = (directory / row['File']).read_bytes()
        if hashlib.sha256(raw).hexdigest() != row.get('SHA256'):
            raise RuntimeError(f'Source artwork SHA mismatch: {key}')
        if extension:
            actual_source = (root / row['SourceGLB']).resolve()
            expected_source = (root / 'art/ocean_checkpoint_02/creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb').resolve()
            if actual_source != expected_source or hashlib.sha256(expected_source.read_bytes()).hexdigest() != row.get('SourceSHA256'):
                raise RuntimeError('Extension card is not from the approved exact skinned source')
        art = Image.open(io.BytesIO(raw))
        if art.format != 'PNG' or art.mode != 'RGBA' or art.size != (row.get('Width'),row.get('Height')) or art.size != (512,320):
            raise RuntimeError(f'Artwork dimensions/format mismatch: {key}')
        art.load();verified_art[key] = art
if args.art_dir:
    load_art(args.art_dir,CANONICAL)
if args.extension_art_dir:
    load_art(args.extension_art_dir,EXTENSION,True)

def art_layer(im, node, rect, clip):
    """Paint only an actual Collection ImageLabel emitted by the view."""
    prefix = 'CollectionImage_'
    name = node.get('Name', '')
    if not name.startswith(prefix) or node['ClassName'] != 'ImageLabel':
        return False
    key = name[len(prefix):]
    # Only exact known game IDs, never an arbitrary fixture file reference.
    if key not in CANONICAL|EXTENSION:
        return False
    x, y, w, h = [round(v) for v in rect]
    if w <= 0 or h <= 0:
        return True
    layer = Image.new('RGBA', (w, h))
    draw = ImageDraw.Draw(layer)
    if key in verified_art:
        art = verified_art[key].copy()
        art.thumbnail((max(1, w-4), max(1, h-4)), Image.Resampling.LANCZOS)
        layer.alpha_composite(art, ((w-art.width)//2, (h-art.height)//2))
    else:
        label = 'ART NOT AVAILABLE'
        f = ns['font'](10, True)
        draw.text(((w-draw.textlength(label,font=f))/2, max(0, h//2-5)), label, font=f, fill=(202,221,238))
    left=max(x,round(clip[0]),0); top=max(y,round(clip[1]),0)
    right=min(x+w,round(clip[0]+clip[2]),im.width); bottom=min(y+h,round(clip[1]+clip[3]),im.height)
    if right>left and bottom>top:
        im.alpha_composite(layer.crop((left-x,top-y,right-x,bottom-y)),(left,top))
    return True

for name, entry in ns['D'].items():
    w, h = entry['Size']
    im = Image.new('RGBA', (w, h), (8, 22, 33, 255))
    drawer = ImageDraw.Draw(im)
    drawer.rounded_rectangle((5, 15, w-6, h-15), radius=16, fill=(12, 29, 42), outline=(69, 121, 130), width=1)
    preview = False
    for _, __, node, rect, clip, rot in ns['collect'](entry['Tree'], entry['Size'], device_edges=True):
        if art_layer(im,node,rect,clip):
            preview=True
        else:
            ns['draw_node'](im, node, rect, clip, rot)
    framed = Image.new('RGB', (w, h+46), (12, 26, 37))
    framed.paste(im.convert('RGB'), (0, 23))
    drawer = ImageDraw.Draw(framed)
    title = name.replace('collection_', '').replace('_', ' ').upper()
    drawer.text((10, 4), title, font=ns['font'](11, True), fill=(231, 242, 239))
    footer = ('ORIGINAL CARD ART · IMPORT PREVIEW · NOT STUDIO' if verified_art else 'IMAGE IMPORT FIXTURE · NO SOURCE ART · NOT STUDIO') if preview else 'SOURCE UI FIXTURE · NOT STUDIO'
    drawer.text((10, h+29), footer, font=ns['font'](9), fill=(151, 190, 198))
    framed.save(out / (name + '.png'), optimize=True)
print(f'Rendered {len(ns["D"])} source collection fixtures to {out}')
