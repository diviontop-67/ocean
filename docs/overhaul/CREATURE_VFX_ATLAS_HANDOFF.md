# Original creature VFX atlas and integration handoff

The original PNGs are generated locally by
`assets/models/overhaul_world/source/build_creature_vfx_atlas.py`.
The contact image is an actual composite of sampled generated frames, not a
gameplay or Studio render. No downloaded images, copied proprietary VFX,
gameplay changes, models, or external asset IDs are involved.

## Authoring evidence

`assets/models/overhaul_world/creature_vfx_textures/creature_vfx_manifest.json`
records six exact RGBA files, 512×512 four-by-four atlases (16 frames each),
128×128 corresponding static fallbacks, transparent seven-pixel cell gutters,
SHA-256, file dimensions, exact optional template paths, and **null Roblox
asset IDs**. Decoded RGBA is 3,342,336 bytes for all six before driver mip
overhead; loading only three static variants is 196,608 bytes. Each atlas
starts and ends fully transparent. The silt remains translucent; procedural
value noise is coherent as it evolves. The source PNGs are project-authored,
not a declaration of an external public-domain license.

- `FX_CreatureWarningRipple`: decorative ripple during an actual server
  telegraph. The exact trusted danger boundary must still be rendered by
  native geometry; a sprite is never a damage-volume visualization.
- `FX_CreatureSiltWake`: brief silt from accepted MudBurst or escape; no
  extra attack, collision, obscure-information or gameplay effect.
- `FX_CaptureSecuredGlint`: only after the durable confirmed owner receipt.
  No cue on a predicted, claimed, provisional, missed or failed save.

Each has `_4x4` and `_Static` suffix. Resolve an approved named
`ParticleEmitter`, `Texture`, `Decal` or appropriate holder under
`ReplicatedStorage.TempestTide.V12.Templates.VFX` using the existing
`TT_VerifiedVFX` convention. Require real published content, never invent an
ID. Missing assets retain existing trusted native geometry feedback. Import
later only in the authorized private V1.2 experience; keep exact downloaded/
approved files and rights records (the above are originals). Mark approved
templates verified only after actual appearance, permission, moderation and
alpha checks. The actual optional reaction presenter uses pooled BillboardGui/ImageLabel with explicit 128px row-major ImageRect offsets, not an additional continuously emitting ParticleEmitter. Its truthful accepted cue phase drives a single bounded sequence; mobile and reduced motion use the exact static fallback. Native telegraph geometry is always retained when textures are unavailable. No hidden information or gameplay state.

## Offline evidence

```sh
python tests/test_v12_creature_vfx_assets.py
lune run tests/test_v12_creature_control_vfx_pool.luau
lune run tests/test_v12_capture_client_boundaries.luau
```

150 raw source/hash/alpha/layout/reproducibility checks. Actual native-shaped
control VFX budget reproduction previously allocated 160→320 Parts between
full replacements; the fixed source retains 160 desktop, at most 44 mobile,
and retires first, deduplicates accepted callbacks across geometry eviction,
rejects future/invalid/expired records, prioritizes own feedback, and
cleans all owned Instances. This is source and raw-media validation only,
not native rendering, import, actual six-client performance or publication.

For additional art, prefer original assets or an independently verified
[CC0 release](https://creativecommons.org/publicdomain/zero/1.0/). Examples:
[Unity Labs original CC0 flipbooks](https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks),
[Kenney particle textures](https://kenney.nl/assets/particle-pack).
Their specific author license governs raw repository distribution. Free
Creator Store content alone does not prove independent raw redistribution
rights; see [Creator Store terms](https://en.help.roblox.com/hc/en-us/articles/21308223046932-Creator-Store-Terms).
Native performance guidance: [Creator Hub visual effects](https://create.roblox.com/docs/onboarding/artists).
