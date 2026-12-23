# TEMPEST TIDE — Menu Art & Loading/Title Composition

Original 2D art package for the unified **loading → title** pirate-storm experience.
Everything in `assets/menu/` is generated from code in `tools/gen_menu_art.py`
(Python + Pillow + NumPy + OpenCV); no external stock art, no traced or copied
game assets, and no Sea of Thieves logos, skull emblems, or map art were used.
The Sea of Thieves title screen was used only as a high-level composition and
mood reference (framed chart board + wordmark).

Title lockup: **TEMPEST TIDE** — subtitle: *A Stormbound Voyage*.

---

## 1. Runtime asset registry (uploaded to Roblox)

All 12 runtime images were uploaded through the Roblox Open Cloud Assets API
(`assetType: "Image"`, creator user `2891065471`) and re-polled after upload:
**every asset is `state: "Active"`, `moderationState: "Approved"`**.
Canonical machine-readable registry: [`_asset_ids_menu.json`](../_asset_ids_menu.json)
(`keys` = semantic key → numeric asset id; `assets` = full metadata with dimensions,
transparency, sizes, hashes, operation ids and usage notes).

| Semantic key | File (`assets/menu/`) | Dimensions | Alpha | Size | Roblox asset ID | Intended runtime use |
|---|---|---|---:|---:|---|---|
| `menu_logo` | `TEMPEST_TIDE_Logo.png` | 3600×531 | transparent | 0.73 MB | `110797450212148` | Pre-rendered wordmark; draw at 35–45% of board/screen width (828 px in the 1920 mockup, 40% of inner board = 461 px still legible). |
| `menu_emblem` | `Emblem.png` | 1024×1024 | transparent | 0.49 MB | `81349252620332` | Storm-compass & wave-crest medallion. 104 px above the wordmark in the 1920 composition (98–110 px recommended live). |
| `menu_parchment_base` | `ParchmentBase.png` | 2048×1536 | opaque RGB | 3.56 MB | `137376814251987` | Aged chart paper; 4:3 face texture for the 3D board or 2D board image. Calm central reading zone. |
| `menu_cartography` | `CartographyOverlay.png` | 2048×1536 | transparent | 0.59 MB | `135588941066844` | 4:3 overlay registered 1:1 to `ParchmentBase`: coastlines, rhumb lines, compass rose, dashed route, ship marker, coordinate stamps, labels. |
| `menu_route_line` | `RouteLine.png` | 1024×256 | transparent | 0.05 MB | `96387652287381` | Brass dashed curved route segment with waypoint ring + arrowhead (optional animated loading/map overlay). |
| `menu_compass_marker` | `CompassMarker.png` | 512×512 | transparent | 0.09 MB | `126786761400103` | Brass compass needle marker (ring + tick marks + amber hub); map position/progress marker. |
| `menu_loading_seal` | `LoadingSeal.png` | 640×640 | transparent | 0.26 MB | `74440546210977` | Wax/brass seal with engraved 72-tick progress ring, compass rose and waves; loading progress ornament. |
| `menu_button_divider` | `ButtonDivider.png` | 1024×72 | transparent | 0.03 MB | `111503309309725` | Thin antique-gold divider with open diamond + amber jewel; subtitle rule / menu-group divider. |
| `menu_button_selection` | `ButtonSelectionMarker.png` | 768×84 | transparent | 0.02 MB | `139625767560010` | Thin antique-gold selected-row underline ornament with compass star + curl tails; ~318×35 px in mockup. |
| `menu_frame_ornament` | `FrameOrnament.png` | 512×512 | transparent | 0.06 MB | `118284378694540` | Carved dark-wood & brass corner bracket (top-left orientation; flip H/V for the other three corners). 260×260 px in mockup. |
| `menu_closeup_bg` | `ParchmentCloseup.png` | 1920×1080 | opaque RGB | 2.52 MB | `138968854402058` | Stage 1 loading backdrop: framed chart on moonlit harbor, wordmark upper-center, quiet lower/central route area. |
| `menu_vignette` | `Vignette.png` | 1920×1080 | transparent | 0.18 MB | `127939668536484` | Midnight/deep-teal edge vignette with transparent centre; optional overlay for loading close-up stages. |

> Always treat `_asset_ids_menu.json` as the source of truth for asset IDs and metadata.

