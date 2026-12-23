# MENU_SCENE — TEMPEST TIDE 3D loading / title set

Owned by **MenuScene3D**. Source files:

| File | Role |
|---|---|
| `src/menu/MenuSceneConfig.luau` | Palette tokens, `ORIGIN`, board/surface geometry, camera marker CFrames, semantic asset keys, `MenuLightingSpec`, motion + budget constants |
| `src/menu/MenuSceneBuilder.luau` | Pure builder: creates the `MenuScene` folder (geometry, SurfaceGui, lights, camera markers) and returns a `BuiltScene` handle. No loops, no Lighting changes |
| `src/menu/MenuSceneController.luau` | Camera ownership + close→reveal transition, Lighting snapshot/restore, **one** Heartbeat loop for flicker / sway / water drift, reduced motion, teardown |

The set is a compact, cinematic 3D pirate-harbor title stage: a heavy framed parchment
**HeroBoard** on a timber easel at a dock, a moored ship silhouette, lantern post, cargo
hoist, crates/barrel/rope/spyglass, distant cliffs + lighthouse + moon, and a dark-teal
water plane. Composition follows `assets/menu/ParchmentCloseup.png` and
`assets/menu/TitleScreenMockup_16x9.png` (MenuArtAssets) for the centered board with
upper-center emblem + wordmark and a quiet lower/central route area for the live menu.

Everything is built **client-side** under one Folder at `MenuSceneConfig.ORIGIN =
Vector3.new(0, 3000, 0)` so it never collides with the y=0 ocean. All BaseParts are
`Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`.
`CastShadow` is enabled only on hero woodwork (board backing + rails, easel legs/tray, ship
deck hulls) and is a no-op while `GlobalShadows = false` in the menu lighting spec.

---

## 1. Files you own / runtime placement

The three modules are siblings and require each other with `script.Parent.X`:

```lua
local Config     = require(script.Parent.MenuSceneConfig)
local Builder    = require(script.Parent.MenuSceneBuilder)
local Controller = require(script.Parent.MenuSceneController)
```

Deploy them as sibling `ModuleScript`s (for example `ReplicatedStorage.MenuShared.MenuSceneConfig`
/ `.MenuSceneBuilder` / `.MenuSceneController`). The builder/controller must run on the client
that owns the camera (LocalScript in StarterPlayerScripts or wherever the menu controller lives).
`MenuSceneBuilder` only touches `workspace`; `MenuSceneController` touches client `Lighting`,
`RunService.Heartbeat` and the given `Camera`.

---

## 2. Public API

### `MenuSceneBuilder.build(parent: Instance?, assets: { [string]: any }?): BuiltScene`

* `parent` defaults to `workspace`. An existing `MenuScene` child of `parent` is destroyed
  first, so rebuilding is idempotent.
* `assets` maps semantic keys (section 4) to `rbxassetid://…`, bare numeric ids or numbers.
  Missing keys are allowed and build a color/ink fallback.
* Returns `BuiltScene`:

| Field | Meaning |
|---|---|
| `folder` | `Folder "MenuScene"` (already parented) |
| `nodes` | map of named nodes — `CameraMarkers`, `MapCloseCamera`, `MenuRevealCamera`, `MenuLookAt`, `HeroBoard`, `Parchment`, `HeroBoardSurface` (SurfaceGui), `TimberStand`, `Harbor`, `Ship`, `ShipRigging`, `Lanterns`, `DockLantern`, `ShipLantern`, `MoonFill`, `KeyLanternLight`, `ShipLanternLight`, `MoonFillLight`, `DistantLand`, `Foreground`, `MenuWater`, `WaterTexture`, `Flag` |
| `boardSurface` | `SurfaceGui "BoardArt"` on `HeroBoard/Parchment` |
| `lights` | `{ warm = { PointLight, PointLight }, cool = SpotLight }` |
| `water` | `{ part = Part, texture = Texture }` |
| `sway` | 9 `SwayItem`s (flag 1, hanging cargo 4, dock lantern 4) |
| `usedAssets` | map semantic key → normalized asset id actually used (`nil` when fell back) |
| `closeCameraCFrame`, `revealCameraCFrame`, `lookAtCFrame`, `closeFOV`, `revealFOV` | identical to the camera marker parts / their attributes |
| `stats` | `{ parts, beams, lights, attachments, guiObjects }` |
| `setBoardArtVisible(bool)` | toggles `BoardArt.Enabled` only (frame/stand/harbor stay) |
| `destroy()` | destroys the folder; idempotent; marks `scene.destroyed = true` |

Camera marker parts carry attributes `FieldOfView` (number, on the two camera markers) and
`LookAt` (boolean, true on `MenuLookAt`).

### `MenuSceneController.new(scene: BuiltScene, options?: ControllerOptions): Controller`

