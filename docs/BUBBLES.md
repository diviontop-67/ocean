# Bubbles — Painted Bead Sprites + `BubbleVfx`

Client-side underwater bubble layer for the calm turquoise pool/ocean place. It replaces the old single-droplet emitter with detailed two-to-three-tone painted bubbles (icy highlight upper-left, translucent cyan body, deep navy-blue crescent lower-right, thin pale bounce light, crisp rim arc, subtle cyan outer glow) driven by native `ParticleEmitter`s only.

| Deliverable | Path |
| --- | --- |
| Sprite generator (PIL/numpy, no external assets) | `tools/gen_bubbles.py` |
| Hero single bubble | `assets/textures/bubbles/bubble_single.png` |
| 4x4 rising-cluster flipbook | `assets/textures/bubbles/bubble_flipbook.png` |
| Static tiny-bubble cluster | `assets/textures/bubbles/bubble_cluster_static.png` |
| Pop ring sprite | `assets/textures/bubbles/bubble_ring.png` |
| Contact-sheet preview (not uploaded) | `assets/textures/bubbles/preview_bubbles.png` |
| Client ModuleScript | `src/client/BubbleVfx.luau` |

Regenerate everything deterministically with `python tools/gen_bubbles.py`.

---

## 1. Texture assets

| File | Dimensions | Format | Intended use |
| --- | --- | --- | --- |
| `bubble_single.png` | 256x256 | RGBA, transparent bg | Main `BubbleVfx` near emitter texture (`textures.bubble`). Also usable for `WaterConfig.BubbleSpriteId`. |
| `bubble_flipbook.png` | 1024x1024 | RGBA, transparent bg | 4x4 grid of 16 cells, 256x256 each, row-major (frames 0-3 top row … 12-15 bottom row). Each cell holds 2-3 bubbles of varying size rising in a seamless Loop. Used by the far/tiny emitter (`textures.bubbleFlipbook`). |
| `bubble_cluster_static.png` | 512x512 | RGBA, transparent bg | Static cluster (11 bubbles) for hero billboards, foreground decals, splash follow-up sprites, loading/UI accents. |
| `bubble_ring.png` | 128x128 | RGBA, transparent bg | Tiny pop ring + 3 satellite droplets; use on a `ParticleEmitter` with `FlipbookMode = OneShot`-style burst (`Emit(1)`) at the surface or on dive entry. |
| `preview_bubbles.png` | 1480x960 | RGB | Review only: composited on a deep blue gradient with a size ladder (64 → 12 px). Do not upload. |

Art notes:

- Bubble diameter fills ~69% of the 256 cell so the outer glow never clips; the single sprite's glow is the only genuinely soft element (analytic Gaussian), the rim, highlight, crescent and bounce arc are crisp.
- Hairline features (bounce light, rim arc) thicken automatically below r ≈ 44 px so bubbles still read at 12-24 px on screen.
- Flipbook cells are clipped to their 256 px cell; seam columns/rows verified at alpha 0, so `Grid4x4` never shows neighbor bleed.
- `bubble_single.png` opaque coverage ≈ 55%, body alpha peaks around 0.55-0.7 so the pool water reads through the glass body; the highlight/crescent are the opaque anchors.

### Upload + Roblox texture settings

Upload each PNG as an Image asset (Decal/Image upload). Then:

- **Single sprite** (`bubble_single.png`): assign to `ParticleEmitter.Texture = "rbxassetid://<id>"`. Leave `FlipbookLayout = None`. No tiling properties needed.
- **Flipbook** (`bubble_flipbook.png`): it is a full 1024x1024 image containing 16 equal 256 px cells. Set on the emitter:
  - `FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4`
  - `FlipbookMode = Enum.ParticleFlipbookMode.Loop`
  - `FlipbookFramerate = NumberRange.new(12, 18)` (module default; 12-18 fps reads as slow drifting bubbles)
  - `FlipbookStartRandom = true` (optional in Studio, set true by the module)
- **Static cluster / ring**: plain `Texture` IDs; for the ring prefer a low-rate or `Emit()`-driven emitter with `Lifetime ≈ 0.35-0.6 s`, `Size` 0.4 → 0.9 studs, `Transparency` 0 → 1.

### How to pass asset IDs

The module never hardcodes asset IDs. Two pending constants at the top of `src/client/BubbleVfx.luau` are empty until upload:

```lua
BubbleVfx.PENDING_BUBBLE = ""     -- bubble_single.png upload ID
BubbleVfx.PENDING_FLIPBOOK = ""   -- bubble_flipbook.png upload ID
```

Recommended keys to record in `_asset_ids.json` (and mirror in `WaterConfig`):

| `_asset_ids.json` key | Value |
| --- | --- |
| `WaterSurface_BubbleSprite` | uploaded `bubble_single.png` ID |
| `WaterSurface_BubbleFlipbook` | uploaded `bubble_flipbook.png` ID |
| `WaterSurface_BubbleCluster` | uploaded `bubble_cluster_static.png` ID |
| `WaterSurface_BubbleRing` | uploaded `bubble_ring.png` ID |