All runtime PNGs are ≤ 3.6 MB (limit target 2–4 MB).

### Reference-only approval sheets (local, not uploaded, not runtime)

| File (`assets/menu/`) | Dimensions | Size | Purpose |
|---|---|---:|---|
| `TitleScreenMockup_16x9.png` | 1920×1080 RGB | 2.57 MB | **Visual approval reference** for UI/3D agents: parchment board, dark-wood + brass frame, harbor mood, wordmark, emblem, subtitle, divider, sample menu (`BEGIN VOYAGE` selected gold-on-dark). |
| `LoadingScreenMockup_16x9.png` | 1920×1080 RGB | 2.57 MB | Loading-state preview over `ParchmentCloseup`: `LoadingSeal`, progress ring (64%), caption, tip, divider. |
| `FontSpecimen.png` | 1920×1200 RGB | 2.42 MB | OFL candidate comparison (Cinzel / Cormorant Garamond / EB Garamond) with menu labels at desktop 34 px and mobile 27 px. |

`_asset_ids_menu.json` lists these under `reference_only` with `uploaded: false`.

---

## 2. Palette tokens (strict)

All art uses the brief palette; shading is produced only by mixing tokens, alpha,
and neutral tonal multipliers (no off-palette hues).

| Token | Hex | Primary use in art |
|---|---|---|
| Midnight | `#071A20` | Harbor sky/sea depth, enamel grounds, ink shadows, vignette |
| Deep Teal | `#102B31` | Enamel fields, harbor clouds/mid-water, selected-row bar |
| Dark Wood | `#241B18` | Board frame, corner bracket wood, dark shading |
| Secondary Wood | `#493329` | Frame/bracket bevels and wood grain |
| Parchment Shadow | `#8F7C5B` | Parchment edges, stains, foxing, cartography under-tones |
| Parchment Base | `#D8C8A4` | Paper body (measured centre ≈ `#D8C9A8`), card grounds |
| Parchment Highlight | `#E7D9B9` | Ivory logo fill, foam crests, paper light, specimen highlights |
| Main Ink | `#29221B` | Logo keyline, menu labels, outlines, dark type |
| Muted Ink | `#5B4C38` | Cartography ink, stamps, captions, secondary type |
| Aged Gold | `#9A702F` | Brass fillets, ornament linework, route line, deep gold shading |
| Light Antique Gold | `#D6B36C` | Selected button text/border, brass highlights, star facets |
| Warm Amber | `#C8783E` | Jewel centers, warm wax shading, small accents |
| Cool Moon Teal | `#668B95` | Moon glow, wave and sea glints, enamel rim light, footer text |

**Gold restraint:** on the final `TitleScreenMockup_16x9.png`, a warm-metal mask
(hue 18–56°, saturation > 0.25, value > 0.35, G/R < 0.895) measures **5.08%** of
pixels (`ParchmentCloseup` 4.63%, `LoadingScreenMockup` 5.11%); a stricter
saturated-gold mask (saturation > 0.38) is only **2.4–2.9%**. Gold/brass lives in
the frame fillets, corner brackets, ornaments, route line and selected row; large
surfaces stay parchment, dark wood, or teal.

---

## 3. Sources & licences

### Artwork
- **All PNGs are original, code-generated artwork** (`tools/gen_menu_art.py`),
  including the illustrated wordmark, compass/wave emblem, parchment, cartography,
  ornaments, and composed scenes. No third-party textures, brushes, photographs,
  AI image generators, or commercial-game assets were used.
- No Sea of Thieves assets, logos, skull/emblem motifs, map art, or trade dress
  were copied. Shared pirate-genre cues are limited to generic cartographic
  conventions (compass rose, rhumb lines, coastline hatching, coordinate stamps,
  an original tiny ship silhouette) and a framed-chart composition.
- Programs/fonts used for the baked mockups only: Pillow, NumPy, OpenCV. Live UI
  strings are not baked except as clearly labelled static mockup samples.

### Fonts (bundled under `assets/menu/fonts/`)
Downloaded as variable TTFs from the Google Fonts GitHub repository
(`https://raw.githubusercontent.com/google/fonts/main/ofl/...`) on 2026-12-21.
All three are licensed under the **SIL Open Font License, Version 1.1**; the
original `OFL.txt` for each is bundled unmodified beside the TTF.

