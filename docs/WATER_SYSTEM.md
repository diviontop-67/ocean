# Calm Pool Water System

Top-down turquoise swimming-pool water surface: an opaque turquoise base with
slowly drifting, transparent caustic/shimmer layers, one deterministic analytic
`WaveField` shared by visuals and physics, local custom swimming, an underwater
camera look, pooled ripple rings and an optional storm overlay. No custom
shaders, no EditableMesh/EditableImage, no Terrain water, no boats.

| File | Role |
| --- | --- |
| `src/water/WaterConfig.luau` | ModuleScript — every tunable + asset ID. Single source of truth. |
| `src/water/WaveField.luau` | ModuleScript — deterministic wave height/normal/velocity + ripple events + `selfTest()`. |
| `src/client/WaterClient.luau` | LocalScript (StarterPlayerScripts) — textures, live attributes, ripples, swimming, underwater FX, optional storm, debug. |
| `docs/WATER_SYSTEM.md` | This guide. |

---

## 1. Explorer hierarchy

```
ReplicatedStorage
└─ OceanShared                     (existing shared folder)
   ├─ WaterConfig                  ModuleScript  ← src/water/WaterConfig.luau
   ├─ WaveField                    ModuleScript  ← src/water/WaveField.luau
   └─ OceanWeather                 ModuleScript  (existing StormWeather; optional)

StarterPlayer
└─ StarterPlayerScripts
   └─ WaterClient                  LocalScript   ← src/client/WaterClient.luau

Workspace
├─ WaterSystem
│  └─ WaterSurface                 Part (300 × 300 footprint, axis-aligned; top face = mean water level)
│     ├─ BaseTexture               Texture  Face=Top  ZIndex=1  (opaque turquoise base + blurred cells)
│     ├─ ShimmerTexture            Texture  Face=Top  ZIndex=2  (soft cyan shimmer pools)
│     ├─ CausticsATexture          Texture  Face=Top  ZIndex=3  (bright caustic network A)
│     ├─ CausticsBTexture          Texture  Face=Top  ZIndex=4  (secondary caustic network B)
│     └─ RippleGui                 SurfaceGui Face=Top  (created at runtime by WaterClient)
│        └─ Ripple_1 .. Ripple_8   ImageLabel pool (8 max; reused, never recreated)
├─ WaterBubbleRig                  Part, anchored, invisible (runtime; child of Workspace)
│  └─ BubbleAttachment
│     └─ UnderwaterBubbles         ParticleEmitter (rate 26, enabled only while camera underwater)
├─ PoolDebug                       Folder (runtime verification attributes, see §9)
└─ StormWeather_<id>               Folder (optional; only if StormWeather is started — §8)

Workspace.CurrentCamera
└─ WaterUnderwaterTint             ColorCorrectionEffect (runtime; enabled only underwater)
```

`WaterClient` resolves `WaterConfig` / `WaveField` from
`ReplicatedStorage.OceanShared` first, then `ReplicatedStorage.WaterShared` /
`ReplicatedStorage.Water`, then directly under `ReplicatedStorage`. It waits up
to 60 s for `Workspace.WaterSystem.WaterSurface`.

`WaterSurface` is assumed **axis-aligned** (no rotation): world X maps to the
face U axis, world Z to V, and `Position.Y + Size.Y/2` is the mean water level.
The part's `Size` (not a config value) is used for bounds and ripple mapping,
so moving/resizing the part is respected; 300 × 300 matches the textures and
config defaults.

---

## 2. Assets and where the IDs go

All uploaded IDs are **baked as constants at the top of
`src/water/WaterConfig.luau`** (a ModuleScript cannot read `_asset_ids.json` at
runtime). Values were read from `_asset_ids.json` after the uploads completed.
If an upload is ever replaced, update `WaterConfig` and re-sync. Setting an ID
to `""` (the `PENDING` value) makes the client leave that Texture as-is on the
Part (or hide that layer).