Pass them at construction (both bare numbers and `rbxassetid://` strings are accepted):

```lua
local BubbleVfx = require(script.Parent.BubbleVfx)

local bubbles = BubbleVfx.new({
    rigParent = workspace,
    textures = {
        bubble = WaterConfig.BubbleSpriteId,       -- "rbxassetid://123..." or 123 or ""
        bubbleFlipbook = WaterConfig.BubbleFlipbookId,
    },
    rateScale = 1,
})
bubbles:start()
```

An empty `bubbleFlipbook` (or an engine without flipbook properties) falls back to the single sprite on the far emitter. An empty `bubble` leaves the Roblox default particle texture, so fill it before shipping.

---

## 2. `src/client/BubbleVfx.luau` API

Self-contained client ModuleScript (no other project modules required). It creates one invisible anchored rig `Part` (`OceanBubbleVfxRig`, `CanCollide/CanQuery/CanTouch/CastShadow = false`, `Massless`, `Locked`, `Transparency = 1`), one `Attachment`, and three native `ParticleEmitter`s:

| Emitter | Texture | Role | Steady rate (underwater) | Size (studs) | Lifetime |
| --- | --- | --- | --- | --- | --- |
| `BubblesNear` | `bubble_single.png` | crisp readable bubbles around the camera | 24/s × `rateScale` (governed) | 0.12 → 0.20 → 0.30 → 0.40 | 1.5-2.1 s |
| `BubblesFar` | `bubble_flipbook.png` | tiny rising clusters (each cell 2-3 bubbles) | 10/s × `rateScale` (governed) | 0.25 → 0.40 → 0.46 → 0.50 (cell size; inner bubbles ≈ 0.11-0.22) | 1.4-2.0 s |
| `BubblesBurst` | `bubble_single.png` | `:Emit()` bursts, `Rate = 0`, armed | 0 | 0.14 → 0.24 → 0.34 → 0.40 | 1.5-2.1 s |

Shared emitter settings: `Speed` 0.5-1.6 (near/burst) and 0.6-2.2 (far), `Acceleration = (0, 7, 0)`, `Drag = 0.4`, wide `SpreadAngle` (180/180 near, 160/160 far & burst), slow `Rotation`/`RotSpeed` (±30°/±18°/s near, ±15°/±8°/s far), `Transparency` 1 → ~0.2 → 1 (fade in/out), pale cyan-white `Color` sequence, `LightEmission = 0.35`, `LightInfluence = 0.1`, `ZOffset = 0.1`, `Orientation = FacingCamera`, `Shape = Box / Volume / Outward` around the rig (1 stud).

### Constructor

```lua
local vfx = BubbleVfx.new(options?)
```

| Option | Default | Meaning |
| --- | --- | --- |
| `rigParent` | `Workspace` | Instance the hidden rig Part is parented to (must be in the DataModel; do not pass the `Camera`). |
| `textures.bubble` | `BubbleVfx.PENDING_BUBBLE` | Single-bubble sprite ID (near + burst, flipbook fallback). |
| `textures.bubbleFlipbook` | `BubbleVfx.PENDING_FLIPBOOK` | 4x4 flipbook ID (far emitter). |
| `rateScale` | `1` | Multiplies both emitter base rates (e.g. `0.5` for low-end mobile). |
| `camera` | `Workspace.CurrentCamera` | Camera the rig follows; re-resolved each update if nil. |
| `nearRate` / `farRate` | `24` / `10` | Base rates before `rateScale` and the live-budget governor. |
| `maxLive` | `54` | Live-particle ceiling the governor targets (kept under 60). |
| `burstCount` / `maxBurst` | `6` / `12` | Default and maximum particles for `:emitBurst`. |
| `spawnOffset` | `Vector3.new(0, 0.35, -2.2)` | Camera-local rig offset (slightly up, 2.2 studs ahead of camera). |
| `autoUpdate` | `true` | When true, `:start()` connects `RenderStepped` and calls `:update(dt)`; when false the caller drives `:update(dt)`. |
| `lightEmission` / `lightInfluence` | `0.35` / `0.1` | Passthrough for all emitters. |

Helper: `BubbleVfx.attachToCamera(options?)` — same table as `new`, but defaults `camera` to the current camera immediately; returns the controller. (For a camera-parented emitter rig, callers can instead pass `camera = Workspace.CurrentCamera` to `new`; the rig stays anchored in `rigParent` and copies the camera `CFrame` each update.)

### Methods