| Local file | Upstream path | Copyright / licence file | Role |
|---|---|---|---|
| `assets/menu/fonts/Cinzel.ttf` | `ofl/cinzel/Cinzel[wght].ttf` | © 2020 The Cinzel Project Authors — `OFL_Cinzel.txt` | Base glyph proportions for the illustrated wordmark; specimen display column. |
| `assets/menu/fonts/CormorantGaramond.ttf` | `ofl/cormorantgaramond/CormorantGaramond[wght].ttf` | © 2015 the Cormorant Project Authors — `OFL_CormorantGaramond.txt` | Mockup menu labels, recommended live-UI Garamond candidate; specimen. |
| `assets/menu/fonts/EBGaramond.ttf` | `ofl/ebgaramond/EBGaramond[wght].ttf` | © 2017 The EB Garamond Project Authors — `OFL_EBGaramond.txt` | Subtitle, captions, footer, cartography labels, specimen meta/notes. |

Weights instantiated: Cinzel **Bold**; Cormorant Garamond **SemiBold**;
EB Garamond **SemiBold** / **Medium**. The wordmark is a raster PNG with custom
vector modifications (elongated wave-crest T crossbars, brass rivets, wave swash
ligature, faceted compass-star separator), so no font is needed at runtime for
the logotype. Live UI uses `Enum.Font.Garamond` per the brief.

---

## 4. Typography guidance

- **Wordmark:** `TEMPEST_TIDE_Logo.png` — transparent RGBA; never recreate with live text.
- **Live UI target:** Roblox `Enum.Font.Garamond` (the Cormorant/EB Garamond
  specimens are visual proxies used for the static approval mockup).
- **Recommended live sizes (1920×1080 reference):** menu labels 33 px, tracking
  +3.6 px, all caps; subtitle 21 px tracking +6.2 px; footer 17 px tracking +4.2 px;
  loading caption 25 px tracking +4.0 px; tip 21 px.
- **Selected row:** light antique gold `#D6B36C` on midnight/deep-teal bar
  (`#102B31 → #071A20` vertical gradient, ≥ 92% opaque) with a 2 px `#D6B36C`
  border; unselected rows: main ink `#29221B` directly on the calm parchment
  centre with small aged-gold diamond markers.
- **Mobile:** specimen shows labels at 27 px tracking +2.4 px with a 42 px-tall
  selected bar. At 720p/phone scale, scale the whole menu group with `UIScale`
  rather than reducing below 22 px; the emblem/wordmark remain raster and crisp.
- **Specimen:** `FontSpecimen.png` compares Cinzel (display), Cormorant Garamond
  (recommended live UI) and EB Garamond (alternate/captions) at desktop 34 px and
  mobile 27 px with selected/unselected menu samples.

---

## 5. Composition & hand-off spec (1920×1080 reference)

`ParchmentCloseup.png` and `TitleScreenMockup_16x9.png` share identical board
geometry so the 2D backdrop and the 3D board close-up can match.

### Board geometry
| Element | Rect / value | Notes |
|---|---|---|
| Outer frame (rounded r≈16) | `x 348–1572`, `y 68–1004` → **1224×936** | Centered at `(960, 536)`; 63.75% of screen width, 86.7% height. |
| Inner parchment opening | `x 384–1536`, `y 104–968` → **1152×864** | Exact 4:3; maps `ParchmentBase.png` / `CartographyOverlay.png` (2048×1536) at exactly **0.5625×**. |
| Frame band | 36 px | Dark wood with ink keylines, 5.5 px outer brass fillet, ~4.6 px inner brass lip, 8 diamond studs; 4 corner brackets 260×260 px (`FrameOrnament.png` flips). |
| Backdrop | 1920×1080 | Procedural moonlit harbor: midnight/deep-teal sky, moon at right margin (~`x 1705, y 171`), sea stacks, sea glints, dark-wood dock/mooring post in foreground, baked + asset vignette. |

### Foreground layout (shared logo/emblem)
| Element | Position (1920×1080) | Size |
|---|---|---|
| Emblem | top-left `(908, 132)`, center `(960, 184)` | 104×104 px |
| Wordmark | top-left `(546, 242)`, center `(960, 303)` | 828×122 px (43.1% of screen width, 71.9% of inner board; verified legible down to 461 px = 40% of inner board width) |
| Active-preview typography (title/loading only) | subtitle center `y 385`; divider 486×35 at `y 409`; selected bar `x 736–1184, y 474–532`; selector 318×35 at `y 535`; rows centered at `y 503 / 592 / 660 / 728`; footer center `y 1045` | See `TitleScreenMockup_16x9.png` |

