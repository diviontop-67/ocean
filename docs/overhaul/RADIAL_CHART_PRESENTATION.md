# Radial navigation presentation and native UI corrections

## Actual geography and route ownership

The chart has the same horizontal extents, half-disc shape, floor, salinity gate and land collision footprint as WorldConfig. Its three southern freshwater habitat bands are Sunlit Shelf, Rootmaze and Deep Grotto; the shallow approach is navigable water, not an invented fourth creature habitat. Saltglass is still a real separate gated cove. Six plot and dock placements, actual public landmarks, permitted survey markers and exact current-frame water/depth certification remain authoritative.

* Full chart: four true nested circular fills clipped to the actual southern semicircle, with true north apron / salt rectangles. The immutable shape contract is checked against the canonical point and interval geometry; a changed/nonconforming shape falls back to conservative shared footprint strips. The original island outline, collision land union, canonical gate wall spans and actual public terrain remain separate layers. A void is not water; no boss/fish private coordinates are charted.
* Circular HUD minimap: conservative canonical footprint strips intersect the actual local disc; neutral dial outside the water, exact source contours and accepted coarse sonar returns only. It uses the original bounded 112 span pool, with adaptive strip count in complex views. Actual preview dense sweep verifies all accepted fills and stable pool size.
* Waypoint: click/tap, gamepad cursor and clear use the unchanged local interaction. Exact X/Z and CoreUI-safe input transform, canonical level full-yaw hull, actual floor/pressure/surface/depth, land, gate aperture and water certificates are checked. An invalid click never clears the previously accepted pin. The UI draws only the route owner's bounded certified Path, not a line inferred from a pin. Temporarily unavailable guidance preserves the pin without showing a fictitious path. This is manual navigation, not motion/teleport authority.

## Native QA findings corrected in the successor

Two defects were discovered during the real prior private Studio play session, not during a raster mock. The old QA place/package was not hot-edited.

1. **Minimap tap ignored:** the visible MapMini root was Interactable=false, so native GuiState was NonInteractable even though its descendant ExpandMap had Active=true and Interactable=true. The root and direct Hit now enable Interactable only while their accepted navigation surface is actually visible and available. Decorative descendants remain noninteractive. The headless callback fixture now checks effective ancestor interactability, not only direct signal activation; hidden/stale input does not open a chart.
2. **Board objective opens Build:** the visible BOARD YOUR SUB objective near the real aquarium contractor previously reused whatever generic contextual Primary action was enabled. Board now routes only to actual admitted Board, an explicitly unavailable fitted gear dealer, or the actual boarding marker. Normal Talk remains a distinct context. Return, Exhibit, Collect and Upgrade objectives likewise allow only their own actual destination/action. The production GUI callback regression covers the unrelated contractor, real separate Talk, gear route and admitted Board.

## Mobile and compact desktop direction

The mobile safe-area survival group and circular map move to 3 px inside their respective safe corners; this does not override Roblox device insets. Roll moves beside the movement thumb, rise/dive by the look thumb, scan/ability separate from the full-size Capture and direct attack slot controls. Desktop HUD action geometry remains unchanged. All 44 px minimum actions, actual joystick/skill/input routes and disabled empty gear semantics remain intact. Desktop Expedition Cargo uses a centered compact scrolling panel with picture-first passive specimen cards, real capacity meters and concise count/mass; landscape mobile cargo panel sizing is unchanged. Existing permanent Index/Animals/Visit gallery is unchanged. No new gameplay systems or remote authority.

## Verification

Dedicated source-backed checks: radial projection inverse and dense footprint paint parity, real land/void/certification/full-hull placement, accepted event disks and certified route display; full chart native-shaped widget interaction and label geometry over 17 viewports; circular minimap fixed pool and effective input ancestry; pure layout and full production GUI callback fixtures. Source-backed rasters are explicitly offline, not claims of new native Studio renders.
