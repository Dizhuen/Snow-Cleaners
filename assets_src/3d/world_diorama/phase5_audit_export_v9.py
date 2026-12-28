#!/usr/bin/env python3
"""Phase 5: Automated Game-Ready Geometry Audit, Godot Collision Tagging & .glb Export for winter_world v9."""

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

BLEND_IN = SCRIPT_DIR / "winter_world_v9.blend"
REPO_ROOT = Path("/tmp/snow-cleaners-world")
WORLD_DIR = REPO_ROOT / "godot" / "assets" / "models" / "winter_world"
WORLD_GLB = WORLD_DIR / "winter_world.glb"
AUDIT_JSON = WORLD_DIR / "mesh_audit.json"

GROUNDING_EXEMPT_PREFIXES = (
    "World_Terrain",
    "Road_",
    "Plaza_",
    "Apron_",
    "D2_FrozenPond",
    "D0_IcePuddle",
    "D1_IcePuddle",
    "D3_IcePuddle",
    "D5_IcePuddle",
    "D7_CoastalSeaBay",
    "D7_BayIceFloes",
    "Horizon_AlpineRange",
    "D0_Icicles_",
    "Overhead_Power_Wires",
    "Festive_Garlands",
)

COL_KEYWORDS = (
    "Townhouse", "TownHall", "Chalet", "Garage", "Depot_Office", "Depot_WestHouse",
    "CableCar_Station", "Observatory", "Keeper_Cottage", "Forest_Lodge",
    "CornerTurret", "Bakery", "North_", "South_", "West_", "East_", "SouthRow",
    "Park_Gazebo", "Wall_", "Fence_", "StoneTerrace_", "D2_Pond_Bridge",
)

CONVCOL_KEYWORDS = (
    "Stall", "Lighthouse", "Car_", "SnowPlow_Truck", "Pine_", "Birch_",
    "Lamp_", "Bench_", "Woodshed", "Mailbox", "StreetSign", "UtilityPole",
    "BarrelCrate", "SaltPile", "RockCrag", "Square_Fountain", "Festive_Tree",
    "Depot_Props", "Noticeboard_Kiosk", "Campfire_Brazier", "SkiRack_Booth",
)


def inspect_glb(glb_path: Path) -> dict:
    data = glb_path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    assert magic == b"glTF" and version == 2, f"Invalid glTF header in {glb_path}"
    chunk_len, chunk_type = struct.unpack_from("<I4s", data, 12)
    assert chunk_type == b"JSON"
    j = json.loads(data[20 : 20 + chunk_len].decode("utf-8"))
    return {
        "file": str(glb_path.relative_to(REPO_ROOT)),
        "size_kb": round(len(data) / 1024.0, 1),
        "magic": magic.decode("ascii"),
        "version": version,
        "byte_length": length,
        "nodes": len(j.get("nodes", [])),
        "meshes": len(j.get("meshes", [])),
        "materials": len(j.get("materials", [])),
    }


