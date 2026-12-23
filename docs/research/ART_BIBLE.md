# Ocean Art Bible

**Binding art direction for the stylized "Valorant-like" illustrative Roblox ocean.**
Version 1.0 · Applies to: open-sea water, crests and foam, shoreline/obstacle foam, shallows caustics and ripples, glow and sparkles, underwater depth, calm/normal/stormy presets, lighting. Companion: `REFERENCE_NOTES.md` (per-image evidence and what not to copy).

**Authority.** This file is the contract. If code, a texture or a screenshot disagrees with it, this file wins unless the exception is recorded in the Change Log at the end. Every hex below is a token: use the token name and hex verbatim in code, textures and scene setup.

---

## 1. Style thesis

**One sentence.** Paint the ocean the way a Valorant splash artist would: a handful of clean, high-contrast blue shapes, each carrying one smooth gradient ramp from a single upper-left key light, edged with thick jagged hand-painted white foam and thin white crack lines, finished with restrained cyan glow — so every wave reads as a silhouette in under half a second from gameplay distance.

**The five non-negotiables**

1. **Graphic shapes before rendering.** Every wave, crest, foam patch and ripple starts as a closed, readable 2D silhouette (a cut-out). If the form does not read when filled with one flat colour, no texture or glow can save it.
2. **ONE dominant key light for everything.** Light comes from the upper-left (about 45° elevation, 30–45° left of camera-forward) on every asset, preset and biome. Lit surfaces use the top of the ramp; lee/under surfaces use the bottom. No second sun, no conflicting rim lights.
3. **Gradient-ramp shading, not physical shading.** Each form carries 3–4 flat-ish colour steps with smooth gradients *inside* each step — a stylised Lambert ramp: `LightCyan → MidBlue → DeepBlue → DeepestNavy` (deep water) or `ShallowTealLight → ShallowTeal → ShallowTealDeep` (shallows). Step boundaries are clean curves with a 2–6% soft-ish transition (not a 50% airbrush, not a 1 px razor).
4. **Stylised specular, not reflections.** Highlights are painted shapes: a broken pale-cyan/white band on the upper lit face, short white dash clusters, and 4-point star sparkles on the sun side. No mirror images of sky, clouds, islands or characters.
5. **Gameplay readability over realism.** Contrast lives in silhouettes, foam rims and the brightest band (L\* ≥ 80); mid-tones stay quiet. A player must separate crest, safe trough and hazard/foam from 100 studs. That is why foam cores can be pure white while the water body never exceeds about L\* 82, and why micro detail is deliberately omitted.

**Hand-painted feel rules (derived from the references)**

- Edges are confident but not vector-perfect: vary stroke width along a line by 20–40%, let 10–20% of rim segments break or thicken, and let a few tips overshoot the silhouette.
- Keep visible "brush decisions": irregular lobe counts on foam blobs, deliberate left/right asymmetry on every crest (see references 15608, 15612).
- Bake the light into the asset. Ramp, rim highlight, shadow step and bounce are authored, not left to the engine.
- Omit tiny detail. The real caustics photo inside reference 15616 is far busier than the painted result; the painting keeps about 8–12 major ribbon shapes per frame and drops the rest. Our target is the painted study, never the photo.

**What "Valorant-like illustrative" does NOT mean here:** no black ink outlines around water (only `NavyOutline`/`DeepestNavy` body steps), no 2-tone cel posterisation (we use 3–4 steps with gradients inside), no anime speed-line hatching, no rainbow or iridescent colour, no photographic translucency, no shader dependencies.

---

## 2. Palette (binding tokens)

All hexes are sRGB. They were sampled with Python PIL from the full-resolution PNGs in `water_references/` (artwork region, UI excluded; median-cut quantisation plus targeted region statistics — full evidence in `REFERENCE_NOTES.md`). L\* is CIE lightness (0–100) for value-ladder checks. The three spec anchors **#8FD3FF / #3D8BFF / #1F5FD0** agree with sampled pixels (`#8FD6F5`, `#2789E8`/`#1B65CE`, `#1B65CE`) and are canonical.

### 2.1 Core water tokens

| Token | Hex | L\* | Sampled evidence (image, share or panel) | Use |
|---|---|---|---|---|
| `LightCyan` | **#8FD3FF** | 82 | #8FD6F5 (15606, 10%), #94E1F5 (15612, 11%), #89C6F8 (15608 rim) | Band 1 lit water, crest lip, ice-rim, shallow top |
| `SkyCyan` | **#6ED0F8** | 79 | #6ED0F8 (15606, 3.6%), #69D2F9 (15606, 7%), #68D0F5 (15612, 6%) | Band 1→2 transition, specular fill, glow tint |
| `MidBlue` | **#3D8BFF** | 59 | #2789E8 (15606, 5.3%), #2790E6 (15610, 4.7%), #258EE9 (15610) | Band 2 wave face, foam shadow tint, mid-tone body |
| `DeepBlue` | **#1F5FD0** | 43 | #1B65CE / #1B64CD (15608, 15609 body, 5–6%), #1E6BD1 (15609) | Band 3 body, crest shadow mass, wave base |
| `DeepBlueShade` | **#2B5895** | 37 | #2B5895 / #305B91 (15608, 15609 secondary), #285887 (15611 lower blob p30) | Band 3→4 transition, shadow step, foam underside |
| `DeepestNavy` | **#012847** | 15 | #012847 (15614 base panel, 15%), #002847 (p10) | Band 4, deep troughs, underwater base, wave undercut |
| `AbyssNavy` | **#012339** | 13 | #012339 (15614 bottom strip), #001D31 (15614 p10) | Lowest underwater band, worst-case shadow (never pure black) |
| `NavyOutline` | **#0B344B** | 20 | #0B344B (15606, 6.4%), #0F304F (15612, 11.4%) | Dark contour on deep water, halo edge against dark sky |
| `ShallowTealLight` | **#2CAA96** | 63 | #2CAA96 (15617 flat base, 29%), #2CA997 | Shallows lit plane, top of shallow gradient |
| `ShallowTeal` | **#04A391** | 60 | #04A391 (15621, 37%), #05A293 (15621, 42%), #089F9E (15618, 42%), #16A295 (15616, 35%) | Turquoise shallows base / surface plane |
| `ShallowTealDeep` | **#027E80** | 48 | #027E80 / #047175 / #06797B (15616, 15618, 15621), #02997B (15621, 5.7%) | Ripple troughs, undercut shadows, deep teal accents |
| `CausticBaseBlue` | **#086C99** | 43 | #086C99 (15613 base panel), #046D98 (15613, 18.7%) | Blue-shifted caustic layer base (seabed variant) |
| `CausticMidTeal` | **#1D8EB1** | 55 | #1D8EB1 (15613, 6.3%), #2B94B6 (cell mid) | Caustic cell mid-tone |
| `CausticLightTeal` | **#42AFC6** | 66 | #42AFC6 / #4CB4CC (15613 gradient p90), #51B0CB | Lit cell rim, caustic gradient corner |
| `Mint` | **#14E6D9** | 83 | #14E6D9 (15621, 14.1%), #18E3D6 (15616), #17E1D9 (15619) | Caustic/ripple line body, hot cyan fill patches |
| `MintHalo` | **#5AF2E3** | 88 | #5AF2E3 (15621, 4.4%), #58ECDE (15616), #7DFBF0 (halo mask mean) | Soft halo around linework, glow rim, bloom seed |
| `MintPale` | **#9AFAF1** | 92 | #9AFAF1 (15621, 1.6%), #9BFCF4 (15621 pale mask) | Soft blended line edge, foam shadow tint, echo strokes |
| `CausticWhite` | **#E0FAFF** | 97 | #E0FAFF (15613 p99), #E6FCFE (15613 brightest 1%) | Caustic web hot core, bubble highlight |
| `FoamWhite` | **#F2FAFB** | 98 | #EAF8FA (15606, 10%), #EFF3F5 (15608, 13%), #F0FEFF (15609), #FDFEFE (15621) | Foam rims, crack lines, spray, shoreline collar |
| `FoamCore` | **#FFFFFF** | 100 | #FFFFFF (15621 cores, 15613 max) | Hot core only: ≤ 1/3 of foam rim area, sparkle centres |
| `GlowCyan` | **#27B2E7** | 68 | #27B2E7 / #28B2E7 (15611, 4%), #2C82AA–#5FB0DA (15614 shafts/surface p90–p99) | Outer glow tint, sun-side sparkles, light shafts |
| `LimeLift` | **#8AF8C9** | 90 | #8AF8C9 (15620 warm mask p90), #76EA97 (15621 warm mask mean); outliers to #97FFB5 | Single accent: sun-side reflection dabs, ≤ 3% of frame |

