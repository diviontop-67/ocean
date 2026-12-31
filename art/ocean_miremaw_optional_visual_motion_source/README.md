# Miremaw: optional visual-only idle and slow glide motion source

This is an add-only illustration/animation asset source checkpoint, not a game update. It does not assign new clip meaning, controller state, native asset IDs, AI, gameplay or network behavior. The approved Miremaw visual geometry and original rig, texture, source animations and prior art remain immutable. The seven existing visual clip records and all their source binary arrays are retained byte-for-byte. Literal Mermaid art is not included: no actual source rig was located.

Two new source actions:

- `Creature_Miremaw_A_VisualIdleHover`: 4.8 s of delicate in-place tail balance, breathing, asymmetric fin drift and subtle lure sway.
- `Creature_Miremaw_A_VisualSlowGlide`: 3.6 s of delayed rear-body side flexion, restrained forebody, counterbalance and slow natural tail stroke. The caudal fan flex is purposefully reduced to avoid stretching detail mesh elements. The whole creature translation stays fixed.

All three tiers preserve the exact 18-joint hierarchy, inverse bind matrices, authored two opaque meshes, material, skin weights and packed authored texture maps. No geometry/material edit. New animations have shared 20 Hz time arrays, deduplicated shared sampler data, and two-key constant reset channels; explicit rest translations/scales for all joints avoid stale inherited presentation when a clip is evaluated separately. The loops close exactly and meet one-sided angular-velocity seams. Actual evaluated vertex comparisons and animated LOD silhouettes are reported, not native FPS measurements. The existing short historical Cruise was preserved, not edited or remapped.

## Recreate exact portable source

The frozen small append patch stores only the new accessor/view/animation records and added BIN bytes. It relies on the owner-approved original `Miremaw_OriginalVisual_Near.glb`, `...LOD1.glb`, `...LOD2.glb` assets; the original source SHA256 values are in the patch. No duplicate source model or original artwork is in this ZIP. To reconstruct the exact optional derivative:

```
python3 apply_exact_visual_motion_append_patch.py --source-dir /path/to/authorized/original/raw --dest-dir /path/to/new/isolated/output
```

With no `--dest-dir`, the tool verifies derived hashes in memory only. It refuses unexpected original source bytes, and never overwrites different existing files. The deterministic pure Python reconstruction requires no Blender or external dependency. The procedural author source `build_and_verify_idle_glide.py` is available for editable art and curve review; it needs Python/NumPy/SciPy/Pillow, an adjacent exact original art directory, and writes only separate optional sources. Blender 4.3.2 fresh-import actual source proof was performed `--factory-startup --disable-autoexec`, sampling both optional actions at 30 fps frame times; material/geometry and all old animation records were unchanged. Source shapes can be edited on a fresh-imported copy, but the exact immutable original `.blend` remains separate.

No user render was requested. The actual source and quantitative proof are the deliverables. Native Roblox commissioning, playback, game-state selection and actual device profiling remain separate and unverified.
