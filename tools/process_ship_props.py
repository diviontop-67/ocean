"""Process user-supplied ship props into normalized Roblox-import-ready GLBs.

Inputs (repo root): cooker.glb, anchor.glb, repairbox.glb, cannon.zip, hull.zip
Outputs: assets/models/shipprops/*.glb + manifest.json + previews/*.png

Run:
  "/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background \
      --python tools/process_ship_props.py

Units: 1 stud = 0.28 m. Each prop is normalized to a bottom-center pivot
(min Y = 0, X/Z centered) and scaled to a practical deck size in studs.
No geometry is fabricated: only decimation/cleanup, pivot, scale and texture
re-encoding as needed.
"""
import bpy
import bmesh
import json
import math
import os
import shutil
import zipfile
from mathutils import Vector

ROOT = "C:/Users/divya/downloads/ocean"
OUT_DIR = os.path.join(ROOT, "assets/models/shipprops")
PREVIEW_DIR = os.path.join(OUT_DIR, "previews")
BUILD_DIR = os.path.join(ROOT, "assets/models/_build_ship_props")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)
os.makedirs(BUILD_DIR, exist_ok=True)

# key -> (input kind, source path relative to ROOT, target longest XZ dimension in studs, target max tris)
SPECS = {
    "Ship_Cooker_A": ("glb", "cooker.glb", 5.4, 9000),
    "Ship_Anchor_A": ("glb", "anchor.glb", 4.8, 7000),
    "Ship_RepairBox_A": ("glb", "repairbox.glb", 3.8, 6000),
    "Ship_Cannon_A": ("zip_fbx", "cannon.zip", 7.2, 7000),
    "Ship_Hull_A": ("zip_fbx", "hull.zip", 40.0, 12000),
}


def extract_zip(zip_rel, key):
    out = os.path.join(BUILD_DIR, "source", key)
    os.makedirs(out, exist_ok=True)
    src_zip = os.path.join(ROOT, zip_rel)
    with zipfile.ZipFile(src_zip) as zf:
        zf.extractall(out)
    fbx = []
    for dirpath, _, names in os.walk(out):
        for n in names:
            if n.lower().endswith(".fbx"):
                fbx.append(os.path.join(dirpath, n))
    assert fbx, "no FBX in " + zip_rel
    return fbx[0]


def bbox(obj):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for v in obj.data.vertices:
        w = obj.matrix_world @ v.co
        for i in range(3):
            mn[i] = min(mn[i], w[i])
            mx[i] = max(mx[i], w[i])
    return mn, mx


def tri_count(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def join_meshes():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert objs, "no mesh objects imported"
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def process(key, kind, rel, target_xz, max_tris):
    print("=== processing", key, rel)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if kind == "glb":
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, rel))
    else:
        fbx = extract_zip(rel, key)
        bpy.ops.import_scene.fbx(filepath=fbx)
    obj = join_meshes()
    obj.name = key
    obj.data.name = key + "_Mesh"

    mn, mx = bbox(obj)
    dims0 = mx - mn
    print("  source dims (Blender XYZ):", [round(v, 4) for v in dims0], "tris", tri_count(obj))

    # Decimate high-poly raw Tripo meshes while preserving silhouette.
    tris = tri_count(obj)
    if tris > max_tris:
        mod = obj.modifiers.new("Optimize", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.18, max_tris / float(tris))
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        tris = tri_count(obj)

    # Scale by the horizontal footprint (X/Z in glTF = Blender X/Y after export Y-up).
    mn, mx = bbox(obj)
    dims = mx - mn
    horiz = max(dims.x, dims.y)
    scale = target_xz / max(horiz, 1e-5)
    obj.scale = (scale, scale, scale)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Bottom-center pivot: X/Y (Blender horizontal) centered, min Blender Z = 0.
    mn, mx = bbox(obj)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    for v in obj.data.vertices:
        w = obj.matrix_world @ v.co
        w.x -= cx
        w.y -= cy
        w.z -= mn.z
        v.co = obj.matrix_world.inverted() @ w
    obj.data.update()
    mn, mx = bbox(obj)
    gltf_dims = [round(mx.x - mn.x, 4), round(mx.z - mn.z, 4), round(mx.y - mn.y, 4)]
    print("  normalized glTF dims X,Y,Z:", gltf_dims, "tris", tris)

    # Keep a single material slot / texture set; remove scripts/animations.
    for o in list(bpy.data.objects):
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    for cam in [o for o in bpy.data.objects if o.type in {"CAMERA", "LIGHT"}]:
        bpy.data.objects.remove(cam, do_unlink=True)

    out_glb = os.path.join(OUT_DIR, key + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )

    # Simple preview render (Cycles CPU, small).
    try:
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 16
        scene.render.resolution_x = 320
        scene.render.resolution_y = 320
        scene.render.film_transparent = True
        scene.world = bpy.data.worlds.new("PreviewWorld")
        scene.world.use_nodes = True
        bg = scene.world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.05, 0.06, 0.08, 1.0)
            bg.inputs[1].default_value = 1.2
        cam_data = bpy.data.cameras.new("PreviewCam")
        cam = bpy.data.objects.new("PreviewCam", cam_data)
        scene.collection.objects.link(cam)
        scene.camera = cam
        mn, mx = bbox(obj)
        center = (mn + mx) * 0.5
        radius = max((mx - mn).length * 0.5, 0.1)
        cam.location = center + Vector((1.6, -2.2, 1.5)) * radius
        direction = center - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        cam_data.lens = 50
        sun_data = bpy.data.lights.new("PreviewSun", "SUN")
        sun = bpy.data.objects.new("PreviewSun", sun_data)
        sun.rotation_euler = (math.radians(52), 0, math.radians(35))
        sun_data.energy = 3.5
        scene.collection.objects.link(sun)
        rim_data = bpy.data.lights.new("PreviewRim", "SUN")
        rim = bpy.data.objects.new("PreviewRim", rim_data)
        rim.rotation_euler = (math.radians(65), 0, math.radians(-130))
        rim_data.energy = 1.6
        rim_data.color = (0.7, 0.82, 1.0)
        scene.collection.objects.link(rim)
        scene.render.filepath = os.path.join(PREVIEW_DIR, key + ".png")
        bpy.ops.render.render(write_still=True)
    except Exception as e:
        print("  preview render skipped:", e)

    return {
        "key": key,
        "source": rel,
        "outputGlb": os.path.relpath(out_glb, ROOT).replace("\\", "/"),
        "dimensionsStuds": {"x": gltf_dims[0], "y": gltf_dims[1], "z": gltf_dims[2]},
        "triangles": tris,
        "pivot": "bottom-center",
        "front": "-Z",
        "up": "+Y",
        "units": "studs",
        "uploadStatus": "pending",
        "modelAssetId": None,
        "importerMapIds": None,
        "preview": "assets/models/shipprops/previews/" + key + ".png",
    }


def main():
    manifest = {"schemaVersion": 1, "note": "Processed user-supplied ship props; assetIds filled only after real Studio upload/insert.", "models": {}}
    for key, (kind, rel, target, maxtris) in SPECS.items():
        try:
            manifest["models"][key] = process(key, kind, rel, target, maxtris)
        except Exception as e:
            print("FAILED", key, e)
            raise
    with open(os.path.join(OUT_DIR, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("DONE", json.dumps({k: v["dimensionsStuds"] for k, v in manifest["models"].items()}))


if __name__ == "__main__":
    main()
