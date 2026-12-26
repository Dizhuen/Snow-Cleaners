"""Matte-clay / vinyl-toy snow_blower for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Width: 1.25 m along X, depth: ~0.72 m along Y.
Handlebar grips centered at exact Blender (±0.24, +0.395, +0.905) for 2-bone Arm IK.

Exact 5 rigid parts & Blender world pivots:
  Blower_Chassis (0.0,   0.0,   0.0)
    ├── Auger_Rotor  (0.0,  -0.18,  0.245)
    ├── Chute_Nozzle (0.0,  -0.08,  0.48)
    ├── Wheel_L      (-0.33, 0.16,  0.17)
    └── Wheel_R      (0.33,  0.16,  0.17)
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


def _make_pillowed_auger_hood(
    name: str,
    width_x: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Thick curved pillowed orange auger housing (open toward -Y) with soft rolled edges."""
    bm = bmesh.new()
    nx, na = 14, 12
    half_x = width_x * 0.5
    r_in = 0.212
    r_out = 0.252
    cy, cz = -0.175, 0.248
    inner_grid = []
    outer_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -half_x + width_x * u
        # Gentle pillowed arch across X width
        edge_round = 1.0 - 0.08 * ((2.0 * u - 1.0) ** 4)
        in_row = []
        out_row = []
        for ia in range(na):
            ang = math.radians(-68.0 + 188.0 * ia / (na - 1))
            dy = math.cos(ang)
            dz = math.sin(ang)
            in_row.append(bm.verts.new(Vector((x, cy + dy * r_in, cz + dz * r_in * edge_round))))
            out_row.append(bm.verts.new(Vector((x, cy + dy * r_out, cz + dz * r_out * edge_round))))
        inner_grid.append(in_row)
        outer_grid.append(out_row)

    for ix in range(nx - 1):
        for ia in range(na - 1):
            bm.faces.new((outer_grid[ix][ia], outer_grid[ix + 1][ia], outer_grid[ix + 1][ia + 1], outer_grid[ix][ia + 1]))
            bm.faces.new((inner_grid[ix][ia], inner_grid[ix][ia + 1], inner_grid[ix + 1][ia + 1], inner_grid[ix + 1][ia]))
    for ix in range(nx - 1):
        bm.faces.new((inner_grid[ix][0], inner_grid[ix + 1][0], outer_grid[ix + 1][0], outer_grid[ix][0]))
        bm.faces.new((outer_grid[ix][na - 1], outer_grid[ix + 1][na - 1], inner_grid[ix + 1][na - 1], inner_grid[ix][na - 1]))
    for ia in range(na - 1):
        bm.faces.new((inner_grid[0][ia], outer_grid[0][ia], outer_grid[0][ia + 1], inner_grid[0][ia + 1]))
        bm.faces.new((outer_grid[nx - 1][ia], inner_grid[nx - 1][ia], inner_grid[nx - 1][ia + 1], outer_grid[nx - 1][ia + 1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _make_spiral_auger(
    name: str,
    x_start: float,
    x_end: float,
    cy: float,
    cz: float,
    r_inner: float,
    r_outer: float,
    turns: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Chunky smooth vinyl-toy spiral auger ribbon blade."""
    bm = bmesh.new()
    steps = 20
    thick = 0.022
    rings = []
    for i in range(steps + 1):
        t = i / steps
        x = x_start + (x_end - x_start) * t
        ang = t * turns * 2.0 * math.pi
        ca, sa = math.cos(ang), math.sin(ang)
        p0 = Vector((x - thick * 0.5, cy + ca * r_inner, cz + sa * r_inner))
        p1 = Vector((x - thick * 0.5, cy + ca * r_outer, cz + sa * r_outer))
        p2 = Vector((x + thick * 0.5, cy + ca * r_outer, cz + sa * r_outer))
        p3 = Vector((x + thick * 0.5, cy + ca * r_inner, cz + sa * r_inner))
        rings.append([bm.verts.new(p) for p in (p0, p1, p2, p3)])

    for i in range(steps):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _build_balloon_wheel(
    tag: str,
    cx: float,
    cy: float,
    cz: float,
    col: bpy.types.Collection,
    mat_tire: bpy.types.Material,
    mat_rim: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Chunky balloon rubber tire with rounded tread lugs and silver rim."""
    objs: list[bpy.types.Object] = []
    # Main balloon tire (wide rounded cylinder)
    objs.append(
        make_beveled_cylinder(
            f"{tag}_Tire", 0.168, 0.118, (cx, cy, cz), col, mat_tire,
            segments=20, bevel=0.036, bevel_segments=3,
            rotation=(0.0, math.pi * 0.5, 0.0),
        )
    )
    # 10 rounded tread lugs around circumference
    n_lugs = 10
    for i in range(n_lugs):
        a = 2.0 * math.pi * i / n_lugs
        ly = cy + math.cos(a) * 0.162
        lz = cz + math.sin(a) * 0.162
        objs.append(
            make_beveled_box(
                f"{tag}_Lug_{i}", (0.106, 0.030, 0.036), (cx, ly, lz), col, mat_tire,
                bevel=0.010, segments=1, rotation=(a, 0.0, 0.0),
            )
        )
    # Silver rim disc & hub cap
    objs.append(
        make_beveled_cylinder(
            f"{tag}_Rim", 0.092, 0.126, (cx, cy, cz), col, mat_rim,
            segments=16, bevel=0.016, bevel_segments=2,
            rotation=(0.0, math.pi * 0.5, 0.0),
        )
    )
    objs.append(
        make_sphere_sculpt(
            f"{tag}_Hub", 0.042, (cx + (-0.056 if cx < 0 else 0.056), cy, cz), col, mat_rim,
            scale=(0.55, 1.0, 1.0), segments=12, ring_count=6,
        )
    )
    return objs


def build() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_orange = make_pbr_material("Blower_Orange", srgb("#E86425"), roughness=0.72, coat_weight=0.0)
    mat_metal = make_pbr_material("Blower_Silver", srgb("#B5BEC7"), metallic=0.35, roughness=0.68, coat_weight=0.0)
    mat_dark = make_pbr_material("Blower_Charcoal", srgb("#3E434A"), roughness=0.78, coat_weight=0.0)
    mat_rubber = make_pbr_material("Blower_Rubber", srgb("#2D3238"), roughness=0.84, coat_weight=0.0)
    mat_snow = make_pbr_material("Blower_Snow", srgb("#F4F8FC"), roughness=0.85, coat_weight=0.0)

    # Exact world pivots
    chassis_pv = (0.0, 0.0, 0.0)
    auger_pv = (0.0, -0.18, 0.245)
    chute_pv = (0.0, -0.08, 0.48)
    wheel_l_pv = (-0.33, 0.16, 0.17)
    wheel_r_pv = (0.33, 0.16, 0.17)

    # 1. Blower_Chassis: pillowed orange auger hood (1.25m wide), rounded engine, handlebars, grips, snow caps
    hood_w = 1.25
    chassis_parts = [
        _make_pillowed_auger_hood("Auger_Hood", hood_w, col, mat_orange),
        # Soft rounded side cheek plates enclosing the auger ends
        make_beveled_box(
            "Hood_Side_L", (0.048, 0.36, 0.38), (-hood_w * 0.5 + 0.024, -0.145, 0.235), col, mat_orange,
            bevel=0.022, segments=2,
        ),
        make_beveled_box(
            "Hood_Side_R", (0.048, 0.36, 0.38), (hood_w * 0.5 - 0.024, -0.145, 0.235), col, mat_orange,
            bevel=0.022, segments=2,
        ),
        # Rounded skid shoes on lower hood corners
        make_beveled_box(
            "Skid_L", (0.056, 0.16, 0.036), (-0.54, -0.18, 0.018), col, mat_metal,
            bevel=0.014, segments=2,
        ),
        make_beveled_box(
            "Skid_R", (0.056, 0.16, 0.036), (0.54, -0.18, 0.018), col, mat_metal,
            bevel=0.014, segments=2,
        ),
        # Rounded orange neck cowling joining hood to engine
        make_beveled_box(
            "Hood_Cowling", (0.54, 0.24, 0.30), (0.0, 0.03, 0.34), col, mat_orange,
            bevel=0.055, segments=3, taper_top=(0.88, 0.90),
        ),
        # Rounded dark charcoal engine block
        make_beveled_box(
            "Engine_Block", (0.42, 0.30, 0.28), (0.0, 0.18, 0.38), col, mat_dark,
            bevel=0.060, segments=3, taper_top=(0.90, 0.88),
        ),
        # Cute round fuel cap on engine top
        make_beveled_cylinder(
            "Engine_Cap", 0.048, 0.045, (-0.11, 0.17, 0.53), col, mat_orange,
            segments=12, bevel=0.012, bevel_segments=2,
        ),
        # Rear wheel axle connecting Wheel_L and Wheel_R
        make_beveled_cylinder(
            "Rear_Axle", 0.028, 0.68, (0.0, 0.16, 0.17), col, mat_metal,
            segments=12, bevel=0.006, bevel_segments=1,
            rotation=(0.0, math.pi * 0.5, 0.0),
        ),
        # Plush snow caps resting on hood & engine
        make_snow_pillow(
            "Hood_Snow_L", (0.36, 0.20, 0.075), (-0.34, -0.16, 0.49), col, mat_snow,
            overhang=0.020, droop=0.016, segments=14, ring_count=7,
        ),
        make_snow_pillow(
            "Hood_Snow_R", (0.32, 0.18, 0.068), (0.36, -0.15, 0.488), col, mat_snow,
            overhang=0.018, droop=0.014, segments=14, ring_count=7,
        ),
        make_snow_pillow(
            "Engine_Snow", (0.26, 0.16, 0.056), (0.06, 0.20, 0.525), col, mat_snow,
            overhang=0.016, droop=0.014, segments=12, ring_count=6,
        ),
        # Twin thin dark push handlebars rising toward exact grip targets (±0.24, +0.395, +0.905)
        make_swept_tube(
            "Handlebar_L",
            catmull_rom_sample([
                (-0.18, 0.22, 0.34),
                (-0.22, 0.30, 0.62),
                (-0.24, 0.38, 0.875),
                (-0.24, 0.395, 0.905),
            ], samples_per_seg=2),
            0.018, col, mat_dark, segments=10,
        ),
        make_swept_tube(
            "Handlebar_R",
            catmull_rom_sample([
                (0.18, 0.22, 0.34),
                (0.22, 0.30, 0.62),
                (0.24, 0.38, 0.875),
                (0.24, 0.395, 0.905),
            ], samples_per_seg=2),
            0.018, col, mat_dark, segments=10,
        ),
        # Rounded handlebar grips centered at exact (±0.24, +0.395, +0.905)
        make_beveled_cylinder(
            "Grip_L", 0.028, 0.115, (-0.24, 0.395, 0.905), col, mat_rubber,
            segments=12, bevel=0.012, bevel_segments=2,
            rotation=(0.0, math.pi * 0.5, 0.0),
        ),
        make_beveled_cylinder(
            "Grip_R", 0.028, 0.115, (0.24, 0.395, 0.905), col, mat_rubber,
            segments=12, bevel=0.012, bevel_segments=2,
            rotation=(0.0, math.pi * 0.5, 0.0),
        ),
        # Rounded orange control console connecting the twin bars
        make_beveled_box(
            "Control_Console", (0.38, 0.10, 0.12), (0.0, 0.365, 0.875), col, mat_orange,
            bevel=0.032, segments=3, rotation=(math.radians(-22.0), 0.0, 0.0),
        ),
        # Cute chunky toggle knob on console
        make_sphere_sculpt(
            "Console_Knob", 0.022, (0.08, 0.38, 0.945), col, mat_dark,
            segments=10, ring_count=6,
        ),
    ]

    # 2. Auger_Rotor: central shaft + left/right spiral blades + center orange paddle
    auger_parts = [
        make_beveled_cylinder(
            "Auger_Shaft", 0.032, 1.16, (0.0, -0.18, 0.245), col, mat_dark,
            segments=12, bevel=0.008, bevel_segments=1,
            rotation=(0.0, math.pi * 0.5, 0.0),
        ),
        _make_spiral_auger(
            "Auger_Spiral_L", -0.56, -0.05, -0.18, 0.245, 0.032, 0.175, 1.65, col, mat_metal
        ),
        _make_spiral_auger(
            "Auger_Spiral_R", 0.56, 0.05, -0.18, 0.245, 0.032, 0.175, 1.65, col, mat_metal
        ),
        make_beveled_box(
            "Auger_Paddle_A", (0.09, 0.028, 0.29), (0.0, -0.18, 0.245), col, mat_orange,
            bevel=0.010, segments=2,
        ),
        make_beveled_box(
            "Auger_Paddle_B", (0.09, 0.29, 0.028), (0.0, -0.18, 0.245), col, mat_orange,
            bevel=0.010, segments=2,
        ),
    ]

    # 3. Chute_Nozzle: curved bright orange discharge chute + rounded deflector hood
    chute_pts = catmull_rom_sample([
        (0.0, -0.08, 0.48),
        (0.0, -0.09, 0.64),
        (0.0, -0.13, 0.78),
        (0.0, -0.22, 0.85),
    ], samples_per_seg=2)
    chute_parts = [
        make_beveled_cylinder(
            "Chute_Collar", 0.105, 0.06, (0.0, -0.08, 0.49), col, mat_dark,
            segments=16, bevel=0.014, bevel_segments=2,
        ),
        make_swept_tube(
            "Chute_Tube", chute_pts, [0.082, 0.080, 0.076, 0.070], col, mat_orange,
            segments=14, smooth=True,
        ),
        make_sphere_sculpt(
            "Chute_Deflector", 0.088, (0.0, -0.23, 0.865), col, mat_orange,
            scale=(1.05, 1.25, 0.68), segments=14, ring_count=8,
            rotation=(math.radians(28.0), 0.0, 0.0),
        ),
    ]

    # 4 & 5. Balloon treaded wheels with silver rims
    wheel_l_parts = _build_balloon_wheel("Wheel_L", -0.33, 0.16, 0.17, col, mat_rubber, mat_metal)
    wheel_r_parts = _build_balloon_wheel("Wheel_R", 0.33, 0.16, 0.17, col, mat_rubber, mat_metal)

    # Build exact 5 rigid pivoted parts
    chassis_obj = make_pivoted_part(chassis_parts, "Blower_Chassis", chassis_pv)
    auger_obj = make_pivoted_part(auger_parts, "Auger_Rotor", auger_pv, chassis_obj, chassis_pv)
    chute_obj = make_pivoted_part(chute_parts, "Chute_Nozzle", chute_pv, chassis_obj, chassis_pv)
    wl_obj = make_pivoted_part(wheel_l_parts, "Wheel_L", wheel_l_pv, chassis_obj, chassis_pv)
    wr_obj = make_pivoted_part(wheel_r_parts, "Wheel_R", wheel_r_pv, chassis_obj, chassis_pv)

    # Ground at Z=0
    bpy.context.view_layer.update()
    all_parts = [chassis_obj, auger_obj, chute_obj, wl_obj, wr_obj]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_parts for c in o.bound_box)
    chassis_obj.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "snow_blower.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build()
