"""Matte-clay / vinyl-toy helper_worker tracked mini-snowplow for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Exact 6 rigid hierarchical parts:
  Robot_Body (root — rounded teal dome body, dark visor, glowing cyan eyes, snow cap)
    ├── Brush_L       (left curved steel plow wing, push arm & snow lip)
    ├── Brush_R       (right curved steel plow wing, push arm & snow lip)
    ├── Wheel_L       (left chunky black rubber caterpillar track + 3 rollers)
    ├── Wheel_R       (right chunky black rubber caterpillar track + 3 rollers)
    └── Status_Beacon (glowing warm amber dome beacon + thin antenna)
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ASSETS_3D = Path(__file__).resolve().parents[1]
if str(ASSETS_3D) not in sys.path:
    sys.path.insert(0, str(ASSETS_3D))

from craft_helpers import (  # type: ignore
    catmull_rom_sample,
    finalize_and_export,
    finalize_bmesh,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_pivoted_part,
    make_snow_pillow,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _build_plow_half(
    side: float,
    tag: str,
    col: bpy.types.Collection,
    mat_plow: bpy.types.Material,
    mat_dark: bpy.types.Material,
    mat_snow: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Build one half (left or right) of the curved steel mini-snowplow blade & push arm."""
    objs: list[bpy.types.Object] = []
    bm = bmesh.new()
    nx, nz = 7, 7
    x0 = 0.0 if side > 0 else -0.34
    x1 = 0.34 if side > 0 else 0.0
    thick = 0.022
    front_grid = []
    back_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = x0 + (x1 - x0) * u
        outer = abs(x) / 0.34
        # Slight V-sweep forward at outer edges like a cozy mini-plow
        sweep_y = -0.345 + 0.042 * (outer ** 1.6)
        height_scale = 1.0 - 0.10 * (outer ** 3.0)
        f_row = []
        b_row = []
        for iz in range(nz):
            v = iz / (nz - 1)
            z = 0.028 + 0.175 * v * height_scale
            # C-shaped scoop curvature
            y = sweep_y + 0.056 * math.sin(v * math.pi * 0.85) + 0.020 * v
            f_row.append(bm.verts.new(Vector((x, y - thick * 0.5, z))))
            b_row.append(bm.verts.new(Vector((x, y + thick * 0.5, z))))
        front_grid.append(f_row)
        back_grid.append(b_row)

    for ix in range(nx - 1):
        for iz in range(nz - 1):
            bm.faces.new((front_grid[ix][iz], front_grid[ix + 1][iz], front_grid[ix + 1][iz + 1], front_grid[ix][iz + 1]))
            bm.faces.new((back_grid[ix][iz], back_grid[ix][iz + 1], back_grid[ix + 1][iz + 1], back_grid[ix + 1][iz]))
    for ix in range(nx - 1):
        bm.faces.new((back_grid[ix][0], back_grid[ix + 1][0], front_grid[ix + 1][0], front_grid[ix][0]))
        bm.faces.new((front_grid[ix][nz - 1], front_grid[ix + 1][nz - 1], back_grid[ix + 1][nz - 1], back_grid[ix][nz - 1]))
    for iz in range(nz - 1):
        bm.faces.new((back_grid[0][iz], front_grid[0][iz], front_grid[0][iz + 1], back_grid[0][iz + 1]))
        bm.faces.new((front_grid[nx - 1][iz], back_grid[nx - 1][iz], back_grid[nx - 1][iz + 1], front_grid[nx - 1][iz + 1]))

    objs.append(finalize_bmesh(f"{tag}_Blade", bm, col, mat_plow, smooth=True))

    # Rounded outer blade cap
    objs.append(
        make_beveled_cylinder(
            f"{tag}_EndCap", 0.016, 0.165, (side * 0.34, -0.285, 0.112), col, mat_dark,
            segments=10, bevel=0.006, bevel_segments=1,
        )
    )
    # Front push arm connecting blade back to robot chassis
    arm_pts = [
        (side * 0.145, -0.175, 0.112),
        (side * 0.175, -0.295, 0.105),
    ]
    objs.append(make_swept_tube(f"{tag}_PushArm", arm_pts, 0.024, col, mat_dark, segments=10))
    # Plush snow lip peeking over top edge of plow blade
    objs.append(
        make_snow_pillow(
            f"{tag}_SnowLip", (0.28, 0.075, 0.042), (side * 0.165, -0.300, 0.198), col, mat_snow,
            overhang=0.012, droop=0.010, segments=12, ring_count=6,
        )
    )
    return objs


