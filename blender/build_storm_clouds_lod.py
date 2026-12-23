#!/usr/bin/env python3
"""Low-poly LOD builder for the sculpted storm-cloud modules (Blender 5.3 headless).

Reads the preserved high-res source GLBs in assets/models/ (StormTower,
StormAnvil, StormBillows, StormBase, StormMammatus), collapse-decimates the
already-sculpted closed shells to LOD triangle budgets, re-fits them to the
exact design stud bounds + pivot, rebuilds the seamless box UVs + StormCloud_Mat
material, and exports {Name}_LOD.glb / .fbx into assets/models/lod/.

Run from the project root:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background \
    --factory-startup --python blender/build_storm_clouds_lod.py --
  # optional quick assembly preview render (Cycles CPU, low samples):
  "...blender.exe" --background --factory-startup \
    --python blender/build_storm_clouds_lod.py -- --preview

Nothing outside assets/models/lod/ is written; source GLBs/FBXs and
assets/storm_grey/StormCloud_Albedo.png are only read.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
import time
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

import build_storm_clouds as base  # noqa: E402  (existing generator, reused read-only)

ROOT = base.ROOT
SRC_DIR = base.MODEL_DIR
LOD_DIR = SRC_DIR / "lod"
ALBEDO_PATH = base.ALBEDO_PATH

# LOD triangle budgets (all under the ~5,500 target; Mammatus ~3,000).
LOD_TARGETS = {
    "StormTower": 5400,
    "StormAnvil": 5500,
    "StormBillows": 5200,
    "StormBase": 5500,
    "StormMammatus": 2900,
}

# LOD usage tiers (documented in docs/STORM_CLOUD_LOD.md).
LOD_TIERS = {
    "StormTower": "hero warm-wall core (2.2K-4K tris less than source; near/mid)",
    "StormAnvil": "hero canopy (mid, widest silhouette; near/mid)",
    "StormBillows": "hero lit shoulder (near/mid; duplicate at 0.8x scale)",
    "StormBase": "hero dark base shelf (near/mid, lowest tri density)",
    "StormMammatus": "mid/far hanging pouches; also mobile tier",
}

MODULE_ORDER = base.MODULE_ORDER

# Output variants: same LOD geometry, optionally denser UVs for close/large
# hero placement (MeshParts scaled 3.5-5x). Base variant keeps the original
# names; uv3 divides each UV tile (metres) by 2.8 -> ~2.8x higher UV density.
VARIANTS = {
    "base": dict(out_suffix="_LOD", uv_divisor=1.0, manifest="lod_metrics.json",
                 preview="preview_lod_assembly.png"),
    "uv3": dict(out_suffix="_LOD_UV3", uv_divisor=2.8, manifest="lod_uv3_metrics.json",
                preview="preview_lod_uv3_assembly.png"),
}


def clear_scene():
    base.clear_scene()


def import_glb(path: Path):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    if not meshes:
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"no mesh imported from {path}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def clear_custom_normals(obj):
    me = obj.data
    try:
        if getattr(me, "has_custom_normals", False):
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception as exc:  # pragma: no cover - API fallback
        print(f"[{obj.name}] custom normal clear op failed ({exc}); removing attribute")
    for attr in list(me.attributes):
        if attr.name == "custom_normal":
            me.attributes.remove(attr)
    me.update()


def decimate_to_target(obj, target_tris: int):
    """Collapse-decimate until triangle count <= target_tris."""
    passes = 0
    for _ in range(6):
        cur = base.mesh_tri_count(obj.data)
        if cur <= target_tris:
            break
        ratio = min(1.0, float(target_tris) / float(max(cur, 1)))
        dec = obj.modifiers.new("LODDecimate", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        base.apply_modifier(obj, dec.name)
        passes += 1
    return passes


def mesh_health(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    nonmanifold = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    boundary = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    # Connected components (islands).
    seen = np.zeros(len(bm.verts), dtype=bool)
    islands = 0
    for v in bm.verts:
        if seen[v.index]:
            continue
        islands += 1
        stack = [v]
        seen[v.index] = True
        while stack:
            cur = stack.pop()
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if not seen[o.index]:
                    seen[o.index] = True
                    stack.append(o)
    bm.free()
    # Degenerate triangle count + signed volume.
    mesh.calc_loop_triangles()
    vol = 0.0
    degenerate = 0
    verts = mesh.vertices
    for lt in mesh.loop_triangles:
        a, b, c = (verts[i].co for i in lt.vertices)
        vol += a.dot(b.cross(c)) / 6.0
        if (b - a).cross(c - a).length < 1e-10:
            degenerate += 1
    return dict(
        nonmanifold_edges=int(nonmanifold),
        boundary_edges=int(boundary),
        islands=int(islands),
        degenerate_tris=int(degenerate),
        signed_volume_m3=round(float(vol), 2),
    )


def rebuild_material(obj, material):
    me = obj.data
    me.materials.clear()
    me.materials.append(material)


def export_lod(obj, name: str, out_suffix: str = "_LOD"):
    LOD_DIR.mkdir(parents=True, exist_ok=True)
    obj.name = f"{name}{out_suffix}"
    obj.data.name = f"{name}{out_suffix}_mesh"
    glb_path = LOD_DIR / f"{name}{out_suffix}.glb"
    fbx_path = LOD_DIR / f"{name}{out_suffix}.fbx"

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    fbx_size = 0
    try:
        bpy.ops.export_scene.fbx(
            filepath=str(fbx_path),
            use_selection=True,
            object_types={"MESH"},
            mesh_smooth_type="FACE",
            path_mode="COPY",
            embed_textures=True,
        )
        fbx_size = fbx_path.stat().st_size
    except Exception as exc:  # FBX is a companion; GLB is primary.
        print(f"[{name}] optional FBX export skipped: {exc}")
        if fbx_path.exists():
            fbx_path.unlink()
    return glb_path, (fbx_path if fbx_size else None)


def make_lod_material():
    """Fresh StormCloud_Albedo image + StormCloud_Mat (no .001 suffixes)."""
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)
    for im in list(bpy.data.images):
        bpy.data.images.remove(im)
    img = bpy.data.images.load(str(ALBEDO_PATH), check_existing=False)
    img.colorspace_settings.name = "sRGB"
    img.name = "StormCloud_Albedo"
    img.pack()
    return base.make_cloud_material(img)


def build_lod(name: str, out_suffix: str = "_LOD", uv_divisor: float = 1.0):
    t0 = time.time()
    spec = dict(base.MODULE_SPECS[name])
    spec["uv_tile_m"] = float(spec["uv_tile_m"]) / float(uv_divisor)
    target_tris = LOD_TARGETS[name]
    src_glb = SRC_DIR / f"{name}.glb"
    if not src_glb.exists():
        raise FileNotFoundError(src_glb)

    clear_scene()
    obj = import_glb(src_glb)
    print(f"[{name}] import {time.time() - t0:.1f}s")
    clear_custom_normals(obj)
    print(f"[{name}] normals cleared {time.time() - t0:.1f}s")
    src_tris = base.mesh_tri_count(obj.data)
    src_verts = len(obj.data.vertices)
    src_co = base.get_coords(obj.data)
    src_dims_studs = (src_co.max(axis=0) - src_co.min(axis=0)) * base.STUDS_PER_METER
    target_studs = np.array(spec["size_studs"], dtype=np.float64)
    if not np.allclose(src_dims_studs, target_studs, rtol=0.0, atol=1.0):
        raise RuntimeError(
            f"[{name}] source dims mismatch: got {src_dims_studs.tolist()} expected {target_studs.tolist()}"
        )

    passes = decimate_to_target(obj, target_tris)
    print(f"[{name}] decimated {time.time() - t0:.1f}s")
    # Restore exact design bounds and the documented pivot after decimation.
    base.fit_to_bounds(obj, spec)
    # Clean normals/shading + canonical seamless UVs identical to the source mapping.
    base.recalc_normals_and_smooth(obj)
    base.box_uv_project(obj, spec["uv_tile_m"])
    material = make_lod_material()
    rebuild_material(obj, material)
    obj.data.update()
    print(f"[{name}] shaded/uv/material {time.time() - t0:.1f}s")

    glb_path, fbx_path = export_lod(obj, name, out_suffix)
    me = obj.data
    co = base.get_coords(me)
    mn, mx = co.min(axis=0), co.max(axis=0)
    dims_m = mx - mn
    health = mesh_health(me)
    uv_loops = len(me.loops)
    uv_layer = me.uv_layers.active
    uv = np.empty(uv_loops * 2, dtype=np.float32)
    uv_layer.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    tris = base.mesh_tri_count(me)

    stats = dict(
        module=name,
        source_glb=src_glb.relative_to(ROOT).as_posix(),
        glb=glb_path.relative_to(ROOT).as_posix(),
        fbx=(fbx_path.relative_to(ROOT).as_posix() if fbx_path else None),
        source_tris=int(src_tris),
        source_verts=int(src_verts),
        tris=int(tris),
        verts=int(len(me.vertices)),
        decimate_passes=int(passes),
        target_tris=int(target_tris),
        dims_m=[round(float(v), 4) for v in dims_m],
        dims_studs=[round(float(v) * base.STUDS_PER_METER, 2) for v in dims_m],
        design_studs=[float(v) for v in spec["size_studs"]],
        bbox_min_m=[round(float(v), 4) for v in mn],
        bbox_max_m=[round(float(v), 4) for v in mx],
        pivot=spec["pivot"],
        uv_layers=len(me.uv_layers),
        uv_min=[round(float(v), 4) for v in uv.min(axis=0)],
        uv_max=[round(float(v), 4) for v in uv.max(axis=0)],
        uv_tile_m=float(spec["uv_tile_m"]),
        uv_divisor=float(uv_divisor),
        materials=[m.name for m in me.materials if m],
        glb_bytes=int(glb_path.stat().st_size),
        fbx_bytes=int(fbx_path.stat().st_size) if fbx_path else 0,
        tier=LOD_TIERS[name],
        **health,
    )
    print(
        f"[{name}{out_suffix}] tris={src_tris}->{tris} verts={len(me.vertices)} dims_studs={stats['dims_studs']} "
        f"bbox={stats['bbox_min_m']}..{stats['bbox_max_m']} nonmanifold={health['nonmanifold_edges']} "
        f"islands={health['islands']} vol={health['signed_volume_m3']} glb={stats['glb_bytes'] // 1024}KB "
        f"fbx={stats['fbx_bytes'] // 1024}KB ({time.time() - t0:.1f}s)"
    )
    return stats


def render_lod_assembly(samples: int = 12, out_suffix: str = "_LOD",
                        preview_name: str = "preview_lod_assembly.png"):
    """Quick assembly preview of the 5 LOD GLBs, written into assets/models/lod/."""
    clear_scene()
    objs = {}
    for name in MODULE_ORDER:
        glb_path = LOD_DIR / f"{name}{out_suffix}.glb"
        if not glb_path.exists():
            raise FileNotFoundError(glb_path)
        obj = import_glb(glb_path)
        obj.name = f"{name}{out_suffix}_PREVIEW"
        objs[name] = obj

    scene = bpy.context.scene
    base.setup_preview_world(scene)
    base.setup_preview_lights(scene)
    base.setup_render_settings(scene, 1280, 720, samples)
    cam = base.make_camera(scene, name="StormLODPreviewCam", lens=21.0)

    # Park originals out of frame, build the documented preview assembly.
    for obj in objs.values():
        obj.location = Vector((0.0, -2000.0, 0.0))
    dups = base.build_assembly_duplicates(objs)

    bpy.ops.mesh.primitive_plane_add(size=6000.0, location=(0.0, 700.0, 0.0))
    sea = bpy.context.active_object
    sea.name = "PreviewOceanPlane_LOD"
    sea.data.materials.append(base.make_preview_material("PreviewOceanMat_LOD", (20, 40, 55), roughness=0.35))

    cam.location = Vector((0.0, 0.0, 1.8))
    cam.rotation_euler = (math.radians(90.0 + 25.7), 0.0, 0.0)
    out = LOD_DIR / preview_name
    scene.render.filepath = str(out)
    t0 = time.time()
    bpy.ops.render.render(write_still=True)
    print(f"[render] {out.name} ({time.time() - t0:.1f}s)")
    return out


def parse_args(argv):
    p = argparse.ArgumentParser(description="Build low-poly storm cloud LODs")
    p.add_argument("--preview", action="store_true", help="Render quick LOD assembly preview")
    p.add_argument("--preview-samples", type=int, default=12, help="Cycles samples for preview")
    p.add_argument("--only", type=str, default="", help="Comma-separated module names (default all)")
    p.add_argument("--variant", choices=sorted(VARIANTS), default="base",
                   help="base = original *_LOD outputs; uv3 = *_LOD_UV3 with 2.8x UV density")
    p.add_argument("--uv-divisor", type=float, default=None,
                   help="Override UV tile divisor (tile_m / divisor). Non-1 values require a non-base --variant or --suffix.")
    p.add_argument("--suffix", type=str, default="",
                   help="Override output suffix (e.g. _LOD_UV4); use with --uv-divisor.")
    return p.parse_args(argv)


def main(argv=None):
    if argv is None:
        argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    args = parse_args(argv)
    if not ALBEDO_PATH.exists():
        raise FileNotFoundError(f"missing albedo texture: {ALBEDO_PATH}")

    wanted = [m.strip() for m in args.only.split(",") if m.strip()] or list(MODULE_ORDER)
    variant = VARIANTS[args.variant]
    out_suffix = args.suffix or variant["out_suffix"]
    uv_divisor = float(args.uv_divisor) if args.uv_divisor is not None else float(variant["uv_divisor"])
    if args.variant == "base" and out_suffix == "_LOD" and abs(uv_divisor - 1.0) > 1e-9:
        # Never overwrite the canonical base outputs when overriding density.
        raise SystemExit("--uv-divisor override with base outputs would overwrite *_LOD files; "
                         "use --variant uv3 or pass a distinct --suffix")
    manifest_name = variant["manifest"]
    preview_name = variant["preview"]
    if abs(uv_divisor - variant["uv_divisor"]) > 1e-9 or out_suffix != variant["out_suffix"]:
        tag = out_suffix.lstrip("_").lower()
        manifest_name = f"{tag}_metrics.json"
        preview_name = f"preview_{tag}_assembly.png"
    t_start = time.time()
    metrics = []
    for name in wanted:
        if name not in base.MODULE_SPECS:
            raise SystemExit(f"unknown module: {name}")
    for name in wanted:
        metrics.append(build_lod(name, out_suffix=out_suffix, uv_divisor=uv_divisor))

    # Merge with existing manifest when building a subset.
    manifest_path = LOD_DIR / manifest_name
    existing = {}
    if args.only and manifest_path.exists():
        for row in json.loads(manifest_path.read_text(encoding="utf-8")).get("modules", []):
            existing[row["module"]] = row
    for row in metrics:
        existing[row["module"]] = row
    ordered = [existing[m] for m in MODULE_ORDER if m in existing]
    manifest = dict(
        generator="blender/build_storm_clouds_lod.py",
        variant=args.variant,
        out_suffix=out_suffix,
        uv_divisor=uv_divisor,
        unit_scale="design studs / 3.5 = metres; scale MeshPart by 3.5x in Studio",
        albedo="assets/storm_grey/StormCloud_Albedo.png (embedded in GLB + FBX)",
        modules=ordered,
        total_tris=sum(r["tris"] for r in ordered),
        total_glb_bytes=sum(r["glb_bytes"] for r in ordered),
        total_fbx_bytes=sum(r["fbx_bytes"] for r in ordered),
    )
    LOD_DIR.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    if args.preview:
        render_lod_assembly(samples=args.preview_samples, out_suffix=out_suffix, preview_name=preview_name)

    print("\n===== STORM CLOUD LOD SUMMARY =====")
    for r in ordered:
        print(
            f"{r['glb'].split('/')[-1][:-4]}: tris={r['tris']} verts={r['verts']} dims_studs={r['dims_studs']} "
            f"uv_tile_m={r['uv_tile_m']:.3f} glb={r['glb_bytes'] / 1024:.0f}KB fbx={r['fbx_bytes'] / 1024:.0f}KB "
            f"nonmanifold={r['nonmanifold_edges']} islands={r['islands']}"
        )
    print(f"TOTAL_TRIS={manifest['total_tris']} elapsed={time.time() - t_start:.1f}s")


if __name__ == "__main__":
    main()
