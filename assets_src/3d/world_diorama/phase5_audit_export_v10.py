#!/usr/bin/env python3
"""Phase 5 Geometry Audit, Grounding Check, Godot Collision Tagging & glTF 2.0 Export for winter_world v10."""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import build_winter_world as bww  # noqa: E402

IN_BLEND = SCRIPT_DIR / "winter_world_v10.blend"
REPO_ROOT = Path("/tmp/snow-cleaners-world") if Path("/tmp/snow-cleaners-world/godot").exists() else SCRIPT_DIR.parents[2]
OUT_DIR = REPO_ROOT / "godot" / "assets" / "models" / "winter_world"
OUT_GLB = OUT_DIR / "winter_world.glb"
AUDIT_JSON = OUT_DIR / "mesh_audit.json"

EXCLUDE_COLLECTIONS = {"06_Gameplay_Heroes", "07_Cameras_Lights"}

NO_COLLISION_KEYWORDS = (
    "road_", "plaza_", "apron_", "puddle", "pond", "snowbank", "bush",
    "hatch", "coastal", "horizon", "alpine", "ice", "floe", "garland",
    "wire", "icicle", "medallion", "tire", "slush", "crack", "awning",
)
TRIMESH_COL_KEYWORDS = (
    "terrain", "townhouse", "town_hall", "townhall", "chalet", "garage",
    "cablecar", "cable_car", "observatory", "cottage", "wall", "fence",
    "terrace", "bastion", "bridge", "pier", "gazebo", "lodge", "office",
    "westhouse", "bakery", "turret", "slatehouse", "southrow", "north_", "south_",
)


def strip_collections() -> int:
    removed = 0
    for cname in EXCLUDE_COLLECTIONS:
        col = bpy.data.collections.get(cname)
        if not col:
            continue
        for obj in list(col.all_objects):
            bpy.data.objects.remove(obj, do_unlink=True)
            removed += 1
        bpy.data.collections.remove(col)
    # Remove any stray lights or cameras
    for obj in list(bpy.data.objects):
        if obj.type in {"LIGHT", "CAMERA"}:
            bpy.data.objects.remove(obj, do_unlink=True)
            removed += 1
    bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)
    return removed


