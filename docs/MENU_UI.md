# TEMPEST TIDE — Menu UI, Theme & Boot Loader

Runtime-built 2D interface layer for the unified loading → title-screen → voyage
experience. Nothing is pre-authored in Studio: `MenuBootLoader` and `MenuUI`
build every `ScreenGui`, `Frame`, `ImageLabel`, `TextButton`, panel and tween
from code.

| File | Role |
|---|---|
| `src/menu/MenuTheme.luau` | Palette tokens, typography hierarchy, spacing, motion/reduced-motion helpers, responsive board layout math, contrast pairs, semantic asset resolution, handoff signals, credits copy. Pure data + helpers; no ScreenGui. |
| `src/menu/MenuBootLoader.luau` | Stage 1 boot loader: builds `BootScreen`, replaces Roblox's default loading screen, preloads only the essential list with honest progress, drives the bounded handoff and fades out. |
| `src/menu/MenuUI.luau` | Stage 3 title interface: builds `MainMenuGui` (parchment board, logo, menu options, Settings/Credits panels, TransitionOverlay), button states, gamepad/touch/mouse input, settings persistence, responsive layout. |

Peers (not owned here): `MenuSceneConfig/MenuSceneBuilder/MenuSceneController`
(3D harbor set), `MenuAudio` (audio beds/cues), `MenuArtAssets` (PNG art +
`_asset_ids_menu.json`).

---

## 1. Fixed palette

All colours come from `MenuTheme.Hex` / `MenuTheme.Palette`; no other colour is
introduced.

| Token | Hex | Usage |
|---|---|---|
| `Midnight` | `#071A20` | Full-bleed background, board shadow, TransitionOverlay, vignette fallback |
| `DeepTeal` | `#102B31` | Close-up placeholder backing, mood accents |
| `DarkWood` | `#241B18` | Board border, selected option backing, panel/button controls |
| `SecondaryWood` | `#493329` | Inner board trim |
| `ParchmentShadow` | `#8F7C5B` | Slider rail, faint dividers, parchment fallback edge |
| `ParchmentBase` | `#D8C8A4` | Parchment fallback, panel backing, boot close-up fallback |
| `ParchmentHighlight` | `#E7D9B9` | Parchment fallback centre, toggle knob, text stroke |
| `MainInk` | `#29221B` | Normal text on parchment / panels |
| `MutedInk` | `#5B4C38` | Heading, tagline, version, map notation, slider values |
| `AgedGold` | `#9A702F` | Progress fill, divider diamonds, toggle-on pill, ornaments (never small text on parchment) |
| `LightAntiqueGold` | `#D6B36C` | Selected option text, selection marker/stroke, compass marker, Close button text |
| `WarmAmber` | `#C8783E` | Reserved for lantern / warm accents (3D scene + audio-led UI) |
| `CoolMoonTeal` | `#668B95` | Reserved for cool moon / sea accents (3D scene) |

### Contrast pairs (WCAG 2.x ratios, computed by `MenuTheme.contrastRatio`)

| Pair | Ratio | Usage |
|---|---|---|
| `MainInk` on `ParchmentBase` | 9.50 | Normal menu option, panel text |
| `MainInk` on `ParchmentHighlight` | 11.22 | Logo fallback / bright parchment |
| `MutedInk` on `ParchmentBase` | 5.02 | Heading, tagline, version, hints |
| `LightAntiqueGold` on `DarkWood` | 8.45 | Selected / hovered option |
| `ParchmentBase` on `Midnight` | 10.80 | Boot close-up text check |
| `ParchmentBase` on `DeepTeal` | 9.01 | Boot close-up on teal fallback |
| `DarkWood` on `ParchmentBase` | 10.22 | Strong icons / toggle-on text |
| `WarmAmber` on `DarkWood` | 4.99 | Non-text accents |
| `CoolMoonTeal` on `Midnight` | 4.83 | Non-text accents |
| `AgedGold` on `ParchmentBase` | 2.69 | **Ornament lines only — never small text** |

---

## 2. Typography

Live text uses Roblox's built-in serif only:

```lua
local ok, face = pcall(function() return Font.fromEnum(Enum.Font.Garamond) end)
-- FontFace applied with pcall; fallback: legacy `.Font = Enum.Font.Garamond`
-- (or Enum.Font.Bodoni if Garamond is unavailable).
```

`MenuTheme.applyFont(instance, textSize?)` handles the feature detection. No
Creepster/Bangers/Luckiest Guy/Permanent Marker/blackletter/script fonts are
used. The **only** custom type asset is the illustrated wordmark
(`menu_logo`); a Garamond "TEMPEST TIDE" `TextLabel` is the fallback when its
ID is nil.

| Token | Desktop | Compact | Portrait | Range / notes |
|---|---|---|---|---|
| `logo` | image (aspect 6.78:1) | image | image | fallback text 22–56 px Garamond |
| `boardHeading` | 20 | (hidden) | 18 | 18–22 px, "Chart your course" |
| `menuOption` | 30 | 27 | 26 | 25–30 px; touch floor ≥ 21 px physical |
| `secondary` | 24 | 21 | 22 | Settings row labels, Close buttons |
| `panelHeading` | 32 | 26 | 27 | "Settings" / "Credits" |
| `tagline` | 15 | 13 | 14 | "A Stormbound Voyage" |
| `mapNotation` | 13 | 14 | 12 | hints / small values (12–15 px) |
| `version` | 12 | 13 | 12 | 11–13 px (`Tempest Tide · v1.0.0`; compact shows `v1.0.0`) |
| `bootStatus` | 19 | 17 | 18 | boot status line |
| `bootTagline` | 14 | 13 | 13 | boot subtitle |
| `bootPercent` | 12 | 12 | 12 | boot percentage |

