# Reference Notes

Honest, per-image notes on the 16 reference screenshots in `water_references/` and the four contact sheets, with sampled colours, concrete shape/linework observations, what to borrow, and what **not** to copy. Companion to `ART_BIBLE.md` (binding rules live there; this file is the evidence behind them).

## Method and caveats

- Every file in `water_references/` is a **1080×2424 phone screenshot** of an image-sharing app (status bar, captions, like buttons included). The artwork itself is the near-square band **y ≈ 490–1570** (1080×1080) in 15607–15615 and 15617–15621; 15606 is slightly taller (y ≈ 445–1596 with captions); 15616 is a white-background slide whose panels span y ≈ 510–1570.
- All colours below were **sampled from pixels with Python PIL** (median-cut quantisation of the artwork crop, plus targeted region statistics for panels, gradients and line masks). Percentages are approximate shares of the quantised artwork pixels. Luminance values quoted are CIE L\*.
- **Contact sheets** `contact_1.png`–`contact_4.png` are 2160×4848 2×2 composites of the same screenshots with filename labels, in row-major order:
  - `contact_1.png`: 15606 (TL), 15607 (TR), 15608 (BL), 15609 (BR)
  - `contact_2.png`: 15610 (TL), 15611 (TR), 15612 (BL), 15613 (BR)
  - `contact_3.png`: 15614 (TL), 15615 (TR), 15616 (BL), 15617 (BR)
  - `contact_4.png`: 15618 (TL), 15619 (TR), 15620 (BL), 15621 (BR)
  They contain no new information; use them for fast orientation and review the originals for detail.
- **Honest gaps:** there are **no sunset, 3D, gameplay-camera, top-down/tiling, motion or Roblox screenshots** in the set. The warm sunset palette in `ART_BIBLE.md` §2.3 is therefore *derived*, not sampled; the cool dusk variant is anchored to sampled 15611 colours. Motion rules (scroll speeds, breathing periods, twinkle) are authored, not observed. The set is also incomplete for two creators: magic.cg slides are 1/7–7/7 (complete) and candice.mak.artist is 1/6–6/6 (complete), but the niniphearts series only includes **2/4, 3/4 and 4/4** (slide 1/4, presumably bubbles, is missing).

---

## 15606.png — `contact_1.png` top-left

**What it is:** magic.cg / "KantaKerro" — *WATER TUTORIAL* (slide 1/7), cover slide. A library of bright blue anime-style water forms on a near-black navy field.

**What it shows:** 7–8 separate water forms arranged like a sticker sheet: a ribbon wave with a foam rim (top-left), a curling "C" wave (top-right), a small orb, a short squiggle/smile shape, a spiky vertical fountain, a fan/lotus splash, a wide cup/crown splash (bottom-left) and a tall tornado column with a mushroom cap (bottom-right). Each form is built from a saturated blue body, pale cyan-to-white chunky rim strokes, thin white inner flow lines, small detached droplets, and a soft dark-cyan halo.

**Sampled colours:** background `#03141E` 48–53%; foam/highlight `#EAF8FA` 10–11%; light cyan `#90D7F5` 10–11%; cyan glow/rim `#69D2F9` 7%; mid blue body `#2789E8` 5–6%; dark halo `#0B344B` 6–7%; mid halo `#1E4D67` 5%; secondary `#236594` 2%, `#59A7DC` 1.6%. Illustration-pixel percentiles (excluding background): p30 `#2B8AE4`, p50 `#64D5FF`, p70 `#82D5FF`, p90 `#EAFEFF`.

**Concrete observations:**
- Rims are white with a cyan fringe, strongly variable in width (thin at ends, 2–3× thicker on the top/lit arcs), edged with short brushy teeth; the underside of rims has a pale-cyan step, not a dark outline.
- Thin interior lines (roughly 1/4–1/6 of rim thickness) run parallel to the rim, then peel off into the body like muscle/fold lines.
- A few droplets/chips detach from the rim and fade; they share the rim's two-tone read (white top-left, blue underside).
- The dark halo is a soft, wide glow around the silhouette (not a hard drop shadow), blending into the black field through `#0B344B` and `#1E4D67`.

**Borrow:** palette relationship (dark navy field → saturated mid blue body → pale cyan/white rim → soft halo); variable rim thickness and brushy teeth; inner flow lines thinner than rims; rim → chips → spray reading order; chips carrying the two-tone highlight.

**Do not copy:** the near-black void background (our ocean sits in a lit world); pure cyan `#69D2F9` as a body colour (our body tokens are `LightCyan → MidBlue → DeepBlue`); anime "solid rope" water physics (the tornado, floating orbs and hovering squiggles do not read as real ocean); literal placement/composition of the sticker sheet.

**Informs:** `ART_BIBLE.md` §2.1, §3.2, §3.5.

---

## 15607.png — `contact_1.png` top-right

**What it is:** magic.cg slide 2/7 ("Let's start with basic shape").

**What it shows:** the first step of the tutorial: 8 flat blobs in a single light blue on pure black, with a few thick, simple white highlight blobs. No gradients, no shadow, no glow — pure shape design.