`options`:

| Key | Default | Meaning |
|---|---|---|
| `reducedMotion` | `false` | cuts the reveal, disables idle breathing, settles flicker, freezes sway/water |
| `applyLighting` | `false` | if true, calls `applyLighting()` immediately (otherwise call it explicitly) |
| `autoCameraIdle` | `true` | controller's Heartbeat calls `updateCameraIdle`; set `false` if the host calls it from its own `RenderStepped` |
| `timeSource` | `Workspace:GetServerTimeNow` | injectable clock (tests / deterministic tooling) |

Methods:

| Method | Behaviour |
|---|---|
| `setCameraAtClose(camera?)` | Takes ownership: snapshots camera type/FOV/subject (first time or camera change), cancels any transition, sets `CameraType = Scriptable`, `CFrame = MapCloseCamera`, `Focus = Board.ArtCFrame`, `FieldOfView = 35`. Returns `boolean` |
| `moveCameraToReveal(camera?, duration?, reducedMotion?)` | Smoothstep (`a*a*(3-2a)`) lerp of `CFrame`, `Focus` and `FieldOfView` from the **current** pose to `MenuRevealCamera` / `MenuLookAt` / 44. Re-targets cleanly if called mid-transition. `duration` defaults to `3.2`s. `reducedMotion = true` (or `duration <= 0`) cuts straight to the reveal pose; an explicit non-nil `reducedMotion` argument also syncs the controller's motion flag via `setReducedMotion`. Returns `boolean` |
| `cancelCameraTransition(snapToTarget?: boolean)` | Stops a running transition. Default (`true`/`nil`) jumps to the reveal pose and state `"reveal"`; `false` holds the current interpolated pose as the new idle base. Returns `true` only if a transition was running |
| `restoreGameplayCamera(camera?, character?)` | Cancels transition, sets `CameraType = Custom`, restores snapshot FOV (or 70) and subject (or, when `character` is given, its `Humanoid` then `PrimaryPart`), clears ownership and snapshot. State `"gameplay"`; the controller never writes to that camera again. Returns `boolean` |
| `updateCameraIdle(dt, camera?)` | Tiny breathing (`±0.045` studs, `±0.16°` yaw / `0.13°` pitch / `0.07°` roll, ~0.3 rad/s) layered on the parked close/reveal pose. Returns `false` and holds still during transitions, in `"gameplay"`/`"none"`, under reduced motion, or if the camera is not owned. Called automatically by the controller loop when `autoCameraIdle = true` |
| `setBoardArtVisible(visible)` | Delegates to `scene.setBoardArtVisible`; lets MenuUI hide the 3D SurfaceGui art when its 2D `MenuBoard` overlays the same rect. Returns `boolean` |
| `setSceneVisible(visible)` | Reparents the whole `MenuScene` folder to `scene.parent` / `nil` (hiding removes its lights from the world and skips motion work). Returns `boolean` |
| `setReducedMotion(enabled)` | Updates the flag; enabling cuts any running transition to its destination and immediately settles lights/sway/water |
| `applyLighting()` | Snapshots and applies `MenuLightingSpec` to global `Lighting` (idempotent). Returns `boolean` |
| `restoreLighting()` | Restores everything `applyLighting()` changed (and destroys effects it created). Returns `true` only if lighting was applied |
| `isLightingApplied()` | `boolean` |
| `getCameraState()` | `"none"` \| `"close"` \| `"reveal"` \| `"transition"` \| `"gameplay"` |
| `destroy()` | Disconnects the loop, restores the camera snapshot if a camera is owned (even mid-transition), calls `restoreLighting()`, destroys the scene folder. Safe to call repeatedly or after any failure point |

Invariants:

* **One owner, one loop.** The controller owns at most one camera. Acquiring a different
  camera releases the previous one back to its snapshot first. The whole set uses one
  `RunService.Heartbeat` connection in the controller — there are no per-part loops, no
  `task.spawn` loops, no per-transition connections.
* **Destroy mid-transition** clears the transition, restores `CameraType`/`FieldOfView`/subject
  from the snapshot and disconnects before destroying the folder. Post-destroy calls to camera
  methods return `false` without touching the camera.
* **Determinism.** All phases (flicker, sway, water drift) derive from
  `Workspace:GetServerTimeNow()`, so every client sees the same flicker/sway phase at the same
  server instant. Transition timing uses the same clock.
* **A transition frame lands exactly on the target pose**; idle breathing starts on the
  following frame.

---

## 3. Hierarchy and budget

