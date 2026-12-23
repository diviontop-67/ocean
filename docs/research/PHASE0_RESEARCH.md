# Phase 0 Research — Stylized Roblox Ocean

**Date:** 2026-12-20 · **Scope:** technology constraints, licenses and tooling for the stylized Valorant-like ocean in Roblox place *"Ocean in progress"* (placeId 98704929584390). Roblox Studio was **not** modified for this report.

**Method.** Roblox Creator docs were fetched as Markdown by appending `.md` to each docs URL (pages carry `last_updated: 2026-12-18`). GitHub facts come from `api.github.com/repos/...` and raw `LICENSE` files on 2026-12-20. Release facts come from official release pages. Claims not documented by a primary source are marked **not documented** or `[INFERENCE]`.

---

## 0. Corrections to the mission prompt

| Mission prompt says | Primary source says | Source |
|---|---|---|
| Mesh limit "10k or 20k" | **20,000 triangles** per individual mesh. `EditableMesh` is also capped at **20,000 triangles / 60,000 vertices** (a quad counts as 2 triangles). | [specifications](https://create.roblox.com/docs/art/modeling/specifications), [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) |
| Set `Lighting.Technology` to `Future` | `Lighting.Technology` is **deprecated**, read-only, RobloxScriptSecurity, and only modifiable in Studio. Docs say it is superseded by **`LightingStyle`** (`Realistic` / `Soft`) + **`PrioritizeLightingQuality`**. The enum still lists `Future = 4` ("most advanced technology for high-fidelity lighting and shadows") and `Unified = 5`. | [Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting), [Technology](https://create.roblox.com/docs/reference/engine/enums/Technology) |
| "No custom shaders" | Confirmed verbatim: "Roblox doesn't support custom shaders." Allowed substitutes: `SurfaceAppearance` / `MaterialVariant` PBR, `Neon`, `ForceField`, `EditableImage`, `EditableMesh`. | [onboarding/developers](https://create.roblox.com/docs/onboarding/developers) |
| Runtime mesh/image APIs | `EditableMesh` / `EditableImage` work in Studio **and in-game**, but **fail by default in published games** until *Enable Mesh / Image APIs* is enabled (Creator Dashboard ▸ Configure ▸ Settings, or Studio Experience Settings ▸ Security ▸ Allow Mesh / Image APIs). | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh), [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage) |

---

## 1. Roblox engine limits (verified)

### 1.1 Meshes, skinning, textures

| Topic | Documented fact | Source |
|---|---|---|
| Mesh budget | Individual meshes cannot exceed **20,000 triangles**. Geometry must be watertight (no exposed holes/backfaces), quads where possible, no N-gons, non-zero volume. | [specifications](https://create.roblox.com/docs/art/modeling/specifications) |
| Rigging / skinning | Max **4 bones/joints per vertex**; **no root influences**; bones frozen with scale `1,1,1`, rotation `0,0,0`; root joint at `0,0,0`; only **one animation track** per exported `.fbx`. | [specifications](https://create.roblox.com/docs/art/modeling/specifications) |
| Skinned-mesh classes | The current engine API index lists `Bone` and `WrapDeformer`; there is **no `SkinnedMesh` class** in the index (`/reference/engine/classes/SkinnedMesh` returns 404). Skinning is imported on rigged meshes. | [llms.txt](https://create.roblox.com/docs/reference/engine/llms.txt), [Bone](https://create.roblox.com/docs/reference/engine/classes/Bone), [WrapDeformer](https://create.roblox.com/docs/reference/engine/classes/WrapDeformer) |
| MeshPart | `MeshPart.DoubleSided` renders both polygon faces (useful for "cards" such as leaves/cloth); `RenderFidelity` defaults to `Automatic`. | [MeshPart](https://create.roblox.com/docs/reference/engine/classes/MeshPart) |
| Texture formats / size | `.png`, `.jpg`, `.tga`, `.bmp`; supports up to **4096×4096**; guidance: 256² (5×5 studs), 512² (10×10), 1024² (20×20). The same page's UV section also states "up to **1024×1024** pixel spaces for texture maps". One material per mesh, single UV set, UVs in 0–1 (overlaps allowed). | [texture-specifications](https://create.roblox.com/docs/art/modeling/texture-specifications) |
| PBR maps | 5 maps: Color (albedo), Normal (OpenGL tangent-space only), Roughness, Metalness, Emissive Mask. `SurfaceAppearance` properties generally **cannot be modified by scripts during a game** (engine pre-processing). | [texture-specifications](https://create.roblox.com/docs/art/modeling/texture-specifications), [surface-appearance](https://create.roblox.com/docs/art/modeling/surface-appearance) |
| "Custom materials" | Custom materials are `MaterialVariant` (PBR textures) in `MaterialService`. Docs: "you can't create custom materials that look exactly like base materials" (no shader authoring). | [parts/materials](https://create.roblox.com/docs/parts/materials) |

### 1.2 EditableMesh / EditableImage

| Topic | Documented fact | Source |
|---|---|---|
| EditableMesh limits | **60,000 vertices and 20,000 triangles**; exceeding throws an error. | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) |
| EditableMesh memory | "strict client-side memory budgets", while server, Studio and plugins are unlimited. **No numeric budget is documented.** `FixedSize` and multi-referencing (one mesh linked to several MeshParts) help. | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) |
| Static conversion | Convert an unchanged `EditableMesh` to `Opaque` content with `AssetService:CreateDataModelContentAsync()` (server storage budget can fail it with `CreateContentResult.StorageLimitExceeded`), use the returned `Content`, then `Destroy()` the editable copy. | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh), [AssetService](https://create.roblox.com/docs/reference/engine/classes/AssetService) |
| Creation | `AssetService:CreateEditableMesh()` creates an empty mesh (returns `nil` if the device-specific editable memory budget is exhausted); `CreateEditableMeshAsync(content, {FixedSize=…})` defaults to `FixedSize = true` (less memory, no topology changes). Capability: `DynamicGeneration`. | [AssetService](https://create.roblox.com/docs/reference/engine/classes/AssetService) |
| Permissions | `CreateEditableMeshAsync` only loads assets owned by / explicitly shared with the game owner, the Studio user, or (client-side) the player, or a group they can edit. | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) |
| EditableImage | Same published-game opt-in toggle and "strict client-side memory budgets" (no number documented). **Only one displayed `EditableImage` can be updated per frame.** Methods include `DrawCircle`, `DrawLine`, `DrawRectangle`, `DrawImage`, `WritePixelsBuffer`. | [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage) |

### 1.3 ParticleEmitter, Beam, Trail, Highlight

| Topic | Documented fact | Source |
|---|---|---|
| Particle emission rate | "A single particle emitter can create up to **400 particles per second (100 per second on mobile)**." `Rate` is particles/second. | [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters), [ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter) |
| Particle lifetime | Maximum lifetime is **20 seconds**; higher `Lifetime` values are internally capped at 20. | [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters) |
| Global particle cap | **Not documented.** Guide says "mobile devices have much lower limits than desktops" and particles flicker when limits are reached; reduce `Rate`, `Lifetime`, area or emitter count. | [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters) |
| Particle flipbooks | Textures of 2×2 (4 frames), 4×4 (16), 8×8 (64) or custom grid; `FlipbookFramerate` max **30 fps**; modes `Loop`, `OneShot`, `PingPong`, `Random`; `FlipbookStartRandom`; frames need transparent spacing. Clients **auto-deactivate flipbooks** when low on memory; reuse textures to save memory. | [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters), [ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter) |
| Manual bursts | `ParticleEmitter:Emit(particleCount)` emits particles instantly; useful with `Rate = 0`. | [ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter) |
| Beam | Connects **two Attachments** (`Attachment0`, `Attachment1`; falls back to the attachments' parent parts). `Segments` defaults to **10**; needs at least `n-1` segments for `n` color/transparency keypoints. Texture scrolls via `Texture`, `TextureMode`, `TextureLength`, `TextureSpeed`; also `Width0/1`, `CurveSize0/1`, `FaceCamera`, `LightEmission`, `LightInfluence`, `ZOffset`. Renders 2 triangles per segment. Visual quality can change with the player's graphics setting. | [Beam](https://create.roblox.com/docs/reference/engine/classes/Beam), [effects/beams](https://create.roblox.com/docs/effects/beams) |
| Trail | Swept ribbon between two Attachments. `Lifetime`, `MinLength`, `MaxLength` (0 = no max), `Texture`, `TextureLength`, `TextureMode` (`Wrap`/`Static`/`Stretch`), `WidthScale`, `FaceCamera`, `LightEmission`, `Transparency`/`Color` sequences. Changing attachments while drawing clears existing segments. | [Trail](https://create.roblox.com/docs/reference/engine/classes/Trail), [effects/trails](https://create.roblox.com/docs/effects/trails) |
| Highlight | Performance limit of **255 simultaneous `Highlight` instances per client**; disabled Highlights still consume a slot. | [Highlight](https://create.roblox.com/docs/reference/engine/classes/Highlight) |

### 1.4 Lighting and post-processing

- **No custom shaders.** Official substitutes: `SurfaceAppearance`/`MaterialVariant` for PBR materials, `SurfaceAppearance` or `Neon` for emissive surfaces, `ForceField` for intersection effects, and `EditableImage`/`EditableMesh` for dynamic textures and geometry ([onboarding/developers](https://create.roblox.com/docs/onboarding/developers)).
- **Post-processing objects** addable to `Lighting` (all players) or `Camera` (one player): `BloomEffect`, `BlurEffect`, `ColorCorrectionEffect`, `DepthOfFieldEffect`, `SunRaysEffect`, `ColorGradingEffect` ([environment/post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects)).
  - `ColorCorrectionEffect`: `Brightness`, `Contrast`, `Saturation`, `TintColor` ([post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects)).
  - `SunRaysEffect`: `Intensity` (opacity), `Spread` (width), tied to `ClockTime`/`TimeOfDay` ([SunRaysEffect](https://create.roblox.com/docs/reference/engine/classes/SunRaysEffect), [post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects)).
  - `Atmosphere` (child of `Lighting`): `Density`, `Offset`, `Color`, `Decay`, `Glare`, `Haze`, `StartDistance` ([environment/atmosphere](https://create.roblox.com/docs/environment/atmosphere), [Atmosphere](https://create.roblox.com/docs/reference/engine/classes/Atmosphere)).
  - `ColorGradingEffect`: tonemapper preset `Default` or `Retro` ([post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects)).
  - Some effects do not show at lower rendering quality; raise Studio's **Editor Quality Level** to see them ([post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects)).
- **Lighting technology (changed):**
  - `Lighting.Technology`: deprecated, `ReadOnly`, `RobloxScriptSecurity`, "non-scriptable and only modifiable in Studio" ([Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting)).
  - Superseded by `LightingStyle` — `Realistic` ("most advanced and realistic lighting and shadows Roblox can deliver") vs `Soft` ("flat, retro-Roblox look") — and `PrioritizeLightingQuality` — `true` prioritizes advanced shadows/high-quality shaders over view distance ([LightingStyle](https://create.roblox.com/docs/reference/engine/enums/LightingStyle), [environment/lighting](https://create.roblox.com/docs/environment/lighting)).
  - `ShadowSoftness` is valid only when `LightingStyle = Realistic` ([environment/lighting](https://create.roblox.com/docs/environment/lighting)).
  - `Enum.Technology`: `Legacy=0`, `Voxel=1`, `Compatibility=2` (deprecated), `ShadowMap=3`, `Future=4` ("most advanced technology for high-fidelity lighting and shadows"), `Unified=5` (no description in docs) ([Technology](https://create.roblox.com/docs/reference/engine/enums/Technology)).
  - Roblox announced **Unified Lighting fully live in all experiences** on 2025-07-23 ([DevForum announcement](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)).
  - **Recommendation:** use `LightingStyle = Realistic` + `PrioritizeLightingQuality = true` in Studio; if the installed Studio build still exposes `Technology`, `Future` remains the high-fidelity choice. Mapping of "Future" onto `Realistic`/`Unified` is `[INFERENCE]` from the deprecation note and the enum descriptions; **not tested in Studio here**.

### 1.5 Terrain water and swimming

- `Terrain` water properties: `WaterColor` (default `[0.05, 0.33, 0.36]` dark teal), `WaterReflectance` 0–1 (default 1), `WaterTransparency` 0–1 (default 0.3), `WaterWaveSize` **0–1 studs**, `WaterWaveSpeed` **0–100** ([Terrain](https://create.roblox.com/docs/reference/engine/classes/Terrain)).
- `HumanoidStateType.Swimming` exists; setting `Swimming` when not in water auto-reverts to `GettingUp` ([Humanoid](https://create.roblox.com/docs/reference/engine/classes/Humanoid), [HumanoidStateType](https://create.roblox.com/docs/reference/engine/enums/HumanoidStateType)).
- `Humanoid:SetStateEnabled(state, enabled)` prevents entering a state regardless of caller; **the change does not replicate between server and client**, so set it on both sides ([Humanoid](https://create.roblox.com/docs/reference/engine/classes/Humanoid)).
- **Not documented:** a dedicated "disable Terrain water" switch. Not using Terrain water (custom mesh water + custom swim logic) is the documented-capability route `[INFERENCE]` ([Terrain](https://create.roblox.com/docs/reference/engine/classes/Terrain), [Humanoid](https://create.roblox.com/docs/reference/engine/classes/Humanoid)).

---

## 2. How the requested look maps onto documented capabilities

The mission's look is achievable only through baked textures, mesh/UV tricks, emitters/beams/trails, Neon/emissive and post-processing — because **custom shaders are not supported** ([onboarding/developers](https://create.roblox.com/docs/onboarding/developers)). The combinations below are `[INFERENCE]` (design synthesis), each built from the sourced capabilities in §1.

| Requested look element | Allowed Roblox mechanism | Sources |
|---|---|---|
| Flat colour bands `#8FD3FF`, `#3D8BFF`, `#1F5FD0`, deepest navy; turquoise variant | Bake the bands into the mesh's **albedo/colour texture** (`MeshPart.TextureID`) or PBR Color map (`SurfaceAppearance`); tint with `SurfaceAppearance.Color` / `MeshPart.Color`; `MaterialVariant` for tileable terrain-like surfaces. | [surface-appearance](https://create.roblox.com/docs/art/modeling/surface-appearance), [parts/materials](https://create.roblox.com/docs/parts/materials) |
| Thick jagged hand-painted white foam rims on crests + thin white crack lines | Paint into baked colour textures; for dynamic/foam-line drawing at runtime use `EditableImage` (published-game toggle, one displayed image update per frame, client memory budget). | [texture-specifications](https://create.roblox.com/docs/art/modeling/texture-specifications), [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage) |
| Soft cyan outer glow | `Neon` material, `SurfaceAppearance` emissive mask + `EmissiveStrength`, plus `BloomEffect`; `LightEmission = 1` on particles/beams is additive. | [onboarding/developers](https://create.roblox.com/docs/onboarding/developers), [post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects), [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters) |
| Turquoise ripple / caustic water with bright mint-white swirling line work, soft blended edges | Scrolling textures: `Beam` with `TextureSpeed`/`TextureMode`/`TextureLength` and `Transparency` sequences; `Trail` with `TextureMode` (`Wrap`/`Stretch`) and `Transparency`; `ParticleEmitter` flipbooks (2×2/4×4/8×8, ≤30 fps, softened with `FlipbookBlendFrames`). Note `SurfaceAppearance` properties can't be scripted during play. | [Beam](https://create.roblox.com/docs/reference/engine/classes/Beam), [Trail](https://create.roblox.com/docs/reference/engine/classes/Trail), [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters), [surface-appearance](https://create.roblox.com/docs/art/modeling/surface-appearance) |
| Deep-blue underwater, light shafts, bubbles | Underwater tint via `ColorCorrectionEffect`/`Atmosphere`/`Fog`; light shafts via `SunRaysEffect` (needs sun/`ClockTime`) and additive `Beam`s (attachments required); bubbles via `ParticleEmitter` (`LightEmission`, `Transparency` sequences, flipbooks). Budgets: ≤400 particles/s per emitter (100/s mobile), lifetime ≤20 s, flipbooks ≤30 fps. | [post-processing-effects](https://create.roblox.com/docs/environment/post-processing-effects), [SunRaysEffect](https://create.roblox.com/docs/reference/engine/classes/SunRaysEffect), [effects/beams](https://create.roblox.com/docs/effects/beams), [effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters) |
| Wave-crest meshes | ≤20,000 triangles per mesh. Official specs require watertight, non-zero-volume geometry, which conflicts with open sheet/card water surfaces; `MeshPart.DoubleSided` exists for card meshes. Expect to split into several meshes and/or close geometry. | [specifications](https://create.roblox.com/docs/art/modeling/specifications), [MeshPart](https://create.roblox.com/docs/reference/engine/classes/MeshPart) |
| Animated vertex/UV geometry | `EditableMesh` (≤20,000 tris / 60,000 verts, toggle for published games, client memory budgets, `FixedSize`, convert static meshes via `CreateDataModelContentAsync`). | [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh), [AssetService](https://create.roblox.com/docs/reference/engine/classes/AssetService) |

**Practical budgets from the workspace VFX skill** (`skills/roblox-suite/roblox-vfx/SKILL.md`, MIT): emit cosmetic VFX on clients via RemoteEvent; overdraw is the main mobile bottleneck; keep `Rate = 0` and call `Emit()` for bursts; set `Enabled = false` + `:Clear()` before destroying continuous emitters. Highlight cap 255/client matches the official doc.

---

## 3. Unreal Engine 5.9 and `niagara-to-roblox`

**Unreal Engine 5.9**
- Released **10 December 2026** (forum announcement `created_at: 2026-12-10T17:31:58Z`; official release notes page) ([forum](https://forums.unrealengine.com/t/unreal-engine-5-9-released/2880274), [release notes](https://dev.epicgames.com/documentation/unreal-engine/unreal-engine-5-9-release-notes?lang=en-US)).
- Official download: <https://www.unrealengine.com/en-US/download> (via Epic Games Launcher / Epic account; not installed on this machine).
- **Value for this project: lookdev/reference only.** UE materials/shaders cannot be imported into Roblox ("Roblox doesn't support custom shaders"); only baked textures/meshes could travel via external tools ([onboarding/developers](https://create.roblox.com/docs/onboarding/developers)).

**`yorusd1/yoruskills` → `skills/niagara-to-roblox`**
- **What it is:** an agent skill that records a finished Unreal Niagara effect layer-by-layer (mesh layers → per-frame Roblox meshes, sprites → camera-facing cards), rebuilds a Studio preview, films Unreal and Studio through matching cameras, compares them, and optionally uploads a reusable "kit" to Roblox ([SKILL.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/SKILL.md)).
- **Requirements:** Windows, Unreal Engine 5 ("made and tried on **5.8**"), Visual Studio C++ tools (plugin is built per engine version), Python 3.9+ with `numpy scipy pillow opencv-python windows-capture`, ffmpeg on PATH (optional, for smaller videos), Roblox Studio + Studio MCP `execute_luau` or command bar ([SKILL.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/SKILL.md)).
- **Size / cost limits:** each mesh is capped at **19,900 triangles** ("Roblox's limit is 20,000"); texture pages are **1024×1024 max**; one page ≈ **5 MB fresh, 1.4 MB compressed**, so "a hundred pages are a lot for a phone"; a sample 11-layer, 42-frame effect needed 66 pages; cut cost with `build --every 2`, `bake --detail 0.5`, `--skip`, shorter takes ([how-it-works.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/how-it-works.md), [in-a-game.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/in-a-game.md)).
- **Limits / darkening-style behaviour:** records **one take** (nothing reacts to the game: no collision, no bone-following, beams don't hit); ribbons, light renderers, lightweight emitters, decal/component/volume renderers, mesh flipbooks, and camera-turned meshes are **not taken over**; scene-reading materials (refraction, depth fade) fail; post-processing (bloom, exposure, colour grading) is **not included**; Unreal's linear light is converted per texel to match Studio's blending, and "white in a kit stands for a light of 2.56" — a `BloomEffect` with `Threshold` makes it glow, and even without one Roblox applies its own bloom above 2; sprite cards are drawn after bloom and never glow; transparency sorts by part midpoint so overlapping soft layers can swap order; `Lighting.ExposureCompensation` is compensated for at build time ([limits.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/limits.md), [in-a-game.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/in-a-game.md)).
- **Not tried by the author:** Macs, Unreal versions other than 5.8, GPU emitters, game-driven user parameters, effects longer than a few hundred frames ([limits.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/limits.md)). **UE 5.9 compatibility is not established.**
- **License:** repository API reports `NOASSERTION`; `SOURCES.md` lists `niagara-to-roblox` as "Yoru's own local skill" without naming a license; `LICENSE.md` assigns no reuse license to it (it only names MIT packages, the noncommercial tree kit, and two skills with no license specified); no `LICENSE`/`LICENSE.md` exists inside `skills/niagara-to-roblox/` (raw fetch returned 404) ([repo metadata](https://api.github.com/repos/yorusd1/yoruskills), [SOURCES.md](https://github.com/yorusd1/yoruskills/blob/main/SOURCES.md), [LICENSE.md](https://github.com/yorusd1/yoruskills/blob/main/LICENSE.md)). **Treat as all rights reserved — do not redistribute or install without the author's permission.**
- **Safety:** the plugin builds C++ inside Unreal and never modifies the project; Python deps are installed with pip; Studio preview writes to Studio's content folder; **only** `shared.N2R.Publish({ Yes = true })` uploads to the signed-in Roblox account ("ask its owner first, every time", content passes moderation) ([SKILL.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/SKILL.md), [in-a-game.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/in-a-game.md)).
- **Verdict:** not needed for building the ocean from scratch (no UE project, no UE installed, author tested 5.8 only, no explicit license). Do not install.

---

## 4. The ten user-listed repositories (checked 2026-12-20)

All ten exist, are active (pushed recently), and are not archived ([GitHub API](https://api.github.com/)). **None of them runs inside Roblox** (Roblox executes only Luau/engine features; no native libraries and no custom shaders — [onboarding/developers](https://create.roblox.com/docs/onboarding/developers)). Runtime facts below are from the repos' own descriptions/licences.

| Repo | License (source file) | Stars / last push | Runs in Roblox? | Real use here |
|---|---|---|---|---|
| [turanszkij/WickedEngine](https://github.com/turanszkij/WickedEngine) | MIT — [LICENSE.txt](https://github.com/turanszkij/WickedEngine/blob/master/LICENSE.txt) "Copyright (c) 2026 Turánszki János" | 7,489 / 2026-12-20 | **No** — native C++ engine | Offline visual reference only |
| [jrouwe/JoltPhysics](https://github.com/jrouwe/JoltPhysics) | MIT — [LICENSE](https://github.com/jrouwe/JoltPhysics/blob/master/LICENSE) "Copyright 2021 Jorrit Rouwe" | 13,338 / 2026-12-20 | **No** — C++ physics library | Not usable; Roblox runs its own physics |
| [effekseer/Effekseer](https://github.com/effekseer/Effekseer) | MIT — [LICENSE](https://github.com/effekseer/Effekseer/blob/master/LICENSE) "Copyright (c) 2011 Effekseer Project" (bundled third-party parts keep their own licences) | 2,756 / 2026-10-30 | **No** — native particle middleware | Offline reference; output could only be baked to textures/flipbooks |
| [TokisanGames/Terrain3D](https://github.com/TokisanGames/Terrain3D) | MIT — [LICENSE.txt](https://github.com/TokisanGames/Terrain3D/blob/main/LICENSE.txt) "Copyright (c) 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors." | 5,415 / 2026-12-14 | **No** — Godot 4 addon | Not usable in Roblox |
| [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel) | MIT — [LICENSE.md](https://github.com/Zylann/godot_voxel/blob/master/LICENSE.md) "Copyright (c) 2016-2024 Marc Gilleron" | 4,462 / 2026-12-11 | **No** — Godot module | Not usable in Roblox |
| [RodZill4/material-maker](https://github.com/RodZill4/material-maker) | MIT — [LICENSE.md](https://github.com/RodZill4/material-maker/blob/master/LICENSE.md) "Copyright (c) 2018-present Rodolphe Suescun and contributors" | 6,603 / 2026-12-05 | Not at runtime — **offline texture authoring** | **Yes (offline):** author seamless foam/caustic/ripple maps and export PNGs for Roblox `SurfaceAppearance`/`MaterialVariant`. Latest release **1.8** (2026-10-25) ships `material_maker_1_8_windows.zip` ([release](https://github.com/RodZill4/material-maker/releases/tag/1.8)) |
| [recastnavigation/recastnavigation](https://github.com/recastnavigation/recastnavigation) | Zlib — [License.txt](https://github.com/recastnavigation/recastnavigation/blob/main/License.txt) "Copyright (c) 2009 Mikko Mononen memon@inside.org" | 8,841 / 2026-02-27 | **No** — C++ navmesh toolset | Not usable; Roblox has `PathfindingService` |
| [guillaumeblanc/ozz-animation](https://github.com/guillaumeblanc/ozz-animation) | API says `NOASSERTION`; [LICENSE.md](https://github.com/guillaumeblanc/ozz-animation/blob/master/LICENSE.md) states **MIT** | 3,446 / 2026-08-01 | **No** — C++ animation library | Not usable at runtime; offline animation baking only in theory |
| [zeux/meshoptimizer](https://github.com/zeux/meshoptimizer) | MIT — [LICENSE.md](https://github.com/zeux/meshoptimizer/blob/master/LICENSE.md) "Copyright (c) 2016-2026 Arseny Kapoulkine" | 9,579 / 2026-12-13 | Not at runtime — **offline CLI/library** | **Yes (offline):** simplify/optimize glTF/OBJ meshes to stay under Roblox's 20,000-triangle and mobile budgets before import |
| [Auburn/FastNoiseLite](https://github.com/Auburn/FastNoiseLite) | MIT — [LICENSE](https://github.com/Auburn/FastNoiseLite/blob/master/LICENSE) "Copyright(c) 2020 Jordan Peck … Contributors" | 3,650 / 2026-10-17 | **No** — C++ single-header | Algorithm can be **ported to Luau** for deterministic wave/caustic masks `[INFERENCE]` |

---

## 5. Skill repos, plugins and Blender MCP

| Repo | License | Status / notes | Source |
|---|---|---|---|
| `nonlooped/roblox-suite` (cloned at `skills/roblox-suite`) | MIT, "Copyright (c) 2026 nonlooped" | 17 vanilla-engine skills: `roblox`, `roblox-animation`, `roblox-audio`, `roblox-audit`, `roblox-core`, `roblox-datastores`, `roblox-gamepasses`, `roblox-mcp`, `roblox-networking`, `roblox-npcs`, `roblox-open-cloud`, `roblox-physics`, `roblox-rojo`, `roblox-teleport`, `roblox-testing`, `roblox-user-interfaces`, `roblox-vfx`. `roblox-vfx` covers ParticleEmitter/flipbooks/Beam/Trail/Highlight and mobile fill-rate budgets; last reviewed 2026-12-10. | local files; [repo](https://github.com/nonlooped/roblox-suite) |
| `m4bwav/roblox-agent` (cloned at `skills/roblox-agent`) | MIT, "Copyright (c) 2026 Mark Rogers" | v0.1.11; five skills: `roblox-agent-checks`, `roblox-agent-cloud`, `roblox-agent-project`, `roblox-agent-studio`, `roblox-agent-workflow`. Workflow rules: plan before code → look APIs up in `.md` docs (never recall) → avoid deprecated calls (`task.wait`, `LinearVelocity`, `Animator:LoadAnimation`, `TextChatService`…) → never trust the client (validate/rate-limit remotes, server authority) → `UpdateAsync` + `pcall` + session locks → scan Creator Store assets/plugins for backdoors → AI rules → keep repo `AGENTS.md`; skills install nothing on their own. | local files; [repo](https://github.com/m4bwav/roblox-agent) |
| `proyecto26/blender-ai-plugin` (cloned at `skills/blender-ai-plugin`) | MIT, "Copyright (c) 2026 Proyecto 26" | v2.0.0; drives the **official Blender Lab MCP**; targets **Blender 5.2+ only** (no fallbacks for older versions); full Blender skill library + tested `bpy` scripts. | local `README.md`, `plugin.json`; [repo](https://github.com/proyecto26/blender-ai-plugin) |
| [Roblox/roblox-studio-agent-plugin](https://github.com/Roblox/roblox-studio-agent-plugin) | MIT, "Copyright (c) 2026 Roblox Corporation" | Official Roblox Studio agent plugin. | [LICENSE](https://github.com/Roblox/roblox-studio-agent-plugin/blob/main/LICENSE) |
| [Roblox/libmp](https://github.com/Roblox/libmp) | MIT, "Copyright (c) 2026 Roblox Corporation" | Official Roblox library. | [LICENSE](https://github.com/Roblox/libmp/blob/main/LICENSE) |
| **Official Blender Lab MCP server** | Not verified from a primary license file (projects.blender.org blocked automated fetch); likely GPL-3.0-or-later as a Blender add-on `[INFERENCE]` — verify before redistribution | Source: [projects.blender.org/lab/blender_mcp](https://projects.blender.org/lab/blender_mcp) (v1.0.3, Sep 2026); product page: [blender.org/lab/mcp-server](https://www.blender.org/lab/mcp-server/). Requires **Blender 5.2+** (5.3 installed OK) and Python 3.10+ for the server; warns the server lets an LLM run arbitrary Python inside Blender without guards. Optional. | local `skills/blender-ai-plugin/docs/BLENDER_MCP_SETUP.md`; [Blender Lab](https://projects.blender.org/lab/blender_mcp/releases/tag/v1.0.3) |
| [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp) | **GPL-3.0** ([LICENSE](https://github.com/ahujasid/blender-mcp/blob/main/LICENSE)) | Community/unofficial Blender MCP; **not cloned, not used**; prefer the official Blender Lab MCP. | GitHub |
| [yorusd1/yoruskills](https://github.com/yorusd1/yoruskills) | Repo API `NOASSERTION`; mixed per-skill: MIT (copied third-party skills), PolyForm Noncommercial 1.0.0 + CC BY-NC-SA 4.0 (low-poly tree kit), **no reuse license specified** for `uv-guided-texturing`, `video-to-roblox-mocap` and (not named) `niagara-to-roblox` | 110★, pushed 2026-12-18, created 2026-11-28. Not installed. See §3 for `niagara-to-roblox`. | [SOURCES.md](https://github.com/yorusd1/yoruskills/blob/main/SOURCES.md), [LICENSE.md](https://github.com/yorusd1/yoruskills/blob/main/LICENSE.md) |
| `claude-eyes` (workspace `claude-eyes/SKILL.md`, method by fwjelaa, FWJ STUDIOS) | No license file present in workspace | Local skill that turns video into timestamped frame sheets with ffmpeg; needs `ffmpeg`/`ffprobe`. | local file |

---

## 6. Web search skill evaluation

Goal: a real, maintained, licensed web-search skill that works with the built-in `web_search` tool or needs no paid API, with no secrets/executors.

| Candidate | License | Activity / adoption | Requirement | Verdict |
|---|---|---|---|---|
| [Rainnystone/websearch-enhanced](https://github.com/Rainnystone/websearch-enhanced) | Apache-2.0 | 1★; created and last pushed 2026-07-20 (single-day history) | Fallback chain built on AnySearch (external provider) | **Reject** — not established/maintained |
| [arterm-sedov/web-search-skill](https://github.com/arterm-sedov/web-search-skill) | **None** | 0★; last pushed 2026-06-23 | — | **Reject** — unlicensed |
| [firecrawl/skills](https://github.com/firecrawl/skills) | ISC | 205★; pushed 2026-12-18 | Requires `FIRECRAWL_API_KEY` (commercial service) | **Reject** — paid API |
| [mvanhorn/last30days-skill](https://github.com/mvanhorn/last30days-skill) | MIT | ~86k★; pushed 2026-12-20 | Social/recency search (Reddit, HN, Polymarket, GitHub work with zero config; optional API keys); installs helper CLIs | **Not a general web-search skill**; optional only |
| [xinghe-labs/easy-websearch](https://github.com/xinghe-labs/easy-websearch) | MIT | 23★; pushed 2026-12-13 | Zero API keys (9 keyless engines scraped + verticals); Node ≥18 / Python ≥3.9; installs MCP/CLI/skill | **Closest keyless option**, but low adoption + scrapes engines → do not install by default |
| [hec-ovi/websearch-skill](https://github.com/hec-ovi/websearch-skill) | MIT | 13★; pushed 2026-08-13 | Python 3.11+/uv; "Status: early"; optional Tor layer | **Reject for now** — early, low adoption |

**Verdict:** none of the candidates is clearly safe, well-adopted, maintained **and** free of paid-API dependencies for general web search. The harness already provides a built-in `web_search` tool, so **install nothing**. Re-evaluate `easy-websearch` only if a self-hosted keyless fallback is explicitly wanted (accepting scraping/ToS and low-adoption risk `[INFERENCE]`).

---

## 7. Open questions / not documented

1. **EditableMesh / EditableImage client memory budget numbers** — docs say "strict" but publish no figures ([EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh), [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage)).
2. **Installed Studio UI vs docs for lighting** — docs mark `Lighting.Technology` deprecated and Studio-only; whether the current Studio build still shows it, and how `LightingStyle`/`PrioritizeLightingQuality` map onto `Future`/`Unified`, must be checked in Studio at build time ([Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting)).
3. **Global particle cap** — only per-emitter rate caps (400/s; 100/s mobile) and lifetime cap (20 s) are documented ([effects/particle-emitters](https://create.roblox.com/docs/effects/particle-emitters)).
4. **MeshPart vertex colors from Blender import** — not documented on the pages fetched; `EditableMesh` has vertex color attributes ([EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)).
5. **Blender Lab MCP license** — primary license text could not be fetched (Cloudflare 403); verify before redistributing ([projects.blender.org](https://projects.blender.org/lab/blender_mcp)).
6. **`niagara-to-roblox` on UE 5.9** — untested by its author (5.8 only) ([limits.md](https://github.com/yorusd1/yoruskills/blob/main/skills/niagara-to-roblox/references/limits.md)).

See **CREDITS.md** for licenses/attribution and **DOWNLOADS.md** for what remains to download.
