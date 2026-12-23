# Anime Water VFX — Binding Direction (user master prompt)

Added 2026-12-20 by user request. This supplements `ART_BIBLE.md`; where the two differ,
this document wins for **wave style, highlights, splashes and hero water VFX**. The
reference images in `water_references/` remain the palette/foam/shallow-caustic source.
The result must read as **hand-painted anime liquid water**, not photoreal water, not
generic magic energy, and not foam-heavy water.

## 1. Shape & silhouette

- Elegant, exaggerated, organic flowing forms: large sweeping curves, twisting ribbons,
  curling waves, spirals, crescents, S-flows.
- Thick streams narrowing to thin pointed/tapered ends; folded sheets, rounded bulging
  sections, irregular splash crowns breaking into sharp tips.
- A few detached droplets, tiny fragments and thin trailing strands around main forms.
- Combine smooth rounded curves with broken, jagged, pointed splash edges.
- Every shape should feel fluid, weightless, graceful, powerful, captured mid-motion.

## 2. Palette & depth (visible layers, no flat blue)

| Role | Token / colours |
|---|---|
| Deepest shadows / folds | `DeepestNavy #012847`, `AbyssNavy #012339` |
| Royal-blue shadow mass | `DeepBlue #1F5FD0`, `DeepBlueShade #2B5895` |
| Main ocean body | `MidBlue #3D8BFF`, `SkyCyan #6ED0F8` |
| Lit/cyan/turquoise surfaces | `LightCyan #8FD3FF`, `Mint #14E6D9`, `ShallowTeal #04A391`, `CausticLightTeal #42AFC6` |
| Soft pale-aqua / ice transitions | `MintPale #9AFAF1`, `MintHalo #5AF2E3`, `CausticWhite #E0FAFF` |
| Hottest reflected highlights | `FoamCore #FFFFFF`, sparingly, surrounded by `LightCyan` / pale cyan |

Strong contrast between deep navy/royal shadows and bright cyan-white lit areas. Gradients
inside each form describe curved volume. No grey/muddy water, no flat single-colour blue.

## 3. Highlights & reflections (critical)

- Brilliant white and pale-cyan highlights painted along **selected** curved surfaces and
  edges, following the direction, folds and curvature of the water.
- Long flowing brushstrokes, short broken streaks, small reflective patches, thin irregular
  lines.
- Thicker/brighter where the water curls, folds or catches light; break into smaller
  strokes near pointed splash tips.
- Pure white used sparingly for hottest reflections, surrounded by pale cyan and bright blue.
- **Never** a continuous white outline around every shape; highlights are varied, selective,
  broken and painted onto the water.

## 4. Internal shading & painted detail

- Layered bands and patches following flow: dark royal-blue inside folds and under curls,
  medium blue for main volume, bright cyan streaks on light-facing surfaces, pale-blue
  reflected-light patches, thin white directional brushstrokes.
- Internal marks are directional and curved and describe liquid shape, not random decoration.
- Three-dimensional volume with a clearly illustrated anime appearance.

## 5. Painting style

Polished anime key-visual / anime VFX illustration quality: clean readable shapes,
expressive hand-painted brushwork, crisp cel-shaded shadow shapes, smooth blue gradients,
sharp luminous highlights, slightly irregular painterly edges. Large forms clear and
well-designed; smaller brushstrokes around selected edges for energy. Reads like a skilled
anime effects artist painted it — not generic 3D liquid, not smooth vector art.

## 6. Motion & energy

Direction of movement easy to read: sweep, curl, twist, burst, break into droplets.
Directional strokes show flow. Streams full/thick in the centre, taper naturally at ends.
Limited detached droplets/splashes support the movement without clutter. Graceful, fluid,
energetic — not chaotic.

## 7. Presentation / composition

When presenting isolated effects use solid black or very dark navy background; water clearly
separated; water is the main subject. In the ocean scene, keep the same clarity and contrast
between wave forms and sky/foam.

## Priority order

1. **Flowing water ribbons** — curved twisting sweeping streams, thick centre, thin pointed
   ends; liquid, not fabric or energy beams.
2. **Explosive splashes** — irregular crowns/bursts with sharp tapered tips, detached
   droplets, layered blue interiors; never symmetric starbursts.
3. **Curling waves** — thick forms bending into crescents/loops/spirals; dark inner folds +
   bright outer surfaces.
4. **Painted white-cyan highlights** — selective, broken, brush-shaped on curves, not outlines.
5. **Strong blue colour depth** — navy/royal shadows vs vivid cyan/turquoise/pale aqua/white.
6. **Hand-painted anime finish** — crisp cel-shaded forms, smooth gradients, expressive strokes,
   clean silhouettes, controlled detail.

## Avoid (negative prompt)

Photorealistic water, realistic ocean/pool photography, realistic liquid simulation,
Blender-style 3D water render, generic 3D CGI, plastic/metallic/glass/ice/crystal look, fire,
flames, smoke, lightning/electricity **as water** (storm lightning is sky VFX, never water
linework), blue energy beams/holograms, fabric/cloth/jelly/slime, **foam-heavy water**,
excessive bubbles, muddy/grey water, flat single-colour blue, dull lighting, weak contrast,
blurry silhouettes, low detail, noisy texture/random scribbles/decorative lines, geometric
patterns, perfectly repetitive or symmetrical shapes, continuous thick white outlines,
excessive bloom/glow, generic magical aura, vague abstract swirls, vector-only graphics.

## Roblox translation (no shaders)

| Anime water element | Roblox technique |
|---|---|
| 5-layer blue body ramp | `EditableMesh` vertex colours (AbyssNavy → DeepBlue → MidBlue → SkyCyan/LightCyan → Mint/ShallowTeal highlights) + smooth normals; `SmoothPlastic`, no Reflectance |
| Painted highlight strokes | Dynamic white/cyan ribbon mesh (`EditableMesh` overlay, `SmoothPlastic`/`Neon` core) following selected crests; broken arcs of 3–8 strokes per crest, never a closed outline; plus `SurfaceAppearance` overlay texture with alpha if uploaded |
| Flowing liquid ribbons | Hero ribbon meshes (procedural or Blender, cel-shaded vertex colours + white edge strokes) sweeping off crests and near the breaking-wave zone |
| Curling waves | Procedural/Blender crescent-curl meshes with dark inner fold, bright outer lip and broken white rim; animated/lilted in breaking zones |
| Splashes / crowns / droplets | Procedural VFX mesh pools + `ParticleEmitter` droplets/spray with white-cyan sprites; hero crown splash meshes at breaker impacts |
| Internal directional strokes | Vertex-colour streak bands + scrolling alpha texture strokes along flow; no noise textures |
| Deep-water light shafts & bubbles | Additive `Beam`s + `ParticleEmitter` bubbles (deep palette) |
| Glow | restrained `BloomEffect` on white/cyan highlight cores and `Neon` ribbon cores only |

Visual acceptance for the anime direction: at first glance the surface must read as
hand-painted liquid anime water — sweeping curls, tapered ribbons, dramatic irregular crests,
selective luminous white-cyan strokes on curves, deep royal/navy folds under bright cyan
surfaces. If it reads as flat blue noise, foam stickers, plastic, or generic 3D ocean, it fails.