```
Workspace
└── MenuScene (Folder)                         [built at ORIGIN = (0, 3000, 0)]
    ├── CameraMarkers (Folder)                 3 parts (transparent, CanQuery=false)
    │   ├── MapCloseCamera (Part)              CFrame = close camera pose, FOV attr 35
    │   ├── MenuRevealCamera (Part)            CFrame = reveal camera pose, FOV attr 44
    │   └── MenuLookAt (Part)                  CFrame at (0.1, 3010.6, 0.4)
    ├── HeroBoard (Model)                      39 parts (30 board + 9 TimberStand)
    │   ├── FrameBacking, FrameTop, FrameBottom, FrameLeft, FrameRight
    │   ├── FrameCornerTL/TR/BL/BR             secondary-wood corner blocks
    │   ├── FrameBossTL/TR/BL/BR               brass cylinder bosses (AgedGold, Metal)
    │   ├── OuterTrimTop/Bottom/Left/Right     beveled outer edge strips
    │   ├── InnerFilletTop/Bottom/Left/Right   aged-gold inner liner around the opening
    │   ├── FrameNailTopL/TopR/BottomL/BottomR/LeftT/LeftB/RightT/RightB  8 brass nails
    │   ├── Parchment (Part 16 x 12 x 0.12)    front face at board-local z = -0.30
    │   │   └── BoardArt (SurfaceGui)          Front face, 100 px/stud -> 1600 x 1200
    │   │       └── Root (Frame)
    │   │           ├── ParchmentBase (ImageLabel)  or FallbackParchment (Frame)
    │   │           ├── CartographyOverlay (ImageLabel)  or FallbackInk (Frame)
    │   │           ├── Emblem (ImageLabel)  or FallbackEmblem / FallbackEmblemNeedle / FallbackEmblemDot
    │   │           ├── TitleLogo (ImageLabel)  or FallbackWordmark + FallbackRule + FallbackSubtitle
    │   │           ├── BorderTop/Bottom/Left/Right (thin ink lines)
    │   │           ├── OrnamentTL/TR/BR/BL (ImageLabel, only when menu_frame_ornament given)
    │   │           └── VignetteTop/Bottom/Left/Right (UIGradient edge shading)
    │   └── TimberStand (Model)
    │       ├── Tray, TrayLip, TopClamp         tray cut in board space so it tilts with the board
    │       ├── FrontLegL, FrontLegR            behind the board, tops stop below its top edge
    │       ├── RearLegL, RearLegR
    │       └── CrossbarLow, CrossbarRear
    ├── Harbor (Model)                         39 parts
    │   ├── Dock (Folder)                      16: Plank1..8, StringerFront/Back, Piling1..6
    │   ├── Props (Folder)                     20: BarrelBody/HoopLow/HoopHigh, Crate/CrateBandLow/High,
    │   │                                          SpyglassTube/Eyepiece, RopeCoilLow/High,
    │   │                                          HoistPost/Arm/Brace/Wheel/BracketA/BracketB,
    │   │                                          CargoRope/CargoCrate/CargoBandLow/CargoBandHigh
    │   └── LanternPost (Folder)               3: LanternPost, LanternPostArm, LanternPostBrace
    ├── Ship (Model)                           30 parts + 10 Beams + 20 Attachments
    │   ├── HullMid, HullBow, HullCheekA/B, Prow, Deck, SideRailA/B, SternCastle, SternTrim
    │   ├── SternLanternArm
    │   ├── MastMain, MastFore, MastMizzen
    │   ├── YardMainLower/Upper/Top, YardForeLower/Upper, YardMizzen
    │   ├── SailMainLower/Upper/Top, SailForeLower/Upper, SailMizzen, SailTatterMain/Fore
    │   ├── Bowsprit, Flag
    │   └── Rigging (Folder)                   Forestay, MainStay, MainToMizzen, MainBackstay, JibStay,
    │                                           ForeShroudA/B, MainShroudA/B, MizzenBackstay (Beam, width 0.085)
    ├── Lanterns (Folder)                      10 parts + 3 lights
    │   ├── DockLantern (Model)                Hook, Chain, Cap, Glass (KeyLanternLight), Base   [sway group]
    │   ├── ShipLantern (Model)                Glass (ShipLanternLight), Chain, Cap, Base
    │   └── MoonFill (Part, Transparency 1)    MoonFillLight (SpotLight, -Z aims at art centre)
    ├── DistantLand (Model)                    10 parts
    │   ├── CliffLeft, CliffRightFar, CliffRightNear, SeaStack
    │   ├── LighthouseRock, LighthouseTower, LighthouseGallery, LighthouseBeacon (Neon), LighthouseRoof
    │   └── MoonDisc (Neon Ball)
    ├── Foreground (Model)                     4: NearPiling, NearPilingCap, NearPilingRopeA/B
    └── MenuWater (Part 360 x 1 x 280)         1 part; top surface at y = 2996.8
        └── MoonRipples (Texture, Top face)    reused Storm_WaterOverlay id, tiled 22 studs, drifts
```

### Counts (measured by build harness)