def _build_caterpillar_track(
    side: float,
    tag: str,
    col: bpy.types.Collection,
    mat_track: bpy.types.Material,
    mat_steel: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Chunky black rubber caterpillar track loop with 3 visible rounded rollers."""
    cx = side * 0.278
    objs: list[bpy.types.Object] = []

    # Outer rubber track oval loop swept around 3-roller wheelbase
    track_pts = catmull_rom_sample([
        (cx, -0.195, 0.088),
        (cx, -0.165, 0.155),
        (cx, 0.0, 0.162),
        (cx, 0.165, 0.155),
        (cx, 0.195, 0.088),
        (cx, 0.155, 0.026),
        (cx, 0.0, 0.024),
        (cx, -0.155, 0.026),
        (cx, -0.195, 0.088),
    ], samples_per_seg=2)
    objs.append(
        make_swept_tube(f"{tag}_Belt", track_pts, 0.032, col, mat_track, segments=10, closed_loop=False)
    )
    # Rounded solid inner track frame block
    objs.append(
        make_beveled_box(
            f"{tag}_Frame", (0.068, 0.34, 0.105), (cx, 0.0, 0.092), col, mat_track,
            bevel=0.028, segments=2,
        )
    )
    # 3 visible rounded rollers per side (front, middle, rear)
    for i, ry in enumerate((-0.145, 0.0, 0.145)):
        r_rad = 0.056 if i != 1 else 0.052
        objs.append(
            make_beveled_cylinder(
                f"{tag}_Roller_{i}", r_rad, 0.102, (cx, ry, 0.090), col, mat_steel,
                segments=14, bevel=0.014, bevel_segments=2,
                rotation=(0.0, math.pi * 0.5, 0.0),
            )
        )
        objs.append(
            make_sphere_sculpt(
                f"{tag}_Hub_{i}", 0.024, (cx + side * 0.052, ry, 0.090), col, mat_track,
                scale=(0.55, 1.0, 1.0), segments=10, ring_count=6,
            )
        )
    return objs


def build_asset() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_teal = make_pbr_material("Bot_TealBody", srgb("#38B59B"), roughness=0.72, coat_weight=0.0)
    mat_visor = make_pbr_material("Bot_DarkVisor", srgb("#27323A"), roughness=0.55, coat_weight=0.0)
    mat_eye = make_pbr_material(
        "Bot_CyanEye", srgb("#E0FFFF"), roughness=0.35, coat_weight=0.0,
        emission=srgb("#E0FFFF"), emission_strength=2.6,
    )
    mat_track = make_pbr_material("Bot_RubberTrack", srgb("#2D3238"), roughness=0.84, coat_weight=0.0)
    mat_plow = make_pbr_material("Bot_SteelPlow", srgb("#9EAAB5"), metallic=0.28, roughness=0.70, coat_weight=0.0)
    mat_beacon = make_pbr_material(
        "Bot_AmberBeacon", srgb("#FFBC36"), roughness=0.40, coat_weight=0.0,
        emission=srgb("#FFBC36"), emission_strength=2.6,
    )
    mat_snow = make_pbr_material("Bot_Snow", srgb("#F4F8FC"), roughness=0.85, coat_weight=0.0)

    # Exact pivots
    body_pv = (0.0, 0.0, 0.0)
    brush_l_pv = (-0.18, -0.25, 0.11)
    brush_r_pv = (0.18, -0.25, 0.11)
    wheel_l_pv = (-0.278, 0.0, 0.090)
    wheel_r_pv = (0.278, 0.0, 0.090)
    beacon_pv = (0.0, 0.055, 0.355)

    # 1. Robot_Body: adorable rounded teal dome body, dark visor faceplate, 2 glowing cyan eyes, plush snow tuft
    body_parts = [
        # Lower rounded chassis tub
        make_beveled_box(
            "Chassis_Base", (0.46, 0.42, 0.155), (0.0, 0.015, 0.152), col, mat_teal,
            bevel=0.058, segments=3, taper_top=(0.94, 0.94),
        ),
        # Soft rounded dome cabin
        make_sphere_sculpt(
            "Cabin_Dome", 0.238, (0.0, 0.015, 0.228), col, mat_teal,
            scale=(1.04, 0.96, 0.62), segments=22, ring_count=12,
        ),
        # Cute front dark visor faceplate (faces -Y)
        make_beveled_box(
            "Visor_Faceplate", (0.285, 0.085, 0.098), (0.0, -0.195, 0.232), col, mat_visor,
            bevel=0.036, segments=3, rotation=(math.radians(14.0), 0.0, 0.0),
        ),
        # 2 glowing white-cyan eyes
        make_sphere_sculpt(
            "Eye_L", 0.028, (-0.068, -0.236, 0.236), col, mat_eye,
            scale=(1.08, 0.55, 1.08), segments=12, ring_count=6,
        ),
        make_sphere_sculpt(
            "Eye_R", 0.028, (0.068, -0.236, 0.236), col, mat_eye,
            scale=(1.08, 0.55, 1.08), segments=12, ring_count=6,
        ),
        # Rear rounded bumper/pack accent
        make_beveled_box(
            "Rear_Pack", (0.24, 0.095, 0.12), (0.0, 0.215, 0.195), col, mat_visor,
            bevel=0.032, segments=2,
        ),
        # Plush snow tuft resting slightly off-center on dome
        make_snow_pillow(
            "Dome_Snow", (0.19, 0.14, 0.048), (-0.07, -0.02, 0.365), col, mat_snow,
            overhang=0.014, droop=0.010, segments=12, ring_count=6,
        ),
    ]

    # 2 & 3. Split curved steel plow blade + push arms into Brush_L and Brush_R
    brush_l_parts = _build_plow_half(-1.0, "Brush_L", col, mat_plow, mat_track, mat_snow)
    brush_r_parts = _build_plow_half(1.0, "Brush_R", col, mat_plow, mat_track, mat_snow)

    # 4 & 5. Chunky black rubber caterpillar tracks with 3 visible rollers per side
    wheel_l_parts = _build_caterpillar_track(-1.0, "Wheel_L", col, mat_track, mat_plow)
    wheel_r_parts = _build_caterpillar_track(1.0, "Wheel_R", col, mat_track, mat_plow)

    # 6. Status_Beacon: glowing warm amber dome beacon + base collar + thin antenna
    beacon_parts = [
        make_beveled_cylinder(
            "Beacon_Base", 0.048, 0.034, (0.0, 0.055, 0.368), col, mat_visor,
            segments=14, bevel=0.010, bevel_segments=2,
        ),
        make_sphere_sculpt(
            "Beacon_Dome", 0.040, (0.0, 0.055, 0.398), col, mat_beacon,
            scale=(1.0, 1.0, 1.15), segments=14, ring_count=8,
        ),
        make_beveled_cylinder(
            "Beacon_Antenna", 0.008, 0.095, (0.078, 0.095, 0.405), col, mat_visor,
            segments=8, bevel=0.002, bevel_segments=1,
            rotation=(math.radians(-10.0), math.radians(12.0), 0.0),
        ),
        make_sphere_sculpt(
            "Beacon_Tip", 0.018, (0.088, 0.104, 0.456), col, mat_beacon,
            segments=10, ring_count=6,
        ),
    ]

    # Build exact 6 rigid pivoted parts
    body_obj = make_pivoted_part(body_parts, "Robot_Body", body_pv)
    brush_l_obj = make_pivoted_part(brush_l_parts, "Brush_L", brush_l_pv, body_obj, body_pv)
    brush_r_obj = make_pivoted_part(brush_r_parts, "Brush_R", brush_r_pv, body_obj, body_pv)
    wl_obj = make_pivoted_part(wheel_l_parts, "Wheel_L", wheel_l_pv, body_obj, body_pv)
    wr_obj = make_pivoted_part(wheel_r_parts, "Wheel_R", wheel_r_pv, body_obj, body_pv)
    beacon_obj = make_pivoted_part(beacon_parts, "Status_Beacon", beacon_pv, body_obj, body_pv)

    # Guarantee exact grounding at Z=0
    bpy.context.view_layer.update()
    all_objs = [body_obj, brush_l_obj, brush_r_obj, wl_obj, wr_obj, beacon_obj]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_objs for c in o.bound_box)
    body_obj.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "helper_worker.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build_asset()