Sizes are **logical canvas pixels**; `MenuUI` multiplies them by the board
`UIScale` (0.86–1.4) and enforces physical-pixel floors for touch devices
(menu options ≥ 21 px, targets ≥ 44 px). See §8 for measured results.

---

## 3. Semantic asset keys

`MenuTheme.AssetKeys` / `MenuTheme.resolveAssets(overrides)` normalise values
to `rbxassetid://…` strings. Each key accepts a number or string; **nil falls
back to palette colours + drawn ornaments** so the UI is complete with zero
asset IDs.

| Key | Node(s) | Fallback when nil |
|---|---|---|
| `menu_logo` | Boot `GameTitleLogo.LogoImage`, Menu `TitleLogoImage.LogoImage` | Garamond "TEMPEST TIDE" (`LogoFallback`), MainInk + ParchmentHighlight stroke |
| `menu_emblem` | Boot `SmallGameEmblem.EmblemImage` | Drawn compass: AgedGold ring, LightAntiqueGold needle, AgedGold dot |
| `menu_parchment_base` | Menu `MenuBoard.ParchmentImage` | Rounded ParchmentHighlight→ParchmentBase→ParchmentShadow gradient + wood border |
| `menu_cartography` | Menu `MenuBoard.CartographyOverlay`, boot `ParchmentCloseup.FallbackCartography` | Hidden |
| `menu_route_line` | Boot `RouteTrack.RouteLine` | Thin ParchmentShadow rule behind the gold progress fill |
| `menu_compass_marker` | Boot `RouteTrack.CompassMarker.MarkerImage` | Drawn gold bead with DarkWood centre + AgedGold stroke |
| `menu_loading_seal` | Boot `RouteTrack.LoadingSeal` (optional, hidden when nil) | — |
| `menu_button_divider` | Boot none; Menu `Divider.DividerOrnament` + per-button `ButtonDivider` | Drawn gold line + diamond / 1 px ParchmentShadow rule |
| `menu_button_selection` | Per-option `SelectionMarker` underline | 2 px LightAntiqueGold bar |
| `menu_frame_ornament` | Menu `MenuBoard.FrameOrnament` overlay | Drawn DarkWood border + SecondaryWood/AgedGold inner trim |
| `menu_closeup_bg` | Boot `ParchmentCloseup` (ScaleType Crop) | ParchmentBase field + Midnight shade (`FallbackShade`) + optional cartography + vignette |
| `menu_vignette` | Boot + Menu `Vignette` / `BackgroundVignette` | Midnight UIGradient (edges ~0.35–0.55 opaque, centre clear) |

`MenuTheme.DefaultAssets` is all `nil` by design; the tiny ReplicatedFirst
script and the menu controller pass the uploaded manifest IDs
(`_asset_ids_menu.json`) as `assets = { menu_logo = 123…, … }`.
`MenuTheme.applyImage` sets `Image` and, as a fallback on newer clients, falls
back to `ImageContent = Content.fromUri(uri)` under `pcall`.

### Boot close-up alignment (`menu_closeup_bg`)

`assets/menu/ParchmentCloseup.png` (1920×1080) bakes the board at **62.5 %
width × 85 % height, centred at y = 0.4917**, with the logo and emblem already
drawn on the parchment. `MenuBootLoader` therefore:

* anchors `BootContent` to that exact rectangle in desktop landscape so the live
  `RouteTrack` / `StatusText` / `PercentText` sit on the lower parchment
  (route at 0.855 of the board, status 0.93, percent 0.975);
* hides the overlay `GameTitleLogo` / `SmallGameEmblem` in that case to avoid a
  double logo/emblem (`options.overlayBranding` overrides; default `auto` =
  show only when there is no close-up or it is cropped in portrait/compact);
* keeps the live `Tagline` text on the parchment just below the baked wordmark.

---

## 4. Handoff signals

`MenuTheme.ensureHandoffSignals()` creates, if absent:

```
ReplicatedFirst
└── HandoffSignals (Folder)
    ├── MenuSceneReady     (BindableEvent)  -- fired by MenuBootLoader
    └── MainMenuVisible    (BindableEvent)  -- fired by the menu controller (MenuUI:notifyMenuVisible)
```

Folder attributes mirror the events so late scripts cannot miss them:
`MenuSceneReady = true` once the boot loader signals, `MainMenuVisible = true`
once the controller reports the menu visible.

Boot sequence (`MenuBootLoader.start`):

1. Build `BootScreen`, parent to `PlayerGui`, **then** call
   `ReplicatedFirst:RemoveDefaultLoadingScreen()`.
2. Preload only the essential list — resolved `BootImageKeys` (logo, emblem,
   parchment, cartography, close-up, vignette, route line, compass marker,
   loading seal, button divider, selection marker, frame ornament) + optional
   `options.audio` + `options.preloadList` — one item at a time, incrementing
   the bar only when `ContentProvider:PreloadAsync` for that item returns.
3. `SkipButton` sets `_skipped`, hides itself and stops the preload wait; it does
   **not** bypass `game:IsLoaded()`, `MenuSceneReady` or the `MainMenuVisible`
   wait.
4. `preloadTimeout` (default 6 s) and `maxWait` (default 12 s from start) bound
   every wait. On timeout the bar completes, warnings are logged, and the flow
   fades safely.
5. Connect `MainMenuVisible` **before** setting the attribute and firing
   `MenuSceneReady` (a fast controller can answer synchronously).
6. Wait for `MainMenuVisible` or `maxWait`, wait one frame, then
   `fadeOut(0.35)` → `destroy()`.

`MenuUI:bindSceneReady(callback)` runs the callback immediately on a new thread
if `MenuSceneReady` already fired, otherwise connects it.

---

## 5. Node hierarchy

### BootScreen (`MenuBootLoader`)