| Bucket | Parts | Notes |
|---|---:|---|
| CameraMarkers | 3 | invisible helpers |
| HeroBoard total | 39 | 30 board frame/panel + 9 TimberStand |
| Harbor total | 39 | Dock 16 + Props 20 + LanternPost 3 |
| Ship | 30 | + 10 Beams, 20 Attachments (non-parts) |
| Lanterns | 10 | DockLantern 5 + ShipLantern 4 + MoonFill holder 1 |
| DistantLand | 10 | cliffs 4 + lighthouse 5 + moon 1 |
| Foreground | 4 | near-camera piling + cap + 2 rope wraps |
| MenuWater | 1 | |
| **Total BaseParts** | **136** | budget `< 180`, ideal `80–140` |
| Beams | 10 | rigging only |
| Lights | 3 | 2 warm `PointLight` (Shadows off) + 1 cool `SpotLight` (Shadows off) |
| Sway-animated parts | 9 | 1 flag, 4 cargo, 4 dock lantern |
| SurfaceGui objects | 18 with all assets | ~48 with every fallback (frames/images/text, excludes gradients/strokes) |

Per-frame work in the controller loop: 2 light brightness writes, 9 CFrame writes (sway,
skipped under reduced motion), 1 texture offset pair, optional camera transition/idle write.
When the folder is unparented the motion block returns immediately.

---

## 4. Semantic assets

`assets` parameter keys read by the builder (`MenuSceneConfig.Assets`):

| Key | Used for | If `nil` |
|---|---|---|
| `menu_parchment_base` | `BoardArt/Root/ParchmentBase` ImageLabel (ScaleType `Crop`, 2048 x 1536 = 4:3 fits the 16 x 12 stud art exactly) | `FallbackParchment`: parchment-base color + soft highlight gradient + 3 crease lines |
| `menu_cartography` | `BoardArt/Root/CartographyOverlay` ImageLabel, `ImageTransparency = 0.12` | `FallbackInk`: 8 faded rhumb lines, bottom-left compass rose, 7 dashed route segments across the quiet lower third, 3 rounded isle blobs |
| `menu_logo` | `BoardArt/Root/TitleLogo` ImageLabel (ScaleType `Fit`, 69.3% of art width, centered at (0.497, 0.163)) | `FallbackWordmark` TextLabel (`Font = Enum.Font.Garamond`, text `TEMPEST TIDE`, `Fallback=true`) + `FallbackRule` + `FallbackSubtitle` (`A STORMBOUND VOYAGE`) |
| `menu_emblem` | `BoardArt/Root/Emblem` ImageLabel (square 140.8 px on the 1600 x 1200 canvas, centered at (0.504, 0.0875)) | `FallbackEmblem` brass ring (`UIStroke`, `UICorner`) + gold diamond needle + dot |
| `menu_frame_ornament` | four 240 x 240 px ImageLabels at the art corners, rotated 0/90/180/270 (top-left art authored) | inner ink border lines + edge vignette only |
| `menu_water_overlay` | overrides the tiled water `Texture` | defaults to reused `rbxassetid://89785697193816` (`Storm_WaterOverlay.png`, `StormOcean_Overlay` in `_asset_ids.json`) |

Keys in the manifest that this scene does **not** read (they belong to MenuUI):
`menu_route_line`, `menu_compass_marker`, `menu_loading_seal`, `menu_button_divider`,
`menu_button_selection`, `menu_closeup_bg`, `menu_vignette`.

Asset values may be `"rbxassetid://123"`, `"123"` or `123`; the builder normalizes them via
`normalizeAsset()` and records the result in `scene.usedAssets`. Fallback elements are
created only when their asset is nil, so supplying the asset removes the live-text fallback
(`FallbackWordmark`) automatically.

SurfaceGui details: `Face = Front` (-Z), `SizingMode = PixelsPerStud`, `PixelsPerStud = 100`
(16 x 12 studs → 1600 x 1200), `LightInfluence = 0.25`, `Brightness = 1`,
`ZIndexBehavior = Sibling`, `ClipsDescendants = true`. ZIndex layers: Root 1, Base 2,
FallbackInk 3, Cartography 4, Emblem 5, Logo 6, Border 7, Vignette 8, Ornament 9.

Layout measured from `TitleScreenMockup_16x9.png` / `ParchmentCloseup.png` (art-normalized
UV, origin top-left):