- `ParchmentCloseup.png` (Stage 1 backdrop) contains **only** harbor + framed
  board + parchment + cartography overlay + emblem + wordmark + vignette. No
  subtitle, menu text, or caption is baked, leaving the lower/central route area
  (inner `y ≈ 800–930` in screen space, route arc `y ≈ 820–860`) quiet for live UI.
- `TitleScreenMockup_16x9.png` adds the subtitle, gold divider, selected bar +
  selector, sample menu labels, and footer to demonstrate the approved look.
- `LoadingScreenMockup_16x9.png` demonstrates the loading state over
  `ParchmentCloseup`: subtitle + divider, `LoadingSeal` at 152 px centered
  `(960, 742)` inside a 96 px-radius progress ring (64% arc), caption
  `CHARTING THE STRAIT · 64%` at `y 858`, tip at `y 890` on a soft parchment wash.

### Notes for 3D board agent (`MenuScene3D`)
- Match the board silhouette to the table above: face-on/close-up board centered
  at ~64% screen width and ~87% height, 4:3 face, with the camera aimed at the
  board centre so the wordmark occupies the upper-center band (`y 22–34%`) and
  the route/loading zone (`y 60–86%`) stays uncluttered.
- Use `ParchmentBase` + `CartographyOverlay` (or the closeup atlas) on the board
  face; the overlay is registered 1:1 to the paper. Frame wood should read
  `#241B18 → #493329` with antique-brass fillets (`#9A702F → #D6B36C`), matching
  `FrameOrnament.png` at the corners.
- Keep the board lighting warm from upper-left, with cool moon teal rim light
  from the upper-right; avoid blowing out parchment highlights (`#E7D9B9`) so
  dark-ink labels keep ≥ 7:1 contrast.

### Notes for UI agent (`MenuUI`)
- Menu labels in the mockup are centered at `x 960`; selected bar 448×58 px
  rounded r=11 with gold text, unselected rows in `#29221B` with 33 px Cormorant
  Garamond SemiBold-style caps (+3.6 tracking). Use live `Enum.Font.Garamond`.
- `ButtonDivider.png` sits at 486–520 px wide under the subtitle; `ButtonSelectionMarker.png`
  at ~318 px wide directly beneath the selected row (or mid-edge if using a
  horizontal row layout). `menu_route_line`, `menu_compass_marker`,
  `menu_loading_seal` are available for loading/map UI accents; `menu_vignette`
  can be layered over any stage if not already baked (do not double it heavily).

---

## 6. Visual QA notes (what was checked & fixed)

All outputs were rendered and visually inspected from the generated PNGs, then
re-rendered after fixes.

1. **Wordmark (`TEMPEST_TIDE_Logo.png`)**
   - Replaced the stock T crossbars with original elongated, upturned
     wave-crest terminals + brass diamond rivets; removed leftover stock T-serif
     remnants behind the custom bars.
   - Added the rolling brass wave swash linking both words, the hairline echo,
     and the faceted 8-point compass-star separator (amber-jewel boss) sized to
     cap height.
   - Iterated ink outline / brass rim / ivory fill so the mark reads on parchment
     and on dark backgrounds; test renders confirmed legibility at 768 px and at
     461 px width (40% of the 1152 px inner board).
2. **Emblem (`Emblem.png`)**
   - First pass read as beige "horns"; rebuilt the lower section as moon-teal
     swells with ivory-gold foam bands and ivory foam curl crests. Checked that it
     reads as storm-compass + wave-crest at ~100 px without copying any skull motif.
3. **Parchment (`ParchmentBase.png`)**
   - Layered procedural macro/medium/fine fibers, foxing, water stains with tide
     rims, creases, laid-paper ribbing and baked margin hints; measured centre
     tone ≈ `(216.5, 201.7, 167.8)` ≈ `#D8C8A4`, darkening toward `#8F7C5B` at
     edges. Kept the central 60% clean and calm for logo/menu.