```
PlayerGui
└── BootScreen (ScreenGui; DisplayOrder 1000, ScreenInsets None, ResetOnSpawn false)
    ├── BootRoot (CanvasGroup; Frame fallback if CanvasGroup is unavailable)
    │   ├── FullScreenBackground   Frame, Midnight, full bleed
    │   ├── ParchmentCloseup       ImageLabel scaleType Crop (menu_closeup_bg) or ParchmentBase fallback
    │   │   └── FallbackShade / FallbackCartography   (only when no close-up)
    │   ├── Vignette               ImageLabel (menu_vignette) or Midnight UIGradient
    │   ├── BootContent            Frame centred on the parchment board rectangle
    │   │   ├── SmallGameEmblem    menu_emblem / drawn compass
    │   │   ├── GameTitleLogo      Frame + UIAspectRatioConstraint 6.78
    │   │   │   ├── LogoImage      menu_logo
    │   │   │   └── LogoFallback   TextLabel "TEMPEST TIDE"
    │   │   ├── Tagline            "A Stormbound Voyage"
    │   │   ├── RouteTrack         (34 px tall hit-less track)
    │   │   │   ├── RouteLine      ImageLabel menu_route_line or 2 px ParchmentShadow rule
    │   │   │   ├── LoadingProgress Frame track (DarkWood 0.5) + UICorner pill
    │   │   │   │   └── Fill       Frame, AgedGold→LightAntiqueGold gradient, Size.X = progress
    │   │   │   ├── CompassMarker  ImageLabel menu_compass_marker or drawn bead; X follows progress
    │   │   │   └── LoadingSeal    ImageLabel menu_loading_seal (optional)
    │   │   ├── StatusText         cycles "Charting the waters…" / "Preparing the harbor…" /
    │   │   │                      "Raising the sails…" / "Loading the voyage…" → "The harbor is ready…"
    │   │   └── PercentText        honest processed-asset percentage
    │   └── SkipButton             subtle TextButton, 96×44, bottom-right
```

### MainMenuGui (`MenuUI`)

```
PlayerGui
└── MainMenuGui (ScreenGui; DisplayOrder 20, ScreenInsets CoreUISafeInsets, ResetOnSpawn false)
    ├── SafeProbe                  invisible Frame measuring the safe area
    ├── BackgroundVignette         menu_vignette or Midnight gradient, absolute full bleed
    ├── MenuBoard                  Frame, anchor/pos centre, UIScale "LayoutScale", UIAspectRatioConstraint, UISizeConstraint
    │   ├── BoardShadow            Midnight, 0.5 transparency, 12 px below
    │   ├── ParchmentImage         ImageLabel menu_parchment_base (Crop) or parchment gradient
    │   ├── CartographyOverlay     ImageLabel menu_cartography (optional)
    │   ├── BoardFrame             UIStroke DarkWood 9 + InnerTrim (SecondaryWood 2.5 + AgedGold 1)
    │   │   └── (FrameOrnament     menu_frame_ornament ImageLabel sibling of BoardFrame's trim)
    │   ├── TitleLogoImage         UIAspectRatioConstraint 6.78, UISizeConstraint
    │   │   ├── LogoImage          ImageLabel menu_logo
    │   │   └── LogoFallback       TextLabel "TEMPEST TIDE" (Garamond)
    │   ├── TaglineLabel           "A Stormbound Voyage"
    │   ├── Divider                menu_button_divider or gold line + diamond
    │   ├── BoardHeading           "Chart your course" (hidden in compact)
    │   ├── MenuOptions            UIListLayout (vertical, LayoutOrder) + AutomaticSize Y
    │   │   ├── BeginVoyageButton  TextButton (+ ButtonScale, SelectionMarker, ButtonDivider, SelectionStroke)
    │   │   ├── ContinueButton     hidden unless hasSave / continueVisible
    │   │   ├── SettingsButton
    │   │   └── CreditsButton
    │   ├── VersionLabel           "Tempest Tide  ·  v1.0.0" (compact: top-left "v1.0.0")
    │   ├── SettingsPanel          Frame 1×1 over the board, visible on demand
    │   │   ├── Title              "Settings"
    │   │   ├── Divider
    │   │   ├── CloseButton        44 px+ target, LightAntiqueGold on DarkWood
    │   │   └── SettingsScroll     ScrollingFrame (AutomaticCanvasSize Y, UIListLayout, UIPadding)
    │   │       ├── Row_MusicVolume      slider (Label, Slider_MusicVolume → Rail/Fill/Knob, Value)
    │   │       ├── Row_SfxVolume        slider ("Effects")
    │   │       ├── Row_AmbienceVolume   slider
    │   │       ├── Row_Graphics         cycle button (Auto → High → Medium → Low)
    │   │       ├── Row_CameraSensitivity slider
    │   │       ├── Row_ReducedMotion    toggle (On/Off)
    │   │       └── Row_Subtitles        toggle (On/Off)
    │   ├── CreditsPanel           Frame 1×1 over the board, visible on demand
    │   │   ├── Title              "Credits"
    │   │   ├── Subtitle           "TEMPEST TIDE  ·  A Stormbound Voyage"
    │   │   ├── Divider
    │   │   ├── CloseButton
    │   │   └── CreditsScroll      ScrollingFrame → CreditsText (automatic height, wrapped)
    ├── TransitionOverlay          absolute full bleed, Midnight, Active only while transitioning
    │   ├── RouteWipe              LightAntiqueGold 3 px line sweeping left→right
    │   └── VoyageLabel            "Raising the sails…"
    └── (BindableEvents)           BeginVoyageEvent, ContinueRequestedEvent, SettingsChangedEvent,
                                   OptionsRevealedEvent, TransitionCompletedEvent, SettingsOpenedEvent,
                                   CreditsOpenedEvent, PanelsClosedEvent, MenuShownEvent
```