| Element | Center (u, v) | Size (u, v) | Notes |
|---|---|---|---|
| Emblem | (0.504, 0.0875) | (0.088, 0.1173) | #D8C8A4 circle 100 px in the 1920x1080 mockup |
| Title logo | (0.497, 0.163) | (0.693, 0.1363) | logo spans ~41% of the 16:9 frame ≈ 69% of the 4:3 art width; `TEMPEST_TIDE_Logo.png` is 3600 x 531 (≈6.78:1) |
| Fallback wordmark | (0.497, 0.178) | (0.68, 0.125) | only when `menu_logo` is nil |
| Fallback subtitle | (0.497, 0.322) | (0.36, 0.042) | only when `menu_logo` is nil |
| Inner ink border | inset 0.02 | 1.8 px lines | `MutedInk` at 0.62 transparency |
| Edge vignette | strips | 5% sides / 5.5% top+bottom | `DarkWood` gradient 0.52 → 1.0 transparency |
| Corners | — | 0.15 x 0.20 (240 x 240 px) | ornaments only |
| Quiet zone | v 0.40 – 0.90 | full width | lower/central area reserved for live menu + route art |

> If MenuArtAssets changes the logo aspect ratio, `ScaleType = Fit` keeps it inside the box;
> adjust `Surface.Logo.Aspect` only if the measured width needs to stay exact.

---

## 5. Camera markers

`MenuSceneConfig.Camera` (all coordinates local to `ORIGIN = (0, 3000, 0)`; world = local + (0, 3000, 0)):

| Marker | Position (world) | Target / LookVector | Rotation rows (X, Y, Z axes as world components) | FOV |
|---|---|---|---|---|
| `MapCloseCamera` | **(4.8161, 3012.4000, -25.3567)** | looks at art centre **(0.8469, 3012.4000, -0.2963)**; LookVector (-0.1564, 0, 0.9877) | `[-0.9874, 0.0224, 0.1564]`, `[0.0227, 0.9997, 0.0000]`, `[-0.1564, 0.0035, -0.9877]` | **35°** |
| `MenuRevealCamera` | **(6.8000, 3013.6000, -30.5000)** | looks at `MenuLookAt` **(0.1000, 3010.6000, 0.4000)**; LookVector (-0.2110, -0.0945, 0.9729) | `[-0.9773, -0.0200, 0.2110]`, `[0.0000, 0.9955, 0.0945]`, `[-0.2119, 0.0923, -0.9729]` | **44°** |
| `MenuLookAt` | **(0.1000, 3010.6000, 0.4000)** | — (reveal look-at target at the board/hero area) | — | — |

Derivation (see `MenuSceneConfig.luau`):

* Board: center local `(0.8, 12.4, 0)`, yaw `-9°`, roll `-1.3°`, outer `18 x 14` studs, art
  `16 x 12` studs at board-local `z = -0.30`. Board space: origin at centre, front (parchment)
  side is `-Z`.
* Close: `CLOSE_FOV = 35°` vertical (Roblox default `FieldOfViewMode = Vertical`);
  visible height at the art plane `= 16.0` studs → `D = 16 / (2·tan(17.5°)) = 25.3728` studs
  along the board's front normal. Camera up = board up (`(0.0224, 0.9997, 0.0035)`), so the
  board maps to a centered, unrotated rectangle.

### Projected composition (16:9, normalized screen coords, origin top-left)

**MapCloseCamera (FOV 35)** — matched to `ParchmentCloseup.png`:

| Element | Screen x | Screen y |
|---|---|---|
| Outer frame (18 x 14) | 0.183 … 0.817 (63.5% wide, centered 0.500) | 0.0625 … 0.9375 (87.5% tall) |
| Art opening (16 x 12) | 0.219 … 0.781 | 0.125 … 0.875 |
| Emblem centre | 0.504 | 0.134 |
| Logo centre | 0.497 | 0.205 |
| Mockup frame for comparison | 0.179 … 0.820 (64.1%) | 0.063 … 0.906 (84.3%) |

Visible margins around the board: **right margin** — lantern (0.846, 0.656), lantern post
(0.75–0.93), ship stern/mizzen/sails (0.925–0.99), moon disc (0.896, 0.102); **left margin**
— hoist post/arm (≈0.06–0.14), pulley (0.137, 0.792), far cliff bands along the horizon;
**bottom 6%** — easel tray/lip and dock; **top 6%** — clean sky. No non-board geometry
occludes the board inside the close-up frame (verified by an occlusion check over all part
corners in the build harness).

**MenuRevealCamera (FOV 44)** — pulled back ~10 studs and slightly to the right:

| Element | Screen x | Screen y |
|---|---|---|
| Outer frame (18 x 14) | 0.271 … 0.688 | 0.138 … 0.721 (center ≈ (0.480, 0.430)) |
| Art opening (16 x 12) | 0.310 … 0.665 | 0.180 … 0.679 (center ≈ (0.488, 0.430)) |
| Ship (main mast top / bow / stern) | 0.76 … 0.87 | 0.04 … 0.83 |
| Lantern / lantern post | 0.705 / 0.759 | 0.52 / 0.46 |
| Hoist top / pulley / hanging cargo | 0.17 / 0.27 / 0.27 | 0.58 / 0.63 / 0.80 |
| Near-camera piling (foreground crop) | 0.02 … 0.11 | 0.50 … 1.00 |
| Dock / easel legs / tray | 0.17 … 0.75 | 0.70 … 1.00 |
| Lighthouse / far cliffs | 0.26 / 0.23 | 0.41 / 0.48 |
| Moon disc | 0.760 | 0.083 |