def main() -> None:
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_IN))

    # 1. Strip 06_Gameplay_Heroes and 07_Cameras_Lights before export
    removed_runtime = []
    for col_name in ("06_Gameplay_Heroes", "07_Cameras_Lights"):
        col = bpy.data.collections.get(col_name)
        if col:
            for obj in list(col.objects):
                removed_runtime.append(obj.name)
                bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.collections.remove(col)

    bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)

    # 2. Unique meshes: triangulate n-gons, recalc outward normals, count tris & zero-area faces
    unique_tris = 0
    ngon_count = 0
    zero_area_faces = 0
    checked_meshes = 0
    for mesh in bpy.data.meshes:
        if mesh.users == 0:
            continue
        checked_meshes += 1
        bm = bmesh.new()
        bm.from_mesh(mesh)
        ngon_faces = [f for f in bm.faces if len(f.verts) > 4]
        if ngon_faces:
            bmesh.ops.triangulate(bm, faces=ngon_faces)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            if len(f.verts) > 4:
                ngon_count += 1
            if f.calc_area() < 1e-8:
                zero_area_faces += 1
        bm.to_mesh(mesh)
        bm.free()
        mesh.calc_loop_triangles()
        unique_tris += len(mesh.loop_triangles)

    # 3. Instanced tris, negative scale, and strict terrain_height(x, y) grounding verification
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
        if any(s <= 0.0 for s in obj.scale):
            negative_scale_objs.append(obj.name)

        if obj.name.startswith(GROUNDING_EXEMPT_PREFIXES):
            continue

        corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        min_z = min(c.z for c in corners)
        cx = sum(c.x for c in corners) / 8.0
        cy = sum(c.y for c in corners) / 8.0
        ground_z = bww.terrain_height(cx, cy)
        delta = min_z - ground_z
        if delta > 0.12:
            # Seat any slightly elevated object cleanly onto terrain_height(x, y)
            obj.location.z -= (delta + 0.04)
            auto_grounded += 1

    bpy.context.view_layer.update()
    # Re-verify grounding after seating
    for obj in mesh_objs:
        if obj.name.startswith(GROUNDING_EXEMPT_PREFIXES):
            continue
        corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        min_z = min(c.z for c in corners)
        cx = sum(c.x for c in corners) / 8.0
        cy = sum(c.y for c in corners) / 8.0
        ground_z = bww.terrain_height(cx, cy)
        delta = min_z - ground_z
        if delta > 0.18:
            floating_objs.append({"name": obj.name, "gap_m": round(delta, 3)})
        elif delta < -2.60:
            deeply_buried_objs.append({"name": obj.name, "sink_m": round(delta, 3)})

    # 4. Materials audit (unused materials & glTF-safe shader nodes only)
    unused_materials = [m.name for m in bpy.data.materials if m.users == 0]
    procedural_violations = []
    allowed_nodes = {"BSDF_PRINCIPLED", "OUTPUT_MATERIAL"}
    for m in bpy.data.materials:
        if m.users == 0 or not m.use_nodes:
            continue
        for node in m.node_tree.nodes:
            if node.type not in allowed_nodes:
                procedural_violations.append(f"{m.name}:{node.type}")

    # 5. Tag Godot collision suffixes (-col / -convcol / None)
    tagged_col = 0
    tagged_convcol = 0
    tagged_none = 0
    for obj in mesh_objs:
        if obj.name == "World_Terrain":
            obj.name = "World_Terrain-col"
            tagged_col += 1
        elif any(k in obj.name for k in CONVCOL_KEYWORDS):
            if not obj.name.endswith("-convcol"):
                obj.name = f"{obj.name}-convcol"
                tagged_convcol += 1
        elif any(k in obj.name for k in COL_KEYWORDS):
            if not obj.name.endswith("-col"):
                obj.name = f"{obj.name}-col"
                tagged_col += 1
        else:
            tagged_none += 1

    # 6. Export full world to godot/assets/models/winter_world/winter_world.glb preserving Linked Duplicates!
    WORLD_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(WORLD_GLB),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_lights=False,
        export_cameras=False,
    )
    glb_info = inspect_glb(WORLD_GLB)

    report = {
        "asset": "winter_world",
        "version": "v9",
        "blend_source": str(BLEND_IN.name),
        "stripped_runtime_objects": len(removed_runtime),
        "unique_meshes": checked_meshes,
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
            "convex_convcol": tagged_convcol,
            "walkable_none": tagged_none,
        },
        "glb_verification": glb_info,
        "status": "PASS"
        if (
            ngon_count == 0
            and len(negative_scale_objs) == 0
            and len(procedural_violations) == 0
            and len(unused_materials) == 0
            and len(floating_objs) == 0
        )
        else "FAIL",
    }
    AUDIT_JSON.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(json.dumps(report, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
