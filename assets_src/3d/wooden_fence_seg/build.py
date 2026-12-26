"""Modular 2.0m honey-brown wooden picket fence segment with snow cap (Blender 5.3.1)."""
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


def make_fence_snow_cap(
    name: str,
    width_x: float,
    y_center: float,
    y_half: float,
    heights: list[float],
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Continuous pillowy matte-clay snow drift resting across plank tops."""
    bm = bmesh.new()
    nx = len(heights)
    ny = 3
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        z_top = heights[ix]
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            y = y_center + (v - 0.5) * 2.0 * y_half
            dome_y = math.sin(v * math.pi) ** 0.5
            h = thickness * (0.45 + 0.55 * dome_y)
            top_row.append(bm.verts.new(Vector((x, y, z_top + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_top - 0.03))))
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
    mat_wood = make_pbr_material("Fence_HoneyWood", (0.3813, 0.1981, 0.0823), roughness=0.80)
    mat_snow = make_pbr_material("Fence_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 7 chamfered planks spanning 2.0m wide with slightly varied heights (0.95m - 1.12m)
    plank_heights = [1.02, 1.10, 0.98, 1.08, 1.12, 0.95, 1.04]
    count = len(plank_heights)
    total_w = 2.0
    step = total_w / count
    plank_w = step * 0.84
    for i, ph in enumerate(plank_heights):
        px = -total_w * 0.5 + step * (i + 0.5)
        parts.append(make_beveled_box(
            f"Plank_{i}", (plank_w, 0.055, ph), (px, -0.025, ph * 0.5),
            col, mat_wood, bevel=0.012, segments=1,
        ))

    # 2 horizontal rear rails connecting planks cleanly
    parts.append(make_beveled_box("RailLow", (total_w, 0.045, 0.085), (0.0, 0.025, 0.28), col, mat_wood, bevel=0.0))
    parts.append(make_beveled_box("RailHigh", (total_w, 0.045, 0.085), (0.0, 0.025, 0.74), col, mat_wood, bevel=0.0))

    # Continuous pillowy matte #F4F8FF snow cap resting on top
    parts.append(make_fence_snow_cap("FenceSnowCap", total_w, -0.02, 0.058, plank_heights, 0.095, col, mat_snow))

    merged = join_mesh_objects(parts, "wooden_fence_seg")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "wooden_fence_seg.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
