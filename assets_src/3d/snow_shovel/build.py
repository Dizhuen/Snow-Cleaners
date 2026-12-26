"""Matte-clay / vinyl-toy snow_shovel (exact 0.850 m X width) for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Single merged mesh `snow_shovel`.
Compact wooden T/D-grip & shaft pass cleanly through exact Blender IK points:
  (-0.04, +0.266, +0.548) and (+0.035, +0.150, +0.415).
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
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_rounded_scoop_blade(
    name: str,
    width_x: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Thick curved matte-clay snow-pusher scoop blade with rounded vinyl-toy corners."""
    bm = bmesh.new()
    nx, nz = 18, 8
    half_x = width_x * 0.5
    thick = 0.026
    front_grid = []
    back_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -half_x + width_x * u
        edge_t = abs(2.0 * u - 1.0)
        # Soft corner rounding along top/front edges
        corner_round = 1.0 - 0.14 * (edge_t ** 4.0)
        wing_fwd = -0.048 * (edge_t ** 2.2)
        top_height = 0.255 * corner_round
        f_row = []
        b_row = []
        for iz in range(nz):
            v = iz / (nz - 1)
            z = 0.008 + top_height * v
            # Bottom lip hugs Z=0.008 with thickness so blade touches Z=0 cleanly
            y_curve = -0.22 + 0.135 * math.sin(v * math.pi * 0.80) + 0.032 * v + wing_fwd
            # Slight pillowy taper at outer left/right edges
            local_t = thick * (0.72 if iz in (0, nz - 1) else 1.0)
            f_row.append(bm.verts.new(Vector((x, y_curve - local_t * 0.5, z))))
            b_row.append(bm.verts.new(Vector((x, y_curve + local_t * 0.5, z))))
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

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_blade = make_pbr_material("Shovel_DarkSteel", srgb("#5C646E"), metallic=0.25, roughness=0.70, coat_weight=0.0)
    mat_wood = make_pbr_material("Shovel_WarmWood", srgb("#8F6A48"), roughness=0.78, coat_weight=0.0)
    mat_grip = make_pbr_material("Shovel_GripWood", srgb("#7C5839"), roughness=0.74, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 1. Exact 0.850 m wide dark steel curved scoop blade with rounded vinyl-toy corners
    blade_w = 0.850
    parts.append(_make_rounded_scoop_blade("Shovel_Blade", blade_w, col, mat_blade))

    # Rounded front wear-edge tube hugging bottom of blade (keeps exact 0.850 m width)
    lip_pts = [
        (-0.415, -0.268, 0.014),
        (-0.220, -0.232, 0.014),
        (0.0, -0.220, 0.014),
        (0.220, -0.232, 0.014),
        (0.415, -0.268, 0.014),
    ]
    parts.append(make_swept_tube("Shovel_WearLip", lip_pts, 0.014, col, mat_blade, segments=10))

    # Soft reinforcement ribs on back of blade
    for rx in (-0.22, 0.0, 0.22):
        parts.append(
            make_beveled_box(
                f"Shovel_Rib_{rx:.2f}", (0.036, 0.028, 0.165), (rx, -0.095, 0.125), col, mat_blade,
                bevel=0.010, segments=2, rotation=(math.radians(-26.0), 0.0, 0.0),
            )
        )

    # 2. Warm rounded socket collar bridging blade center to wooden shaft
    parts.append(
        make_beveled_cylinder(
            "Shovel_Socket", 0.032, 0.10, (0.0, -0.055, 0.18), col, mat_blade,
            radius_top=0.026, segments=12, bevel=0.008, bevel_segments=1,
            rotation=(math.radians(-38.0), 0.0, 0.0),
        )
    )

    # 3. Warm wooden shaft passing cleanly through lower IK hand grip (+0.035, +0.150, +0.415)
    #    up to the D-grip base near (0.0, +0.235, +0.515)
    shaft_pts = catmull_rom_sample([
        (0.0, -0.04, 0.20),
        (0.018, 0.065, 0.315),
        (0.035, 0.150, 0.415),  # Exact lower hand IK target
        (0.012, 0.215, 0.495),
        (0.0, 0.242, 0.520),
    ], samples_per_seg=2)
    parts.append(make_swept_tube("Shovel_Shaft", shaft_pts, 0.022, col, mat_wood, segments=12))

    # 4. Compact wooden D/T-grip passing cleanly through upper IK hand grip (-0.04, +0.266, +0.548)
    grip_bar_pts = [
        (-0.082, 0.266, 0.548),
        (-0.040, 0.266, 0.548),  # Exact upper hand IK target
        (0.0, 0.266, 0.548),
        (0.040, 0.266, 0.548),
        (0.082, 0.266, 0.548),
    ]
    parts.append(make_swept_tube("Shovel_DGripBar", grip_bar_pts, 0.021, col, mat_grip, segments=12))

    # Rounded side cheeks connecting shaft neck to D-grip crossbar
    for side in (-1.0, 1.0):
        cheek_pts = catmull_rom_sample([
            (0.0, 0.238, 0.515),
            (side * 0.062, 0.252, 0.530),
            (side * 0.076, 0.266, 0.548),
        ], samples_per_seg=2)
        parts.append(make_swept_tube(f"Shovel_DGripArm_{side:+.0f}", cheek_pts, 0.017, col, mat_grip, segments=10))
        parts.append(
            make_sphere_sculpt(
                f"Shovel_DGripCap_{side:+.0f}", 0.021, (side * 0.082, 0.266, 0.548), col, mat_grip,
                segments=10, ring_count=6,
            )
        )

    merged = join_mesh_objects(parts, "snow_shovel")
    # Ground Z only so exact X/Y coordinates of both IK hand grips remain preserved
    ground_bottom_center([merged], center_xy=False)

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "snow_shovel.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build()
