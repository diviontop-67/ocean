# Unified aquarium interior architecture — actual source assets

This original editable/GLB kit covers exactly 207 independent visible piece IDs from the reviewed 884-piece unified 68 × 70 plot-local design:
- 32 foundations and 128 individual floor panels. The existing 30 Starter Hall placements and 16 actual historical near/far assets remain unchanged; 130 new placements use 55 dimension-exact reusable source templates (110 new GLBs).
- 32 individually purchased ceiling fixtures using six distinct sculptural marine families (paired flowing wave bands, coral bloom, opposing kelp leaves, leaf-cluster canopy, faceted violet halo, and elongated concentric cyan halo), exact roof-midpoint mount positions.
- 15 individually purchased service and sign pieces: three build-counter components, four reception/register components, two dynamic-owner badge art components, six enlarged high-contrast colorful self-standing gallery information plaques, with actual bold solid glyph mesh and distinct habitat icon. No additional invisible/free permanent architecture or whole-room purchase is implied.

All 76 new reusable source model families (76 editable compressed Blender masters, 152 raw near/far GLBs) are original solid-color architecture, no external textures. Reusing an identical physical template does not own a second placement. Each PieceId, local origin, dependencies, raw-source hash and LOD mapping is explicit in the two binding candidates. Nothing has a Roblox native asset ID or an authoritative price. No gameplay/source/native activation, collision policy, profile, economy or publication is implemented here.

## Exact source and fit

- Floor: reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json; actual raw geometry reports/UNIFIED_FLOOR_ACTUAL_GEOMETRY_PROOF.json.
- Fixtures: reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json; actual fresh-import geometry and fit reports/UNIFIED_INTERIOR_FIXTURES_ACTUAL_PROOF.json.
- Ceiling mount follows the architecture owner's analytic roof equation. reports/UNIFIED_LIGHT_ACTUAL_SHELL_FIT.json checks actual authored roof and overhead frame triangles, exact shell source SHA, all 64 near/far mount placements. Re-run on refreshed final shell before delivery. The tiny central top contact is intentional; the rest of the actual compact housing clears the roof.
- Foundation top .04; purchased finished floor .10, exact contiguous height and geometry. Old entrance threshold ramps retained byte-exact. First private 27-piece structural closure uses bought foundations and the exact bought tiles only; actual remaining support is at the foundation datum rather than faked finished tile. Public 74-piece closure has exact full paid route surface. Every one of 128 tile removals creates its own actual missing finished surface, despite template reuse. Native temporary worksite boundary/public access and authorization must still be implemented separately.
- All geometry is authored plot-local with Blender X = Roblox X, Blender Y = −Roblox Z, Blender Z = Roblox Y. Fixtures use standard positive Roblox Y-axis CFrame yaw; for Blender this is positive Z-axis rotation. Gallery plaques front their actual nearest certified dry routes and occupy already-purchased first-bay foundations, no prerequisite changed. Exact conservative radius and route padding audited; the revised primary plaques are 1.86 × 3.30 studs, and the Apex plaque is physically slim at 1.32 × 3.30 studs to fit the narrow front apron. The large themed graphic and bold name are on the same bought object; actual signed horizontal proof remains at least .2886 stud residual from the padded dry-route envelope and .1783 stud from relevant conservative obstacles. All old plaque and generic luminaire variants were superseded and excluded from current art. The physical bold upright AQUARIUM exterior inscription is part of the separately purchased existing owner-badge frame (actual width 12.6, lower y8.30). The separate owner-name plate remains blank for later dynamic native owner text, never a baked fake owner. Actual final entrance shell triangle mounting, visible exterior glyph and upper entry clearance are verified. No fake ownership, visitor rewards or native screen interactions baked into art.
- The actual curved modern reception body, separate matching rounded worktop, angled compact build console, display and registers occupy existing exact horizontal service envelopes. Their separately paid linked pieces physically attach to correct earlier art. No speculative functional screens.

## Reproduce from the reviewed plan

Use Blender 4.3+ background mode, one or two threads:

    blender -b -t 1 --python source/build_floor_extension.py
    blender -b -t 1 --python source/verify_unified_floor.py
    blender -b -t 1 --python source/build_interior_fixtures.py
    blender -b -t 1 --python source/verify_interior_fixtures.py
    blender -b -t 1 --python source/verify_light_actual_shell_fit.py -- /path/to/exact/shell.blend

The converted lettering uses system DejaVu Sans Condensed Bold; no external font file, asset ID, or hidden runtime dependency is included. The build reads the exact local reviewed plan and prior Starter art as siblings, not an online or protected asset source. Final fixture contact views use actual source GLBs, explicit legible review arrangements and exact source digests. Earlier partial lobby source context render was historical before this service refinement and is excluded from the final transfer allowlist. The full gallery assembly belongs to the architecture/tank integration proof. This is an art-only Blender preview, not a game screenshot or assurance of installed native lighting, storage, safety barriers, collision or purchase logic.
