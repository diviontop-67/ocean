# Storm Sky V2 Art (dark oppressive storm set)

Procedurally generated with numpy/PIL (`tools/gen_storm_sky_v2.py`), 2026-12-22.
Palette: charcoal / slate / desaturated navy / blue-grey; no stars, sun, cyan or green.
All images uploaded to Roblox as Image assets on creator userId 2891065471; all states Approved.

Runtime skybox uses the brighter-approved variants plus a horizon-darkened side face:
`StormSkyV2_SkyUp_brighter.png` → 127344491363175, `StormSkyV2_SkySide_brighter.png` → 138860048621159 (base bright side),
`StormSkyV2_SkySide_br2.png` → **120849034874469** (runtime side: lower 55% progressively darkened into deep storm haze so the
horizon is swallowed without a bright strip), `StormSkyV2_SkyDown_brighter.png` → 119101972174739.
The original dark faces below remain available as backups.

| Local PNG | Roblox asset ID | Size | Use |
| --- | ---: | --- | --- |
| `StormSkyV2_SkyUp.png` | 92516076561264 | 1024×1024 opaque | Seamless dark overhead skybox ceiling (fills zenith gaps behind hero clouds) |
| `StormSkyV2_SkySide.png` | 87156141943043 | 2048×1024 opaque | Horizontally seamless side skybox (all 4 sides): dark cloud deck fading into low cold horizon haze |
| `StormSkyV2_SkyDown.png` | 87047056274345 | 1024×1024 opaque | Seamless dark sea-haze lower skybox |
| `StormSkyV2_Canopy_A.png` | 79569834969344 | 1024×1024 RGBA | Soft overhead canopy ceiling card (feathered all borders) |
| `StormSkyV2_Canopy_B.png` | 86398411790655 | 1024×1024 RGBA | Alternate soft canopy sheet for ring layering |
| `StormSkyV2_Tower.png` | 72743609054169 | 768×1024 RGBA | Distant storm-wall cumulonimbus card behind 3D towers |
| `StormSkyV2_Anvil.png` | 85200644667976 | 1024×384 RGBA | Distant anvil cap card behind 3D anvils |
| `StormSkyV2_Shelf.png` | 76429580408721 | 1536×512 RGBA | Soft distant shelf/gust-front layer behind 3D shelf |
| `StormSkyV2_Mammatus.png` | 122186625716945 | 1024×512 RGBA | Restrained mammatus card variant (3D LOD mesh carries hero patch) |
| `StormSkyV2_Scud_A.png` | 81462545643466 | 1024×256 RGBA | Ragged low scud shreds A |
| `StormSkyV2_Scud_B.png` | 133983600267275 | 1024×256 RGBA | Ragged low scud shreds B |
| `StormSkyV2_RainCurtain.png` | 109414703704387 | 512×1024 RGBA | Soft distant rain shaft / storm-wall rain core |

`contact_sheet.png` shows every texture over dark slate and over a light checker for alpha inspection.
All RGBA cards feather alpha to 0 at every border; skybox images are opaque and tile seamlessly (SkySide wraps left/right).

Existing assets (`assets/sky/*`, `assets/storm_brighter/*`, `assets/storm_grey/*`) are preserved and
still used for horizon bank cards and legacy fallbacks.
