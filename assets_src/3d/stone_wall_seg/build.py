"""Modular 2.0m low courtyard stone wall segment with coping and snow cap (Blender 5.3.1)."""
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
    finalize_bmesh,
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_pbr_material,
)


def make_wall_snow_cap(
    name: str,
    width_x: float,
    y_half: float,
    z_base: float,
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Plush pillowy matte-clay snow blanket along the stone coping cap."""
    bm = bmesh.new()
    nx, ny = 9, 3
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        wave = 0.014 * math.sin(u * math.pi * 2.5 + 0.3)
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            y = (v - 0.5) * 2.0 * y_half
            dome_y = math.sin(v * math.pi) ** 0.45
            h = thickness * (0.40 + 0.60 * dome_y) + wave
            top_row.append(bm.verts.new(Vector((x, y, z_base + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base - 0.018))))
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
    mat_stone = make_pbr_material("Wall_Stone", (0.6584, 0.5711, 0.4564), roughness=0.82)
    mat_snow = make_pbr_material("Wall_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Low modular courtyard stone wall (2.0m wide x ~0.36m deep x ~0.88m tall)
    parts.append(make_beveled_box("WallBase", (2.0, 0.34, 0.14), (0.0, 0.0, 0.07), col, mat_stone, bevel=0.018, segments=1))
    parts.append(make_beveled_box("WallBody", (1.96, 0.28, 0.52), (0.0, 0.0, 0.40), col, mat_stone, bevel=0.018, segments=1))
    # Subtle end pilasters for modular rhythm
    parts.append(make_beveled_box("PilasterL", (0.18, 0.33, 0.66), (-0.91, 0.0, 0.33), col, mat_stone, bevel=0.018, segments=1))
    parts.append(make_beveled_box("PilasterR", (0.18, 0.33, 0.66), (0.91, 0.0, 0.33), col, mat_stone, bevel=0.018, segments=1))
    # Projecting coping cap
    parts.append(make_beveled_box("CopingCap", (2.04, 0.38, 0.10), (0.0, 0.0, 0.71), col, mat_stone, bevel=0.02, segments=1))
    # Plush matte #F4F8FF snow cap
    parts.append(make_wall_snow_cap("WallSnowCap", 2.04, 0.19, 0.755, 0.105, col, mat_snow))

    merged = join_mesh_objects(parts, "stone_wall_seg")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "stone_wall_seg.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
