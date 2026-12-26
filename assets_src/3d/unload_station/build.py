"""Rustic Brick Outdoor Snow-Melting Stove (unload_station — Option B).

Faces -Y in Blender (= +Z forward in Godot, FRONT on contact sheet).
Grounded, cozy winter heating furnace with zero Skeleton3D skinning overhead:
  Furnace_Body (root)
    ├── Firebox_Embers (layered glowing coals & charred logs inside arched iron firebox)
    └── Chimney_Cap (pivoted conical stovepipe rain hood cleanly clear of cauldron)
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from craft_helpers import (
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
    triangulate_ngons,
)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(filepath: Path) -> None:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_yup=True,
    )


def build_asset() -> None:
    clear_scene()
    col = bpy.context.scene.collection

    # Consolidated cozy winter heating palette (9 materials)
    mat_stone = make_pbr_material("Stove_HearthStone", (0.42, 0.41, 0.40), roughness=0.88, metallic=0.02)
    mat_mortar = make_pbr_material("Stove_Mortar", (0.56, 0.52, 0.47), roughness=0.92, metallic=0.0)
    mat_brick_a = make_pbr_material("Stove_BrickRed", (0.62, 0.22, 0.14), roughness=0.84, metallic=0.02)
    mat_brick_b = make_pbr_material("Stove_BrickRusset", (0.48, 0.17, 0.11), roughness=0.86, metallic=0.02)
    mat_iron = make_pbr_material("Stove_CastIron", (0.14, 0.15, 0.17), roughness=0.56, metallic=0.72)
    mat_iron_dark = make_pbr_material("Stove_IronDark", (0.06, 0.07, 0.08), roughness=0.70, metallic=0.58)
    mat_brass = make_pbr_material("Stove_BrassLatch", (0.78, 0.54, 0.18), roughness=0.35, metallic=0.82)
    mat_bark = make_pbr_material("Stove_LogBark", (0.28, 0.17, 0.10), roughness=0.90, metallic=0.0)
    mat_wood_cut = make_pbr_material("Stove_LogCut", (0.78, 0.60, 0.38), roughness=0.78, metallic=0.0)
    mat_embers = make_pbr_material(
        "Stove_EmbersGlow", (1.0, 0.24, 0.02), roughness=0.38, metallic=0.0,
        emission=(1.0, 0.28, 0.03), emission_strength=4.2,
    )
    mat_water = make_pbr_material("Stove_MeltWater", (0.16, 0.34, 0.44), roughness=0.22, metallic=0.06)
    mat_snow = make_pbr_material("Stove_MeltingSnow", (0.90, 0.95, 1.0), roughness=0.75, metallic=0.0)

    brick_mats = [mat_brick_a, mat_brick_b]
    parts: list[bpy.types.Object] = []

    # Forward is -Y (firebox faces -Y / FRONT; chimney stands on rear masonry chase at +Y)
    cx = 0.08
    cy = -0.06

    # 1. Grounded stone hearth slab + front ash apron (-Y)
    parts.append(make_beveled_box(
        "Hearth_Slab", (1.52, 1.44, 0.15), (0.0, 0.02, 0.075), col, mat_stone, bevel=0.022,
    ))
    parts.append(make_beveled_box(
        "Hearth_Apron", (0.88, 0.24, 0.10), (cx, cy - 0.68, 0.050), col, mat_stone, bevel=0.016,
    ))

    # 2. Inner mortar core block
    parts.append(make_beveled_box(
        "Mortar_Core", (0.92, 0.88, 0.98), (cx, cy, 0.64), col, mat_mortar, bevel=0.012,
    ))

    # Rear brick flue pedestal (+Y) supporting the chimney completely clear of the cauldron
    chim_x = cx - 0.12
    chim_y = cy + 0.56
    parts.append(make_beveled_box(
        "Flue_Pedestal", (0.42, 0.34, 1.02), (chim_x, chim_y - 0.04, 0.66), col, mat_brick_b, bevel=0.014,
    ))
    parts.append(make_beveled_box(
        "Flue_CapStone", (0.46, 0.38, 0.07), (chim_x, chim_y - 0.04, 1.18), col, mat_stone, bevel=0.012,
    ))

    # 3. Staggered raised brick courses on all 4 sides
    course_h = 0.132
    course_gap = 0.008
    n_courses = 7
    brick_d = 0.048
    for row in range(n_courses):
        zc = 0.15 + course_h * 0.5 + row * (course_h + course_gap)
        stagger = (row % 2) * 0.115

        # Front (-Y) and Back (+Y) walls
        for side_y, is_front in ((-0.445, True), (0.445, False)):
            for c_idx in range(4):
                bx = cx - 0.35 + c_idx * 0.235 + (stagger - 0.055)
                bx = max(cx - 0.37, min(cx + 0.37, bx))
                bw = 0.210
                if is_front and 1 <= row <= 4 and abs(bx - cx) < 0.22:
                    continue
                bmat = brick_mats[(row + c_idx + (0 if is_front else 1)) % 2]
                parts.append(make_beveled_box(
                    f"Brick_Y_{row}_{c_idx}_{'F' if is_front else 'B'}",
                    (bw, brick_d, course_h - 0.008),
                    (bx, cy + side_y, zc), col, bmat, bevel=0.008,
                ))

        # Left (-X) and Right (+X) walls
        for side_x, tag in ((-0.465, "L"), (0.465, "R")):
            for c_idx in range(4):
                by = cy - 0.33 + c_idx * 0.220 + (stagger - 0.055)
                by = max(cy - 0.35, min(cy + 0.35, by))
                bmat = brick_mats[(row + c_idx + (1 if tag == "L" else 0)) % 2]
                parts.append(make_beveled_box(
                    f"Brick_X_{row}_{c_idx}_{tag}",
                    (brick_d, 0.200, course_h - 0.008),
                    (cx + side_x, by, zc), col, bmat, bevel=0.008,
                ))

    # 4. Heavy cast-iron top cornice rim & 4 vertical corner iron straps
    parts.append(make_beveled_box(
        "Iron_TopPlate", (1.02, 0.98, 0.075), (cx, cy, 1.155), col, mat_iron, bevel=0.014,
    ))
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            parts.append(make_beveled_box(
                f"Corner_Strap_{int(sx)}_{int(sy)}", (0.062, 0.062, 1.00),
                (cx + sx * 0.475, cy + sy * 0.455, 0.65), col, mat_iron, bevel=0.008,
            ))

    # 5. Front Cast-Iron Firebox Frame, Grate Door & Recessed Dark Interior (-Y = FRONT!)
    parts.append(make_beveled_box(
        "Firebox_Interior", (0.48, 0.18, 0.50), (cx, cy - 0.38, 0.56), col, mat_iron_dark, bevel=0.008,
    ))
    parts.append(make_beveled_box(
        "Firebox_FrameL", (0.065, 0.095, 0.54), (cx - 0.245, cy - 0.465, 0.56), col, mat_iron, bevel=0.008,
    ))
    parts.append(make_beveled_box(
        "Firebox_FrameR", (0.065, 0.095, 0.54), (cx + 0.245, cy - 0.465, 0.56), col, mat_iron, bevel=0.008,
    ))
    parts.append(make_beveled_box(
        "Firebox_Sill", (0.58, 0.130, 0.065), (cx, cy - 0.475, 0.29), col, mat_iron, bevel=0.009,
    ))
    parts.append(make_beveled_box(
        "Firebox_Lintel", (0.58, 0.118, 0.088), (cx, cy - 0.472, 0.84), col, mat_iron, bevel=0.012,
    ))
    # Iron grate bars spaced cleanly to showcase glowing coals
    for i in range(5):
        gx = cx - 0.16 + i * 0.08
        parts.append(make_beveled_cylinder(
            f"Firebox_Bar_{i}", 0.011, 0.48, (gx, cy - 0.495, 0.56), col, mat_iron,
            segments=8, bevel=0.002,
        ))
    parts.append(make_beveled_box(
        "Firebox_CrossBar", (0.44, 0.030, 0.032), (cx, cy - 0.504, 0.64), col, mat_iron, bevel=0.005,
    ))
    parts.append(make_beveled_cylinder(
        "Firebox_Latch", 0.022, 0.055, (cx + 0.22, cy - 0.525, 0.64), col, mat_brass,
        segments=10, bevel=0.005, rotation=(math.pi / 2.0, 0.0, 0.0),
    ))
    # Charred firewood logs resting inside firebox (contrast behind glowing embers)
    parts.append(make_beveled_cylinder(
        "Firebox_CharLogL", 0.042, 0.34, (cx - 0.07, cy - 0.42, 0.43), col, mat_iron_dark,
        segments=8, bevel=0.005, rotation=(0.15, 1.15, 0.35),
    ))
    parts.append(make_beveled_cylinder(
        "Firebox_CharLogR", 0.040, 0.32, (cx + 0.08, cy - 0.41, 0.44), col, mat_iron_dark,
        segments=8, bevel=0.005, rotation=(-0.12, -1.10, -0.25),
    ))

    # 6. Heavy Cast-Iron Snow-Melting Cauldron / Vat on Top (positioned forward, 100% clear of chimney!)
    vat_cy = cy - 0.04
    vat_profile = [
        (0.0, 1.18),
        (0.33, 1.18),
        (0.38, 1.25),
        (0.42, 1.38),
        (0.445, 1.49),
        (0.455, 1.53),
        (0.405, 1.535),
        (0.380, 1.46),
        (0.330, 1.34),
        (0.0, 1.33),
    ]
    parts.append(make_lathe_profile("Melting_Vat", vat_profile, (cx, vat_cy, 0.0), col, mat_iron, segments=28))

    # Flat recessed dark melt-water disc (smooth=False so no pearly bubble highlight!)
    parts.append(make_beveled_cylinder(
        "Vat_WaterPool", 0.355, 0.024, (cx, vat_cy, 1.355), col, mat_water,
        segments=24, bevel=0.002, smooth=False,
    ))
    # Small melting snow chunks resting on the grate for clear gameplay cue
    parts.append(make_sphere_sculpt(
        "MeltSnow_A", 0.095, (cx - 0.10, vat_cy - 0.04, 1.515), col, mat_snow,
        segments=10, ring_count=8, scale=(1.2, 0.9, 0.45),
    ))
    parts.append(make_sphere_sculpt(
        "MeltSnow_B", 0.075, (cx + 0.12, vat_cy + 0.07, 1.510), col, mat_snow,
        segments=10, ring_count=8, scale=(1.0, 1.1, 0.42),
    ))
    # Heavy iron snow-melting grate bars over cauldron
    for i in range(-2, 3):
        bar_len = 2.0 * math.sqrt(max(0.395 * 0.395 - (i * 0.125) ** 2, 0.03))
        parts.append(make_beveled_box(
            f"Vat_GrateBar_{i}", (bar_len, 0.022, 0.024),
            (cx, vat_cy + i * 0.125, 1.495), col, mat_iron_dark, bevel=0.004,
        ))
    parts.append(make_beveled_box(
        "Vat_GrateCross", (0.026, 0.76, 0.026), (cx, vat_cy, 1.488), col, mat_iron_dark, bevel=0.004,
    ))
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        h_pts = [
            Vector((cx + sx * 0.41, vat_cy - 0.09, 1.42)),
            Vector((cx + sx * 0.50, vat_cy - 0.09, 1.42)),
            Vector((cx + sx * 0.50, vat_cy + 0.09, 1.42)),
            Vector((cx + sx * 0.41, vat_cy + 0.09, 1.42)),
        ]
        parts.append(make_swept_tube(
            f"Vat_Handle_{tag}", h_pts, [0.015] * 4, col, mat_iron, segments=8, cap_ends=True,
        ))

    # 7. Tall Riveted Stovepipe Chimney on Rear Masonry Pedestal (100% clear of cauldron rim!)
    parts.append(make_beveled_cylinder(
        "Chimney_Flange", 0.145, 0.07, (chim_x, chim_y, 1.24), col, mat_iron, segments=20, bevel=0.008,
    ))
    parts.append(make_beveled_cylinder(
        "Chimney_Pipe", 0.105, 1.00, (chim_x, chim_y, 1.74), col, mat_iron, segments=20, bevel=0.006,
    ))
    for rz in (1.48, 1.78, 2.08):
        parts.append(make_beveled_cylinder(
            f"Chimney_Collar_{int(rz * 100)}", 0.118, 0.030, (chim_x, chim_y, rz), col, mat_iron_dark,
            segments=20, bevel=0.004,
        ))
    for k in range(4):
        ang = math.radians(k * 90.0 + 45.0)
        parts.append(make_beveled_cylinder(
            f"Chimney_Strut_{k}", 0.009, 0.12,
            (chim_x + math.cos(ang) * 0.094, chim_y + math.sin(ang) * 0.094, 2.26),
            col, mat_iron_dark, segments=6, bevel=0.002,
        ))

    # 8. Stacked Split Firewood Pile on Left Side (-X) in Iron Rack
    rack_x = -0.57
    for sy in (-0.28, 0.28):
        rack_pts = [
            Vector((rack_x - 0.13, cy + sy, 0.62)),
            Vector((rack_x - 0.13, cy + sy, 0.17)),
            Vector((rack_x + 0.12, cy + sy, 0.17)),
            Vector((rack_x + 0.12, cy + sy, 0.62)),
        ]
        parts.append(make_swept_tube(
            f"LogRack_{int(sy * 100)}", rack_pts, [0.014] * 4, col, mat_iron, segments=8, cap_ends=True,
        ))

    log_coords = [
        (-0.62, 0.225), (-0.52, 0.225),
        (-0.63, 0.320), (-0.53, 0.320),
        (-0.62, 0.415), (-0.52, 0.415),
        (-0.58, 0.505),
    ]
    for idx, (lx, lz) in enumerate(log_coords):
        log_r = 0.048 + (idx % 2) * 0.006
        log_len = 0.64 + (idx % 3) * 0.03
        parts.append(make_beveled_cylinder(
            f"Firewood_Bark_{idx}", log_r, log_len, (lx, cy, lz), col, mat_bark,
            segments=10, bevel=0.008, rotation=(math.pi / 2.0, 0.0, 0.03 * (idx - 3)),
        ))
        parts.append(make_beveled_cylinder(
            f"Firewood_End_{idx}", log_r * 0.84, log_len + 0.008, (lx, cy, lz), col, mat_wood_cut,
            segments=10, bevel=0.003, rotation=(math.pi / 2.0, 0.0, 0.03 * (idx - 3)),
        ))

    poker_pts = [
        Vector((cx + 0.58, cy - 0.14, 0.16)),
        Vector((cx + 0.52, cy - 0.08, 0.96)),
    ]
    parts.append(make_swept_tube(
        "Fire_Poker", poker_pts, [0.011, 0.012], col, mat_iron, segments=8, cap_ends=True,
    ))
    parts.append(make_sphere_sculpt(
        "Poker_Handle", 0.022, (cx + 0.52, cy - 0.08, 0.98), col, mat_brass,
        segments=10, ring_count=8, scale=(1.0, 1.0, 1.4),
    ))

    furnace_body = join_mesh_objects(parts, "Furnace_Body")
    triangulate_ngons(furnace_body)

    # Layered glowing ember coal bed + flame tongues inside front firebox (-Y)
    ember_parts: list[bpy.types.Object] = []
    ember_offsets = [
        (0.0, 0.0, 0.0, 0.16, 0.09, 0.08),
        (-0.12, -0.01, -0.02, 0.085, 0.075, 0.07),
        (0.12, -0.01, -0.02, 0.085, 0.075, 0.07),
        (-0.06, -0.02, 0.07, 0.065, 0.055, 0.09),
        (0.06, -0.02, 0.08, 0.065, 0.055, 0.10),
        (0.0, -0.02, 0.11, 0.055, 0.050, 0.11),
    ]
    for i, (ex, ey, ez, sx, sy, sz) in enumerate(ember_offsets):
        ember_parts.append(make_sphere_sculpt(
            f"Ember_{i}", 1.0, (ex, ey, ez), col, mat_embers,
            segments=10, ring_count=8, scale=(sx, sy, sz),
        ))
    embers_obj = join_mesh_objects(ember_parts, "Firebox_Embers")
    triangulate_ngons(embers_obj)
    embers_obj.parent = furnace_body
    embers_obj.location = (cx, cy - 0.43, 0.39)

    cap_profile = [
        (0.0, 0.0),
        (0.165, 0.0),
        (0.172, 0.014),
        (0.042, 0.095),
        (0.0, 0.105),
    ]
    chimney_cap = make_lathe_profile("Chimney_Cap", cap_profile, (0.0, 0.0, 0.0), col, mat_iron, segments=20)
    triangulate_ngons(chimney_cap)
    chimney_cap.parent = furnace_body
    chimney_cap.location = (chim_x, chim_y, 2.295)

    bpy.context.view_layer.update()
    all_objs = [furnace_body, embers_obj, chimney_cap]
    min_z = min(
        (obj.matrix_world @ Vector(corner)).z
        for obj in all_objs
        for corner in obj.bound_box
    )
    furnace_body.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "asset.blend"))
    export_glb(out_dir / "unload_station.glb")


if __name__ == "__main__":
    build_asset()