| Method | Behavior |
| --- | --- |
| `:start()` | Idempotent. Connects `RenderStepped → :update(dt)` when `autoUpdate ~= false`, then runs one `:update(0)`. Returns self. |
| `:setUnderwater(bool)` | Enables/disables the near+far emitters, resets the throttle, drops rates to 0 and parks the rig at `(0, -500, 0)` when false; snaps the rig to the camera when true. No-op if state unchanged or destroyed. Returns self. |
| `:update(dt)` | Places the rig at `camera.CFrame * CFrame.new(spawnOffset)` while underwater and runs the live-budget governor (writes `Rate` on both steady emitters). Safe to call with `dt = 0`. No-op after `:destroy()`. |
| `:emitBurst(position?, count?)` | `count` clamped to `1..maxBurst` (default `burstCount`). With `position == nil`, emits from the camera-following rig (`BubblesBurst`), leaving bubbles in front of the viewer. With a world `Vector3`, spawns a temporary anchored burst rig at that position, calls `Emit(count)`, and schedules `Debris:AddItem(rig, 3.5)`. |
| `:destroy()` | Disconnects the render connection, destroys the rig (and with it all emitters). Temp world burst rigs clean themselves up via `Debris`. All other methods become no-ops. |
| `:getRig()` | Returns the rig `Part` (nil after destroy). |
| `:isUnderwater()` | Current underwater flag. |

### Wiring instructions

The swim/water code owns the underwater decision; `BubbleVfx` does not compute wave height itself. In one client script (e.g. `OceanClient`, or wherever `OceanSwim` currently drives bubbles):

```lua
local BubbleVfx = require(script.Parent.BubbleVfx)

local bubbles = BubbleVfx.new({
    rigParent = workspace,
    textures = {
        bubble = OceanConfig.BubbleSpriteId or "",
        bubbleFlipbook = OceanConfig.BubbleFlipbookId or "",
    },
    rateScale = 1,
})
bubbles:start()

-- each frame in the existing swim update, after the underwater check:
bubbles:setUnderwater(underwater)

-- optional: manual pop when the swimmer dives through the surface or lands in water
bubbles:emitBurst(nil, 8)                 -- camera-space puff
bubbles:emitBurst(entryWorldPosition, 6)  -- splash-site puff

-- on player/character reset:
bubbles:destroy()
```

If a helper `setUnderwater` is called once per frame, the state guard makes it cheap (returns immediately unless the value flips). If the existing `OceanSwim` bubble rig (`OceanBubbleRig` / `UnderwaterBubbles`, currently using `droplet.png`) is still active, the wiring owner should remove or disable that old emitter at the same time, otherwise both sets of bubbles render (double emission and two rigs). `BubbleVfx` intentionally does not touch `OceanSwim.luau` or `src/storm/*`.

---

## 3. Budgets and performance

- **Live particles:** base request is 24/s near (avg lifetime 1.8 s → ≈43 live) + 10/s far (avg 1.7 s → ≈17 live) ≈ 60 at full tilt, so `:update` runs a governor using `ParticleEmitter:GetNumActive()` (near + far + burst):
  - total ≥ `maxLive - 8` (46) → target throttle `0.72`
  - total ≥ `maxLive` (54) or any burst particle active → target throttle `0.4`
  - otherwise → `1.0`; throttle eases at `dt * 4` per second.
  Steady-state live particles therefore sit under 54 (budget `< 60`); a max burst adds at most 12 for ~2 s while steady emitters are throttled to 0.4.
- **Instance count:** 1 Part + 1 Attachment + 3 ParticleEmitters (+1 temp rig per world-position burst, destroyed after 3.5 s). No per-bubble scripts or parts.
- **Per-frame cost:** one `RenderStepped` callback: one CFrame multiply + three `GetNumActive` pcall reads (Lua-side native particle simulation only). No allocations in the steady path.
- **GPU/texture memory:** single 256² (0.25 MB), flipbook 1024² (4 MB), cluster 512² (1 MB), ring 128² (0.06 MB) RGBA uncompressed ≈ 5.3 MB total; runtime uses only the 256² + 1024² (≈4.25 MB). One extra transparent particle layer; well inside the ≤24-32 MB texture budget.
- **Mobile:** `rateScale = 0.5` (≈20 live) is a safe low-end setting; both emitters are native, camera-facing, unlit (`LightInfluence = 0.1`), no shadows (`CastShadow = false`), `Locked/Anchored/Massless` rig.

## 4. Limits (honest)

- Bubbles are baked 2D billboards: they do not refract the scene, cannot split/merge, and do not collide with players or geometry. World-position bursts are visual only.
- The flipbook is a 16-frame seamless rising loop per cell, not a unique simulation: each particle shows the same 2-3 bubble cluster animated at 12-18 fps with random start frame and slow rotation. Cells fade bubbles in at the bottom and out at the top, so individual frames look sparse near t = 0/1 by design.
- The governor relies on `ParticleEmitter:GetNumActive()`. On an engine build without it, `pcall` returns 0 and the governor never throttles; estimated live count then stays around 58-62 at default rates, so use `rateScale ≤ 0.85` if targeting such a build.
- `setUnderwater` stops emission immediately, but particles already alive finish their 1.4-2.1 s life (they are not force-cleared), which avoids a visible pop when surfacing.
- `bubble_ring.png` and `bubble_cluster_static.png` are supplied as sprites only; no emitter in `BubbleVfx` consumes them yet.
- Preview/sprite colors are authored in sRGB to match the ART_BIBLE palette; `Lighting` tint/color-correction (underwater `ColorCorrectionEffect`) will shift them at runtime.
- The generator takes ~50 s (analytic supersampling at 3-4x); outputs are deterministic, so it only needs to re-run after style edits.