Camera move: `setCameraAtClose` → `moveCameraToReveal(camera, 3.2, reducedMotion)`.
`MenuSceneConfig.Camera.RevealDuration = 3.2` s, `ReducedMotionDuration = 0` (cut).
Idle breathing: `MenuSceneConfig.Camera.Idle` (position 0.045 studs, yaw 0.16°, pitch 0.13°,
roll 0.07°, speeds ~0.31–0.34).

Tuning knobs (all in `MenuSceneConfig`): `Camera.CloseVisibleHeight` (larger = smaller board
in close-up; 16.0 gives 87.5% height), `Camera.CloseFOV`, `Camera.RevealCFrame` source values
(`LOOK_AT_LOCAL`, `REVEAL_POSITION_LOCAL`, `REVEAL_FOV`). If you change the close camera
distance, no builder changes are needed — camera markers derive from the board transform.

---

## 6. Lighting / Atmosphere recommendation (`MenuLightingSpec`)

The builder **never** touches global `Lighting`. `MenuSceneController:applyLighting()` takes a
snapshot and applies this spec (client-local); `restoreLighting()` / `destroy()` restore it.

`Lighting` properties:

| Property | Value |
|---|---|
| `ClockTime` | `0` (midnight) |
| `GeographicLatitude` | `18` |
| `Brightness` | `1.5` |
| `Ambient` | `Midnight:Lerp(CoolMoonTeal, 0.26)` |
| `OutdoorAmbient` | `Midnight:Lerp(DeepTeal, 0.6)` |
| `EnvironmentDiffuseScale` | `0.22` |
| `EnvironmentSpecularScale` | `0.12` |
| `ExposureCompensation` | `0.12` |
| `GlobalShadows` | `false` |

Effects (existing `Atmosphere` / `BloomEffect` / `ColorCorrectionEffect` in Lighting are
modified in place and restored; if absent, `MenuSceneAtmosphere` / `MenuSceneBloomEffect` /
`MenuSceneColorCorrectionEffect` are created and destroyed on restore):

| Class | Values |
|---|---|
| `Atmosphere` | `Density = 0.36`, `Offset = 0.08`, `Color = Midnight:Lerp(CoolMoonTeal, 0.32)`, `Decay = DeepTeal`, `Glare = 0.08`, `Haze = 2.1` |
| `BloomEffect` | `Intensity = 0.7`, `Size = 26`, `Threshold = 1.15`, `Enabled = true` |
| `ColorCorrectionEffect` | `Brightness = 0.01`, `Contrast = 0.08`, `Saturation = -0.05`, `TintColor = white:Lerp(CoolMoonTeal, 0.06)`, `Enabled = true` |

Additionally `DisableEffects = { "SunRaysEffect", "DepthOfFieldEffect" }`: any existing
instances of those classes have `Enabled` snapshotted and set to `false` while the menu
lighting is applied.

Snapshot/restore notes:

* `applyLighting()` is idempotent; `restoreLighting()` returns `false` if not applied.
* `destroy()` automatically calls `restoreLighting()` if lighting is still applied.
* Changes are local to the client. If another client system (storm/ocean lighting baseline)
  runs `applyLighting`-style writes while the menu is active, call `controller:applyLighting()`
  **after** it or suppress that system until `restoreLighting()`.
* Recommended order at boot: build scene → applyLighting → camera close → fade boot overlay →
  reveal. At "Begin Voyage": `restoreGameplayCamera(camera, character)` then
  `restoreLighting()` (then `destroy()` when the loading screen is fully hidden).

Local lights in the set (all `Shadows = false`):

| Light | Type | Color | Brightness / Range | Notes |
|---|---|---|---|---|
| `Lanterns/DockLantern/Glass/KeyLanternLight` | PointLight | WarmAmber `#C8783E` | 2.7 / 34 | key light from the board's -X flank (right of frame in both cameras, left of frame in UI space) |
| `Lanterns/ShipLantern/Glass/ShipLanternLight` | PointLight | WarmAmber `#C8783E` | 2.2 / 24 | second warm accent at the ship stern, phase-offset flicker |
| `Lanterns/MoonFill/MoonFillLight` | SpotLight | CoolMoonTeal `#668B95` | 2.0 / 70, Angle 80° | cool fill from the opposite (camera-side, +X upper) flank, aimed at the art centre |