### 2.2 Variant tokens (sampled from 15611 colour study)

| Token | Hex | L\* | Evidence | Use |
|---|---|---|---|---|
| `DuskNavy` | **#20344F** | 21 | #20344F (15611, 5%), #1E3449 (15607) | Cool-variant dark band, halo edge |
| `DuskIndigo` | **#3C54C9** | 40 | #3C54C9 (15611, 3%) | Cool-variant equivalent of `DeepBlue` |
| `DuskIndigoMid` | **#4E5DA4** | 41 | #4E5DA4 (15611 upper blob p50) | Cool-variant body mid-tone |
| `DuskLavender` | **#9AACE5** | 71 | #9AACE5 (15611, 1.3%) | Cool-variant light rim / foam tint |
| `DuskCyan` | **#74DFF7** | 84 | #74DFF7 (15611, 0.9%) | Cool-variant `LightCyan` |
| `CyanVariantBody` | **#23A9E8** | 67 | #23A9E8 (15611 lower blob p50), #27B2E7 (4%) | Alternate cyan body option (locked to one variant per scene) |

### 2.3 Warm and cool sunset variants

**Cool dusk variant = the sampled 15611 set above.** No new hues are invented: `LightCyan→DuskCyan` (#74DFF7), `MidBlue→DuskIndigoMid` (#4E5DA4), `DeepBlue→DuskIndigo` (#3C54C9), `DeepestNavy→DuskNavy` (#20344F), foam `FoamWhite→DuskLavender` (#9AACE5) at 85% with `FoamCore` only in the hottest 20%, glow `GlowCyan→#5F8FE8` (lerp between `DuskIndigoMid` and `DuskCyan`). Shallows teal set stays unchanged (teal reads correctly under dusk light).

**Warm sunset variant is derived (no sunset exists in the reference set — see `REFERENCE_NOTES.md` §Gaps).** It recolours lighting tokens only; hue structure, value ladder, shapes and foam coverage stay identical.

| Token | Hex | Replaces | Use |
|---|---|---|---|
| `SunsetCream` | **#FFF1DC** | `FoamWhite` | Foam rims, cracks, spray in warm light |
| `SunsetGold` | **#FFC46B** | `LightCyan` (lit lip) | Band 1 lit lip, sun-side specular band |
| `SunsetPeach` | **#FF9B7A** | `SkyCyan` (transition + specular fill) | Band 1→2 transition, 1–2 px warm rim light on crest tops |
| `SunsetCoral` | **#FF7A6B** | small accent | Detached chips on sun side, ≤ 1% frame area; never a body colour |
| `SunsetHorizon` | **#FFD39A** | horizon/glow tint | Sky horizon, outer glow warm tint |
| `SunsetMidBlue` | **#4B63C8** | `MidBlue` | Band 2 wave face (kept cool-violet to contrast warm light) |
| `SunsetDeepBlue` | **#2A3F9C** | `DeepBlue` | Band 3 body |
| `SunsetDeepNavy` | **#14224A** | `DeepestNavy` / `AbyssNavy` (#0C1730) | Band 4 and deepest underwater |
| `SunsetGlow` | **#FFB067** | `GlowCyan` | Outer glow, warm bloom seed |
| `SunsetMint` | **#FFD9A8** | `Mint` / `MintHalo` on shallows | Caustic lines in warm light become pale gold-cream, not green |

**Sunset rules.** (1) Never tint the whole frame orange: `SunsetMidBlue`/`SunsetDeepBlue` keep 55–70% of the frame cool, warm light occupies ≤ 30%. (2) Shallows stay turquoise (`ShallowTeal` unchanged); only their linework goes warm. (3) `LimeLift` is replaced by `SunsetGold` dabs. (4) Warm sunset requires warm key light from upper-left matching the baked highlight; cool dusk uses sampled indigo and keeps the same key direction.

### 2.4 Palette usage rules

- **Coverage 60 / 25 / 10 / 5.** ~60% of water pixels are band bodies (one dominant family: deep set or shallow set), ~25% secondary band colours, ~10% light lines/foam/mint, ~5% hot cores + glow + accent. The 5% layer is what makes the frame pop; exceeding it flattens the image.
- **Value ladder (L\*):** deep set 15 → 37 → 43 → 59 → 79/82; shallow set 48 → 60/63 → 83 → 88 → 97. Adjacent band steps must differ by ≥ 12 L\*; keep the body below L\* 85 so foam (L\* 98) and caustic cores (L\* 97+) remain the brightest things on screen.
- **One accent hue per frame.** `LimeLift` (or its sunset replacement) is the only non-blue/teal hue allowed, capped at 3% of water area and only on the sun side. Never add purple bodies, yellow bodies, pink bodies.
- **Deep set vs shallow set is a depth decision, not decoration.** Open/deep water and crests use the blue set; shallow water/shoreline/seabed caustics use the teal set. Transition happens through a depth gradient (`DeepestNavy` ↔ `ShallowTealDeep` over 0.5–1.5 studs of depth), never as random interleaving.
- **No pure black, no grey.** Darkest permitted value is `AbyssNavy` #012339. Shadows in the teal set use `ShallowTealDeep` or a lerp toward `CausticBaseBlue`, never desaturated grey-green. `FoamCore` #FFFFFF is reserved for hot cores, sparkles and caustic junctions.
- **Token parity.** If code defines a colour constant that is not one of the tokens above (or a documented lerp between two adjacent tokens), that is a palette violation.

---

## 3. Water recipe

Seven pillars. Each gives shape language, measured ratios and Roblox-safe authoring notes; implementation mapping is in §5.

### 3.1 Depth and height bands (3–4 hard-ish bands, smooth gradients inside each)

**Surface / wave faces (height-banded, 4 bands):**

| Band | Wave-height zone | Gradient (lit end → shadow end) | Share of a wave face | Notes |
|---|---|---|---|---|
| Band 0 — Lit lip | top 12–18% of wave height (H > 0.72) | `LightCyan` #8FD3FF → `SkyCyan` #6ED0F8 | 12–18% | Carries the painted specular band (§3.5) and the foam rim sits on its top edge |
| Band 1 — Upper face | H 0.45–0.72 | `SkyCyan` → `MidBlue` #3D8BFF | 25–32% | Largest lit area in calm/normal; receives sun-side dashes |
| Band 2 — Lower face | H 0.18–0.45 | `MidBlue` → `DeepBlue` #1F5FD0 | 25–32% | Quiet zone, no detail |
| Band 3 — Trough / base / undercut | bottom 18–25% (H < 0.18) or surface facing away from key light | `DeepBlue` → `DeepBlueShade` #2B5895 → `DeepestNavy` #012847; deepest creases `AbyssNavy` #012339 | 18–25% | Deepest dark on screen; between crests, calm water plane is `DeepestNavy`→`NavyOutline` |

Rules:
- **Hard-ish edges.** Each band boundary is a clean curve following the wave height contour/silhouette. Wobble it hand-placed ±8–12% of band height with 2–3 deliberate kinks. Boundary transition width = **2–6% of wave height**. Where a lit crest band meets a darker band, insert a 1–2% sliver of the lighter colour as an edge light on the sun side.
- **Smooth inside each band.** A 2-stop gradient along the light direction (upper-left → lower-right) or along height. No noise, no texture detail in the base ramp (noise belongs only to foam/caustic/ripple layers).
- **One source of truth for thresholds.** Bands are driven by height + `dot(normal, keyLightDir)`, quantised at the thresholds above. The same thresholds must be used for (a) the vertex-colour ramp on meshes and (b) the baked band texture. Mismatched thresholds create accidental 5-band double steps.
- **Calm/normal/storm shifts thresholds, not the palette:** calm compresses to 3 active bands (Band 0/1 light-dominant, thin Band 3); storm expands Band 2+3 to 40–50% of the face and darkens troughs (see §3.7).

**Open water plane (between waves):** `DeepestNavy` #012847 → `NavyOutline` #0B344B with Band 2/3 faces rising from it. No flat single-colour plane (anti-goal #3): always at least a gradient plus the crest faces.

**Shallows / seabed (caustic base, 3 bands + gradient):** `ShallowTealLight` #2CAA96 (lit corner) → `ShallowTeal` #04A391 → `ShallowTealDeep` #027E80 (far corner); blue-shifted caustic variant uses `CausticBaseBlue` #086C99 → `CausticMidTeal` #1D8EB1 → `CausticLightTeal` #42AFC6.

**Underwater depth stack (from reference 15614, sampled per strip):**

| Depth band | Screen depth | Colours |
|---|---|---|
| Surface glow | 0–12% | `#0D6185` base with wavy blurred streaks `#267DA4` → `#5FB0DA`, highlights to `#9EE3FC` |
| Upper | 12–40% | `#014F72` → `#024D6F` (mean `#026083`) |
| Mid | 40–72% | `#013F5F` → `#01324E` |
| Abyss | 72–100% | `#01324E` → `#012339` (never darker) |

### 3.2 Crest foam (thick jagged rim + thin crack lines + dispersal)

**Construction order: rim → cracks → chips/streaks → fade mask.** Foam is the brightest, thickest linework on screen; everything below is subordinate.

- **Thick rim.** Thickness **5–9% of crest height** on the windward/lit top third, tapering to 2–3% at both ends. Silhouette: **8–14 chunky jagged teeth/tufts per crest**, tooth width 4–8% of crest width, lengths varying 2–3×. Colour `FoamWhite` #F2FAFB, with `FoamCore` #FFFFFF in the thickest top-third of the rim (≤ 1/3 of rim area) and a 2–4 px (at 1080p) `MintPale` #9AFAF1 / `SkyCyan` shadow tint along the underside edge. Never a constant-width outline.
- **Rim gaps.** 25–40% of the crest perimeter has bites/gaps showing `LightCyan`/`MidBlue` beneath — concentrated on the lee side and ends. Foam never closes as a complete sticker outline; average coverage across all crests is 50–65% of perimeter in normal preset.
- **Thin crack lines.** 1–3 lines per crest, branching at most once (at 20–40% of length), root thickness **0.6–1.4% of crest width** tapering to a point, length 25–60% of the crest. Direction follows flow: parallel to the rim for 20–30% of its length, then peeling down the face. Colour `FoamWhite` → `MintPale`, alpha 85–95%. A crack may cross at most one band boundary, and never reaches the bottom band.
- **Dispersal (not stickers).** 4–10 chips + 2–4 brushy streaks trailing downwind from the rim. Chip size 1–4% of crest width; alpha 90% at detachment falling to 0 over 25–40% of crest width with soft blended edges. Place chips as continuations of rim teeth (rim → chips → spray), not as random dots. Chips carry the same 2-tone read as droplets: `FoamWhite` top-left, `SkyCyan`/`MidBlue` underside (reference 15609, 15615).
- **Motion.** Two layers: (1) UV scroll of the baked foam texture along flow, 0.04–0.10 UV/s; (2) slow erosion/pulse mask so rim thickness changes ±15% at 0.25–0.5 Hz. Boiling happens at rim tips and cracks first. Never slide the whole rim rigidly across the mesh, and never run all crests in phase — offset phases per crest.
- **Anti-sticker rules.** Provide ≥ 3 foam-texture variants; vary rotation ±25° and scale 0.85–1.25; rotate/flip the mapping per instance. Foam must always sit on a crest/silhouette or be visibly detaching from one; no isolated identical stamps; no foam on the lee side below Band 1; no perfectly round blobs or constant-width strokes.

### 3.3 Shoreline and obstacle foam (drifting, breathing)

- **Shape language.** An irregular collar at the waterline of beaches, rocks, pillars, docks, floating props. Width 6–14% of obstacle radius (0.5–1.5 studs for props), built from 3–6 overlapping arc strokes with lobes and 15–30% gaps on the lee side / deep-water side — never a clean ring or halo. Add 2–3 thin trailing arcs peeled outward along the drift direction, plus a dark contact line (`ShallowTealDeep` or `DeepBlueShade`) directly under the foam to separate it from the surface.
- **Breathing.** Uniform scale 1.00 ↔ 1.06 and opacity 0.72 ↔ 0.95 on a 3–5 s period. Asymmetric: swell out over 35% of the cycle, relax over 65%. Split shoreline segments into 2–3 staggered phase groups so a long shore never pulses in unison (offsets 0.4–1.3 s).
- **Drifting.** Foam lobes drift slowly along the contact tangent (tile scroll 0.01–0.03 UV/s) and dissolve/re-form on a loop of 2.5–4 s, with a ±0.15 stud vertical bob on top-surface foam. Trailing arcs lengthen on the out-breath and shrink on the in-breath.
- **Preset scaling.** Calm: only within ~0.5–1 stud of contact, 40% thinner than normal, 4–5 s breathing. Normal: full collar + 2 arcs. Stormy: 1.8–2.6 s, collar breaks into streaks reaching 2–4 studs out, occasional spray particles at rock impacts, foam climbs at most 0.3 stud up vertical faces.
- **Placement.** Curved top-surface strips conforming to the water plane (slightly above it: 0.02–0.05 studs) or small ring/arc meshes hugging the obstacle with alpha textures. Not billboards that slice geometry. Fade opacity out by 100–150 studs; beyond that show only the dark contact line.

### 3.4 Caustics and ripple linework in shallows

Two related looks sharing palette and edge rules: **(A) cell caustic web** on the shallow seabed/water, **(B) ribbon ripples** on the shallow surface.

**(A) Cell caustic web (reference 15613)**
- **Base.** `ShallowTealLight` → `ShallowTeal` → `ShallowTealDeep`, or the blue-shifted `CausticBaseBlue` → `CausticMidTeal` → `CausticLightTeal` on a bluer seabed. One diagonal gradient per tile (lit upper-left corner, deeper lower-right).
- **Cell topology.** Irregular rounded Voronoi-like polygons: **1 large cell (35–45% of tile), 3–5 medium (15–25%), 4–8 small (6–12%)**. Aspect ratios 1:1 to 1:1.8, edges bowed (never straight), no 4-way junctions — junctions are 3-way or soft blobs. Cell interiors get soft airbrushed patches of `CausticMidTeal`/`DeepTeal` and slightly darker edges near lines; no hard shapes inside cells.
- **Web lines.** Width **1.5–3.5% of tile width** (e.g. 8–18 px on a 512 tile), 1.6–2× thicker at 3-way junctions, tapering thinner along long edges; about 15% of edges break/fade before joining so the web is never a perfect net. Colours: line body `CausticLightTeal` → `Mint` #14E6D9 → hot core `CausticWhite` #E0FAFF / `MintPale` on top of junctions. 
- **Soft blended edges.** Every line is two layers: a hot core (40–50% of total width) plus a wide `MintHalo` #5AF2E3 halo at 35–55% alpha, 2–3× core width, feathered 6–10 px at 512. No unfeathered vector lines.
- **Motion and anti-tiling.** Two copies of the seamless tile scrolling in different directions (tile A 0.015 UV/s, tile B 0.011 UV/s at 180°, or 90°) plus a slow two-phase crossfade mask (6–9 s period) so cells merge and split. One repeat must be **≥ 18–24 studs** on the water plane. If only one layer is affordable, scroll the tile and crossfade two phase variants; never show a static grid.
- **Placement/fade.** Only in shallow zones (depth ≤ ~2.5 studs) and on shallow water planes. Opacity 0 at the break line/above water, 0.55–0.75 in the shallow core, fading to 0 over 0.5–1 stud of depth before the deep-band edge. Never on the open deep-sea floor.

**(B) Ripple ribbons (references 15616–15621)**
- **Shapes.** Long S-curves, loops, teardrops and eye-shaped cells drifting diagonally upper-left → lower-right (aligned with the key light). A tile holds **8–12 major ribbon shapes**, not more.
- **Line hierarchy.** Thick white-mint core `FoamWhite`/`MintPale` **2.5–4% of frame/tile width** (24–32 px at 960), a `MintHalo` feather 2–3× wider at 45–65% alpha, and 1–3 thinner echo strokes (30–40% width, 60–75% alpha) running parallel. Soft blended outer edge; the core itself may stay crisp.
- **Contrast pair.** Dark teal trough blobs (`ShallowTealDeep` #027E80 / #02997B) hug the underside or inside of each loop with soft edges; 1–2 translucent cyan fill patches (`Mint` at 30–50%) fill eye/teardrop cells; the trough is always on the lower-right/inside (away from the key light).
- **Asymmetric edges.** One side of each loop stays crisp (lit edge), the opposite side smears into the base over 10–20% of line width. Loops fade in and out along their length; they do not close with uniform strength.
- **Accent.** 1–3 `LimeLift` #8AF8C9 soft dabs per frame on the sun-facing crest of a loop (≤ 3% of area), plus sparse pale highlight dashes.
- **Motion.** Same two-layer scroll/crossfade as caustics; add slow sparkles/highlight twinkle via particles.

### 3.5 Light: restrained outer glow and sun-side sparkles

- **Single key light.** Upper-left, consistent for every asset. See §5.4–5.5 for keeping engine lighting subordinate to the baked look.
- **Outer glow.** One soft halo layer on bright crests/crest-heavy shapes, tinted `GlowCyan` #27B2E7 → `SkyCyan` #6ED0F8, 25–45% alpha. Target halo width per side: **8–15% of shape width** to half-falloff. (Reference 15609 measures ≈ 10% past the lit rim and ≈ 17% past the shadow rim, with a faint tail running 20–45% of body width; we deliberately take the tighter range for gameplay readability.) Stronger on the sun side; 60–70% of that strength on the lee side. Hard cap: glow + bloom overspill must stay within **~20% of the shape's width per side** and ~10% of the frame; if it creates a fuzzy blob wider than that, reduce it.
- **Glyph specular.** On each hero crest, a broken pale band in the upper third of the lit face: `LightCyan` → `FoamWhite` at 70–85% alpha, thickness 6–12% of crest height, split into 2–4 chunks with 1–2 short dash clusters below. This is the stylised Lambert highlight; it replaces reflection shading.
- **Sun-side sparkles.** Only in a band along sun-facing crest lips and shallow ripple peaks — never scattered across the whole surface. Two marks: (a) 4-point star sparkle, vertical needle longest, horizontal 60–70%, core `FoamCore`, points `MintHalo`/`GlowCyan`, size 0.3–1.2% of frame width (6–14 px at 1080p); (b) dashes/motes 2–5 px. Density: roughly 1 sparkle per 6–10% of crest length, **max 10–14 visible in frame**. Twinkle 0.6–1.6 s with random phase: alpha 0→1→0, scale 0.8→1.15. Beyond ~120 studs sparkles shrink to low-alpha dots and disappear by 120–180 studs.
- **Underwater / deep water.** Replace sparkles with light shafts and surface ripple streaks: 4–6 tapered additive shafts from the surface, width 4–14% of frame at the top, widest at surface, fading to 0 by 55–70% depth at 20–35% peak strength (`GlowCyan`→`#9EE3FC`); surface band 0–12% carries blurred wavy streaks (`#267DA4`→`#5FB0DA`, highlights `#9EE3FC`).
- **Bubbles/droplets.** Two-to-three-tone painted beads (reference 15615): `FoamWhite`/`CausticWhite` highlight on the upper-left; translucent body `ShallowTealLight`/`LightCyan` at 30–60% alpha; `DeepestNavy`/`NavyOutline` crescent on the lower-right rim; a thin pale bounce (`MintHalo` at 50–70%) inside the shadow edge. Diameter 0.4–2% of screen height; 15–40 live in an underwater scene, rising 0.3–0.8 studs with ±10–15° wobble.

### 3.6 Layering order (Age-of-Sail) and detail budget

Paint (and author) in this order; it is also the fix-order when two layers fight:

1. **Graphic wave shape.** Flat silhouette block in local base colour (`DeepBlue` or `ShallowTeal`). Must read as a silhouette on its own.
2. **Paint.** 3–4 band ramp, form shadow, small bounce light on the underside near lit water (`MintHalo` or `SkyCyan` at 10–20%).
3. **Foam.** Thick jagged rim, crack lines, chips, shoreline collar. White is the highest-value opaque element.
4. **Light.** Specular band, outer halo card, bloom seed, sun-side sparkles.

Then, and only then:
5. **Micro detail (least and last).** ≤ 5–8 motes/spray dots per crest; 1–3 bubble/glint dots per shallow tile; 0–2 lime dabs per frame. If removing it does not hurt the read, remove it.

**Omit tiny detail — numeric limits.**
- No noise texture on water bodies.
- No foam speckle smaller than 2 px at 1080p.
- No crack branching beyond one level.
- No caustic cell smaller than 5% of its tile.
- No bubble smaller than 0.4% of screen height.
- No ripple echo lines more than 3 per main line.

**Underwater paint order (back → front):** deep gradient backdrop (4 depth bands) → top surface ripple streaks → 4–6 light shafts (tapered, faded) → suspended motes/bubbles (mid) → hero bubbles close to camera. Nothing in front of the camera inside 1.5 studs.

### 3.7 Presets: calm / normal / stormy (+ sunset modifiers)

| Parameter | Calm | Normal (default) | Stormy |
|---|---|---|---|
| Peak-to-trough wave height | 0.8–1.5 studs | 2.5–4 studs | 5–8 studs (hero crests 8–10) |
| Wavelength / feature scale | 14–20 studs | 22–32 studs | 34–48 studs |
| Animation & foam scroll speed | 0.6× | 1.0× | 1.6–1.9× |
| Active bands / balance | 3 active bands, light-heavy (Band 0–1 ~55%, thin Band 3) | 4 bands as §3.1 | Band 2+3 expand to 40–50% of face; `DeepestNavy` dominates troughs |
| Foam coverage | thin intermittent rims on 25–35% of crest perimeter, 1 crack, little spray; shoreline collars lead the read | thick rims on ~50–65% of perimeter, 1–3 cracks, chips | near-continuous thick rims 75–90%, 3 cracks/crest, heavy chips/streaks/spray; white ≤ ~20% of frame in break zones |
| Foam erode threshold | high (thin, broken) | mid | low (thick, ragged, more gaps and tufts) |
| Caustic / ripple opacity | 0.70–0.85, broad coverage | 0.55–0.70 | 0.35–0.50, turbid; ribbon detail reduced |
| Sparkle density in frame | 3–5 | 6–10 | 2–5 (whitecaps and spray dominate; 1–2 sun glints) |
| Outer glow alpha | 20–30% | 25–40% | 35–50% with tighter radius |
| Spray particles per breaking crest | 0–2 | 6–12 | 25–40, lifetime 0.5–1.0 s |
| Shoreline foam | ≤ 1 stud band, 4–5 s breathing | collar + 2 arcs, 3–5 s | streaky, 1.8–2.6 s, reaches 2–4 studs out |
| Colour lean | +`ShallowTeal`/`LightCyan` presence; calm bright cyan | canonical palette | bodies shift to `DeepBlue`/`DeepestNavy`; keep foam bright; no muddy grey-green |
| Atmosphere / light | clearer, higher key brightness | baseline (§5.5) | denser haze, dimmer key, cooler fill |

- **Transitions.** Preset changes lerp over 2–4 s (wave amplitude, thresholds, foam thresholds, opacity, particle rates, atmosphere) — never hard-cut, except an authored storm-event beat. Colour tokens stay fixed; presets change how much of each token is on screen.
- **Sunset modifiers.** Warm/cool sunset palettes (§2.3) are orthogonal to the presets: stormy + sunset is valid (dark violet-navy bodies, warm 1–2 px rim light on crest tops, `SunsetCream` foam). Sunset does not change wave geometry or foam coverage.

---

## 4. Anti-goals (reject on sight)

| # | Anti-goal | Why | Do instead |
|---|---|---|---|
| 1 | Photoreal reflections, water mirror, `Reflectance` > 0.1, PBR mirror SurfaceAppearance | Breaks the illustrative read, adds inconsistent brightness and cost | Painted specular band + broken dash clusters (§3.5) |
| 2 | Noisy normal maps, displacement micro-noise, "orange peel" gloss | Roblox normal maps read as generic shiny plastic and erase the clean ramp | Mesh silhouette + baked band ramp; no normal maps on water |
| 3 | Flat uniform blue (single-colour plane, no bands, no gradient) | Instantly reads as unfinished Roblox water | ≥ 3 value steps + lit/shadow ramp on every water surface (§3.1) |
| 4 | Visible tiling from above (repeating stamps, grid caustics, obvious 4-cell repeat) | Ocean is seen from above/third person; repeats kill scale | 2-layer scroll + irregular cells + repeats ≥ 18–24 studs + fade masks + variants |
| 5 | Shimmer/aliasing at distance (1 px bright lines, high-contrast fine sparkles, crawling cracks) | Thin stripes alias and moiré in motion, ruin polish | Min line widths, mip-safe padding, distance fade of fine detail/glow, sparkle size clamps |
| 6 | Foam stickers (uniform outline ring, identical stamp, closed rim, foam on the lee side, foam not attached to a silhouette) | Reads as decal, not paint | §3.2 and §3.3 rules: gaps, thickness variation, ≥ 3 variants, phase offsets |
| 7 | Rainbow/iridescent/oil-slick colours, prismatic caustic fringes | Not in palette; competes with gameplay cues | Allowed tokens only (§2); one accent hue (`LimeLift`) |
| 8 | Glow everywhere / heavy Bloom wash | White-clips silhouettes, hurts HUD and gameplay read | Glow only on brightest forms; bloom threshold above body brightness; ≤ 10% frame |
| 9 | Black ink outlines, uniform vector strokes, grey or grey-green shadows | Breaks hand-painted look; muddies value ladder | Navy shadow steps (`DeepestNavy`, `ShallowTealDeep`); stroke-width variation |
| 10 | Micro-detail carpet; copying the photo in 15616 | Noise at distance; contradicts "omit tiny detail" | Detail budget in §3.6 |
| 11 | Multiple/competing key lights; different light direction per asset | Destroys coherence of a painted scene | One upper-left key light everywhere |
| 12 | Pure black (#000000) or large pure-white fills | Unpainted extremes; white fills flatten foam's job | Darkest `AbyssNavy` #012339; `FoamCore` only in hot cores/glints |
| 13 | Grey/untextured water "placeholders" or particle-only foam | Fails the painterly, shape-first thesis | Mesh silhouettes + baked textures + vertex colours first, particles as garnish |

---

## 5. Roblox-specific execution rules

Everything below uses only Roblox-native capabilities: baked textures, vertex colours, mesh shape, `Texture`/`Beam`/`Trail`/`ParticleEmitter`, `Neon`, and Lighting post-effects. **No custom shaders** (`ShaderMaterial` does not exist), no Unreal/Blender material imports, no screen-space refraction, no UV-offset property on `MeshPart`/`SurfaceAppearance`.

### 5.1 Look element → Roblox primitive

| Look element | Primary implementation | Secondary / fallback | Rules |
|---|---|---|---|
| Wave/crest silhouette | Stylised `MeshPart` (sculpted swell/crest), `Material = SmoothPlastic`, `CastShadow` optional | `Part` blocks for background swells | Silhouette must read with flat `Color`; keep hero mesh ≤ ~2,500 tris |
| 3–4 band ramp | Vertex colours on mesh (`EditableMesh:AddColor`/`BatchAdd(MeshAttribute.Color, …)`, then bake/upload; rendered via `MeshPart` tint) **plus** matching bands in the baked color map | Bake bands fully into the color map (`MeshPart.TextureID` or `SurfaceAppearance.ColorMap`) if vertex colours are not visible on a target platform | Thresholds identical in both (§3.1); verify vertex-colour rendering in Studio before relying on it; no runtime EditableMesh edits on live clients |
| Painted specular band, rim ice, dash clusters | Baked texture (ColorMap / TextureID), vertex-colour slivers | Thin `Neon` strips only for the hottest 1–2 px core | Alpha edge lives in the texture; no engine specular |
| Foam rims, cracks, chips | Alpha textures (seamless strips/tiles) on surface-conforming meshes/`Part`s: `SurfaceAppearance.ColorMap` with `AlphaMode = Overlay` (or `TextureID` + texture alpha), `DoubleSided = false` where single-sided; 0.02–0.05 stud offset above body | `ParticleEmitter` for detached spray | ≥ 3 variants; 2 layers of motion (scroll + erosion mask); `CastShadow=false`; no billboards slicing geometry |
| Foam/caustic/ripple UV scroll on planar water | Thin flat `Part` (Top face) + `Texture` instance: `StudsPerTileU/V` (repeat ≥ 18–24 studs) and animated `OffsetStudsU/V`, `Transparency`, `Face = Top` | `Beam.TextureSpeed` for ribbon/shaft strips; `Trail.TextureLength` for moving crests | Don't animate `MeshPart`/`SurfaceAppearance` UVs (no such property); don't re-render EditableImages per frame |
| Caustic cell web / ripple ribbons | Two stacked `Texture` layers on the shallows plane/mesh: seeded seamless 512 (or 1024 hero) tiles, scrolled in different directions + crossfaded phase masks | Baked static layered alpha meshes for far shallows | `Transparency` only (no additive blend mode on `Texture`); layer alpha budget §5.3 |
| Outer glow / halo | Baked soft-alpha halo card behind the crest (one layer), `CastShadow=false` | `Beam`/`ParticleEmitter` sprite with `LightEmission = 1`, `LightInfluence = 0`, low alpha; tiny opaque `Neon` shell for the hottest core only | Never stack two halos; keep within 8–15% of shape width per side to half-falloff (hard cap ~20%); let Bloom do the rest |
| Sun-side sparkles | `ParticleEmitter` star sprite (4-point, `Orientation = FacingCamera`, short `Lifetime` 0.6–1.6 s, `LightEmission = 1`, `LightInfluence = 0`, `Size` and `Transparency` sequences) via `Emit()` bursts | Small `Neon`/textured quad cards aligned to camera for hero glints | Max 10–14 live in frame; only on sun side; fade/remove by 120–180 studs; random phases |
| Shoreline / obstacle foam | Curved alpha-textured strips on the water plane + arc meshes around obstacles; animate `Texture` offsets / part scale / `Transparency`; phase groups | `ParticleEmitter` spray on storm impacts | 2–3 phase groups; no particle-only foam; no billboards |
| Underwater depth backdrop | Large `Part`/`MeshPart` with baked 4-band vertical gradient texture (or vertex-coloured bands) in `SmoothPlastic` | — | Colours from §3.1 depth stack; no pure black |
| Light shafts | 4–6 `Beam`s with tapered alpha texture (`TextureSpeed` 0.02), `LightEmission = 1`, `LightInfluence = 0`, `FaceCamera = true`, `Width0/1` taper, low-alpha `Color`/`Transparency` sequences | Stretched particle sprites (fallback) | Taper & fade to 0 by 55–70% depth; additive look via brightness, never giant `Neon` cones |
| Bubbles / droplets / spray | `ParticleEmitter` with 2–3-tone sprites (highlight top-left, body, rim shadow, bounce); `Orientation = FacingCamera` or `VelocityParallel`, `LightEmission` 0.6–1, `LightInfluence = 0`, upward `Acceleration`, slight `SpreadAngle`, `Rotation`/`RotSpeed` | Small billboard parts for hero bubbles | 15–40 live underwater; no shaded sphere meshes; no grey sprites |
| Post look | `Lighting.Technology = Future`; `BloomEffect`, `ColorCorrectionEffect`, `Atmosphere`, `SunRaysEffect` under `Lighting` | — | Values in §5.5; `Atmosphere` replaces `Fog` while present |

### 5.2 Roblox limits and platform facts (do not invent around them)

- **No custom shaders / imported materials.** All gradients, light and edge behaviour must be baked or built from the primitives in §5.1.
- **`EditableImage` max size is 1024×1024** (Studio docs) and image uploads are downscaled to 1024×1024; author at 1024 (hero atlas) or 512 (tile) or 256 (sprite) and don't rely on finer detail.
- **EditableImage/EditableMesh do not replicate server → client** — bake and upload final textures/meshes (AssetService uploads or Studio import); never build the look at runtime on the server.
- **Vertex colours** exist via EditableMesh `MeshAttribute.Color` (`AddColor`, `BatchAdd`, `GetVertexColors`, `SetColor`). Confirm on target platform that the MeshPart renders them; if not, the baked color map is the fallback (design textures so both paths produce the same image).
- **`SurfaceAppearance` is PBR-oriented.** For this style use `ColorMap` only (optionally `EmissiveMap` for foam/sparkle cores, and a flat, high RoughnessMap if a map is mandatory). No `NormalMap`, no `MetalnessMap` (or fully black), no mirror gloss. Remember it overrides the part's Material/Color/TextureID path — don't mix both on one part.
- **`Texture` on a `Part`** is the reliable tiled/UV-scrolled surface layer: `StudsPerTileU/V`, `OffsetStudsU/V`, `Transparency`, `Face`. It has no additive blend mode (alpha only).
- **`Beam`** has `Texture`, `TextureSpeed`, `TextureLength`, `TextureMode`, `Width0/1`, `CurveSize0/1`, `Segments`, `FaceCamera`, `LightEmission`, `LightInfluence`, `ZOffset` (the only reliable per-element depth offset).
- **`Neon`** ignores scene lighting, receives no shadows, and uses `BasePart.Color` (no gradient ramp); with `Transparency < 1` it can look milky. Use it for small hot cores and bloom seeds, never for water sheets.
- **Underwater fog** is not automatic: there is no underwater post volume — fake it with the baked depth backdrop, a local `Atmosphere`/`ColorCorrection` swap on camera entry if the camera is scripted, and shafts/particles. Never use full-screen `BlurEffect` for water (it blurs UI and gameplay).
- **RenderFidelity**: `Precise` on hero crests that carry the silhouette; `Automatic`/`Performance` on background ocean so far meshes simplify instead of popping. With `StreamingEnabled`, keep distant ocean as simple opaque low-poly band meshes.

### 5.3 Transparency, sorting and overdraw

- Roblox sorts transparent parts **per part by camera distance to the part origin**, not per pixel. Large overlapping transparent planes (caustic layer + ripple layer + glow card + foam decal + shafts) will pop/flip when the camera orbits.
- **Budget:** at most **3 transparent layers over the same water pixels** at once (recommended: 1 opaque banded body + 1 foam/caustic `Texture` layer + 1 glow/particle layer). If caustics and ripples must coexist, bake them into one combined tile or mask them to non-overlapping zones.
- Keep each transparent element as its own compact part centred on its visible region; avoid concentric transparent shells. For halos, one card behind the crest only.
- `SurfaceAppearance.AlphaMode = Overlay` (with alpha in the ColorMap) for decals; avoid `Transparency` values in the 0.02–0.15 range on large parts (sorting artifacts, ghost halos).
- Flat `Texture` layers on seabed/water go **0.03–0.05 studs** above the surface with `Face = Top` to prevent z-fighting; prefer offset over `ZIndex`-like hacks.
- Fill-rate: large soft additive sprites and full-screen glow cards are expensive on phones. Cap spray sprite size, use low rates + `Emit()` one-shots; fade glow cards off beyond 180–220 studs.
- Particles: `LightEmission = 1` + `LightInfluence = 0` makes them read as emissive without a shader; keep Brightness/alpha below clipping so Bloom doesn't fatten them into squares.

### 5.4 Keeping the illustrative flat-band look under Roblox default shading

Roblox will still apply sun, ambient and shadows to `SmoothPlastic` parts. Keep engine lighting as a gentle multiplier on the authored art:

1. **Bake the ramp into vertex colours + texture** at full albedo values from §2. Engine shading should modulate by roughly ±15%, not decide where bands are.
2. **Use `Material = SmoothPlastic`** (or `Plastic`) on all water bodies, foam and backdrops. Never `Glass`, `Metal`, `ForceField` or `Neon` for water; `Reflectance = 0`.
3. **Flatten engine contribution:** `Lighting.EnvironmentDiffuseScale ≈ 0.2–0.3`, `EnvironmentSpecularScale ≈ 0–0.1`, cool `Ambient`/`OutdoorAmbient` (e.g. `#4A6C94` / `#6E92B8`) so unlit faces fall to navy-blue, not black. Keep `Brightness` moderate (1.5–2.2) so lit faces don't clip to white and erase Band 0.
4. **Align the sun with the painted key light:** set `ClockTime`/`GeographicLatitude` so the visible sun sits upper-left of the default camera (e.g. morning, ~9.5–10.5 h). Because gameplay cameras rotate, also keep engine contrast low (above) and set `ShadowSoftness` 0.25–0.4 so mesh self-shadows never draw hard black shapes across a painted gradient. If self-shadowing still steps on the bands, set `CastShadow = false` on water body parts (body-to-body shadowing is optional; foam/glow cards are always `CastShadow = false`).
5. **Zero physical specular.** No `Reflectance`, no MetalnessMap, no glossy RoughnessMap, no normal maps. Painted specular bands + emissive particles replace them.
6. **Grade after the fact, not before:** one `ColorCorrectionEffect` (subtle saturation/contrast lift, slight cool tint) and one `BloomEffect` with a threshold above body brightness (only white cores, `Mint`/`MintHalo` at high brightness, Neon and `LightEmission = 1` particles bloom). Tune so foam edges stay crisp rather than glowing into fog.
7. **Texture authoring for Roblox's renderer:** author at final resolution (1024 max), keep edges soft where alpha fades (2–4 px feather minimum), pad 8–16 px around tiles for mip safety, never place 1 px high-contrast lines (they crawl), and make sparkle sprites with a soft falloff so they don't shimmer when small.

### 5.5 Lighting baseline (starting values — tune in Studio and capture evidence)

| Property / effect | Calm | Normal | Stormy | Notes |
|---|---|---|---|---|
| `Lighting.Technology` | Future | Future | Future | Required; set in Studio Lighting properties and verify |
| `ClockTime` / `GeographicLatitude` | 10.2 / 38 | 10.0 / 38 | 9.6 / 38 | Sun upper-left of default camera; verify against your camera azimuth |
| `Brightness` | 2.2 | 2.0 | 1.5 | Keep below clipping |
| `Ambient` / `OutdoorAmbient` | #4A6C94 / #6E92B8 | #4A6C94 / #6E92B8 | #3E5A7C / #5B7DA0 | Cool fill; unlit water lands on navy, never black |
| `EnvironmentDiffuseScale` / `EnvironmentSpecularScale` | 0.25 / 0.05 | 0.25 / 0.05 | 0.20 / 0.05 | Keeps ranges flat and illustrative |
| `ExposureCompensation` | +0.10 | 0.00 | −0.15 | |
| `GlobalShadows` / `ShadowSoftness` | true / 0.30 | true / 0.30 | true / 0.35 | Softened so bands aren't cut |
| `BloomEffect.Intensity` / `Size` / `Threshold` | 0.35 / 20 / 1.75 | 0.45 / 20 / 1.75 | 0.55 / 18 / 1.85 | Only white cores/Neon/emissive particles bloom |
| `ColorCorrectionEffect` Brightness / Contrast / Saturation / TintColor | 0.00 / 0.08 / 0.12 / #F2FAFF | 0.00 / 0.08 / 0.10 / #F2FAFF | −0.02 / 0.12 / 0.05 / #F2FAFF | Sunset tint shifts to `SunsetHorizon`-warm |
| `Atmosphere` Density / Offset / Haze / Glare / Color / Decay | 0.22 / 0.15 / 1.4 / 0.4 / #B9D9F2 / #8A93A6 | 0.28 / 0.15 / 1.6 / 0.4 / #B9D9F2 / #8A93A6 | 0.42 / 0.20 / 2.2 / 0.15 / #8AA3BF / #5C6B80 | Atmosphere hides Fog while present; don't set both |
| `SunRaysEffect` Intensity / Spread | 0.06 / 0.9 | 0.08 / 0.9 | 0.04 / 0.8 | Near-zero in daytime; raise for sunset |

These are baseline numbers for a Future-lit scene and must be validated in Studio at high and low graphics quality (see §6). Do not ship values that clip foam (`FoamCore` should still read as a shape, not a white hole).

### 5.6 Budgets and performance guardrails

- Hero crest meshes ≤ ~2,500 tris; secondary crests ≤ ~800; background ocean sheet ≤ ~1,200 tris.
- Water texture memory target ≤ ~24–32 MB total: up to 3 × 1024 hero atlases, 4–6 × 512 tiles (caustic, ripples, foam strips, shoreline), 4 × 256 sprites (star sparkle, glow, bubble, spray).
- One Heartbeat loop drives all `Texture` offsets, preset lerps and foam breathing; zero per-frame allocations; no runtime `EditableImage`/`EditableMesh` editing on live clients.
- Particles: spray ≤ 60 live per hero crest in storm; sparkles ≤ 14 live in frame; bubbles ≤ 40 live underwater; bubbles/spray use `Emit()` bursts with Debris-style cleanup rather than always-on emitters where possible.
- Draw calls: one large planar `Part` with a tiled `Texture` rather than dozens of tile parts; merge static foam/caustic strips where they share a texture.
- Distance: fine cracks/caustics/sparkles fade by 120–180 studs; background water uses `RenderFidelity = Automatic/Performance`; ensure the caustic/ripple repeat is ≥ 18–24 studs.

---

## 6. Acceptance checks and tie-breakers

### 6.1 Screenshot review protocol

Capture six fixed shots per build at ≥ 1080p without HUD covering > 10% of water:

- **A** Gameplay default camera (third person, 20–40 studs from the water).
- **B** Low-angle hero crest close-up.
- **C** Top-down / max zoom-out over shallows and shoreline foam.
- **D** Underwater camera looking toward the surface.
- **E** Stormy preset gameplay shot.
- **F** Sunset variant (warm, and cool dusk) gameplay shot.

Repeat A and E at low graphics quality on a phone-class profile. Compare side-by-side with reference crops: **15608/15609** (band ramp + halo), **15606/15612** (foam rims/cracks/shapes), **15613** (caustic web), **15616/15621** (ripple ribbons + lime accent), **15614** (underwater), **15615** (droplets).

### 6.2 Pass/fail checklist (all must pass)

| # | Check | Pass criteria |
|---|---|---|
| 1 | Silhouette read | Blur the shot 8 px or squint: crests, foam rims and troughs remain distinct shapes; untextured silhouette of each hero wave reads as one flat colour |
| 2 | Band count & ramp | 3–4 bands visible on hero waves (never 1, never > 5), smooth gradient inside each, boundary transitions 2–6% of wave height, hues match §2 tokens |
| 3 | Key light consistency | Brightest region upper-left/lit side on every crest; shadow step lower-right/lee; no inverted highlight, no second key light |
| 4 | Foam read | Rims 5–9% of crest height, jagged with 8–14 tufts and 25–40% gaps; cracks 0.6–1.4% root width with ≤ 1 branch; 4–10 chips fading; ≥ 3 variants in use; no closed sticker rings, no foam on lee side |
| 5 | Caustics & ripples | Cells irregular rounded (1 large/3–5 medium/4–8 small per tile), web 1.5–3.5% width with soft halo and mint/white cores; ripples have core + 2–3× halo + dark teal trough on the away side; diagonal drift matches key light |
| 6 | Glow restraint | Halo only on brightest forms, 8–15% of shape width per side to half-falloff (≤ 20% hard cap), no fuzzy blob, no white-clipped mass; sparkles only sun side, ≤ 14 in frame, sparse and small |
| 7 | Palette & accent | Only §2 tokens (+ allowed lerps); `LimeLift` ≤ 3% area; darkest value `AbyssNavy` not black; white only in foam/caustic/sparkle cores; no muddy grey |
| 8 | Not flat blue | No water region larger than ~15% of frame is a single uniform blue value; every plane has gradient or layered motion |
| 9 | No tiling from above | Shot C shows no obvious repeat, no grid, no visible seams; repeat ≥ 18–24 studs; two layers move differently |
| 10 | Distance stability | At ~100 studs no crawling/moiré of cracks, caustic lines or sparkles; fine detail fades; sparkles become low-alpha dots and vanish by 120–180 studs |
| 11 | Underwater | 4 depth bands from surface `#0D6185` to abyss `#012339`; 4–6 shafts tapering to 0 by 55–70% depth; 15–40 two-to-three-tone bubbles; no photoreal mirror surface |
| 12 | Presets | Calm/normal/stormy differ in wave height, foam coverage, band balance, caustic strength, sparkle/spray density and Atmosphere per §3.7; transitions lerp over 2–4 s |
| 13 | Shoreline foam | Irregular lopsided collar with gaps and 2–3 trailing arcs, visible contact line, breathes (scale 1.00–1.06, alpha 0.72–0.95), drifts, phase groups staggered; no clean rings |
| 14 | Sunset variants | Warm: light tokens replaced per §2.3, 55–70% of water still cool, shallows teal kept; cool: sampled indigo set, foam lavender; `LimeLift` swapped for warm accent |
| 15 | Motion | Foam boils at tips/cracks, caustic layers scroll differently, sparkle twinkle phases random, shoreline groups out of sync; nothing slides rigidly or pulses in unison |
| 16 | Roblox sanity | No normal-map gloss, `Glass`/`Metal`/`Reflectance` on water, no large `Neon` sheets, no transparency popping while orbiting, no missing/streaming-hole textures, low-graphics pass acceptable |

### 6.3 Tie-breakers (use in order when options both pass or reviewers disagree)

1. **Gameplay readability beats painterly fidelity.** If the prettier option reduces crest/trough/hazard read at gameplay distance, reject it.
2. **Hierarchy: silhouette > linework > colour > detail > glow.** Spend remaining effort in that order; never add detail before silhouette and bands are right.
3. **Fewer, bolder shapes beat more accurate ones.** When unsure, remove ~30% of crests/cracks/cells and enlarge the survivors.
4. **Reference evidence beats taste.** Prefer the option closest to the sampled tokens and the named reference crops (15608/15609 ramp + halo, 15613 caustics, 15616/15621 ripples, 15614 underwater).
5. **Consistency beats a hero shot.** No one-off asset with a different light direction, band count or unlisted hue; presets must obey the same rules across assets.
6. **Roblox-native robustness wins ties.** Prefer opaque/vertex-colour/baked-texture options with fewer transparent layers and lower particle rates.
7. **Restraint wins.** Less glow, fewer sparkles, fewer micro details. If the frame looks closer to the real photo in 15616 than to the painted study, simplify.

### 6.4 Release blockers and sign-off

- Checks **1–10, 12, 14–16** failing are release blockers. Checks 11 and 13 must pass or carry a written, time-boxed exception recorded below.
- Sign-off requires the six screenshots (plus low-graphics pass), reviewer initials, and pass/fail per check.

| Check | Evidence file | Result | Reviewer / date |
|---|---|---|---|
| 1–4 Silhouette, bands, key light, foam | | | |
| 5 Caustics & ripples | | | |
| 6–10 Glow, palette, flat blue, tiling, distance | | | |
| 11–13 Underwater, presets, shoreline | | | |
| 14–16 Sunset, motion, Roblox sanity | | | |

---

## 7. Change log

| Date | Change | Reason | Approved by |
|---|---|---|---|
| 2026-12-20 | v1.0 initial issue; palette sampled with PIL from `water_references/*.png`; warm sunset set derived (no sunset reference exists) | Initial art direction | Art Direction |
