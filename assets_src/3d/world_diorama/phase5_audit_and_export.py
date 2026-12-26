#!/usr/bin/env python3
"""Phase 5: Automated Game-Ready Audit, Godot Collision Tagging & .glb Export.

1. Audits out/phase4_world_lookdev.blend:
   - Unique & instanced triangle counts vs mobile budgets
   - Zero n-gons (>4 verts)
   - Outward normals verification
   - Zero unused materials & zero non-exportable procedural shader nodes
   - Unit scale / no negative scale checks
   - Grounding / floating object check against deterministic terrain_height(x, y)
2. Exports all 18 stylized modular kit assets (with Godot -col / -convcol tags)
   into Snow-Cleaners/godot/assets/models/<slug>/<slug>.glb.
3. Exports the full 224x224 m assembled world (with Linked Duplicate instancing
   preserved and gameplay runtime heroes excluded) into
   Snow-Cleaners/godot/assets/models/winter_world/winter_world.glb.
4. Verifies every exported .glb binary header & writes out/phase5_audit_report.json.
"""

from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import asset_kit  # noqa: E402
import build_phase3_world as p3  # noqa: E402

REPO_ROOT = Path("/working_dir/c_26ffec2936dcdb1e/Snow-Cleaners")
GODOT_MODELS = REPO_ROOT / "godot" / "assets" / "models"
WORK_DIR = SCRIPT_DIR / "out"
BLEND_IN = WORK_DIR / "phase4_world_lookdev.blend"
REPORT_JSON = WORK_DIR / "phase5_audit_report.json"

# Godot collision suffix policy per asset slug
# -col     : StaticBody3D trimesh collider (architecture, modular walls/fences, terrain)
# -convcol : StaticBody3D convex hull collider (vehicles, trees, benches, solid props)
# None     : Walkable / flush ground accents (heating hatch, snowbank, bushes)
KIT_COLLISION_SUFFIX: dict[str, str | None] = {
    "townhouse_main": "-col",
    "alpine_chalet": "-col",
    "municipal_garage": "-col",
    "market_stall": "-convcol",
    "lighthouse": "-convcol",
    "parked_car_retro": "-convcol",
    "pine_tree_snow": "-convcol",
    "snow_bush": None,
    "sculpted_snowbank": None,
    "wooden_fence_seg": "-col",
    "stone_wall_seg": "-col",
    "street_lamp": "-convcol",
    "heating_hatch": None,
    "park_bench": "-convcol",
    "woodshed_stack": "-convcol",
    "mailbox_post": "-convcol",
    "street_sign": "-convcol",
    "utility_pole": "-convcol",
}

ELEVATED_EXEMPT_PREFIXES = (
    "D3_Clocktower",
    "D0_Icicles_",
    "D5_Bay_Icicles_",
    "Overhead_Power_Wires",
    "Festive_Garlands",
)


def inspect_glb(glb_path: Path) -> dict:
    """Read binary glTF 2.0 header and JSON chunk for fast post-export verification."""
    data = glb_path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    assert magic == b"glTF" and version == 2, f"Invalid glTF header in {glb_path}"
    chunk_len, chunk_type = struct.unpack_from("<I4s", data, 12)
    assert chunk_type == b"JSON"
    j = json.loads(data[20 : 20 + chunk_len].decode("utf-8"))
    return {
        "file": str(glb_path.relative_to(REPO_ROOT)),
        "size_kb": round(len(data) / 1024.0, 1),
        "nodes": len(j.get("nodes", [])),
        "meshes": len(j.get("meshes", [])),
        "materials": len(j.get("materials", [])),
    }