**Sampled colours:** black background `#010102` 86%; flat shape blue `#84C4FB` 13%; white highlight `#DDEEF3` 1%; minor edge greys `#304F68`, `#1E3449` (anti-aliasing only).

**Concrete observations:**
- The shapes are asymmetric, lumpy cut-outs — roughly circular/teardrop forms with 3–5 bulges, not perfect circles. Several carry a separate small satellite blob.
- Highlights are simple comma/dash blobs sitting on the upper-left of each form, sometimes stretching off the edge; one or two highlights are detached from the main shape.
- Value structure is intentionally minimal: flat base + white highlight only. The point is silhouette and highlight placement.

**Borrow:** the "silhouette first" discipline and the shape vocabulary (asymmetric lumpy masses + satellites); highlight blobs sit upper-left and read as shapes of their own.

**Do not copy:** the pure black background and the single-flat-blue finish (our water needs 3–4 bands, §3.1); literal blob outlines as wave shapes.

**Informs:** §1 (shapes before rendering), §3.1, §3.5 (highlight placement).

---

## 15608.png — `contact_1.png` bottom-left

**What it is:** magic.cg slide 3/7: adding the shadow layer and the first highlight ("clip shadow in a darker base colour, add a shine/highlight").

**What it shows:** one hero blob on black, now with a two-tone body, a white highlight mass on the upper-left, and small detached droplets. Palette: `#020305` 73%; white highlight `#EFF3F5` 10%; deep body blue `#1B64CD` 5.3%; light body blue `#89C6F8` 4%; dark edge `#193052` 2.5%; transitional `#2B5895` 1%, `#2B496F` 1.3%; anti-alias greys `#9CA2A8`, `#58708C`.

**Concrete observations:**
- **Two-value body with a scalloped boundary:** the lit region (`#84C5FD`–`#89C6F8`) wraps the upper-left; the deep region (`#1B64CD`–`#1B65CE`) occupies the centre/lower-right. The boundary is a hand-drawn wavy/scalloped curve with 4–6 bulges, not a straight Lambert terminator.
- The highlight is a thick white cap on the top/top-left edge with 2–3 jagged drips hanging down over the lit blue; a small secondary highlight strip sits apart.
- Two small satellite droplets at left and right have their own tiny rim highlight + deep body, repeating the parent's shading logic.
- No glow yet; the shapes sit directly on black. No pure black inside the water form.