| WaterConfig field | `_asset_ids.json` key | Asset ID | Source PNG | Layer |
| --- | --- | --- | --- | --- |
| `BaseTextureId` | `WaterSurface_BaseColor` | `rbxassetid://134733341959617` | `assets/textures/Water_BaseColor.png` | `BaseTexture` (opaque) |
| `ShimmerTextureId` | `WaterSurface_SoftShimmer` | `rbxassetid://88484149929334` | `assets/textures/Water_SoftShimmer.png` | `ShimmerTexture` |
| `CausticsATextureId` | `WaterSurface_CausticsA` | `rbxassetid://121388592486030` | `assets/textures/Water_Caustics_A.png` | `CausticsATexture` |
| `CausticsBTextureId` | `WaterSurface_CausticsB` | `rbxassetid://100144539724164` | `assets/textures/Water_Caustics_B.png` | `CausticsBTexture` |
| `RippleTextureId` | `WaterSurface_RippleRing` | `rbxassetid://130284779784755` | `assets/textures/Water_RippleRing.png` | `RippleGui` ImageLabels |
| `BubbleSpriteId` (+ `BubbleSpriteGrid4x4 = true`) | `WaterSurface_BubbleFlipbook` | `rbxassetid://109962190787377` | `assets/textures/bubbles/bubble_flipbook.png` (1024² = 4×4 frames) | `UnderwaterBubbles` ParticleEmitter (flipbook) |

Alternative bubble IDs uploaded alongside the flipbook (not wired; use by
swapping `BubbleSpriteId` and setting `BubbleSpriteGrid4x4 = false`):
`WaterSurface_BubbleSprite` = `rbxassetid://131166863400033` (256² single
sprite), `WaterSurface_BubbleCluster` = `rbxassetid://136758576054978`,
`WaterSurface_BubbleRing` = `rbxassetid://81167842591398`.

Storm texture table (`WaterConfig.StormTextures`, passed to `StormWeather.new`):

| StormWeather key | Source | Asset ID |
| --- | --- | --- |
| `rain` | existing `OceanClient` near/mid streak | `rbxassetid://96239191594774` |
| `rainFar` | existing `OceanClient` far sheet | `rbxassetid://113339478225988` |
| `splash` | existing `OceanClient` splash ring | `rbxassetid://109512877850536` |
| `cloudBank` | `StormGrey_cloudBank` | `rbxassetid://110612097648761` |
| `cloudPuff` | `StormGrey_cloudPuff` | `rbxassetid://73255385541025` |
| `cloudWisp` | `StormGrey_cloudWisp` | `rbxassetid://88741848256677` |
| `cloudCeiling` | `StormGrey_cloudCeiling` | `rbxassetid://121313455807034` |
| `skySide` | `StormGrey_skySide` | `rbxassetid://88441351756671` |
| `skyUp` | `StormGrey_skyUp` | `rbxassetid://80154768900085` |
| `skyDown` | `StormGrey_skyDown` | `rbxassetid://130165588077738` |
| `lightningCore` | existing `OceanClient` | `rbxassetid://140500783287783` |
| `lightningGlow` | existing `OceanClient` | `rbxassetid://110529699924620` |

`StormGrey_rainCurtain` (`112563208831085`) also exists in `_asset_ids.json`
but StormWeather's `TextureOptions` has no matching key; `rainFar` keeps the
existing far-sheet ID. **No placeholder keys remain** — every key referenced by
`WaterConfig` has a concrete ID.

The seabed `Texture` uses its own asset (`rbxassetid://102701577835155`) and is
untouched by this system.

---

## 3. Render stack (what each layer does)

All four layers are plain `Texture` children of `WaterSurface`, `Face = Top`.
The client writes `StudsPerTileU/V`, `OffsetStudsU/V`, `Transparency`, and
`Color3` every render frame; texture IDs/tints are also applied at startup
when the config ID is non-empty.

| Layer | Tiling (`StudsPerTile`) | Motion | Opacity / tint |
| --- | --- | --- | --- |
| `BaseTexture` | 86 (static) | none | `Transparency = BaseTransparency` (0); `Color3 = (WaterBaseColor or BaseColorTint) × BaseBrightness` |
| `ShimmerTexture` | 64 | drift 0.18 studs/s along (0.35, −0.55) + wobble 0.55 | `opacity = (1 − ShimmerTransparency) × clamp(GlowIntensity × glowPulse, 0, 1)`; pulse ±7 % at 0.53 rad/s |
| `CausticsATexture` | `54 × ReflectionThickness` | drift 0.45 studs/s along (0.8, 0.25) + wobble 0.40 | see formula below; pulse ±5 % at 0.37 rad/s (phase A) |
| `CausticsBTexture` | `36 × ReflectionThickness` | drift 0.30 studs/s along (−0.45, 0.75) + wobble 0.32 | see formula below; pulse ±5 % at 0.37 rad/s (phase B) |