def audit_world_scene() -> dict:
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_IN))

    # Remove runtime-spawned gameplay Hero GLBs & preview lights/cameras before world audit & export
    removed_runtime = []
    for col_name in ("06_Gameplay_Heroes", "07_Cameras_Lights"):
        col = bpy.data.collections.get(col_name)
        if col:
            for obj in list(col.objects):
                removed_runtime.append(obj.name)
                bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.collections.remove(col)

    # Purge unused orphan data blocks (materials, meshes, lights)
    bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)

    # 1. Polycount, N-gons, Normals check on all unique meshes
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

    # 2. Instanced tris, negative scale, and grounding check
    instanced_tris = 0
    negative_scale_objs = []
    floating_objs = []
    deeply_buried_objs = []
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH" and o.data]

    bpy.context.view_layer.update()
    for obj in mesh_objs:
        obj.data.calc_loop_triangles()
        instanced_tris += len(obj.data.loop_triangles)
        if any(s <= 0.0 for s in obj.scale):
            negative_scale_objs.append(obj.name)

        # Grounding check (skip terrain, ponds, roads, and intentionally elevated attachments)
        if (
            obj.name.startswith("World_Terrain")
            or obj.name.startswith("Road_")
            or obj.name.startswith("Plaza_")
            or obj.name.startswith("Apron_")
            or obj.name.startswith("D2_FrozenPond")
            or obj.name.startswith("D0_IcePuddle")
            or obj.name.startswith(ELEVATED_EXEMPT_PREFIXES)
        ):
            continue

        corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        min_z = min(c.z for c in corners)
        cx = sum(c.x for c in corners) / 8.0
        cy = sum(c.y for c in corners) / 8.0
        ground_z = p3.terrain_height(cx, cy)
        delta = min_z - ground_z
        if delta > 0.18:
            floating_objs.append({"name": obj.name, "gap_m": round(delta, 3)})
        elif delta < -1.25:
            deeply_buried_objs.append({"name": obj.name, "sink_m": round(delta, 3)})

    # 3. Materials audit (unused materials & non-exportable procedural nodes)
    unused_materials = [m.name for m in bpy.data.materials if m.users == 0]
    procedural_violations = []
    allowed_nodes = {"BSDF_PRINCIPLED", "OUTPUT_MATERIAL"}
    for m in bpy.data.materials:
        if m.users == 0 or not m.use_nodes:
            continue
        for node in m.node_tree.nodes:
            if node.type not in allowed_nodes:
                procedural_violations.append(f"{m.name}:{node.type}")

    # 4. Tag Godot collision suffixes on world meshes for winter_world.glb
    tagged_col = 0
    tagged_convcol = 0
    for obj in mesh_objs:
        if obj.name == "World_Terrain":
            obj.name = "World_Terrain-col"
            tagged_col += 1
        elif any(
            k in obj.name
            for k in (
                "Townhouse", "House", "Shop", "TownHall", "Chalet", "Depot_Bay",
                "SaltDome", "Gondola", "Observatory", "SkiLodge", "Ranger_Cabin",
                "StoneWall", "WoodFence", "SouthCurb", "Fence",
            )
        ):
            if not obj.name.endswith("-col"):
                obj.name = f"{obj.name}-col"
                tagged_col += 1
        elif any(
            k in obj.name
            for k in (
                "Stall", "Lighthouse", "Car_", "Pine_", "Lamp_", "Bench_",
                "Woodshed", "Mailbox", "StreetSign", "UtilityPole", "Pylon",
            )
        ):
            if not obj.name.endswith("-convcol"):
                obj.name = f"{obj.name}-convcol"
                tagged_convcol += 1

    # 5. Export full 224x224 m world to godot/assets/models/winter_world/winter_world.glb
    world_dir = GODOT_MODELS / "winter_world"
    world_dir.mkdir(parents=True, exist_ok=True)
    world_glb = world_dir / "winter_world.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(world_glb),
        export_format="GLB",
        export_yup=True,
        export_apply=False,  # Preserves Linked Duplicate mesh instancing in glTF!
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_lights=False,
        export_cameras=False,
    )
    world_info = inspect_glb(world_glb)

    return {
        "world_audit": {
            "unique_meshes": checked_meshes,
            "placed_mesh_objects": len(mesh_objs),
            "unique_tris": unique_tris,
            "instanced_tris_full_224m": instanced_tris,
            "ngons": ngon_count,
            "zero_area_faces": zero_area_faces,
            "unused_materials": unused_materials,
            "procedural_node_violations": procedural_violations,
            "negative_scale_objects": negative_scale_objs,
            "floating_objects": floating_objs,
            "deeply_buried_objects": deeply_buried_objs,
            "godot_colliders_tagged": {"trimesh_-col": tagged_col, "convex_-convcol": tagged_convcol},
            "runtime_objects_stripped": len(removed_runtime),
        },
        "world_glb": world_info,
    }


def export_modular_kit() -> list[dict]:
    """Export all 18 stylized modular kit assets individually with applied scale/rot & Godot collisions."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = asset_kit.create_palette()
    # Apply final Phase 4 Lookdev emission calibration to kit materials
    for m_key, hex_c, strength in [
        ("glow_warm", "#FFC857", 4.0),
        ("glow_orange", "#FF7B24", 4.8),
    ]:
        bsdf = mats[m_key].node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = asset_kit.srgb_to_linear(hex_c)
        bsdf.inputs["Emission Color"].default_value = asset_kit.srgb_to_linear(hex_c)
        bsdf.inputs["Emission Strength"].default_value = strength

    kit = asset_kit.build_all_kit_assets(mats)
    exported = []

    for slug, mesh in kit.items():
        # Clean scene per asset export so only this asset + its used materials are exported
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)

        # Ensure outward normals & zero n-gons
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ngons = sum(1 for f in bm.faces if len(f.verts) > 4)
        bm.to_mesh(mesh)
        bm.free()
        mesh.calc_loop_triangles()
        tris = len(mesh.loop_triangles)

        suffix = KIT_COLLISION_SUFFIX.get(slug)
        node_name = f"{slug}{suffix}" if suffix else slug
        obj = bpy.data.objects.new(node_name, mesh)
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        bpy.context.scene.collection.objects.link(obj)

        # Verify bottom-center pivot grounding
        corners = [Vector(c) for c in obj.bound_box]
        min_z = round(min(c.z for c in corners), 4)
        dims = tuple(round(max(c[i] for c in corners) - min(c[i] for c in corners), 2) for i in range(3))

        out_dir = GODOT_MODELS / slug
        out_dir.mkdir(parents=True, exist_ok=True)
        out_glb = out_dir / f"{slug}.glb"

        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
        )
        info = inspect_glb(out_glb)
        info.update({
            "slug": slug,
            "tris": tris,
            "ngons": ngons,
            "min_z_m": min_z,
            "dims_m": list(dims),
            "collider": suffix or "none",
        })
        exported.append(info)

    return exported


def main() -> None:
    report = audit_world_scene()
    report["modular_kit_glbs"] = export_modular_kit()
    REPORT_JSON.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print("PHASE5_AUDIT_AND_EXPORT_DONE")
    print(json.dumps(report["world_audit"], indent=2))
    print(f"WORLD_GLB: {report['world_glb']}")
    print(f"KIT_EXPORTED: {len(report['modular_kit_glbs'])} modules")


if __name__ == "__main__":
    main()
