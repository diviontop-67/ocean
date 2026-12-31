# Private HUD atlas preview

Production uses verified static images, or the existing native icon fallback. The nine large Studio-only raster data modules are kept under ServerScriptService.OverhaulWorldServer, not in the live client's OverhaulUI folder. The small HudAtlasManifest stays shared. There is no remote or runtime script for transferring these pages.

To test the optional dynamic raster in Studio, save an unpublished, source-synced test place as XML. Make a separate QA copy from the repository root:

```sh
python tools/prepare_private_hud_raster_place.py local-test.rbxlx local-test.private-hud-qa.rbxlx
```

Open **only the new copy** locally. Set the existing private QA opt-ins (Workspace.TT_SubmarineQA and StarterPlayer.StarterPlayerScripts.SubmarineClient.TT_AllowLocalHudRasterQA) before Play. The helper does not set those flags, start Studio or publish. Never publish the QA copy. The ordinary source checkout and original place keep the live layout.