Direction vectors are normalized by the client, so `Speed` is always studs/s.
Drift is `dir × Speed × AnimationSpeed × t`; each moving layer adds a small
sinusoidal wobble (`Amplitude · sin(t·SpeedU + PhaseU)`,
`Amplitude · cos(t·SpeedV + PhaseV)`) so the surface never reads as a conveyor
belt. Offsets are wrapped modulo the layer's tile (`u % tile`), invisible
because the textures are seamless; this keeps the numbers small so float
precision never degrades and large server times cannot cause stutter.

Caustic opacity:

```
causticBase = CausticBrightness × (1 − CausticTransparency)
opacityA = clamp(causticBase × CausticsABrightness × pulseA × (1 − CausticsAExtraTransparency), 0, 1)
opacityB = clamp(causticBase × CausticsBBrightness × pulseB × (1 − CausticsBExtraTransparency), 0, 1)
Texture.Transparency = 1 − opacity
```

Defaults: `CausticBrightness = 1.0`, `CausticTransparency = 0.22`,
`CausticsABrightness = 1.0`, `CausticsBBrightness = 0.85`,
`CausticsAExtraTransparency = 0.0`, `CausticsBExtraTransparency = 0.12`; the
default opacities are therefore A ≈ 0.78, B ≈ 0.58.

`ReflectionThickness` (default 1.0, clamped 0.5–2.0) is folded into the caustic
tile scale: `StudsPerTile = baseTile × ReflectionThickness`. Larger values
stretch the networks (bright lines read thicker); smaller values tighten them.

---

## 4. Live attributes (runtime adjustment)

Set attributes on `Workspace.WaterSystem.WaterSurface` (Studio Properties
window, command bar, or script). The client listens with
`GetAttributeChangedSignal` and re-reads at startup, so edits apply
immediately. Missing or wrong-typed attributes fall back to the config
default; numbers are clamped and NaN is ignored.

