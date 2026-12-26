#!/usr/bin/env python3
"""Offline raster of actual collection view widget fixture; no fish art.

Run the Lune collection test with an output JSON path, then give this script
that path and an output directory. Reuses the existing source UI rasterizer's
layout/painting functions, with no writes to the game's shared previews.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import argparse

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('fixture', type=Path)
parser.add_argument('output', type=Path)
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
for name, entry in ns['D'].items():
    w, h = entry['Size']
    im = Image.new('RGBA', (w, h), (8, 22, 33, 255))
    drawer = ImageDraw.Draw(im)
    drawer.rounded_rectangle((5, 15, w-6, h-15), radius=16, fill=(12, 29, 42), outline=(69, 121, 130), width=1)
    for _, __, node, rect, clip, rot in ns['collect'](entry['Tree'], entry['Size'], device_edges=True):
        ns['draw_node'](im, node, rect, clip, rot)
    framed = Image.new('RGB', (w, h+46), (12, 26, 37))
    framed.paste(im.convert('RGB'), (0, 23))
    drawer = ImageDraw.Draw(framed)
    title = name.replace('collection_', '').replace('_', ' ').upper()
    drawer.text((10, 4), title, font=ns['font'](11, True), fill=(231, 242, 239))
    drawer.text((10, h+29), 'SOURCE UI FIXTURE · NOT STUDIO', font=ns['font'](10), fill=(151, 190, 198))
    framed.save(out / (name + '.png'), optimize=True)
print(f'Rendered {len(ns["D"])} source collection fixtures to {out}')
