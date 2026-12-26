"""High-craft stylized cast-iron and warm cedar park bench for Snow Cleaners (Blender 5.3.1)."""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "assets_src" / "3d"))
sys.path.insert(0, str(ROOT / ".blender-studio"))

from blender_kit import export, scene  # type: ignore
from craft_helpers import (  # type: ignore
    catmull_rom_sample,
    finalize_bmesh,
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_swept_tube,
)


def make_organic_snow_drift(
    name: str,
    x_min: float,
    x_max: float,
    y_center: float,
    y_half: float,
    z_base: float,
    thickness: float,
    col,
    mat,
    *,
    taper_right: bool = False,
) -> bpy.types.Object:
    """Organic, asymmetrically tapered sculpted snow drift with rounded pillowed silhouette."""
    bm = bmesh.new()
    nx, ny = 22, 8
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = x_min + (x_max - x_min) * u
        # Smooth organic oval footprint along X
        oval_x = math.sin(u * math.pi) ** 0.55
        if taper_right:
            asym = max(0.15, (1.0 - 0.65 * (u ** 1.15)))
            y_shift = 0.032 * math.sin(u * math.pi * 2.0)
        else:
            asym = 0.85 + 0.15 * math.sin(u * math.pi * 2.5 + 0.5)
            y_shift = 0.008 * math.sin(u * math.pi * 3.0)
        local_y_half = max(0.014, y_half * (0.28 + 0.72 * oval_x) * (0.55 + 0.45 * asym))
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            y_local = (v - 0.5) * 2.0 * local_y_half
            dome_y = math.sin(v * math.pi) ** 0.55
            wave = 0.010 * math.sin(u * math.pi * 3.5 + 0.6) * dome_y
            h = max(0.005, thickness * oval_x * dome_y * asym + wave * oval_x)
            y = y_center + y_shift + y_local
            top_row.append(bm.verts.new(Vector((x, y, z_base + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base - 0.004))))
        top_grid.append(top_row)
        bot_grid.append(bot_row)

    for ix in range(nx - 1):
        for iy in range(ny - 1):
            bm.faces.new((top_grid[ix][iy], top_grid[ix + 1][iy], top_grid[ix + 1][iy + 1], top_grid[ix][iy + 1]))
            bm.faces.new((bot_grid[ix][iy], bot_grid[ix][iy + 1], bot_grid[ix + 1][iy + 1], bot_grid[ix + 1][iy]))

    for ix in range(nx - 1):
        bm.faces.new((bot_grid[ix][0], bot_grid[ix + 1][0], top_grid[ix + 1][0], top_grid[ix][0]))
        bm.faces.new((top_grid[ix][ny - 1], top_grid[ix + 1][ny - 1], bot_grid[ix + 1][ny - 1], bot_grid[ix][ny - 1]))
    for iy in range(ny - 1):
        bm.faces.new((bot_grid[0][iy], top_grid[0][iy], top_grid[0][iy + 1], bot_grid[0][iy + 1]))
        bm.faces.new((top_grid[nx - 1][iy], bot_grid[nx - 1][iy], bot_grid[nx - 1][iy + 1], top_grid[nx - 1][iy + 1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_iron = make_pbr_material("Bench_CastIron", (0.075, 0.085, 0.100), metallic=0.82, roughness=0.38)
    mat_cedar_a = make_pbr_material("Bench_CedarWarm", (0.52, 0.26, 0.105), roughness=0.48)
    mat_cedar_b = make_pbr_material("Bench_CedarDeep", (0.41, 0.195, 0.075), roughness=0.54)
    mat_bronze = make_pbr_material("Bench_BronzeBolt", (0.80, 0.60, 0.20), metallic=0.90, roughness=0.24)
    mat_snow = make_pbr_material("Bench_Snow", (0.89, 0.94, 0.99), roughness=0.58, coat_weight=0.14)

    parts: list[bpy.types.Object] = []

    # Bench faces -Y (front = -Y, backrest = +Y)
    # 1. Heavy dark graphite cast-iron side frames positioned OUTSIDE slat ends (+/-0.865 m -> zero slat clipping)
    for side_idx, sx in enumerate((-0.865, 0.865)):
        # Front curved leg
        front_leg = catmull_rom_sample([
            (sx, -0.29, 0.02),
            (sx, -0.26, 0.20),
            (sx, -0.24, 0.41),
            (sx, -0.24, 0.58),
        ], samples_per_seg=4)
        parts.append(make_swept_tube(f"FrontLeg_{side_idx}", front_leg, 0.028, col, mat_iron, segments=12))

        # Back curved leg rising into backrest spine
        back_leg = catmull_rom_sample([
            (sx, 0.26, 0.02),
            (sx, 0.21, 0.22),
            (sx, 0.19, 0.42),
            (sx, 0.25, 0.65),
            (sx, 0.30, 0.82),
        ], samples_per_seg=4)
        parts.append(make_swept_tube(f"BackLeg_{side_idx}", back_leg, 0.028, col, mat_iron, segments=12))

        # Horizontal seat support rail
        seat_rail = catmull_rom_sample([
            (sx, -0.28, 0.39),
            (sx, -0.05, 0.40),
            (sx, 0.20, 0.41),
        ], samples_per_seg=3)
        parts.append(make_swept_tube(f"SeatRail_{side_idx}", seat_rail, 0.026, col, mat_iron, segments=12))

        # Scrolled armrest loop outside slats with decorative front curl
        armrest = catmull_rom_sample([
            (sx, -0.24, 0.54),
            (sx, -0.29, 0.59),
            (sx, -0.21, 0.625),
            (sx, 0.02, 0.615),
            (sx, 0.22, 0.59),
        ], samples_per_seg=4)
        parts.append(make_swept_tube(f"Armrest_{side_idx}", armrest, 0.024, col, mat_iron, segments=12))

        # Forged integrated S-scroll brace connecting front leg -> seat rail -> back leg
        scroll_a = catmull_rom_sample([
            (sx, -0.26, 0.20),
            (sx, -0.15, 0.25),
            (sx, -0.05, 0.37),
            (sx, 0.06, 0.27),
            (sx, 0.21, 0.22),
        ], samples_per_seg=4)
        parts.append(make_swept_tube(f"ForgedScroll_{side_idx}", scroll_a, 0.017, col, mat_iron, segments=10))

        # Lower decorative cast-iron arch connecting the two legs cleanly
        lower_arch = catmull_rom_sample([
            (sx, -0.27, 0.14),
            (sx, -0.03, 0.20),
            (sx, 0.22, 0.14),
        ], samples_per_seg=4)
        parts.append(make_swept_tube(f"LowerArch_{side_idx}", lower_arch, 0.016, col, mat_iron, segments=10))

        # Ground foot pads at Z=0.0..0.035
        parts.append(make_beveled_box(f"FootFront_{side_idx}", (0.09, 0.11, 0.035), (sx, -0.29, 0.018), col, mat_iron, bevel=0.008))
        parts.append(make_beveled_box(f"FootBack_{side_idx}", (0.09, 0.11, 0.035), (sx, 0.26, 0.018), col, mat_iron, bevel=0.008))

    # Solid structural horizontal tie-bar connecting the two back legs directly (physically joined at +/-0.865)
    parts.append(make_swept_tube("RearTieBar", [(-0.865, 0.21, 0.22), (0.865, 0.21, 0.22)], 0.016, col, mat_iron, segments=10))
    # Central under-seat iron strap bolted flush against seat slats and rear tie-bar
    parts.append(make_beveled_box("CenterUnderStrap", (0.045, 0.44, 0.028), (0.0, -0.03, 0.402), col, mat_iron, bevel=0.006))
    parts.append(make_swept_tube("CenterBackBrace", [(0.0, 0.17, 0.402), (0.0, 0.21, 0.22)], 0.015, col, mat_iron, segments=10))

    # 2. Four warm alternating cedar seat slats (width 1.66 m -> +/-0.83 m, clear of +/-0.865 frames)
    seat_y = [-0.215, -0.095, 0.025, 0.145]
    for i, sy in enumerate(seat_y):
        mat_s = mat_cedar_a if i % 2 == 0 else mat_cedar_b
        parts.append(make_beveled_box(f"SeatSlat_{i}", (1.66, 0.098, 0.034), (0.0, sy, 0.432), col, mat_s, bevel=0.010, segments=2))
        for bx in (-0.77, 0.77):
            parts.append(make_beveled_cylinder(f"SeatBolt_{i}_{bx}", 0.015, 0.012, (bx, sy, 0.452), col, mat_bronze, segments=10, bevel=0.003))

    # 3. Three warm alternating cedar backrest slats angled comfortably toward -Y
    back_specs = [
        (0.215, 0.545),
        (0.245, 0.665),
        (0.275, 0.785),
    ]
    for i, (by, bz) in enumerate(back_specs):
        mat_s = mat_cedar_b if i % 2 == 0 else mat_cedar_a
        parts.append(make_beveled_box(f"BackSlat_{i}", (1.66, 0.034, 0.098), (0.0, by, bz), col, mat_s, bevel=0.010, segments=2, rotation=(math.radians(-14.0), 0.0, 0.0)))
        for bx in (-0.77, 0.77):
            parts.append(make_beveled_cylinder(f"BackBolt_{i}_{bx}", 0.015, 0.012, (bx, by - 0.020, bz), col, mat_bronze, segments=10, bevel=0.003, rotation=(math.radians(76.0), 0.0, 0.0)))

    # 4. Organic, asymmetrically tapered sculpted snow drifts with rounded edges
    parts.append(make_organic_snow_drift("BackCrestSnow", -0.78, 0.78, 0.285, 0.045, 0.832, 0.044, col, mat_snow, taper_right=False))
    parts.append(make_organic_snow_drift("SeatCreaseSnow", -0.74, 0.36, 0.095, 0.115, 0.449, 0.048, col, mat_snow, taper_right=True))

    merged = join_mesh_objects(parts, "park_bench")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "park_bench.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