The warm lights carry a `BaseBrightness` attribute; flicker multiplies it by
`1 + amplitude · wave(t)` (key ±8.5%, ship ±11%). Reduced motion sets lights to
`BaseBrightness`.

---

## 7. Motion loop (deterministic, centralized)

Single `RunService.Heartbeat` connection created in `MenuSceneController.new`:

1. **Camera**: advance a running transition (`now = timeSource()`); otherwise, if
   `autoCameraIdle`, apply idle breathing to the owned camera.
2. If `scene.folder.Parent == nil` → stop (no light/motion work while hidden).
3. If `reducedMotion`: on first frame (and on toggle) settle lights to base, restore sway
   parts to rest, zero the water texture offsets; then return.
4. Warm lights: `Brightness = BaseBrightness · (1 + amp · (0.6·sin(2.7t + phase) + 0.3·sin(6.1t + 1.7·phase) + 0.1·sin(11.3t + 0.6·phase)))`.
5. Sway (9 parts, one CFrame each):
   `part.CFrame = pivot · CFrame.Angles(pitch·sin(w), yaw·sin(0.83w + 0.6), roll·sin(1.17w + 1.3)) · offset`,
   `w = 2π(freq·t + phase)`. Flag: pivot at main-mast top, yaw 10° / roll 4° / pitch 1.5°,
   freq 0.55 Hz. Hanging cargo (rope + crate + 2 bands): pivot at pulley centre, pitch 1.9° /
   roll 1.2°, freq 0.36 Hz. Dock lantern (chain + cap + glass + base, light moves with glass):
   pivot at the arm hook, pitch 1.5° / roll 1.1°, freq 0.41 Hz.
6. Water: `MoonRipples.OffsetStudsU/V` = `(t · speed · StudsPerTile) mod StudsPerTile`
   (`OffsetSpeed = (0.018, 0.011)` tiles/s, tile 22 studs, `Color3 = CoolMoonTeal`,
   `Transparency = 0.2`).

`t` is `Workspace:GetServerTimeNow()` — flicker/sway phases are identical on every client at
the same instant (deterministic server time). Reduced motion: no flicker, no sway, water
frozen at offset 0, idle camera held still, reveal cut (or `RevealDuration` replaced by 0).

---

## 8. Integration steps

```lua
-- StarterPlayerScripts / menu controller (LocalScript), client only.
local Workspace = game:GetService("Workspace")
local MenuShared = game:GetService("ReplicatedStorage"):WaitForChild("MenuShared")
local MenuSceneBuilder = require(MenuShared.MenuSceneBuilder)
local MenuSceneController = require(MenuShared.MenuSceneController)

-- MenuAssets comes from _asset_ids_menu.json (semantic key -> rbxassetid://id).
local scene = MenuSceneBuilder.build(Workspace, MenuAssets)
local controller = MenuSceneController.new(scene, {
	reducedMotion = settings.reducedMotion, -- boolean
	autoCameraIdle = true,
	applyLighting = false, -- call applyLighting explicitly once the scene is ready
})

local camera = Workspace.CurrentCamera
assert(camera ~= nil)

-- Stage 1 (loading): the BootLoader's ParchmentCloseup backdrop sits over this exact
-- composition; hide the 3D folder until the boot overlay is about to fade (or keep it
-- visible the whole time — it is isolated at y = 3000).
controller:setSceneVisible(true)
controller:applyLighting()
controller:setCameraAtClose(camera) -- matches ParchmentCloseup (frame 63.5% x 87.8%)

-- Stage 2 (MenuSceneReady from MenuBootLoader / HandoffSignals):
local function onSceneReady()
	-- Build + show the 2D MenuUI (not owned by this module).
	-- Option A: overlay MenuUI's 2D MenuBoard onto the 3D board at the reveal camera:
	--   menuUI:setBoardPlacement({ center = Vector2.new(0.480, 0.430),
	--       widthScale = 0.42, heightScale = 0.58 })   -- 3D outer frame rect
	--   -- (or the art opening: center = Vector2.new(0.488, 0.430), 0.355 x 0.50)
	--   controller:setBoardArtVisible(false)            -- avoid double parchment/logo
	-- Option B: keep the 3D SurfaceGui art and align/hide the 2D parchment layer instead.
	controller:moveCameraToReveal(camera, 3.2, settings.reducedMotion)
	-- After the board/menu is on screen, tell the BootLoader to fade out:
	-- menuUI:notifyMenuVisible()
end

-- React to the settings toggle at runtime:
-- controller:setReducedMotion(settings.reducedMotion)

-- Stage 3 (Begin Voyage / cleanup):
local function onBeginVoyage(character)
	controller:restoreGameplayCamera(camera, character)
	controller:restoreLighting()
	controller:destroy()
end
```

Notes for the host:

* `MenuUI:setBoardPlacement` fractions are relative to the core-UI safe area; the rects above
  are normalized to the full 16:9 viewport, so expect a small offset on devices with insets.
  Choose the frame rect (0.42 x 0.58) or the art rect (0.355 x 0.50) depending on whether the
  2D board has its own wood frame. Use `getCameraState()` / `usedAssets` / `stats` for QA.
* If `autoCameraIdle = false`, call `controller:updateCameraIdle(dt, camera)` every render
  step; it is a no-op unless the controller owns the camera and is parked on close/reveal.
* The close camera is a straight-on view (board centered, unrotated) by design. On non-16:9
  viewports (tablet portrait) the 16:9 horizontal FOV assumption crops the board sides; the
  2D UI handles portrait layouts, and you can widen `Camera.CloseFOV` / raise
  `CloseVisibleHeight` if a narrow-screen 3D framing is ever needed.
* `scene.setBoardArtVisible(false)` only disables the SurfaceGui; the frame, easel, lights
  and water keep rendering.

---

## 9. QA performed and unverified risks

Verified offline (not in Roblox Studio):

* `luau-lsp analyze` with Roblox API definitions + source map: **0 diagnostics** on all three modules (`--!strict`).
* Lune build harness (mock Roblox environment, real CFrame/Vector math): **206 checks passing**,
  covering build with assets and without (fallbacks), node paths, all-parts Anchored/CanCollide/
  CanQuery/CanTouch, asset normalization, part budget (136), SurfaceGui layout, close-up framing
  (0.183/0.817 x 0.0625/0.9375), no occluders inside the close-up frame, reveal framing, moon
  placement, camera set/transition/cancel/idle/reduced-motion/restore/destroy-mid-transition,
  flicker/sway/water determinism, hidden-scene short-circuit, and Lighting snapshot/restore
  (existing Atmosphere modified + restored, created Bloom/CC destroyed, SunRays/DoF re-enabled).
* Schematic silhouette previews rendered from the built geometry for both cameras (board,
  easel, ship, rigging, dock, props, lanterns, piling, horizon) — not photoreal, only for
  composition sanity.

Unverified in Roblox Studio (needs Main's playtest):

1. **Lighting balance / mood**: `MenuLightingSpec` values (Atmosphere density, bloom threshold,
   exposure, moon Neon ball visibility through Atmosphere) are reasoned, not rendered. Tune in
   Studio; all values live in `MenuSceneConfig.MenuLightingSpec` and `Layout`.
2. **Material & SurfaceGui look**: `WoodPlanks` grain orientation on dock planks, `Fabric` sails
   brightness (ParchmentShadow may read light; lighten/darken via `Lighting` or swap to a
   `ParchmentShadow:Lerp(DeepTeal, …)` sail color), `Neon` lantern/moon saturation, and how
   `ParchmentBase`/`CartographyOverlay`/`Logo`/`Emblem`/`FrameOrnament` composite on the 3D
   SurfaceGui (crop/transparency/alpha) must be visually checked with the real uploaded ids.
3. **Asset ids**: `_asset_ids_menu.json` was not yet published when this module was written; the
   semantic keys match the brief. Confirm final key names/ids and pass the table to
   `MenuSceneBuilder.build`. Fallback live-text wordmark (`Enum.Font.Garamond`, flagged
   `Fallback=true`) appears only while `menu_logo` is nil.
4. **UIGradient rotation convention** (90° = top→bottom for vignette strips) is assumed; if the
   edge shading appears on the wrong side of a strip, flip the Rotation values in
   `buildBoardSurface`.
5. **ParchmentCloseup match**: outer frame width matches (63.5% vs 64.1%); our frame is 3.5%
   taller at the bottom (87.8% vs 84.3%) because the 3D frame is heavier and the art is 4:3
   while the mockup's interior is ≈1.36:1. Adjust `Camera.CloseVisibleHeight` or shift
   `MenuLookAt`/close target if pixel-exact match is required.
6. **2D/3D board overlap**: `MenuUI`'s default 2D `MenuBoard` (60% x 74%, aspect 1.46) is larger
   than the 3D board at the reveal camera (~42% x 58%). Align it with `setBoardPlacement(...)`
   (section 8) or hide the 3D art with `setBoardArtVisible(false)`; otherwise the 2D board
   covers the 3D board and part of the ship.
7. **Lighting races**: if storm/ocean client modules re-apply a lighting baseline while the
   menu is active, they will overwrite the menu lighting; `restoreLighting()` only restores the
   snapshot taken at `applyLighting()` time.
8. **Beam rigging** (width 0.085) and thin rails/nails at 40–80 studs: visible at 1080p in
   projection math, but sub-pixel or aliased on low-res/mobile — consider widening Beam widths
   or dropping them on low graphics presets if needed.