`BackgroundVignette` and `TransitionOverlay` are direct children of the
`CoreUISafeInsets` ScreenGui; their position/size are expanded by the measured
insets (`SafeProbe.AbsolutePosition/AbsoluteSize` vs `Workspace.CurrentCamera.ViewportSize`)
so they stay full bleed while every interactive element stays inside the safe
area (top bar, notches, home bar).

---

## 6. Button behaviour, events, callbacks

### Option buttons

| State | Text | Backing | Extra |
|---|---|---|---|
| Normal | `MainInk` | transparent (`BackgroundTransparency = 1`) | faint `ButtonDivider` |
| Hover / focus | `LightAntiqueGold` | `DarkWood` (`BackgroundTransparency = 0.06`) | `SelectionMarker` visible, `UIStroke` LightAntiqueGold 0.28, `UIScale` 1.015 |
| Pressed | `LightAntiqueGold` | `DarkWood` solid | `UIScale` 0.985 |

* `AutoButtonColor = false`, `Selectable = true`, `Active = true`, action on
  `Activated` (mouse, touch, gamepad A). `SelectionImageObject` is a shared
  transparent 1×1 frame so the default gamepad box never draws.
* Hover sets `GuiService.SelectedObject`; leaving releases it only if the
  selection was created by hover (gamepad/keyboard selection is preserved).
* Gamepad order: Begin Voyage → Continue (if visible) → Settings → Credits,
  wrapping via explicit `NextSelectionUp/Down`; `MenuOptions` is a selection
  group (`GuiService:AddSelectionParent("TempestTide_MenuOptions", …)`) and each
  panel registers its own group while open. Focused settings rows auto-scroll
  into view.
* All option buttons are ≥ 44 physical px tall on touch devices.
* `setInputLocked(true)` clears selection, disables `Active`/`Selectable` and
  hides selected visuals; `setInputLocked(false)` restores and re-selects the
  first visible option.

### On-screen sound hook (`onUiSound(name)`)

Names match `MenuAudio:playUi` aliases:

