"""Cozy curved dark-iron and warm wood park bench with full snow blanket (Blender 5.3.1)."""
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
    make_pbr_material,
    make_swept_tube,
)


def make_pillowy_blanket(
    name: str,
    width_x: float,
    y_center: float,
    y_half: float,
    z_base: float,
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nx: int = 12,
    ny: int = 5,
    tilt_x_deg: float = 0.0,
) -> bpy.types.Object:
    """Continuous pillowy matte-clay snow blanket along X."""
    bm = bmesh.new()
    top_grid = []
    bot_grid = []
    rad = math.radians(tilt_x_deg)
    cs, sn = math.cos(rad), math.sin(rad)
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        oval_x = math.sin(u * math.pi) ** 0.36
        wave = 0.012 * math.sin(u * math.pi * 3.0 + 0.4)
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            ly = (v - 0.5) * 2.0 * y_half
            dome_y = math.sin(v * math.pi) ** 0.45
            h = max(0.012, thickness * (0.28 + 0.72 * oval_x * dome_y) + wave * dome_y)
            # Local tilted coordinates around (y_center, z_base)
            ry_top = ly * cs - h * sn
            rz_top = ly * sn + h * cs
            ry_bot = ly * cs - (-0.008) * sn
            rz_bot = ly * sn + (-0.008) * cs
            top_row.append(bm.verts.new(Vector((x, y_center + ry_top, z_base + rz_top))))
            bot_row.append(bm.verts.new(Vector((x, y_center + ry_bot, z_base + rz_bot))))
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

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_iron = make_pbr_material("Bench_DarkIron", (0.0595, 0.0704, 0.0844), metallic=0.55, roughness=0.52)
    mat_wood = make_pbr_material("Bench_Wood", (0.3278, 0.1812, 0.0865), roughness=0.78)
    mat_snow = make_pbr_material("Bench_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Bench faces -Y (front = -Y, backrest = +Y)
    for side_idx, sx in enumerate((-0.82, 0.82)):
        front_leg = catmull_rom_sample([
            (sx, -0.28, 0.015),
            (sx, -0.25, 0.22),
            (sx, -0.23, 0.42),
            (sx, -0.23, 0.59),
        ], samples_per_seg=2)
        parts.append(make_swept_tube(f"FrontLeg_{side_idx}", front_leg, 0.030, col, mat_iron, segments=8))

        back_leg = catmull_rom_sample([
            (sx, 0.25, 0.015),
            (sx, 0.21, 0.22),
            (sx, 0.19, 0.42),
            (sx, 0.26, 0.72),
            (sx, 0.30, 0.84),
        ], samples_per_seg=2)
        parts.append(make_swept_tube(f"BackLeg_{side_idx}", back_leg, 0.030, col, mat_iron, segments=8))

        armrest = catmull_rom_sample([
            (sx, -0.25, 0.59),
            (sx, -0.02, 0.61),
            (sx, 0.22, 0.58),
        ], samples_per_seg=2)
        parts.append(make_swept_tube(f"Armrest_{side_idx}", armrest, 0.024, col, mat_iron, segments=8))

        seat_rail = [
            (sx, -0.25, 0.39),
            (sx, 0.20, 0.40),
        ]
        parts.append(make_swept_tube(f"SeatRail_{side_idx}", seat_rail, 0.025, col, mat_iron, segments=8))

    # Rear tie bar
    parts.append(make_swept_tube("RearTieBar", [(-0.82, 0.21, 0.22), (0.82, 0.21, 0.22)], 0.018, col, mat_iron, segments=6))

    # Warm weathered wooden slats (#9B7653) — 3 seat slats + 2 wide back slats
    for i, sy in enumerate((-0.18, -0.02, 0.14)):
        parts.append(make_beveled_box(f"SeatSlat_{i}", (1.60, 0.125, 0.038), (0.0, sy, 0.428), col, mat_wood, bevel=0.010, segments=1))
    for i, (by, bz) in enumerate(((0.22, 0.58), (0.26, 0.76))):
        parts.append(make_beveled_box(
            f"BackSlat_{i}", (1.60, 0.038, 0.135), (0.0, by, bz),
            col, mat_wood, bevel=0.010, segments=1, rotation=(math.radians(-14.0), 0.0, 0.0),
        ))

    # Continuous plush pillowy matte #F4F8FF snow blanket along BOTH full seat and backrest
    parts.append(make_pillowy_blanket("SeatSnowBlanket", 1.56, -0.02, 0.20, 0.448, 0.068, col, mat_snow, nx=12, ny=5, tilt_x_deg=0.0))
    parts.append(make_pillowy_blanket("BackSnowBlanket", 1.56, 0.275, 0.065, 0.828, 0.064, col, mat_snow, nx=12, ny=4, tilt_x_deg=-8.0))

    merged = join_mesh_objects(parts, "park_bench")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "park_bench.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