4. **Cartography (`CartographyOverlay.png`)**
   - Moved "THE LANTERN KEYS" and a small islet after spotting collisions with
     the logo and menu divider in the first composition; removed a redundant
     secondary top-right wind rose that sat behind "TIDE". Verified the overlay
     composited over parchment before re-rendering scenes.
5. **Frame & compositions (`TitleScreenMockup_16x9.png`, `ParchmentCloseup.png`, `LoadingScreenMockup_16x9.png`)**
   - Added continuous brass outer fillets, inner lip trim and diamond studs to the
     dark-wood frame after the first pass read too plain; corner brackets aligned
     to the outer 348/68/1572/1004 rect.
   - Moved the loading caption off raw cartography with a soft parchment wash;
     merged progress into the caption so no gold text collides with the seal.
   - Moon dimmed/textured and shifted into the right margin; harbor silhouettes
     (headland, sea stacks with arch, dock, rope-wrapped post) kept in margins so
     the board remains the hero.
   - Gold/accent check on the final title mockup: warm-metal mask **5.08%**
     (see §2), selected row is gold-on-dark, unselected labels are dark ink on
     parchment, and gold is never used as a large fill.
6. **Font specimen (`FontSpecimen.png`)**
   - Widened mobile row spacing after the 27 px samples initially crowded; all
     three candidates compared at desktop 34 px / mobile 27 px with selected pill
     and unselected rows; OFL attribution + local paths included in the sheet.
7. **Sizes:** every PNG is under 4 MB; `ParchmentBase.png` is the largest at
   3.56 MB; the three 1920-wide composites are 2.5–2.6 MB.

---

## 7. Upload log & regeneration

### Upload log (Open Cloud Assets API)
- Endpoint: `POST https://apis.roblox.com/assets/v1/assets` (via Studio MCP
  `open_cloud_invoke`), multipart field `fileContent`, `assetType: "Image"`,
  creator `userId: "2891065471"`, scopes `asset:read`, `asset:write`.
- Polled each returned operation with `GET /assets/v1/operations/{operationId}`.
- **12 / 12 runtime assets uploaded; final re-poll: all `Active`, `Approved`.**
  One earlier `menu_cartography` revision (`87067760412055`) was superseded by
  the final composition-safe revision **`135588941066844`** after the label/islet
  placement fix; use the ID in `_asset_ids_menu.json` / the table above.
- **Transient failures (resolved):** the first two uploads of `menu_logo` and
  `menu_parchment_base` returned *"No Roblox Studio instances are connected"* on a
  cold MCP connection; retried successfully with the same tool and files.
  No unresolved upload failures.
- Open Cloud asset IDs are numeric; in Studio use `rbxassetid://<asset_id>`.
  `_asset_ids_menu.json` additionally stores display names, operation IDs,
  dimensions, alpha extents, byte sizes, SHA-256 hashes, and usage notes.

### Regenerating artwork
```bash
# all generators / individual keys:
python tools/gen_menu_art.py --only logo,emblem,parchment,cartography,route,marker,seal,divider,selector,frame,vignette,closeup,title,loading,specimen
# or simply:
python tools/gen_menu_art.py
# rebuild manifest from assets + known upload IDs:
python tools/build_menu_manifest.py
# re-upload (bash helper calling Studio MCP open_cloud_invoke):
bash tools/upload_menu_assets.sh <studio_id> "menu_logo|TEMPEST_TIDE_Logo.png|TempestTide_Menu_Logo|description"
```
Generator keys map to files as: `logo→TEMPEST_TIDE_Logo.png`, `emblem→Emblem.png`,
`parchment→ParchmentBase.png`, `cartography→CartographyOverlay.png`,
`route→RouteLine.png`, `marker→CompassMarker.png`, `seal→LoadingSeal.png`,
`divider→ButtonDivider.png`, `selector→ButtonSelectionMarker.png`,
`frame→FrameOrnament.png`, `vignette→Vignette.png`,
`closeup→ParchmentCloseup.png`, `title→TitleScreenMockup_16x9.png`,
`loading→LoadingScreenMockup_16x9.png`, `specimen→FontSpecimen.png`.

Files owned by this package: `assets/menu/**`, `assets/menu/fonts/**`,
`tools/gen_menu_art.py`, `tools/upload_menu_assets.sh`,
`tools/build_menu_manifest.py`, `_asset_ids_menu.json`, `docs/MENU_ASSETS.md`.