def make_colonly_proxy_mesh(src_mesh: bpy.types.Mesh) -> bpy.types.Mesh:
    """Create a 12-triangle bounding-footprint collision proxy mesh for high-poly baked buildings."""
    xs = [v.co.x for v in src_mesh.vertices]
    ys = [v.co.y for v in src_mesh.vertices]
    zs = [v.co.z for v in src_mesh.vertices]
    # Trim roof eaves slightly (90% XY footprint) so player walks right up to walls cleanly
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    hx = 0.45 * (max(xs) - min(xs))
    hy = 0.45 * (max(ys) - min(ys))
    z0 = max(min(zs), -0.35)
    z1 = max(zs)
    bm = bmesh.new()
    verts = [
        bm.verts.new((cx - hx, cy - hy, z0)),
        bm.verts.new((cx + hx, cy - hy, z0)),
        bm.verts.new((cx + hx, cy + hy, z0)),
        bm.verts.new((cx - hx, cy + hy, z0)),
        bm.verts.new((cx - hx, cy - hy, z1)),
        bm.verts.new((cx + hx, cy - hy, z1)),
        bm.verts.new((cx + hx, cy + hy, z1)),
        bm.verts.new((cx - hx, cy + hy, z1)),
    ]
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7),
        (0, 1, 5, 4), (1, 2, 6, 5),
        (2, 3, 7, 6), (3, 0, 4, 7),
    ]
    for f in faces:
        bm.faces.new([verts[i] for i in f])
    bmesh.ops.triangulate(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{src_mesh.name}_ColProxy")
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def verify_glb(path: Path) -> dict:
    raw = path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", raw, 0)
    chunk_len, chunk_type = struct.unpack_from("<II", raw, 12)
    gltf_json = json.loads(raw[20 : 20 + chunk_len].decode("utf-8"))
    return {
        "file": "godot/assets/models/winter_world/winter_world.glb",
        "size_kb": round(len(raw) / 1024.0, 1),
        "magic": magic.decode("ascii", "replace"),
        "version": version,
        "byte_length": length,
        "nodes": len(gltf_json.get("nodes", [])),
        "meshes": len(gltf_json.get("meshes", [])),
        "materials": len(gltf_json.get("materials", [])),
        "images": len(gltf_json.get("images", [])),
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(IN_BLEND))

    stripped = strip_collections()

    # 1. Unique meshes audit (triangulate any stray >3-gon, remove zero-area faces)
    used_meshes = sorted({o.data for o in bpy.data.objects if o.type == "MESH" and o.data}, key=lambda m: m.name)
    unique_tris = 0
    ngon_count = 0
    zero_area_faces = 0
    for m in used_meshes:
        bm = bmesh.new()
        bm.from_mesh(m)
        ngons = [f for f in bm.faces if len(f.verts) > 4]
        if ngons:
            bmesh.ops.triangulate(bm, faces=ngons)
        zfaces = [f for f in bm.faces if f.calc_area() < 1e-8]
        if zfaces:
            bmesh.ops.delete(bm, geom=zfaces, context="FACES")
        if ngons or zfaces:
            bm.to_mesh(m)
        ngon_count += sum(1 for f in bm.faces if len(f.verts) > 4)
        zero_area_faces += sum(1 for f in bm.faces if f.calc_area() < 1e-8)
        bm.free()
        m.calc_loop_triangles()
        unique_tris += len(m.loop_triangles)

    # 2. Grounding & scale check on all placed mesh objects
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH" and o.data]
    bpy.context.view_layer.update()

    instanced_tris = 0
    negative_scale_objs = []
    floating_objs = []
    deeply_buried_objs = []
    auto_grounded = 0

    for obj in mesh_objs:
        obj.data.calc_loop_triangles()
        instanced_tris += len(obj.data.loop_triangles)
        if any(s < 0.0 for s in obj.scale):
            negative_scale_objs.append(obj.name)

        nl = obj.name.lower()
        if any(k in nl for k in ("terrain", "horizon", "coastal", "sea", "garland", "wire", "icicle", "cables", "gondola", "floe")):
            continue
        corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        min_z = min(c.z for c in corners)
        cx = sum(c.x for c in corners) / 8.0
        cy = sum(c.y for c in corners) / 8.0
        ground_z = bww.terrain_height(cx, cy)
        delta = min_z - ground_z
        if delta > 0.18:
            obj.location.z -= (delta + 0.05)
            auto_grounded += 1
            bpy.context.view_layer.update()
            corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
            delta = min(c.z for c in corners) - ground_z
            if delta > 0.18:
                floating_objs.append({"name": obj.name, "gap_m": round(delta, 3)})
        elif delta < -2.60:
            deeply_buried_objs.append({"name": obj.name, "sink_m": round(delta, 3)})

    # 3. Materials audit (glTF 2.0 native PBR nodes only)
    unused_materials = [m.name for m in bpy.data.materials if m.users == 0]
    procedural_violations = []
    allowed_nodes = {
        "BSDF_PRINCIPLED", "OUTPUT_MATERIAL", "TEX_IMAGE",
        "SEPARATE_COLOR", "UVMAP", "NORMAL_MAP", "MAPPING", "TEX_COORD", "MATH",
    }
    for m in bpy.data.materials:
        if m.users == 0 or not m.use_nodes:
            continue
        for node in m.node_tree.nodes:
            if node.type not in allowed_nodes:
                procedural_violations.append(f"{m.name}:{node.type}")

    # 4. Godot collision tagging (-col / -colonly proxies for baked hero buildings / -convcol / None)
    tagged_col = 0
    tagged_colonly = 0
    tagged_convcol = 0
    tagged_none = 0
    proxy_meshes: dict[str, bpy.types.Mesh] = {}
    col_arch = bpy.data.collections.get("02_Architecture_Districts") or bpy.context.scene.collection

    for obj in list(mesh_objs):
        base_name = obj.name.removesuffix("-col").removesuffix("-convcol").removesuffix("-colonly")
        nl = base_name.lower()
        is_baked_hero = obj.data.name.startswith("Baked_Townhouse_")
        if is_baked_hero:
            # Visual mesh without -col + lightweight 12-tri Linked-Duplicate -colonly proxy
            obj.name = base_name
            if obj.data.name not in proxy_meshes:
                proxy_meshes[obj.data.name] = make_colonly_proxy_mesh(obj.data)
            p_obj = bpy.data.objects.new(f"{base_name}_Col-colonly", proxy_meshes[obj.data.name])
            p_obj.location = obj.location.copy()
            p_obj.rotation_euler = obj.rotation_euler.copy()
            p_obj.scale = obj.scale.copy()
            col_arch.objects.link(p_obj)
            tagged_colonly += 1
        elif any(k in nl for k in NO_COLLISION_KEYWORDS):
            obj.name = base_name
            tagged_none += 1
        elif any(k in nl for k in TRIMESH_COL_KEYWORDS):
            obj.name = f"{base_name}-col"
            tagged_col += 1
        else:
            obj.name = f"{base_name}-convcol"
            tagged_convcol += 1

    # 5. Export glTF 2.0 .glb preserving Linked Duplicate instancing + JPEG-90 opaque baked textures
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        export_apply=False,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=90,
        export_texcoords=True,
        export_normals=True,
        export_lights=False,
        export_cameras=False,
    )
    glb_info = verify_glb(OUT_GLB)

    report = {
        "asset": "winter_world",
        "version": "v10",
        "blend_source": IN_BLEND.name,
        "integrated_prebuilt_models": [
            "townhouse_main",
            "townhouse_narrow_bay",
            "townhouse_main_terracotta",
            "townhouse_corner_turret",
        ],
        "stripped_runtime_objects": stripped,
        "unique_meshes": len(used_meshes),
        "collision_proxy_meshes": len(proxy_meshes),
        "placed_mesh_objects": len(mesh_objs),
        "unique_tris": unique_tris,
        "instanced_tris_full_world": instanced_tris,
        "ngons": ngon_count,
        "zero_area_faces": zero_area_faces,
        "unused_materials": unused_materials,
        "procedural_node_violations": procedural_violations,
        "negative_scale_objects": negative_scale_objs,
        "auto_grounded_adjustments": auto_grounded,
        "floating_objects": floating_objs,
        "deeply_buried_objects": deeply_buried_objs,
        "collision_tags": {
            "trimesh_col": tagged_col,
            "colonly_proxies": tagged_colonly,
            "convex_convcol": tagged_convcol,
            "walkable_none": tagged_none,
        },
        "glb_verification": glb_info,
        "status": "PASS"
        if (
            ngon_count == 0
            and zero_area_faces == 0
            and len(negative_scale_objs) == 0
            and len(procedural_violations) == 0
            and len(unused_materials) == 0
            and len(floating_objs) == 0
            and glb_info["magic"] == "glTF"
            and glb_info["version"] == 2
        )
        else "FAIL",
    }
    AUDIT_JSON.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(json.dumps(report, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
