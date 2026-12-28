# Aquarium collectible decor: authored source-only replacement pack

Four original stylized low-poly families for existing aquarium plot decoration IDs. Actual source GLBs are in `models/<key>/`, with editable near Blender masters. Both variants have independently clean reimported material-separated geometry; coral branches and leaf roots were additionally corrected to exact shared quarter-sampled parent centerlines in both LODs after visual inspection; every imported mesh leaf is below 20,000 triangles. No Roblox asset IDs, native import, game UI/economy, new interaction, or publication is included. Existing model IDs are preserved. ViewingBench is visual decoration, not a Seat; GlowLamp contains real material emission but no fabricated PointLight. Native display and collision/LOD activation must wait for private import verification.

| Existing model ID | Near triangles | LOD1 triangles | Actual maximum leaf | Actual near horizontal vertex radius (studs) |
|---|---:|---:|---:|---:|
| Decor_GlowLamp | 2,124 | 1,080 | 660 | 0.606 |
| Decor_ReefCoral | 4,290 | 1,524 | 1,428 | 0.777 |
| Decor_RiverPlant | 3,514 | 1,804 | 790 | 0.871 |
| Decor_ViewingBench | 2,004 | 1,032 | 696 | 0.941 |

Artist convention Blender +Y is forward, +Z up, maps to Roblox -Z forward/+Y up; all geometry has true base Y=-.020 relative source socket. Source actual decoration socket is room Y=.12, actual room floor top .10. Material geometry and root transformations deliberately leave the nominal central source marker unchanged. A neutral render floor/lights are studio presentation only, never exported.

## Verified source fit and required preactivation correction

Actual current source layout sweep: 57,057 assertions, 36 legitimate progression states × six plots, 1,512 continuous visitor routes and 19,248 route segments. All four near/LOD model vertex envelopes checked across all 24 sockets, six plots, four cardinal yaw choices: 4,608 cases. 4,224 safe on current source; only 384 are affected by two existing documented route-adjacent sockets. **Before production activation, preserve those socket IDs and move only `Decor_ReefWing_04` to room-local (-7.5,.12,0) and `Decor_BrineGallery_03` to room-local (+7.5,.12,0)**. These exact proposed corrected locations produce 4,608/4,608 positive geometry clearance (min native solid gap .1923, continuous route reserve1.4595 after actual .90 capsule, nearest prop pair 1.119 studs apart). These changes are NOT applied here. Revalidate source after owner merges them.

Actual proofs: `ACTUAL_DECOR_REIMPORT_GEOMETRY.json`, `ACTUAL_DECOR_SOCKET_SOURCE_PROOF.json`, `ACTUAL_DECOR_FULL_SOCKET_FIT.json`; actual independent `ACTUAL_DECOR_ORGANIC_ATTACHMENT_PROOF.json` verifies triangles physically overlap across 31/31 coral islands and 19/19 plant islands in both LODs, all root-connected, no floating branches or leaves. `source/build_aquarium_decor.py` is full reproducible artist script, `source/verify_geometry_only.py` independent clean GLB verifier, `source/verify_decor_socket_fit.py` exact actual geometry-vs-source clearance proof, `source/verify_render_aquarium_decor.py` authentic near/LOD material renders. `source/finalize_decor_handoff.py` fails closed on missing/stale binary/render, labels actual source-only contact, and emits `WorldArtBounds_replacement_fragment.luau` as proposal, NOT a production edit. No live activation until exact canonical native MeshPart/asset receipt is supplied. Do not copy or overwrite old source GLBs blindly; stage these as a new versioned checkpoint with provenance.
