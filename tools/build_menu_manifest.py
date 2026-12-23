#!/usr/bin/env python3
"""Build _asset_ids_menu.json from the generated PNGs and uploaded Open Cloud asset IDs."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MENU = ROOT / "assets" / "menu"

UPLOADS = {
    "menu_logo": ("TEMPEST_TIDE_Logo.png", "TempestTide_Menu_Logo", 110797450212148,
                  "2bf573d9-1e02-43ff-b825-1e5745051f19",
                  "Title/loading wordmark; draw at 35-45% of screen width (828 px in 1920 mockup)."),
    "menu_emblem": ("Emblem.png", "TempestTide_Menu_Emblem", 81349252620332,
                    "8d939b4c-9f19-492f-b663-5cbf3dd4b4fa",
                    "Storm-compass/wave medallion; 104 px above the wordmark in the 1920 mockup / closeup backdrop."),
    "menu_parchment_base": ("ParchmentBase.png", "TempestTide_Menu_ParchmentBase", 137376814251987,
                            "c17eac5f-acb4-4715-921f-f256fe3962b8",
                            "Opaque paper texture for the 3D board face or 2D board image (4:3)."),
    "menu_cartography": ("CartographyOverlay.png", "TempestTide_Menu_Cartography", 135588941066844,
                         "4ef69ad1-8726-4d37-b6c9-8d1b8edadf1f",
                         "Transparent 4:3 overlay registered 1:1 to ParchmentBase (coastlines, compass, route, stamps)."),
    "menu_route_line": ("RouteLine.png", "TempestTide_Menu_RouteLine", 96387652287381,
                        "f6a41460-d530-437a-a2c2-e7e7a888a2c1",
                        "Optional animated/route overlay for loading screen or map; transparent, 4:1."),
    "menu_compass_marker": ("CompassMarker.png", "TempestTide_Menu_CompassMarker", 126786761400103,
                            "44492262-91cf-4f30-a080-d65c198c626c",
                            "Map position/progress marker; brass needle on transparent background."),
    "menu_loading_seal": ("LoadingSeal.png", "TempestTide_Menu_LoadingSeal", 74440546210977,
                          "7becccdf-5624-416e-b4f4-2b43c3f24396",
                          "Loading progress ornament; rotate or overlay an arc on its engraved tick ring."),
    "menu_button_divider": ("ButtonDivider.png", "TempestTide_Menu_ButtonDivider", 111503309309725,
                            "e9026ce5-75bf-4dac-8f4d-159decc81a10",
                            "Divider under subtitle / above menu groups; transparent, 14.2:1."),
    "menu_button_selection": ("ButtonSelectionMarker.png", "TempestTide_Menu_ButtonSelection", 139625767560010,
                              "dbb4bc84-757e-42d8-af80-f1335da45720",
                              "Selected-row underline ornament; draw at ~318 px wide under the active button."),
    "menu_frame_ornament": ("FrameOrnament.png", "TempestTide_Menu_FrameOrnament", 118284378694540,
                            "f0ceae2b-c6e0-48c7-850b-b272eb4a74c2",
                            "Top-left carved wood/brass corner bracket; flip H/V for the other three board corners."),
    "menu_closeup_bg": ("ParchmentCloseup.png", "TempestTide_Menu_CloseupBG", 138968854402058,
                        "36a0eae2-9956-49f5-a086-0ca99ee62151",
                        "Stage 1 loading backdrop (1920x1080): centered framed board, wordmark upper-center, quiet lower route area."),
    "menu_vignette": ("Vignette.png", "TempestTide_Menu_Vignette", 127939668536484,
                      "14d5ee9b-2979-4f9b-8be8-39aaa69abaf6",
                      "Optional full-screen edge vignette (transparent centre) for loading/close-up stages."),
}

REFERENCE_ONLY = {
    "title_mockup": ("TitleScreenMockup_16x9.png",
                     "Visual approval reference for UI/3D agents; not a runtime asset (build live UI over the 3D board or closeup backdrop)."),
    "loading_mockup": ("LoadingScreenMockup_16x9.png",
                       "Loading-state preview showing LoadingSeal, progress ring, caption and tip over ParchmentCloseup; not a runtime asset."),
    "font_specimen": ("FontSpecimen.png",
                      "Typography comparison sheet for Cinzel, Cormorant Garamond and EB Garamond; not a runtime asset."),
}

PALETTE = {
    "midnight": "#071A20",
    "deep_teal": "#102B31",
    "dark_wood": "#241B18",
    "secondary_wood": "#493329",
    "parchment_shadow": "#8F7C5B",
    "parchment_base": "#D8C8A4",
    "parchment_highlight": "#E7D9B9",
    "main_ink": "#29221B",
    "muted_ink": "#5B4C38",
    "aged_gold": "#9A702F",
    "light_gold": "#D6B36C",
    "warm_amber": "#C8783E",
    "moon_teal": "#668B95",
}


def describe(path: Path) -> dict:
    with Image.open(path) as im:
        w, h = im.size
        mode = im.mode
        has_alpha = "A" in im.getbands()
        alpha_min = alpha_max = None
        if has_alpha:
            alpha = im.getchannel("A")
            alpha_min, alpha_max = alpha.getextrema()
    data = path.read_bytes()
    return {
        "file": str(path.relative_to(ROOT)).replace("\\", "/"),
        "width": w,
        "height": h,
        "aspect": f"{w}:{h}",
        "mode": mode,
        "has_alpha": has_alpha,
        "alpha_range": [alpha_min, alpha_max] if has_alpha else None,
        "transparency": ("transparent background" if has_alpha and alpha_min == 0 else
                         "opaque" if not has_alpha or alpha_min == 255 else "semi-transparent overlay"),
        "file_size_bytes": len(data),
        "file_size_mb": round(len(data) / 1_000_000, 2),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def main():
    assets = {}
    keys = {}
    for key, (fname, display, asset_id, op, use) in UPLOADS.items():
        meta = describe(MENU / fname)
        assets[key] = {
            "asset_id": asset_id,
            "rbx_asset_id": f"rbxassetid://{asset_id}",
            "display_name": display,
            "operation_id": op,
            "state": "Active",
            "moderation": "Approved",
            "upload_status": "ok",
            "runtime_use": use,
            **meta,
        }
        keys[key] = asset_id
    refs = {}
    for key, (fname, note) in REFERENCE_ONLY.items():
        refs[key] = {"uploaded": False, "note": note, **describe(MENU / fname)}
    manifest = {
        "project": "TEMPEST TIDE",
        "sheet": "Menu art & loading/title composition",
        "generated_by": "tools/gen_menu_art.py",
        "uploaded_with": "Roblox Open Cloud Assets API via Studio MCP",
        "creator_user_id": "2891065471",
        "uploaded_date": "2026-12-22",
        "palette_tokens": PALETTE,
        "keys": keys,
        "assets": assets,
        "reference_only": refs,
        "upload_failures": [],
    }
    out = ROOT / "records" / "asset_ids" / "_asset_ids_menu.json"
    out.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out} with {len(assets)} uploaded keys + {len(refs)} reference-only entries")


if __name__ == "__main__":
    main()
