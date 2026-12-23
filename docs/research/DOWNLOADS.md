# Downloads & Installs — Stylized Roblox Ocean

**Status 2026-12-20.** Nothing below is required to start building — the ocean can be built entirely in the already-installed Roblox Studio. Download only the optional items whose workflow you actually want.

## Already installed / present (no action)

| Item | Version / location | Notes |
|---|---|---|
| Roblox Studio + Studio MCP | place *"Ocean in progress"* (placeId 98704929584390) | Connected and verified; do not install any other Roblox tooling. |
| Blender | **5.3.0** — `C:/Program Files/Blender Foundation/Blender 5.3` | Satisfies Blender 5.2+ requirement of the Blender skills and official MCP server. |
| FFmpeg | **9.1** full build (gyan.dev) | Used by `claude-eyes` frame sheets. |
| Skills in `skills/` | `roblox-suite` (MIT), `roblox-agent` (MIT), `blender-ai-plugin` (MIT) | Cloned; licenses in each folder (see `CREDITS.md`). |
| Local skill `claude-eyes/` | workspace | Video → frame sheets (needs ffmpeg). |

## Optional downloads

| # | What | Version / file | Official link | Why you might want it | Cost / requirements |
|---|---|---|---|---|---|
| 1 | **Material Maker** | 1.8 (release 2026-10-25) · `material_maker_1_8_windows.zip` (~110 MB) | [release page](https://github.com/RodZill4/material-maker/releases/tag/1.8) · [direct Windows zip](https://github.com/RodZill4/material-maker/releases/download/1.8/material_maker_1_8_windows.zip) | Author seamless foam, caustic, ripple and colour-band textures offline and export PNG maps for Roblox `SurfaceAppearance`/`MaterialVariant`. MIT license. | Free. Only if you prefer it over Blender/painting for texture maps. |
| 2 | **Blender Lab MCP server** (official) | v1.0.3 (Sep 2026) · add-on `mcp-<version>.zip` + server (`.mcpb`, or `pip`/`uv` from source) | [blender.org/lab/mcp-server](https://www.blender.org/lab/mcp-server/) · [source & releases](https://projects.blender.org/lab/blender_mcp) · [v1.0.3](https://projects.blender.org/lab/blender_mcp/releases/tag/v1.0.3) | Lets the agent drive your installed Blender 5.3 directly (with `skills/blender-ai-plugin`). | Free. Needs Blender 5.2+ (have 5.3) and Python 3.10+ for the server process. **Security:** lets an LLM run arbitrary Python inside Blender with your user permissions — keep `.blend` backups and enable only while working. |
| 3 | **Unreal Engine 5.9** (optional lookdev only) | released 2026-12-10 | [official download](https://www.unrealengine.com/en-US/download) · [release notes](https://dev.epicgames.com/documentation/unreal-engine/unreal-engine-5-9-release-notes?lang=en-US) · [release announcement](https://forums.unrealengine.com/t/unreal-engine-5-9-released/2880274) | Reference/lookdev only. **Roblox cannot import UE materials or shaders** — only baked textures/meshes via other tools. | Free under Epic Games EULA, but large install via Epic Games Launcher + Epic account. Not needed; `niagara-to-roblox` does **not** unblock with 5.9 (author tested UE 5.8 only, and it has no explicit reuse license). |

## No download needed — settings and verdicts

- **EditableMesh / EditableImage in a published game (no download):** enable **Enable Mesh / Image APIs** in Creator Dashboard ▸ Configure ▸ Settings, or Studio ▸ Experience Settings ▸ Security ▸ Allow Mesh / Image APIs ([EditableMesh docs](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)).
- **Web-search skill:** **do not install one** — the built-in `web_search` tool is already available and no candidate met the maintained + licensed + no-paid-API bar (see `PHASE0_RESEARCH.md` §6).

## Do NOT download

- Any Roblox "executor", modified client, or script executor — not needed for building, and against Roblox Terms.
- `ahujasid/blender-mcp` (unofficial, GPL-3.0) — use the official Blender Lab MCP server instead.
- `yorusd1/yoruskills` (especially `niagara-to-roblox`) — mixed/unstated licenses, UE 5.8-only, requires Visual Studio C++ tools and an existing UE project.
- Lookalike "Roblox MCP" repos or unlicensed MCP servers — use the Studio MCP connection already present.