**Borrow:** the scalloped light/shadow boundary (hand-painted, not a straight gradient), the white highlight cap with drips, satellite droplets inheriting local shading, deep shadow colour `#1B64CD` (matches our `DeepBlue` #1F5FD0).

**Do not copy:** stopping at two body values (we add a mid step and a navy step: 3–4 bands total); the highlight cap covering only the top (our specular band is broken across the upper third of the lit face).

**Informs:** §3.1, §3.2, §3.5.

---

## 15609.png — `contact_1.png` bottom-right

**What it is:** magic.cg slide 4/7: adding a blue glow/shine behind the layers plus a bottom shine.

**What it shows:** the same blob now with a soft outer halo and a subtle lighter strip near the bottom edge. Measured horizontal scan through the blob centre (y = 803, 1080-px image): background `#000000` to x≈328 → halo `#090C14`/`#2E4162`/`#324871` from ≈328 to 396 → rim highlight `#92D1F5` at ≈396–412 → deep body `#1E65BE`/`#1B65CE` 412–664 → returning rim `#85C0FE` at 664–668 → transition `#6594D8` → halo `#2E4162` → `#080B10` by ≈784.

**Sampled colours (blob crop):** body p25 `#125FCA`, p50 `#1B67CE`; mid lit body `#226CD0`; rim/lit `#85C5FA`; highlight p95 `#F0FEFF`, p99.5 `#FFFFFF`; halo `#22344F`–`#30466A`; bottom shine area `#2E8EE0`–`#6599DE`.

**Concrete observations:**
- **Halo geometry (measured on rows y = 790–816, averaged):** the body spans x ≈ 396–664 (≈ 260–270 px wide; rim highlights `#84C4F8` left, `#5F8CD1` right; body `#1B65CE`). Halo luminance falls to half of its edge value by ≈ 20 px beyond the lit rim (≈ 8–10% of body width) and ≈ 45–50 px beyond the shadow rim (≈ 17%); the faint tail reaches background at ≈ 55–65 px left and ≈ 120 px right beyond the rims (≈ 20–45% of body width per side). Halo colours run `#426094` → `#2E426B` → `#223049` → `#0D111C`. It is not uniform: wider on the shadow side than on the lit rim and weaker near the bottom.
- Rim highlight is brightest on the upper-left and upper-right shoulders, thinner along the lower edge; the white `#F0FEFF` cap stays a minority of the rim.
- The bottom "shine" is a subtle lighter-blue band just inside the lower silhouette (not a reflection, no sky detail).

**Borrow:** the halo treatment (≈ 10% half-falloff past the lit rim, ≈ 17% past the shadow rim, with a faint tail; the bible tightens our target to 8–15% per side) and its low-alpha colour range; rim highlight concentrated upper-left; bottom bounce as a small lighter-blue strip; satellites keep their own tiny rims and body, with the same halo.

**Do not copy:** an identical closed outline on many shapes (foam must break); a halo so large/strong it merges nearby shapes into a fuzzy mass at gameplay distance.

**Informs:** §3.1, §3.2, §3.5, §5.3.

---

## 15610.png — `contact_2.png` top-left

**What it is:** magic.cg slide 5/7: overlay gradient, sparkle/dot details, and reduced glow opacity.

**What it shows:** a flatter, wider version of the blob with a purple-to-cyan overlay gradient, an overlay highlight layer, random dots and a thin arc line, and a dimmer, tighter glow. The body now shifts from blue at the top to brighter cyan-blue at the bottom.

**Sampled colours:** background `#04090B` 68%; halo `#264C67` 6%, `#19364B` 4.3%, `#34658F` 2.7%; body `#2790E6` 4.7%, `#2582ED`, `#2FAAE9` (bottom); overlay light `#91DCF5` 2.8%, `#78CFFA`, `#5BA5DA`; highlight `#EAF6F7` 6%, brightest `#F0FEFD`; glow band mean `#1D3A50`, p90 `#294D6C`.

**Concrete observations:**
- Body gradient now runs roughly `#335E8C` → white cap `#F0FEFD` → `#2582ED` → `#2791E8` → `#2FAAE9` toward the bottom: the bottom edge picks up a brighter cyan-blue bounce.
- Detail layer is deliberately sparse: a handful of small dots/specks and one thin arc line — used as accents, not texture.
- Glow is reduced in opacity and tighter than slide 4/7; the highlight cap is flatter and wider, with a clean blobby edge.

**Borrow:** the bright bottom bounce (`#2E8EE0`–`#2FAAE9`) as an optional small underside rim; the **detail budget** (one thin arc + a few specks per form); lower-alpha tighter halo.

**Do not copy:** the purple→cyan overlay gradient on water bodies (outside our palette; bodies stay in the sampled blue/teal ramps); always making the bottom brighter than the top regardless of light direction; random floating dots disconnected from flow.

**Informs:** §2.1, §3.5, §3.6 (detail budget).

---

## 15611.png — `contact_2.png` top-right

**What it is:** magic.cg slide 6/7 ("Btw you can play with colors!"): two colour variants of the spherical water form.

**What it shows:** an upper indigo/violet-blue orb and a lower bright-cyan orb, each on black with a dark teal halo, a thin diagonal shine line and two small 4-point sparkle stars.

**Sampled colours:**
- Upper indigo orb: background `#030608` 80%; halo `#20344F` 3.5%, `#284D68` 3.1%; body percentiles p30 `#354974`, p50 `#4E5DA4`, p75 `#8398CF`, p95 `#E4ECEE`; dominant quantised `#3C54C9` 3%, `#4C679F` 2%, `#9AACE5` 2%, `#335F92` 2%, `#9AACE5` light.
- Lower cyan orb: p30 `#285887`, p50 `#23A9E8`, p75 `#40BCE9`, p95 `#D6FFFF`; quantised `#27B2E7` 4%, `#74DFF7` 1%.

**Concrete observations:**
- Each variant keeps the same value structure (dark halo → deep edge → mid body → bright light edge → white highlight); only the hue family shifts (indigo ↔ cyan).
- Sparkles are tiny 4-point crosses (vertical needle slightly longer) plus 1–2 dots, placed near the highlight side; they are pure white at the centre.
- The diagonal shine line is a hairline stroke, much thinner than the highlight mass; it reads as a special accent rather than general texture.

**Borrow:** the cool-variant token set (`DuskNavy` #20344F, `DuskIndigo` #3C54C9, `DuskIndigoMid` #4E5DA4, `DuskLavender` #9AACE5, `DuskCyan` #74DFF7, `CyanVariantBody` #23A9E8) for the cool dusk modifier; the sparkle glyph design (4-point star + dot); the principle that colour variation stays inside one hue family and preserves the value ladder.

**Do not copy:** violet/indigo as the dominant open-ocean body (it is only a cool-light modifier in our bible); sparkles floating in empty space (ours sit only on sun-facing foam/ripple peaks, §3.5).

**Informs:** §2.2, §2.3, §3.5.

---

## 15612.png — `contact_2.png` bottom-left

**What it is:** magic.cg slide 7/7 ("More examples & references"): the summary library of water forms.

**What it shows:** 7–8 different water-form archetypes on a dark navy field: ribbon/arch wave, hook/curl, small sphere, horizontal squiggle, geyser/fountain column, fan/shell splash, wide cup/crown splash, tall tornado/column. All share white rims, cyan-to-blue bodies, thin inner lines and soft halos.

**Sampled colours:** background `#07121E` 47%, halo `#0F304F` 11.4%, secondary halo `#214A6E` 3.8%; foam/highlight `#EAF8FA` 10.1%, brightest `#FEFEFE`; light cyan `#94E1F5` 9.5%; cyan `#68D0F5` 6.1%; mid blue `#3390E5` 3.8%, `#52A7DD` 2.6%, `#2E7BDC` 1.2%; deep/mid `#276193` 2.3%. Illustration percentiles: p30 `#5F8DB0`, p50 `#6CCDF4`, p70 `#92DBFE`, p90 `#F0F9FE`.

**Concrete observations:**
- Distinct silhouette archetypes with one shared shading grammar: rim thickness varies from thin whisker tips to broad white masses; inner crack lines are roughly 1/4–1/6 of rim thickness and often branch once; detached chips and specks appear near the broken ends.
- Some forms have internal "second rims" (a white arc nested inside a larger wave), producing layered reading depth without extra colours.
- Halo treatment is consistent across all forms (same dark teal-navy edge `#0F304F`), which is what makes the sheet feel like one set.
- Value hierarchy is strict: body never approaches white; only rims, inner arcs, sparkles and droplet cores reach `#EAF8FA`–`#FEFEFE`.

**Borrow:** the six-to-eight reusable crest/foam archetypes (ribbon, hook, cup/crown, fan, column, orb) as the vocabulary for wave meshes and foam decals; consistent halo edge colour; rim:crack thickness ratio 4–6:1; strict value hierarchy.

**Do not copy:** rope-like solid curls, tornado/vortex columns and hovering balls as ocean features; placing all eight archetypes in one view (our gameplay frame holds 1–3 hero crests).

**Informs:** §3.2, §3.4 (shape vocabulary), §3.5, §3.6.

---

## 15613.png — `contact_2.png` bottom-right

**What it is:** niniphearts tutorial, slide **2/4** — caustics. A step-by-step panel tutorial: flat base colour, diagonal gradient, blurred circle-mesh, offset lightened duplicate, details, and a final caustic tile. (Slides 1/4 and, if any, 5/4 are not in this folder.)

**What it shows (panels):** base-colour panel; gradient panel (dark corner → bright corner); blurred circle-mesh panel; lightened/offset mesh panel; final tile of caustic cells with bright web lines.

**Sampled colours:**
- Base panel: `#086C99` (p10 `#066B98`, p90 `#0B6D9B`); overall image share `#046D98` 18.7%.
- Gradient panel: mean `#157BA0`, p90 `#42AFC6`, p99 `#4CB4CC`; diagonal samples run from `#44B3C8` (bright corner) → `#2F99B8` → `#0A7EA5` → `#00719D` → `#006495` (dark corner).
- Blurred mesh panel: `#1D8EB1` (6.3% overall), `#3AA7C2`, `#44B0C9`; offset/lightened panel p90 `#57BAD9`, p99 `#6ED3EE`.
- Final tile: mean `#3899BA`, p50 `#2D92B5`, p90 `#8DD0E6`, p99 `#E0FAFF`; deepest 3% `#005E87`; brightest 1% `#E6FCFE`, 0.2% `#EDFDFF`. Web brightness mask (`r>140, g>215`) mean `#C6EEFA`; cell mid-tone `#2B94B6`; deep cell `#026B95`.

**Concrete observations:**
- **Final cell pattern:** irregular rounded polygons, 3-way junctions (no crisp 4-way crosses), one clearly large cell dominating the tile flanked by medium and small cells. Cell interiors grade from deep blue-teal to medium teal with soft airbrushed patches; the cell edge nearest the bright corner is lighter.
- **Web thickness measured on the final tile (275 px wide):** bright runs of 4 px and 4–10 px on regular edges, 8–10 px near junctions, one 24 px blob at a star junction — i.e. about **1.5–3.6% of tile width**, thicker at junctions.
- Lines have a soft halo/blur; the hot core is near-white `#E0FAFF`–`#EDFDFF`, the mid stroke `#8DD0E6`–`#C6EEFA`, the surrounding teal lift `#57BAD9`. There is no pure white flat fill.
- The mesh source is a set of blurred circles, which is why the cells are round-lobed rather than straight-edged; the final adds small details (soft spots, secondary thin lines) inside larger cells.

**Borrow:** cell-construction recipe and topology ratios (1 large, 3–5 medium, 4–8 small per tile; rounded edges; 3-way junctions); measured web widths; three-layer stroke (teal lift → mint → near-white core); cell-size hierarchy and diagonal light gradient; base `#086C99` / mid `#1D8EB1` / light `#42AFC6` / highlight `#E0FAFF` tokens.

**Do not copy:** the blurred-circle mesh look as a finished texture (too lens-like/uniform if tiled directly); a perfectly uniform net (our lines break ~15% of edges and thicken at junctions); using white web brightness everywhere (hot cores only at junctions/peaks); repeating the tile without two-layer scroll and large repeat distance.

**Informs:** §2.1, §3.4(A), §5.1 (tiled `Texture` layers).

---

## 15614.png — `contact_3.png` top-left

**What it is:** niniphearts tutorial, slide **3/4** — underwater scene. Panels: flat base colour, vertical gradient, surface wave texture, rays, blurred/mid-opacity rays, bubbles texture, final, plus a note to add blurred light spots on the surface.

**What it shows (final panel):** deep blue underwater view: a bright turquoise surface band at the top with blurred wavy ripple streaks, 4–6 soft diagonal light shafts fading toward the bottom, tiny pale bubbles clustered under the surface, and a smooth gradient from teal-blue at the top to very dark navy at the bottom.

**Sampled colours:**
- Base panel: `#012847` (p50), share 15% of artwork; gradient panel strips: top `#013D5B`–`#02587B`, bottom `#001D31`–`#001526`.
- Final panel depth strips (top → bottom, 8 strips): `#0D6185` → `#267DA4` (surface streaks, p90 `#53A7D3`, p99 `#7DDAFF`) → `#1B769C` → `#045E82` → `#014C6F` → `#013F5F` → `#01324E` → `#012339`.
- Whole artwork: brightest 1% `#6EC3E9`, brightest 0.1% `#9EE3FC`; shaft/surface p90 `#2C82AA`, p95 `#3F93BC`, p99 `#5FB0DA`, p99.9 `#8CDDFF`; bubbles panel `#054E6F` mean with highlights around `#79A9BE`.

**Concrete observations:**
- **Depth ramp is smooth and continuous**, not banded: about 8 distinguishable values from `#0D6185` to `#012339`. The bottom never goes black; it holds navy `#012339`.
- **Surface band** occupies roughly the top 10–12% of the frame and consists of blurred, mostly horizontal wavy streaks with a few brighter merged highlights (simulating refraction squiggles), brightest near the top-centre.
- **Shafts** originate at the surface, are widest there, soft-edged, and fade out around 50–65% of frame depth; the tutorial's own panels show many fine rays at full opacity, then blurred at ~50% opacity — the final reads as soft beams, not hard lasers.
- **Bubbles** are small pale dots (some slightly elongated) clustered in the upper 35% of the frame, with a few stragglers below; they are sparse, not a particle storm.

**Borrow:** the exact depth-stack colours (surface `#0D6185`, upper `#014F72`/`#024D6F`, mid `#013F5F`/`#01324E`, abyss `#012339`); surface band height (~10–12%) and streak approach; shaft count (4–6 bold beams), taper and fade depth; bubble size/clustering and sparse count.

**Do not copy:** the very fine, many-ray version from the work-in-progress panels; horizontal banding that ignores perspective; putting bubbles uniformly through the whole column; a photoreal mirror surface (none is shown here, and none is allowed).

**Informs:** §2.1, §3.1 (underwater stack), §3.5, §5.1 (shafts, bubbles).

---

## 15615.png — `contact_3.png` top-right

**What it is:** niniphearts tutorial, slide **4/4** — droplets. Step-by-step: base colour → gradient (medium dark to medium light) → highlights on one side → shadow crescent on the edge on the highlight side → reflection (bounce light) inside the shadow.

**What it shows:** clusters of tilted elongated droplets (about 1.4:1 to 1.8:1 ellipses, long axis pointing down-left/camera) on a flat grey-blue background, each with a pale highlight blob on the upper-left, a dark crescent on the opposite lower-right edge, and a thin light bounce line inside the dark crescent.

**Sampled colours:** background `#86A8BB` (~82% of the slide); droplet pixels by luminance percentile: p1 `#000815`, p5 `#0D2230`, p15 `#3D4B57`, p30 `#69818D`, p50 `#7C949F`, p70 `#97ACB3`, p85 `#B7CACE`, p95 `#E9F7F8`, p99 `#FEFFFF`. Quantised droplet tones: shadow `#3A4B58`, mid `#77919C`, light `#B3C8CB`, bounce `#627986`, highlight `#E0EEEF`.

**Concrete observations:**
- Step 3 adds the highlight only on **one side** (upper-left); step 4 puts the dark shadow on the **opposite edge, on the same side where the highlight sits** — i.e. the dark crescent hugs the silhouette right next to the lit cap, not the centre.
- The final step inserts a mid-light "reflexion" sliver inside the dark crescent (light bouncing off the transparent body), which is what makes the drop read as liquid/glass without any refraction.
- Droplets are grouped in clusters of one large + 2–3 medium + several small satellites, all sharing the same light direction.

**Borrow:** the 5-step droplet/drop recipe for our bubble, spray-chip and sparkle sprites; the bounce-light-inside-shadow trick; cluster size hierarchy. **Re-tint into our palette** (do not keep grey): highlight `FoamWhite`/`CausticWhite`; body `ShallowTealLight`/`LightCyan` at 30–60% alpha; shadow crescent `DeepestNavy`/`NavyOutline`; bounce `MintHalo` at 50–70%.

**Do not copy:** the monochrome grey-blue rendering and grey background; the tutorial's flat background hue.

**Informs:** §3.2 (chips), §3.5 (bubbles/droplets), §5.1 (two-to-three-tone particle sprites).

---

## 15616.png — `contact_3.png` bottom-left

**What it is:** candice.mak.artist — *water study.* (slide 1/6). Overview of a 5-step painted teal water-surface study, plus a small real-photo caustics reference ("ref") and a large final crop.

**What it shows:** five numbered panels (1 gradient + sketch, 2 filled shapes, 3 bright accents, plus the "ref" photo and the big result) and a large final image at right: a top-down stylised view of turquoise water made of interlocking loops and S-ribbons — white/mint thick cores, soft mint halos, translucent dark teal trough blobs, bright cyan fills and lime-green highlight dabs.

**Sampled colours (artwork band, UI excluded):** white slide `#F1F3F3`; dominant teals `#16A295` 35–40%, `#18E3D6` 6–7%, `#16CEAE` 5.4%, `#0B6F6E` 3.6%, `#047B84` 2%; highlights `#58ECDE` 3%, `#A0EFE9` 0.9%; dark teal `#06797B`, `#0B917A`; warm/lime mask (~2,550 px): mean `#7BEAA7`, p90 `#90FEC9`; bright-mint mask mean `#71F8E8`; pure white (incl. slide) 31%.

**Concrete observations:**
- **Workflow order matches our layering order:** flat gradient + loose sketch → paint in dark teal trough blobs and bright cyan areas → add white/mint accent lines → add lime reflections and pale fills. The finished painting still shows faint translucent sketch loops under the paint (hand-painted feel).
- Final composition holds about **8–12 major ribbon shapes**, with 2–3 large sweeping S-curves dominating and the rest as supporting loops; the flow drifts diagonally from upper-left to lower-right.
- Linework hierarchy: thick white-mint cores (measured later in 15621 at 2.5–3.3% of frame width) with a 2–3× wider mint halo, plus thinner echo lines; loops are asymmetric — crisp on the lit side, smeared on the other.
- Troughs are soft-edged dark-teal blobs under the loops; cyan fill patches sit inside loop eyes; lime dabs are small and sparse.
- The "ref" photo (real caustics on dark blue with lime-yellow patches and a fine white net) is far denser and more detailed than the painting: the artist simplified ~10× when painting. The photo also shows prismatic blue/green fringes that the painting removes.

**Borrow:** process order for baked ripple textures; shape count ratio (8–12 major shapes per tile/frame); palette additions (`ShallowTeal` #04A391, `ShallowTealDeep` #027E80/#02997B, `Mint` #14E6D9, `MintHalo` #5AF2E3, `MintPale` #9AFAF1, `LimeLift` #8AF8C9); faint sketch-line survival at 10–15% opacity for hand-painted feel; diagonal flow aligned with the key light.

**Do not copy:** the density and realism of the "ref" photo; the photo's iridescent lime/blue fringing; the grey-white slide panels; exact composition (it is a single non-tiling illustration).

**Informs:** §1, §2.1, §3.4(B), §3.6.

---

## 15617.png — `contact_3.png` bottom-right

**What it is:** candice.mak.artist, slide 2/6 — Step 1: "start with a gradient, then the sketch".

**What it shows:** a flat teal gradient square with very thin pale-mint sketch lines: loops, long diagonal ribbons, teardrop cells and a few small connecting strokes.

**Sampled colours:** slide white `#F2F3F3` 64%; gradient base `#2CAA96` 29% (also `#2CA997`), mid `#3AC4AC`, `#44CBB7`; sketch strokes `#51DCD0`, `#A8E1DC`, `#91B0AF`, `#3CD1C3`; deeper bottom strokes `#33857B`.

**Concrete observations:**
- Base is a smooth, gentle gradient from lighter teal (upper-left) to slightly deeper teal (lower-right) — our `ShallowTealLight → ShallowTeal` direction.
- Sketch lines are 2–4 px, low-contrast pale mint, and clearly looser than the final: 2 large loops (one lower-left S-loop), 2 long diagonal ribbons across the frame, several teardrop/eye loops and small connecting strokes.
- Composition is readable at this stage purely from line layout — proof of the silhouette/layout-first discipline.

**Borrow:** the shallow gradient base and the loop/ribbon layout (S-loop, long diagonals, teardrops) as a starting layout for a ripple tile; keeping layout simple before painting.

**Do not copy:** shipping this stage as final (it has no value contrast, foam/highlights, or troughs); copying the exact loop coordinates.

**Informs:** §3.1 (shallows gradient), §3.4(B), §3.6.

---

## 15618.png — `contact_4.png` top-left

**What it is:** candice.mak.artist, slide 3/6 — Step 2: lasso-tool shape carving.

**What it shows:** the flat teal field now has isolated lasso-cut ripple shapes: leaf/petal/eye forms and skinny crescents, each filled with either a darker teal underside or a brighter cyan-to-teal gradient, with sharp unblended edges.

**Sampled colours:** slide white `#F1F3F3` 45%; base `#0A9F9E` 41.6%; bright fills `#15DBD0`, `#11C8B8`, `#50E5DA`; dark undercut `#017C84` 2.1%, `#11867C`; pale `#A7E3E3` 0.6%.

**Concrete observations:**
- Shape vocabulary: eye/leaf shapes (pointed ends), petal/crescent arcs, long tapered ribbons, and small round "bubble" cells. Each has a flat dark interior or a simple 2-stop gradient (dark on one end, bright on the other).
- Dark teal `#017C84` is used as the undercut/underside; bright cyan `#15DBD0`–`#50E5DA` is used for lit fills; base `#0A9F9E` sits between them.
- Shapes sit on the gradient field with crisp edges — at this stage they read as cut-outs, which shows the silhouette library clearly.

**Borrow:** the petal/eye/crescent/ribbon/round-cell silhouette library for ripple cells; the `#017C84`-type dark teal undercut; using a 2-stop interior gradient per shape rather than flat fill.

**Do not copy:** leaving shapes as unblended cut-outs or floating isolated stickers (next step blends edges for contrast); uniform line weight around every shape.

**Informs:** §3.4(B), §3.2 (shape vocabulary).

---

## 15619.png — `contact_4.png` top-right

**What it is:** candice.mak.artist, slide 4/6 — Step 3: "blend some edges to create contrast".

**What it shows:** the carved shapes now have their edges selectively blended: one edge stays crisp and bright, the opposite edge smears into the surrounding water; dark teal undercuts hug the undersides; bright cyan bands appear along the tops of loops.

**Sampled colours:** slide white `#F2F3F3` 63%; base `#0F9C96` 21%; strong cyan `#17E1D9` 6.1%, `#54EBE2` 1.8%, `#06B5CB`; green-teal `#1ACDB2`; pale mint `#A2EAE7` 0.6%; dark undercut `#017B84` 1.6%, `#10877D`.

**Concrete observations:**
- Each loop shows an **asymmetric edge**: a crisp pale-mint/white-cored top/lit edge and a soft, smeared lower edge that merges into the teal base.
- A dark teal band (`#017B84`) sits just under the bright ridge, giving the "height step" contrast without any drop shadow.
- Bright cyan (`#17E1D9`) appears as soft internal fills and lit segments rather than full outlines.
- Early signs of branching/echo strokes: thinner secondary lines follow the main ribbons at 50–70% strength.

**Borrow:** crisp-lit-edge / smeared-shadow-edge rule; dark band just under the bright ridge; cyan fills instead of solid outlines; echo strokes at reduced opacity/width.

**Do not copy:** the high density of equal-strength loops in the middle of the panel (clutter risk); using cyan everywhere (reserve `Mint`/`MintHalo` for cores and halos, §3.4).

**Informs:** §3.4(B), §1 (asymmetric brush decisions).

---

## 15620.png — `contact_4.png` bottom-left

**What it is:** candice.mak.artist, slide 5/6 — Step 4: adding reflections and the light source.

**What it shows:** the same ripple painting now with lime-green/yellow-green light dabs on the upper-left/lit crests and brighter white/pale-mint highlights along ridge tops; the composition's volume reads clearly (loops, troughs, glints).

**Sampled colours:** slide white `#F2F3F3` 59%; base `#08A292` 19%; cyan `#18E4D8` 6%, `#59F0E1` 2.5%; green-teal `#17CFAB` 5.5%, `#52E6AD`, `#049A7B` 3.1%; dark `#02767B` 1.5%; pale mint `#9EF3EC` 1.1%; lime/warm mask mean `#77EDB5`, p90 `#8AF8C9`.

**Concrete observations:**
- Light dabs are **soft-edged, small, teardrop/leaf-shaped patches** of lime-mint sitting on the sun-facing upper-left shoulders of loops — they are not mirror reflections and not hard shapes.
- White/pale highlights concentrate on ridge tops and loop apexes facing upper-left; the lower-right sides stay deeper teal.
- Lime pixels are a tiny fraction of the frame (a few hundred to ~1,000 px in the artwork band) — an accent, not a fill.

**Borrow:** placement logic (sun-facing crests only) and soft blob shape of `LimeLift` dabs; growing pale-mint/white highlights on lit ridge tops; keeping the accent area tiny (≤ 3%).

**Do not copy:** scattering green across the right/shadow side; copying exact dab positions; increasing dab count for "more sparkle".

**Informs:** §2.1 (`LimeLift`), §2.4 (accent budget), §3.4(B), §3.5.

---

## 15621.png — `contact_4.png` bottom-right

**What it is:** candice.mak.artist, slide 6/6 — final painting.

**What it shows:** the completed teal water-surface painting: large S-loops and diagonal ribbons with thick white-mint cores, wide mint halos, thinner echo strokes, dark teal trough blobs underneath, translucent cyan fills inside eyes, lime highlight dabs on the upper-left crests, and faint sketch lines remaining.

**Sampled colours:** `#04A391` 37%; `#14E6D9` 14.1%; `#13D0AA` 11.5%; `#02997B` 5.7%; `#047175` 3%; `#5AF2E3` 4.4%; `#9AFAF1` 1.6%; dark UI `#0C1014` 5.9%; pure white mask 15% (includes the slide margin/watermark; artwork white cores are `#FDFEFE`–`#FFFFFF`). Mask means: hot cyan (b>220, g>210, r<120) `#2BF2ED`; pale mint `#9BFCF4`; yellow-green hue 60–140° mean `#5FF288`, p90 `#7CFE99`, p99 `#97FFB5` (small pixel count).

**Concrete observations:**
- **Line weights measured on a 960 px-wide artwork crop (horizontal scan at mid-lower area):** bright white/mint runs of 24–32 px at loop apexes/merges (≈ 2.5–3.3% of width) and 3 px on thin echo strokes; halo feathering around those runs spans roughly 2–3× the core width.
- Large loop cores are bright white at their apex and fade to mint/cyan along their sides; multiple parallel echo lines trail the main ribbon on the outside of curves.
- Dark teal trough blobs (`#027E80`–`#02997B`) sit inside/under the loops, on the away-from-light side; translucent cyan (`#14E6D9`) fills several loop interiors without hard edges.
- Faint sketch lines are still visible in flat areas at roughly 10–15% contrast — a deliberate hand-painted trace.
- Composition cleanly separates three depth layers: dark base + troughs, bright linework + fills, lime accent dabs.

**Borrow:** this is the target look for the shallows ripple texture: core (white) → halo (mint, 2–3×) → echo strokes → dark trough on the away side → translucent cyan fill → sparse lime dabs; measured widths; sketch trace as optional finish; density of ~8–12 major shapes.

**Do not copy:** the exact composition; literal white-coverage amount (15% of pixels including margins; our foam/shallows budget is set per §2.4 and §3.7); using it as a repeating tile without re-authoring for seamlessness, 2-layer scroll, or repeat distance — it is a single framed illustration.

**Informs:** §2.1, §3.4(B), §3.5, §3.6, §6 comparison shots.

---

## Contact sheets

| Sheet | Files (row-major) | Notes |
|---|---|---|
| `contact_1.png` | 15606, 15607 / 15608, 15609 | magic.cg slides 1/7–4/7: shape → shadow → glow |
| `contact_2.png` | 15610, 15611 / 15612, 15613 | magic.cg 5/7–7/7 (overlay/details, colour variants, example library) + niniphearts caustics 2/4 |
| `contact_3.png` | 15614, 15615 / 15616, 15617 | niniphearts underwater 3/4 + droplets 4/4; candice overview 1/6 + Step 1 (2/6) |
| `contact_4.png` | 15618, 15619 / 15620, 15621 | candice Step 2 (3/6), Step 3 (4/6), Step 4 (5/6), final (6/6) |

The sheets are 2160×4848 (2×2 of the 1080×2424 originals); the blue label at the bottom-left of each cell is the source filename. They add no pixels beyond the originals.

---

## Cross-cutting findings

| Ocean system | Strongest references | Key takeaway used in the Art Bible |
|---|---|---|
| Band ramp, value hierarchy | 15608, 15609, 15612 | Two-to-four clean values; scalloped hand-drawn boundaries; body never near white; deep blue `#1B65CE` matches `DeepBlue` #1F5FD0 |
| Key light & specular | 15608, 15609, 15615, 15621 | Single upper-left key; white caps are shapes with drips, not fuzzy specular blobs; same side rule for droplets |
| Outer glow | 15609, 15610, 15611, 15614 | Halo ≈ 10–20% of form width per side to half-falloff (bible target 8–15% per side), low-alpha teal-navy ramp (`#2E4162`–`#324871`), restricted to bright forms |
| Foam rims & cracks | 15606, 15612 | Thick jagged rims (variable 2–3×), cracks 1/4–1/6 rim thickness, rim → chips → spray dispersal, closed rims avoided |
| Caustic cell web | 15613 | Rounded irregular cells (1 large / 3–5 medium / 4–8 small), web 1.5–3.6% of tile width, 3-way junctions, 3-layer haloed stroke |
| Ripple ribbons | 15616, 15617, 15618, 15619, 15620, 15621 | Process order, asymmetric edges, core→halo→echo→trough hierarchy, `LimeLift` ≤ 3% accent, sketch trace |
| Underwater depth, shafts, bubbles | 15614 | 8-step depth stack `#0D6185` → `#012339`; surface streaks in top ~12%; 4–6 soft shafts fading by ~60% depth; sparse clustered bubbles |
| Droplets / bubble sprites | 15615 | Highlight one side, shadow crescent on opposite edge, bounce inside shadow; cluster size hierarchy |
| Colour variants | 15611, 15610 | Hue shifts inside the blue family preserve value structure; sampled indigo/lavender set is the cool dusk modifier |

**Derived (not in references):** warm sunset token set (`SunsetCream`, `SunsetGold`, `SunsetPeach`, `SunsetCoral`, `SunsetHorizon`, `SunsetMidBlue`, `SunsetDeepBlue`, `SunsetDeepNavy`, `SunsetGlow`, `SunsetMint`), all motion timings (UV scroll speeds, breathing periods, twinkle timing, preset transition lerp), shoreline/obstacle foam behaviour, preset parameter values, lighting/post-processing baselines, and all Roblox budgets. These are authored in `ART_BIBLE.md` and must be validated with Studio screenshots (§6) rather than claimed from references.
