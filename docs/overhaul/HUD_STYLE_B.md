# Approved Style B — premium simulator HUD

This is the chosen isolated visual successor of `334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56`. Source-only; no external assets, live IDs, user settings changes or publishing. The source layout and original atlas art have an offline proof, not a native Studio screenshot.

## Actual UI and behavior

- Desktop exploration 1366×768: raised transparent three-row survival/cargo status, existing minimap, distinct horizontal equal sized direct ATTACK 1/2, R scan, Q deploy/retract and level action. Existing accepted skill only, no duplicate Attack/weapon selector or fake resource/region display.
- Landscape touch 844×390 with compact 640/720 fallback: original approved large two direct ATTACK controls, actual aim/move sticks, contextual net, roll/rise/dive, no left rail/overflow/logo. Real disabled/held/cooldown states remain; actual hardware touch and multi-touch require native playtest.
- Compact cargo remains real accepted inventory/specimen art, counts and kg. Capture uses existing actual accepted stage, one fish marker and completion %, existing hold/release/cancel. No authority, mechanics, content, pricing, motion, audio or world changes. Garage, other existing screens and prior 40 approved collection/menu glyphs are preserved.

## Source art and native image lifecycle

`assets/ui/hud_style_b` is add-only: two 680×544 RGBA atlases (38 source-keyed 128×128 cells (36 distinct art designs and two intentional aliases) separated by four transparent pixels), 38 original editable SVG sources, and exact manifest. These are antialiased, locally rendered original art from approved instance/silhouette references; Dock and Attack were separately redesigned from original authored SVGs. Atlas bytes and crop hashes are validated. No public/Roblox asset IDs are assigned. Native HUD geometry remains the real fail-open fallback.

`HudRasterPreview` renders noninteractive local ImageLabels in the *existing* native glyph containers. Same source positions, visible bounds, aspect, enabled/disabled and action callbacks. Nothing replaces a button or makes it actionable. Original fallback node visibility is retained until actual `IsLoaded`, and restored on source loss, timeout, teardown or exceptions. One ScreenGui scope and no more than 64 desired/bound glyphs. One slow source discovery tick per 1.3 s, no pixel changes per frame, no external requests on the default absent-source path.

The production static option is intentionally unavailable until an authorized private import. After explicit asset approval, a trusted importer may add exact ImageLabel holders to `ReplicatedStorage.TempestTide.V12.Templates.HudAtlases` (use the existing actual Templates root). Holder names `HudAtlas1`, `HudAtlas2` must be unique. Their `Image` is the genuine authorized `rbxassetid://…`; attributes `TT_VerifiedHudAtlas=true`, `TT_HudAtlasPNG_SHA256` exact manifest PNG hash, `TT_HudAtlasWidth=680`, `TT_HudAtlasHeight=544`. This is importer attestation, not client verification of a remote asset's bytes. Missing, incorrect, duplicate, withdrawn or unloaded sources preserve built-in art. No asset URI is invented or bound here.

**Private local Studio QA only:** in an existing isolated QA session, and only if the owner has approved use, set the actual mapped SubmarineClient LocalScript attribute `TT_AllowLocalHudRasterQA=true` before play. The existing server-approved QA mode and `RunService:IsClient()/IsStudio()` must also hold. No settings are changed automatically. `EncodingService` Base64/Zstd and SHA256 verifies exact compressed data and decoded RGBA before allocating at most two EditableImages (raw 2,959,360 bytes), each written once. `Content.fromObject` and `ImageLabel.ImageContent` are attempted inside guarded API calls. On missing native API/permissions/memory or loading failure, the original native art remains; no retry loop or external upload. Studio actual graphics behavior is **not yet verified**; if unsupported, leave off and use authorized private static import later. Do not enable Studio Mesh/Image APIs or external asset publication without explicit permission.

Official native API references: [EditableImage](https://create.roblox.com/docs/reference/engine/classes/EditableImage), [ImageLabel](https://create.roblox.com/docs/reference/engine/classes/ImageLabel), [EncodingService](https://create.roblox.com/docs/reference/engine/classes/EncodingService). The source harness tests actual Zstd/hash integrity with Lune and native-shaped mocks; these do not certify Roblox graphics, actual loaded asset state or device latency.

## Reproducible source proof

Run the existing `tools/validate.sh` with pinned Lune/Luau-LSP. For genuine Controller source snapshots, from repo root:

```sh
TT_UI_FIXTURE_DIR=/tmp/tempest-style-b lune run tools/overhaul_ui_fixture/render_fixture.luau
TT_UI_FIXTURE_DIR=/tmp/tempest-style-b TT_HUD_HIDPI_DIR=/tmp/tempest-style-b/frames python tools/overhaul_ui_fixture/render_style_b_fixture.py
```

Preview renderer reads actual exported UI tree, exact art keys and tracked PNG bytes; 3× supersampling then Lanczos output, installed approximate font and illustrative water clearly marked NOT STUDIO. It is not a native screenshot or a claim that actual Roblox assets loaded. Before advertising native HD, verify actual Studio private QA at desktop/mobile landscape, valid HUD states, source disappearance/rebound, no UI blanking, actual both attack inputs/capture and one/few atlas allocations at most.