| Name | When |
|---|---|
| `select` | hover / gamepad focus enters an option button |
| `confirm` | option Activated, toggle, graphics cycle, slider gamepad bump |
| `panel_open` | Settings/Credits panel opens |
| `panel_close` | panel Close button |
| `slider` | slider drag release / arrow or gamepad A adjustment (throttling is the audio module's job) |

### BindableEvents (children of `MainMenuGui`, also on the controller)

| Controller field | Child name | Fires when |
|---|---|---|
| `BeginVoyage` | `BeginVoyageEvent` | `BeginVoyageButton.Activated` (no args) |
| `ContinueRequested` | `ContinueRequestedEvent` | `ContinueButton.Activated` |
| `SettingsChanged` | `SettingsChangedEvent` | any setting changes: `(settings, key)`; key `"all"` from `applySettings` |
| `OptionsRevealed` | `OptionsRevealedEvent` | `revealMenuOptions` completed |
| `TransitionCompleted` | `TransitionCompletedEvent` | `fadeOutForVoyage` fade finished |
| `SettingsOpened` / `CreditsOpened` | `…Event` | panel opened |
| `PanelsClosed` | `PanelsClosedEvent` | panel closed via Close button (`"settings"` / `"credits"`) |
| `MenuShown` | `MenuShownEvent` | `showMenu()` |

### Callbacks (`MenuUI.new(options)`)

`onUiSound(name)`, `onBeginVoyage(controller)`, `onContinue(controller)`,
`onSettingsChanged(settings, key, controller)`, `onSettingsOpened(controller)`,
`onCreditsOpened(controller)`, `onTransitionComplete(controller)`,
`onMenuShown(controller)`. All callbacks are invoked under `pcall` (errors are
warned, never break the UI).

### Settings panel interaction

* **Sliders** (Music, Effects, Ambience, Camera Sensitivity): click/tap to set,
  drag with mouse/touch (`UserInputService.InputChanged` while dragging),
  Left/Right or DPad Left/Right moves ±5 % when focused, gamepad A / keyboard
  activation nudges +10 % (wraps to 0 %). Pointer releases never trigger the
  +10 % nudge (guarded with a 0.35 s pointer-up timestamp).
* **Graphics**: cycle button (Auto → High → Medium → Low) on Activated, or
  Left/Right to step.
* **Reduced Motion / Subtitles**: toggle on Activated; Left/Right sets Off/On.
  Reduced motion is read live by both UIs.
* **Close**: returns focus to the button that opened the panel.

### Settings persistence

Defaults (`MenuTheme`-independent, defined in `MenuUI`):

| Key | Default | Player attribute | Range / values |
|---|---|---|---|
| `MusicVolume` | 0.7 | `TT_MusicVolume` | 0–1 |
| `SfxVolume` | 0.8 | `TT_SfxVolume` | 0–1 (maps to audio "effects") |
| `AmbienceVolume` | 0.7 | `TT_AmbienceVolume` | 0–1 |
| `Graphics` | `"Auto"` | `TT_Graphics` | Auto / High / Medium / Low |
| `CameraSensitivity` | 0.5 | `TT_CameraSensitivity` | 0–1 |
| `ReducedMotion` | `false` | `TT_ReducedMotion` | boolean |
| `Subtitles` | `true` | `TT_Subtitles` | boolean |

Precedence on `MenuUI.new`: module-persisted table → Player attributes →
`options.settings`. Every change updates the module table, writes all attributes
on `Players.LocalPlayer`, refreshes controls and fires `SettingsChanged`.
`MenuUI.getPersistedSettings()` / `MenuUI.setPersistedSettings(t)` expose the
module table; `controller:applySettings(t, fireEvent?)` validates and applies.
Map to `MenuAudio`: `audio:setVolumeCategory("music", MusicVolume)`,
`("effects", SfxVolume)`, `("ambience", AmbienceVolume)`;
`sceneController:setReducedMotion(ReducedMotion)`.

---

## 7. API reference

### `MenuTheme`

* Data: `Hex`, `Palette`, `Typography`, `Spacing`, `Breakpoints`, `Layout`,
  `Motion`, `ContrastPairs`, `AssetKeys`, `BootImageKeys`, `DefaultAssets`,
  `AssetUsage`, `HandoffSignals`, `HandoffFolderName`, `CreditsTitle`,
  `CreditsSubtitle`, `CreditsLines`, `CreditsPlainText`, `BootStatusLines`,
  `BootReadyText`, `BootSkipText`, `BootLogoFallback`, `BootTagline`, `Version`.
* Fonts: `FontFace`, `FallbackFont`, `applyFont(instance, textSize?)`,
  `fontSize(token, mode?)`.
* Helpers: `clamp(v, lo, hi)`, `contrastRatio(hexA, hexB)`,
  `computeBoardLayout(viewportSize)` → `{ mode, portrait, widthPx, heightPx,
  widthScale, heightScale, aspect, uiScale, canvasW, canvasH, ref, viewport }`.
* Motion: `duration(base, reducedMotion?)`, `tweenInfo(base, reducedMotion?,
  style?, direction?)`, `staggerDelay(index, baseStagger?, reducedMotion?)`.
* Assets: `resolveAsset(value)`, `resolveAssets(overrides?)`,
  `applyImage(object, uri)`.
* Handoff: `ensureHandoffSignals(parent?)`, `getHandoffSignal(name, createIfMissing?)`.

### `MenuBootLoader`

```lua
local controller = MenuBootLoader.start(options?)
-- options: assets, audio (array/map of ids or Sounds), preloadList, imageKeys,
--          maxWait = 12, preloadTimeout = 6, minDisplayTime = 0.8,
--          reducedMotion = false, overlayBranding = nil|true|false, onSkip = fn
MenuBootLoader.getBootGui()            -- ScreenGui? of the active boot screen
MenuBootLoader.isActive()              -- boolean
MenuBootLoader.fadeOut(duration?, destroyAfter?)  -- default 0.35 s, destroyAfter = true
MenuBootLoader.destroy()
MenuBootLoader.buildPreloadList(assets, options?)  -- exposed for tests/QA
-- controller: :getBootGui(), :fadeOut(duration?, destroyAfter?), :destroy(),
--             :getStats() -> { total, processed, succeeded, failed, skipped, timedOut },
--             :getLayout(), .gui
```

Module constants: `MaxWait = 12`, `PreloadTimeout = 6`, `MinDisplayTime = 0.8`,
`FadeDuration = 0.35`, `SignalNames`.

### `MenuUI`

```lua
local menu = MenuUI.new(options?)
-- options: assets, settings, hasSave (bool | fn), continueVisible (bool),
--          boardPlacement, hideAfterVoyage = true (default),
--          onUiSound, onBeginVoyage, onContinue, onSettingsChanged,
--          onSettingsOpened, onCreditsOpened, onTransitionComplete, onMenuShown
```

Controller methods:

| Method | Behaviour |
|---|---|
| `showMenu(options?)` | Enables `MainMenuGui`, resets panels/overlay, unlocks input. `options.revealOptions` defaults `true` (options shown, first selected); pass `false` to stage the reveal. Fires `MenuShown`. Non-blocking. |
| `revealMenuOptions(stagger?, reducedMotion?)` | Shows `MenuOptions` and fades button text in staggered order; selects the first visible option. **Yields** until finished and returns the total duration (0 for reduced motion / locked input). Fires `OptionsRevealed`. |
| `setInputLocked(locked)` | Locks/unlocks all interactive controls and clears/restores selection. |
| `setContinueAvailable(available)` / `isContinueAvailable()` | Shows/hides `ContinueButton`, re-links the selection chain. |
| `fadeOutForVoyage(duration?, reducedMotion?, onComplete?)` | Non-blocking; returns the overlay `Tween`. Fades `TransitionOverlay` to Midnight while `RouteWipe` sweeps; fires `TransitionCompleted` and `onComplete`. Hides the GUI afterwards unless `hideAfterVoyage = false`. Reduced motion = quick cut (≤ 0.12 s). |
| `setBoardPlacement(placement?)` | Optional manual board box `{ center = Vector2, widthScale, heightScale }` (fractions of the safe area) to align the 2D board with the 3D HeroBoard at the reveal camera; `nil` restores the responsive default. |
| `notifyMenuVisible()` | Sets `HandoffSignals` attribute `MainMenuVisible = true` and fires `MainMenuVisible` (boot loader fades out). |
| `bindSceneReady(callback)` | Connects to `MenuSceneReady`, or runs `callback` immediately (new thread) if it already fired. |
| `openSettings()` / `openCredits()` / `closePanel()` / `getOpenPanel()` | Panel control. |
| `getSettings()` / `applySettings(t, fireEvent?)` / `isReducedMotion()` | Settings access. |
| `getLayout()` | Snapshot of the last computed layout (`mode`, `widthPx`, `heightPx`, `uiScale`, `canvasW`, `canvasH`, `aspect`, …). |
| `isTransitioning()`, `destroy()` | Transition state; full cleanup (connections, selection groups, GUI). |

Module helpers: `MenuUI.getActive()`, `MenuUI.getPersistedSettings()`,
`MenuUI.setPersistedSettings(t)`, `MenuUI.DefaultSettings`,
`MenuUI.GraphicsOptions`, `MenuUI.SETTINGS_ATTRIBUTE`, `MenuUI.Theme`.

Selection order: creation order = `BeginVoyageButton` (1), `ContinueButton` (2),
`SettingsButton` (3), `CreditsButton` (4); `_refreshSelectionChain` renumbers
visible buttons and wraps Up/Down.

---

## 8. Responsive layout

### Board box (`MenuTheme.computeBoardLayout`)

| Mode | Condition | Board box (fraction of the core-UI safe area) | Aspect |
|---|---|---|---|
| `desktop` | landscape, w ≥ 1000, h ≥ 600 | width `clamp(0.76 × 1.46 × h / w, 0.56, 0.66)` (~0.59 at 16:9), height `width / 1.46` (~0.76) | 1.46 |
| `compact` | landscape otherwise | width `clamp(0.86 × 1.458 × h / w, 0.52, 0.72)`, height 86 % | 1.458 |
| `portrait` | h > 1.08 w or w < 520 | width `min(0.94, 0.86 × h/w × 0.66)`, height ≤ 86 % | 0.66 |

The box is then clamped to mode max sizes (`desktop` 1320×900,
`compact` 760×520, `portrait` 720×1100; min 300×200). `MenuBoard` is sized as
a **design canvas** (`canvasW × canvasH = boardPx / uiScale`) with a
`UIScale` (`LayoutScale`) that renders it at the target pixel size, plus
`UIAspectRatioConstraint` and `UISizeConstraint`. All inner positions are
scale-based fractions of the canvas and buttons/rows are sized in canvas px
through `targetPx()` which enforces ≥ 44 physical px on touch devices.
`TitleLogoImage` carries its own `UIAspectRatioConstraint` (6.78) and
`UISizeConstraint`.

### Measured results (canvas math, before Studio visual QA)

`uiScale = clamp(boardPxWidth / refWidth, 0.86–0.90, 1.35–1.4)`;
refs: desktop 1152×789, compact 560×384, portrait 360×545.

| Viewport (safe area) | Mode | Board px (fraction) | uiScale | Canvas | Option font | Button px | Options end (fraction of canvas) |
|---|---|---|---|---|---|---|---|
| 1920×1080 (safe 1920×1022) | desktop | 1134×777 (59.1 % × 76.0 %) | 0.98 | 1152×789 | 29.5 | 51.2 | 0.70 |
| 1366×768 (safe 1366×710) | desktop | 788×540 (57.7 % × 76.0 %) | 0.86 | 916×627 | 25.8 | 44.7 | 0.78 |
| 1280×720 (safe 1280×662) | desktop | 735×503 (57.4 % × 76.0 %) | 0.86 | 854×585 | 25.8 | 44.7 | 0.81 |
| 1024×768 (4:3, safe 1024×766) | desktop | 676×463 (66.0 % × 60.4 %) | 0.86 | 786×538 | 25.8 | 44.7 | 0.84 |
| 800×450 | compact | 564×387 (70.5 % × 86.0 %) | 1.01 | 560×384 | 27.2 | 46.3 | 0.81 |
| 844×390 (phone landscape) | compact | 489×335 (57.9 % × 86.0 %) | 0.90 | 543×373 | 24.3 | 44.0 | 0.86 |
| 568×320 (small phone landscape) | compact | 401×275 (70.6 % × 86.0 %) | 0.90 | 446×306 | 24.3 | 44.0 | 0.98 |
| 390×844 (phone portrait) | portrait | 367×555 (94.0 % × 65.8 %) | 1.02 | 360×545 | 26.5 | 53.0 | 0.78 |
| 320×568 (small phone portrait) | portrait | 301×456 (94.0 % × 80.2 %) | 0.86 | 350×530 | 22.4 | 44.7 | 0.79 |
| 768×1024 (tablet portrait) | portrait | 581×881 (75.7 % × 86.0 %) | 1.40 | 415×629 | 36.4 | 72.8 | 0.72 |

Per-mode inner layout (fractions of the board canvas):

| Element | Desktop | Compact | Portrait |
|---|---|---|---|
| Logo centre y / width | 0.155 / 0.54 | 0.115 / 0.56 | 0.10 / 0.80 |
| Tagline y | 0.245 | 0.225 | 0.185 |
| Divider y / width | 0.29 / 0.30 | 0.265 / 0.42 | 0.235 / 0.46 |
| Board heading | y 0.345 | hidden (saves space) | y 0.29 |
| MenuOptions top / width | 0.40 / 0.50 | 0.30 / 0.66 | 0.35 / 0.80 |
| Button height (base, touch floor) | 52 | 46 (≥ 44 px) | 52 (≥ 44 px) |
| Button gap | 10 | 4 | 9 |
| VersionLabel | bottom-left | top-left, short text | bottom-centre |
| Panel title / scroll top / scroll height | 0.075 / 0.175 / 0.76 | same | same |
| Settings rows | inline 58 px | inline 50 px | stacked 72 px |

### Settings / Credits panels on small screens

The panels cover the board canvas (1×1) and host a `ScrollingFrame` with
`AutomaticCanvasSize = Y`, so compact landscape canvases scroll vertically
instead of clipping. Focused rows scroll into view via `ensureRowVisible`.
Close buttons remain pinned top-right (44 px+ touch target).

### Safe insets & full bleed

`MainMenuGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets` (set under
`pcall`; legacy clients fall back to the default top-bar inset). `SafeProbe`
measures the inset rectangle; `BackgroundVignette` and `TransitionOverlay` are
positioned at `(-left, -top)` and sized `(1, left + right) × (1, top + bottom)`.
Updates are coalesced (`task.defer`) on `probe.AbsolutePosition/AbsoluteSize`,
`gui.AbsoluteSize` and `GuiService.TopbarInset` changes. Boot uses
`ScreenInsets = None` (full bleed) and keeps `SkipButton` 44 px above the bottom
edge.

### Reduced motion

`MenuTheme.Motion` / `MenuTheme.duration` return 0 when reduced. Effects in the
UI:

* option buttons: no `UIScale` hover/press scaling, state changes are instant
  colour/transparency swaps;
* `revealMenuOptions`: instant show, no stagger wait, returns 0;
* `fadeOutForVoyage`: quick cut (≤ 0.12 s), route wipe skipped;
* boot progress tweens: instant (`reducedMotion = true` option);
* scene controller: read `menu:isReducedMotion()` / `SettingsChanged` and call
  `sceneController:setReducedMotion(value)` (camera pullback/idle off).

### Performance notes

* No per-frame loops: **0** `RenderStepped`/`Heartbeat` connections in
  `MenuUI` or `MenuBootLoader` (boot progress uses `TweenService` + a 0.03–0.05 s
  poll while a bounded phase waits).
* Image layers per screen: boot = close-up + vignette (+ optional fallback
  cartography); menu = vignette + parchment + cartography + optional ornament +
  logo (+ small button markers/dividers using the same asset IDs).
* All connections are stored in `_connections` or live on instances owned by
  the ScreenGui (destroyed with it); `destroy()` disconnects everything and
  removes gamepad selection groups.

---

## 9. Integration

### 9.1 Deployment layout

```
ReplicatedFirst
├── MenuBoot.client.lua            (tiny LocalScript below)
└── Menu
    ├── MenuTheme       (ModuleScript)
    └── MenuBootLoader  (ModuleScript)

ReplicatedStorage
└── Menu
    ├── MenuTheme, MenuUI, MenuBootLoader
    ├── MenuSceneConfig, MenuSceneBuilder, MenuSceneController, MenuAudio
```

`MenuBootLoader` requires `MenuTheme` from its sibling folder
(`script.Parent.MenuTheme`), with a `ReplicatedStorage` search and a compact
built-in fallback theme if it is misplaced. `MenuUI` requires `MenuTheme` from
its sibling folder. Keep a copy of `MenuTheme` in both folders.

### 9.2 `ReplicatedFirst/MenuBoot.client.lua`

```lua
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local menu = ReplicatedFirst:WaitForChild("Menu")
local MenuBootLoader = require(menu:WaitForChild("MenuBootLoader"))

-- Semantic IDs from _asset_ids_menu.json (numbers or "rbxassetid://...").
local MENU_IMAGES = {
	menu_logo = "rbxassetid://<id>",
	menu_emblem = "rbxassetid://<id>",
	menu_parchment_base = "rbxassetid://<id>",
	menu_cartography = "rbxassetid://<id>",
	menu_route_line = "rbxassetid://<id>",
	menu_compass_marker = "rbxassetid://<id>",
	menu_loading_seal = "rbxassetid://<id>",
	menu_button_divider = "rbxassetid://<id>",
	menu_button_selection = "rbxassetid://<id>",
	menu_frame_ornament = "rbxassetid://<id>",
	menu_closeup_bg = "rbxassetid://<id>",
	menu_vignette = "rbxassetid://<id>",
}

local MENU_AUDIO_IDS = {
	-- menu_amb_wind_surf, menu_amb_harbor, menu_music_loop, ui_select,
	-- ui_confirm, ui_panel_open, ui_panel_close, ui_slider, ui_skip, voyage_transition
}

MenuBootLoader.start({
	assets = MENU_IMAGES,
	audio = MENU_AUDIO_IDS,        -- preloaded with the essential image list
	maxWait = 12,                  -- hard handoff cap (seconds)
	preloadTimeout = 6,
})
```

No `WaitForChild("PlayerGui")` is needed in the LocalScript; the module waits
for `PlayerGui`, builds `BootScreen`, parents it, and only then calls
`ReplicatedFirst:RemoveDefaultLoadingScreen()`.

### 9.3 Main-menu controller (StarterPlayerScripts)

```lua
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local menuFolder = ReplicatedStorage:WaitForChild("Menu")
local MenuUI = require(menuFolder:WaitForChild("MenuUI"))
local MenuAudio = require(menuFolder:WaitForChild("MenuAudio"))
local MenuSceneConfig = require(menuFolder:WaitForChild("MenuSceneConfig"))
local MenuSceneBuilder = require(menuFolder:WaitForChild("MenuSceneBuilder"))
local MenuSceneController = require(menuFolder:WaitForChild("MenuSceneController"))

local IMAGES = { -- same semantic table as the boot script
	menu_logo = "rbxassetid://<id>", -- …
}
local AUDIO = { menu_amb_wind_surf = "rbxassetid://<id>", --[[ … ]] }

local audio = MenuAudio.new({ assets = AUDIO, volume = 0.85 })
audio:startLoading() -- starts the continuous loading bed once

local menu = MenuUI.new({
	assets = IMAGES,
	hasSave = false, -- hides ContinueButton; or function() return hasSave end
	onUiSound = function(name)
		audio:playUi(name) -- select / confirm / panel_open / panel_close / slider
	end,
	onSettingsChanged = function(settings, key)
		audio:setVolumeCategory("music", settings.MusicVolume)
		audio:setVolumeCategory("effects", settings.SfxVolume)
		audio:setVolumeCategory("ambience", settings.AmbienceVolume)
		if sceneController ~= nil then
			sceneController:setReducedMotion(settings.ReducedMotion)
		end
		Workspace:SetAttribute("MenuGraphics", settings.Graphics)
		Workspace:SetAttribute("MenuSubtitles", settings.Subtitles)
	end,
	onContinue = function()
		-- resume from save (Continue button only visible when hasSave)
	end,
})
do -- push persisted settings into audio/QA immediately
	local s = menu:getSettings()
	audio:setVolumeCategory("music", s.MusicVolume)
	audio:setVolumeCategory("effects", s.SfxVolume)
	audio:setVolumeCategory("ambience", s.AmbienceVolume)
end

-- Build the 3D harbor set locally (MenuScene3D contract).
local scene = MenuSceneBuilder.build({ assets = IMAGES })
local sceneController = MenuSceneController.new(scene, {
	reducedMotion = menu:isReducedMotion(),
})
local camera = Workspace.CurrentCamera

local revealed = false
local function revealMenu()
	if revealed then return end
	revealed = true

	sceneController:applyLighting()
	sceneController:setCameraAtClose(camera)
	sceneController:setBoardArtVisible(false) -- MenuUI supplies parchment/logo/menu text
	menu:showMenu({ revealOptions = false })  -- enabled under the boot overlay

	-- Let the close-up render behind the boot screen, then let it fade away.
	task.wait(0.1)
	menu:notifyMenuVisible()                  -- boot fades out (0.35 s) and destroys
	audio:startMenuReveal(2.4)
	audio:setInteractive(true)

	-- Pull back to the title view while the button list staggers in.
	task.spawn(function()
		sceneController:moveCameraToReveal(camera, 1.8)
		menu:revealMenuOptions(0.07, menu:isReducedMotion()) -- yields until visible
	end)
end

-- MenuBootLoader fires MenuSceneReady once the game is loaded + assets preloaded.
menu:bindSceneReady(revealMenu)

-- Begin Voyage: map-fold / route wipe, audio hand-off, gameplay hand-over.
menu.BeginVoyage.Event:Connect(function()
	menu:fadeOutForVoyage(1.0, menu:isReducedMotion(), function()
		audio:beginVoyage(function()
			-- Start gameplay StormAudio beds here (after the menu has faded).
		end)
		sceneController:restoreGameplayCamera(camera)
		sceneController.restoreLighting()
		sceneController:setSceneVisible(false)
		-- spawn / reveal the player and enable gameplay HUD here
	end)
end)
```

Handoff contract summary:

1. Boot finishes essential preload + `game:IsLoaded()`, fires `MenuSceneReady`.
2. Controller frames the 3D close-up, enables `MainMenuGui` (staged) and calls
   `menu:notifyMenuVisible()`; this is the only call that lets the boot overlay
   fade out.
3. Controller pulls the camera back, calls `menu:revealMenuOptions(...)`.
4. On Begin Voyage the controller (or `onBeginVoyage`) calls
   `menu:fadeOutForVoyage(duration, reducedMotion)`, then restores the game
   camera/audio. Re-open later with `menu:showMenu()`.
5. If the controller never calls `notifyMenuVisible()`, the boot loader still
   fades safely at `maxWait` (12 s) and destroys itself.

### 9.4 Avoiding double parchment / logo

`MenuUI` renders the parchment, cartography, wordmark, heading and buttons. The
3D `HeroBoard` (`MenuScene3D`) also has a `SurfaceGui` with the same assets for
the close-up. The controller should call
`sceneController:setBoardArtVisible(false)` as soon as `MainMenuGui` is enabled
so only one parchment/logo is visible in the final composition. The default 2D
board is centred (`center = (0.5, 0.5)`, ~59 % × 76 % of the safe area at 16:9).
If the reveal camera frames the 3D board off-centre (MenuSceneConfig notes the
board frame spans roughly x 0.23–0.68, y 0.10–0.64 at reveal), align the 2D
board with:

```lua
menu:setBoardPlacement({
	center = Vector2.new(0.455, 0.37),
	widthScale = 0.45,
	heightScale = 0.54,
})
```

or move the reveal camera so the 3D board matches the centred 2D board.

---

## 10. QA checklist & unverified risks

Verified in this workspace:

* `luau-lsp analyze` (with Roblox global definitions) passes with **0 errors /
  0 warnings** on `MenuTheme.luau`, `MenuBootLoader.luau`, `MenuUI.luau`.
* Layout math for 10 viewports (see §8 table) computed from the same formulas
  as `MenuTheme.computeBoardLayout`.
* Asset aspect ratios checked against generated files in `assets/menu/`
  (`TEMPEST_TIDE_Logo.png` 3600×531 = 6.78:1; `ParchmentCloseup.png` 1920×1080
  board at ~62.5 % × 85 %; `CompassMarker`/`Emblem` 1:1; `ButtonDivider`
  14.2:1; `ButtonSelectionMarker` 9.1:1; `RouteLine` 4:1).
* Contrast ratios computed and listed in §1.

Not yet verified (needs Studio playtest by the main agent):

* Runtime rendering/behaviour in Roblox Studio across devices (no Studio
  play/save was run from this task).
* `UIScale` pivot assumptions: `MenuBoard` relies on scaling about its
  `AnchorPoint (0.5, 0.5)`.
* `ScreenGui.ScreenInsets = CoreUISafeInsets` + `SafeProbe` measurement on real
  phones/tablets and with the topbar hidden/shown; fallback path assumes legacy
  topbar inset.
* `CanvasGroup` availability for the boot fade (a per-descendant transparency
  fallback is implemented).
* `ParchmentCloseup.png` board rectangle (measured from the image) vs the 3D
  `MapCloseCamera` framing (MenuSceneConfig maps a 16:9 art rectangle to 93.75 %
  of the frame; the close-up PNG shows the board at 62.5 % × 85 % inside the
  harbor scene). The boot overlay is aligned to the PNG; reconcile the 3D close
  camera or accept a cross-dissolve.
* `RouteLine.png` (4:1) is drawn with `ScaleType Fit` inside the 34 px route
  track; check it reads clearly behind the gold `LoadingProgress` fill.
* `LoadingSeal.png` placement at the right end of the route track (`x = 1.04`)
  on compact canvases near the board edge.
* `FrameOrnament.png` (1:1) is stretched across the whole board via
  `ScaleType Stretch`; if the art is a corner ornament instead of a frame
  overlay, Main may prefer to omit `menu_frame_ornament` from `assets`.
* Gamepad navigation/auto-scroll inside the settings `ScrollingFrame`s and
  `GuiService:AddSelectionParent` on the installed client.
* `MenuAudio:playUi` acceptance of each hook name used here (`select`,
  `confirm`, `panel_open`, `panel_close`, `slider`).
* Asset IDs: `MenuTheme.DefaultAssets` is `nil` for every key until the
  manifest `_asset_ids_menu.json` is passed in by the caller.