| Attribute | Type | Range | Default (config) | Effect |
| --- | --- | --- | --- | --- |
| `WaterBaseColor` | `Color3` | — | `BaseColorTint` (white) | Replaces the base tint (multiplied by `BaseBrightness`). |
| `CausticBrightness` | number | 0..1 | 1.0 | Caustic highlight strength (scales both caustic layers' opacity; 0 = off). |
| `CausticTransparency` | number | 0..1 | 0.22 | Extra caustic fade-out (1 = invisible). |
| `ReflectionThickness` | number | 0.5..2 | 1.0 | Multiplies caustic `StudsPerTile` (thicker / looser highlight network). |
| `AnimationSpeed` | number | −3..3 | 1.0 | Global multiplier on drift speeds (0 = frozen drift, wobble stays; negative = reverse). |
| `AnimationDirectionU` | number | — (unit-normalized) | unset | When **both** U and V are numbers with non-zero magnitude, this normalized direction replaces the drift direction of Shimmer, Caustics A and Caustics B (each keeps its own speed). Clear either attribute to return to the per-layer config directions. |
| `AnimationDirectionV` | number | — | unset | See above. |
| `GlowIntensity` | number | 0..1 | 0.55 | Shimmer opacity scale (`0` disables shimmer, `1` = full `1 − ShimmerTransparency`). |

Example (Studio command bar during play):

```lua
local s = workspace.WaterSystem.WaterSurface
s:SetAttribute("CausticBrightness", 1.0)
s:SetAttribute("CausticTransparency", 0.10)   -- bolder caustics
s:SetAttribute("ReflectionThickness", 1.35)   -- thicker highlight cells
s:SetAttribute("AnimationSpeed", 0.7)         -- slower drift
s:SetAttribute("GlowIntensity", 0.35)         -- calmer shimmer
```

---

## 5. Controls and swimming

`WaterClient` samples `surfaceTopY + WaveField.Height(root.X, root.Z, now)`
each Heartbeat (root depth = surface Y − root Y). Water is active within the
part footprint plus 1.5 studs.

| State | Rule |
| --- | --- |
| Enter swim | root depth > `Swimming.EnterDepth` (1.1 studs) |
| Exit swim | root depth < `Swimming.ExitDepth` (0.2), leaving the footprint, sitting / platform-standing, death, or jump/Space while depth < `Swimming.SurfaceEscapeDepth` (0.95) — the last case adds an upward hop (`ExitImpulse = 15`) |
| While swimming | `Humanoid.WalkSpeed = 0`, `JumpPower = 0`, `JumpHeight = 0`; `Jumping`/`Swimming` humanoid states disabled (`Jumping` re-enabled on exit); original WalkSpeed/JumpPower/JumpHeight saved and restored exactly on exit |
| Horizontal motion | camera-relative WASD / arrow keys × `Speed` (9 studs/s), smoothed with response 6/s. On mobile/gamepad, `Humanoid.MoveDirection` (thumbstick / left stick) is used automatically when keys are idle |
| Vertical motion | Space / jump request (desktop Space, mobile jump button via `UserInputService.JumpRequest`, gamepad A) = up at `VerticalSpeed` (6.5); Left Ctrl or C = down at `VerticalSpeed` |
| Buoyancy (no vertical input) | target velocity `clamp((depth − RestDepth) × BuoyancyStiffness, −MaxSinkSpeed, MaxRiseSpeed)`, `RestDepth = 0.45`, stiffness 3/s, max rise 5 / sink 2, smoothed 7/s. `Workspace.Gravity × dt` is added back each Heartbeat so gravity does not drag the resting depth down |
| Exit hop | velocity set to `(swimDesired.X, max(current.Y, ExitImpulse), swimDesired.Z)` (15 studs/s up) |

Controls summary:

| Input | Desktop | Mobile | Gamepad |
| --- | --- | --- | --- |
| Swim horizontally | W A S D / arrows (camera-relative) | thumbstick | left stick |
| Swim up / exit near surface | Space | jump button | A (jump) |
| Swim down | Left Ctrl or C | (none; buoyancy floats you) | — |
| Rest pose | floats root ≈ 0.45 studs below surface | same | same |

Character respawns are handled via `CharacterAdded` / `CharacterRemoving`:
state resets, any active swim is exited and the old humanoid restored before
rebinding. Root/humanoid references are re-acquired lazily if missing.

---

## 6. Ripples

Two coordinated effects, both spawned through `spawnWaterRipple`:

1. **Visual ring** — a pooled `ImageLabel` (`Ripple_1..Ripple_8`, texture
   `RippleTextureId`, tint `Ripple.RingColor`) inside `RippleGui` on the top
   face. Ring size grows 4 → 30 studs (entry; swimming/ambient rings scale
   0.55 / 0.65) with ease-out; `ImageTransparency` fades from
   `RingStartTransparency` to 1 over `RingLifetime = 1.2 s`. When all 8 are
   busy the oldest active ring is recycled — no Instance churn.
2. **WaveField event** — `WaveField.AddRippleEvent` with the same world XZ,
   `t0 = now`, and per-kind amplitude/speed/wavelength/damping so the height
   field (and therefore swimming/buoyancy) responds to the ring.

Triggers:

| Kind | When | WaveField amp / speed / wavelength / damping |
| --- | --- | --- |
| `enter` | root crosses downward through the sampled surface, or swim state is entered | 0.035 / 9.5 / 4.2 / 1.25 |
| `swim` | every `SwimInterval = 0.65 s` while swimming with depth < 1.6 | 0.018 / 7.0 / 3.4 / 1.6 |
| `ambient` | every `AmbientInterval = 3.8 s` at deterministic seeded XZ (same on every client for the same server-time cycle) | 0.012 / 6.5 / 5.0 / 1.1 |

WaveField events expire after `Ripple.EventLifetime = 6 s` (pruned each
Heartbeat by `WaveField.PruneRippleEvents(now)`) and the list is capped at
`MaxEvents = 32` (oldest dropped first).

Top-face mapping uses `u = (x − minX)/sizeX`, `v = (z − minZ)/sizeZ` clamped to
0..1. The ring sprite is radially symmetric, so a flipped V orientation on the
Top face is visually identical.

---

## 7. Underwater look

* **Camera tint** — `ColorCorrectionEffect` named `WaterUnderwaterTint` under
  `Workspace.CurrentCamera` (recreated if the camera is replaced on respawn).
  Enabled only when the camera is below the sampled surface by more than 0.05
  studs. Bright blue-teal, never dark: `Brightness = +0.10`, `Contrast = 0.05`,
  `Saturation = 0.10`, `TintColor = RGB(128, 236, 244)`.
* **Bubbles** — anchored invisible `Part` `Workspace.WaterBubbleRig` (10 × 7 × 8
  studs) with an Attachment and `UnderwaterBubbles` ParticleEmitter. While
  underwater the rig follows the camera (`cameraPos + LookVector × 3.5`),
  emitter `Enabled = true`, `Rate = 26`; above water it is disabled and parked
  at `(0, −500, 0)`.
  * Size sequence 0.15 → 0.42 → 0.5 → 0.3 studs; lifetime 1.5–3.0 s.
  * Rise via `Acceleration = (sway, +4.2, sway)`; the horizontal acceleration
    is a slow sinusoidal sway (`±0.9` at 1.6 rad/s, Z at 0.73× speed) so bubbles
    wobble as they rise. Drag 0.8, rotation ±30°, rot speed ±20°/s.
  * Light cyan/white colour sequence (238,255,255 → 200,250,250 → 170,242,246),
    transparency 0.15 → 0.35 → 1.0, `LightEmission = 0.35`,
    `LightInfluence = 0`, `Orientation = FacingCamera`, `ZOffset = 0.1`.
  * Texture: `BubbleSpriteId` (4×4 flipbook when `BubbleSpriteGrid4x4 = true`;
    flipbook layout `Grid4x4`, mode `Loop`, framerate 8–12, random start frame,
    pcall-guarded). With `BubbleSpriteId = ""` the emitter runs untemplated.

---

## 8. Optional storm integration

If `ReplicatedStorage.OceanShared.OceanWeather` (a ModuleScript) exists,
`WaterClient` starts it in a spawned task (so it never blocks water):

```lua
StormWeather.new(Workspace, {
    preset = "storm",
    seed = 314159,
    transitionTime = 3,
    autoUpdate = true,
    seaLevel = 0,
    quality = "medium",
    textures = <WaterConfig.StormTextures with empty strings filtered out>,
})
```

* `pcall` wraps the whole path — a missing/broken module only logs a warning
  and the pool water keeps working.
* To avoid two storms, startup is skipped if any `Workspace` child already
  starts with `StormWeather_` (the folder StormWeather creates). If a separate
  starter owns the storm, set `WaterConfig.StormIntegration.Enabled = false`.
* Set `StormIntegration.Preset`, `Seed`, etc. in `WaterConfig` if needed.
* `src/storm/*` is not modified by this system.

---

## 9. Verification (`Workspace.PoolDebug`)

`WaterClient` writes these attributes to a `Folder` named `PoolDebug` in
`Workspace` every `Debug.UpdateInterval` (0.1 s) — readable in Studio's
Properties window or command bar during play:

| Attribute | Type | Meaning |
| --- | --- | --- |
| `CausticOffsetU` | number | Current Caustics A `OffsetStudsU` (wrapped 0..`tileA`) |
| `CausticOffsetV` | number | Current Caustics A `OffsetStudsV` (wrapped 0..`tileA`) |
| `FrameTime` | number | Last `RenderStepped` delta in milliseconds |
| `Swimming` | boolean | Swim state of the local character |
| `Underwater` | boolean | Camera currently below the sampled surface |
| `SurfaceHeight` | number | Sampled surface world Y (`topY + WaveField.Height`) at the root (or camera / part centre if no root); includes wave + ripple contributions |
| `RippleCount` | number | Active pooled ripple rings (0..8) |

Quick checks:

```lua
local d = workspace.PoolDebug
print(d:GetAttribute("CausticOffsetU"), d:GetAttribute("CausticOffsetV"), d:GetAttribute("RippleCount"))
-- WaveField accuracy in the live engine (command bar):
local WF = require(game.ReplicatedStorage.OceanShared.WaveField)
local r = WF.selfTest()
print(r.ok, r.maxError, r.maxVelocityError, r.maxNormalError, r.maxRippleVelocityError, r.maxRippleNormalError)
```

Headless verification of the committed `WaveField.luau` (Lune, Roblox
datatypes) produced: 5 components, total amplitude 0.100 studs, height range
≈ −0.098 .. +0.096 studs, and:

| Error (central finite differences, h = 1e-3) | Value |
| --- | --- |
| `maxVelocityError` (analytic dP/dt vs fd) | 1.24e-5 |
| `maxNormalError` (analytic normal vs fd height gradient) | 1.20e-5 |
| `maxHeightError` (Height vs SampleSurface.Height) | 2.73e-9 |
| `maxRippleVelocityError` | 5.16e-5 |
| `maxRippleNormalError` | 2.24e-8 |
| `maxError` (tolerance 1e-4) | 5.16e-5 → `ok = true` |

Note: `Position` is a Roblox float32 `Vector3`; differentiating world-space X/Z
above ~100 studs quantises to ~1e-5 studs, so `selfTest` differentiates the
same analytic position in double precision (`sampleBase`) and also checks the
public `Velocity`/`Normal`/`Height` API against it.

---

## 10. WaveField API and math

`local WF = require(game.ReplicatedStorage.OceanShared.WaveField)`

| Function | Returns |
| --- | --- |
| `WF.Height(wx, wz, t, includeRipples?)` | surface height Y (studs). `includeRipples` defaults to `true` |
| `WF.SampleSurface(wx, wz, t, includeRipples?, out?)` | `{ Position: Vector3, Height: number, Normal: Vector3, Velocity: Vector3 }`; pass `out` to reuse a table |
| `WF.Normal(wx, wz, t, includeRipples?)` | unit normal |
| `WF.Velocity(wx, wz, t, includeRipples?)` | dP/dt in studs/s |
| `WF.AddRippleEvent(event, now?)` | stored event copy or `nil` if rejected. `event = { x, z, t0, amp, speed, wavelength, damping }`; missing optional fields fall back to `WaterConfig.Ripple` defaults, `t0` falls back to `now` |
| `WF.SampleRipple(wx, wz, t, out?)` | `{ Height, dHdx, dHdz, dHdt }` from the live event list |
| `WF.PruneRippleEvents(t)` | removes events with `t − t0 ≥ EventLifetime`, returns count removed (future events kept) |
| `WF.ClearRippleEvents()` / `WF.GetRippleEvents()` / `WF.GetRippleEventCount()` | manage/inspect the event list |
| `WF.GetComponents()` / `WF.GetTotalAmplitude()` / `WF.GetSeed()` | introspection |
| `WF.selfTest()` | accuracy report (see §9) |

Base field (from `WaterConfig.WaveField`): 5 components, wavelengths
58 / 44 / 32 / 24 / 18 studs, amplitudes 0.030 / 0.026 / 0.020 / 0.014 / 0.010
(sum 0.100 ≤ 0.12), directions 12° / 52° / −28° / 128° / 76°, phases derived
deterministically from `Seed = 20261221`, `Gravity = 35.0357` studs/s²,
`SteepnessQ = 0.05`, `TimeScale = 1`.

```
k_i = 2π / λ_i,   ω_i = sqrt(g·k_i)·TimeScale,   D_i = (cos dir_i, sin dir_i)
θ_i = k_i (D_i.x·x + D_i.z·z) − ω_i·t + φ_i
H_i = Q·A_i
P.x = x + Σ H_i D_i.x cos θ_i
P.y =     Σ A_i sin θ_i
P.z = z + Σ H_i D_i.z cos θ_i
V.x = Σ  H_i D_i.x ω_i sin θ_i
V.y = Σ −A_i ω_i cos θ_i
V.z = Σ  H_i D_i.z ω_i sin θ_i
dH/dx = Σ A_i k_i D_i.x cos θ_i,   dH/dz = Σ A_i k_i D_i.z cos θ_i
Normal = normalize(−dH/dx, 1, −dH/dz)
```

Radial ripple event (age `= t − t0`, skipped unless `0 < age < EventLifetime`):

```
r = hypot(wx − x, wz − z),  s = r − speed·age,  k = 2π/wavelength,
w = RingWidthFactor·wavelength,  fade = smoothstep(clamp(age/FadeInTime, 0, 1))
h = amp · exp(−damping·age) · fade · sin(k·s) · exp(−(s/w)²)
```

`dH/dx`, `dH/dz` and `dH/dt` are computed analytically from the same formula
and added to the base field (and to `Velocity.Y`, `Normal`). For `r < 1e-9`
the gradient is taken as zero (radial symmetry at the event centre).

**Determinism / time contract:** the field stores nothing except the ripple
event list; all other outputs are pure functions of `(x, z, t)` (robust at
large `GetServerTimeNow()` timestamps — verified at `t ≈ 1.7e9`). Pass the
same clock (`Workspace:GetServerTimeNow()`) to every caller that must agree.
`WaterClient` uses server time for the field and ripple event timestamps, and
`t = serverNow − epoch` (wrapped modulo tile) only for the float texture
offsets.

---

## 11. Adjustment guide (WaterConfig)

All values live in `src/water/WaterConfig.luau`, grouped by section:

| Goal | Change |
| --- | --- |
| Bolder / fainter caustics | Live `CausticBrightness` / `CausticTransparency`, or `CausticsABrightness`, `CausticsBBrightness`, `CausticsA/BExtraTransparency` |
| Calmer / stronger shimmer | Live `GlowIntensity`, or `ShimmerTransparency`, `Animation.GlowPulse.Amplitude` |
| Larger/smaller repeating patterns | `Tiling.Base/Shimmer/CausticsA/CausticsB` (StudsPerTile); live `ReflectionThickness` only affects caustics |
| Slower / faster motion | Live `AnimationSpeed` (or `Animation.<layer>.Speed`); `Animation.<layer>.Direction`; wobble in `Animation.<layer>.Wobble` |
| Less conveyor feel | Increase wobble `Amplitude` (0.3–0.8 studs) or slow `SpeedU/SpeedV` (0.05–0.15 rad/s) |
| Different water hue | Live `WaterBaseColor` (Color3) or `BaseColorTint`; keep it light so the texture's turquoise reads |
| Gentler / flatter pool | Lower `WaveField.Components` amplitudes; keep the sum ≤ 0.12; wavelengths 18–60 studs; change `Seed` for different phases |
| Stronger / weaker swimmer ripples | `Ripple.EnterAmplitude`, `SwimAmplitude`, ring sizes/transparencies |
| Faster / slower swim | `Swimming.Speed`, `VerticalSpeed`, `BuoyancyStiffness`, `RestDepth` |
| Brighter / subtler underwater tint | `Underwater.TintColor`, `Brightness`, `Contrast`, `Saturation` |
| Bubble density / size | `Underwater.BubbleRate` (26), `BubbleSize` keypoints, `BubbleLifetime*`, `BubbleRiseAcceleration` |
| Disable ambient rings | `Ripple.AmbientEnabled = false` (or `AmbientInterval = 0`) |
| Disable custom swimming | `Swimming.Enabled = false` (water visuals/ripples/underwater look continue) |
| Disable storm auto-start | `StormIntegration.Enabled = false` |

Changing `WaveField.Components` or `WaveField.Seed` changes the physics field
for every caller after the module reloads; run `WaveField.selfTest()` after
editing to confirm the amplitude budget and derivative accuracy.

---

## 12. Performance notes (mobile-friendly)

* **Surface visuals:** 4 `Texture` instances updated once per render frame
  (16 property writes); no meshes, no per-vertex work, no custom shaders, no
  EditableMesh/EditableImage, no particle/beam surface substitutes.
* **WaveField:** 5 components, scalar arithmetic only, no allocations in
  `Height`/`Normal`/`Velocity`; `SampleSurface` allocates one table + 3
  `Vector3`s, or pass `out` to reuse. WaterClient calls `Height` once per
  Heartbeat (swim), once per RenderStepped (underwater camera), and once per
  debug publish (10 Hz).
* **Ripples:** one `SurfaceGui` with a fixed pool of 8 `ImageLabel`s created
  once; ring updates only touch an existing label's `Position`/`Size`/
  `ImageTransparency`; wave events capped at 32 and pruned after 6 s.
* **Debug:** `PoolDebug` attributes are written at 10 Hz, not every frame.
* **Bubbles:** one `ParticleEmitter` at rate 26, enabled only while the camera
  is underwater; the rig is parked at Y = −500 when above water.
* **Underwater tint:** one camera-child `ColorCorrectionEffect`.
* **Storm:** `quality = "medium"`; runs only when the module exists and can be
  disabled with one config flag.
* Per-frame allocations in WaterClient are limited to Lua strings/UDim2 for
  active rings and the occasional attribute update; no Instances are created
  during gameplay after startup.

---

## 13. Honest limits

* **Texture offset scrolling is not a per-pixel caustic simulation.** Caustics
  are two pre-generated transparent textures drifting over an opaque base.
  Their interference looks alive, but it does not refract, focus light on the
  pool floor, or respond to geometry. A flipbook of pre-rendered caustic frames
  is an alternative, but it costs far more memory/bandwidth and loses the
  independent-layer drift, so it is not used here.
* **2D surface plane.** The surface is a flat Part with layers; the wave field
  is at most ±0.10 studs and is not applied to the Part's geometry. There is no
  real reflection, refraction, foam, depth-based absorption, or shoreline
  wetness. Underwater is a camera tint + bubbles, not a volumetric effect.
* **Axis-aligned square surface.** `WaterSurface` is assumed unrotated; ripple
  UV mapping uses world X/Z directly. The `RippleGui` canvas is square and
  `ImageLabel` sizes use scale, so a strongly non-square Part would stretch
  rings into ellipses. The 300 × 300 layout matches the textures.
* **Ripple rings sit on the mean plane.** They do not follow the ±0.1 stud wave
  displacement (the sprite is a decal on the top face), though the underlying
  WaveField event does perturb sampled height.
* **SurfaceGui resolution.** `RippleGui` uses a 512 × 512 fixed canvas for
  crisp-enough rings at low cost; rings are soft decorative sprites.
* **Swimming is local-client only.** Movement and exit hop are applied on the
  local character (client owns its character physics in Roblox). There is no
  server-side validation/anti-cheat for swim speed, and other players only see
  the replicated character motion. Character controller differences between
  devices can make `Humanoid.MoveDirection` behave slightly differently; WASD
  and jump are always available on desktop.
* **Buoyancy relies on Heartbeat gravity compensation.** It is tuned for
  default physics; if `Workspace.Gravity` or `Humanoid` physics are heavily
  customized, re-tune `Swimming.BuoyancyStiffness` / `RestDepth`.
* **Textures are baked as static strings.** Re-uploading a PNG does not update
  `WaterConfig`; edit the ID constant and re-sync.
* **Bubble flipbook** requires the uploaded sheet to be a 4 × 4 grid of
  frames (the current `WaterSurface_BubbleFlipbook` is 1024 × 1024 = 4 × 4 of
  256 × 256). A non-grid image must be used with `BubbleSpriteGrid4x4 = false`.
* **Storm duplication guard is best-effort.** `WaterClient` skips starting
  StormWeather if a `StormWeather_*` folder already exists at that moment; if
  another starter starts a storm later, two controllers could coexist. Disable
  `StormIntegration.Enabled` if a Studio starter owns the storm.
* **No clean shutdown control.** `WaterClient` runs for the play session; it
  cleans up on character respawn, but does not expose a stop button. The
  `connections` table is kept for straightforward extension.

---

## 14. Source map for maintainers

* Layer math + live attributes: `WaterClient` → `updateTextures`, `computeOffset`.
* Ripple pool + spawning: `buildRippleGui`, `spawnRingVisual`, `updateRings`,
  `spawnWaterRipple`, `updateAmbientRipples`.
* Swimming: `enterSwim`, `exitSwim`, `applySwimVelocity`, `updateSwim`.
* Underwater: `ensureTintEffect`, `buildBubbleRig`, `updateUnderwater`.
* Storm: `startStormWeather`.
* Field math: `WaveField.luau` header comment + `sampleBase`, `evalRippleEvent`,
  `selfTest`.
