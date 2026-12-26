"""Modular 2.0m honey-brown wooden picket fence with rounded pillowy snow ridge (Blender 5.3.1)."""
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


def make_rounded_fence_snow_ridge(
    name: str,
    width_x: float,
    y_center: float,
    y_half: float,
    heights: list[float],
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Thick rounded capsule/pillowy snow ridge following plank tops with subtle width undulation."""
    bm = bmesh.new()
    nx = len(heights) * 2 - 1
    pts_in_ring = 8
    rings: list[list[bmesh.types.BMVert]] = []

    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        # Interpolate plank height smoothly across X
        f_idx = u * (len(heights) - 1)
        i0 = min(len(heights) - 1, int(f_idx))
        i1 = min(len(heights) - 1, i0 + 1)
        frac = f_idx - i0
        z_top = heights[i0] * (1.0 - frac) + heights[i1] * frac

        edge_x = 0.86 if (ix == 0 or ix == nx - 1) else 1.0
        w_und = 1.0 + 0.14 * math.sin(u * math.pi * 5.0 + 0.4)
        eff_y = y_half * w_und * edge_x
        eff_h = height * (0.90 + 0.12 * math.cos(u * math.pi * 4.0)) * edge_x

        ring: list[bmesh.types.BMVert] = []
        for s in range(pts_in_ring):
            ang = 2.0 * math.pi * s / pts_in_ring
            ly = y_center + math.cos(ang) * eff_y
            sz = math.sin(ang)
            if sz >= 0.0:
                lz = z_top - 0.015 + (sz ** 0.72) * eff_h
            else:
                lz = z_top - 0.015 + sz * 0.042
            ring.append(bm.verts.new(Vector((x, ly, lz))))
        rings.append(ring)

    for ix in range(nx - 1):
        r0, r1 = rings[ix], rings[ix + 1]
        for s in range(pts_in_ring):
            sn = (s + 1) % pts_in_ring
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_wood = make_pbr_material("Fence_HoneyWood", (0.3813, 0.1981, 0.0823), roughness=0.80)
    mat_snow = make_pbr_material("Fence_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 7 softly rounded chamfered planks spanning 2.0m wide (0.95m - 1.12m)
    plank_heights = [1.02, 1.10, 0.98, 1.08, 1.12, 0.95, 1.04]
    count = len(plank_heights)
    total_w = 2.0
    step = total_w / count
    plank_w = step * 0.84
    for i, ph in enumerate(plank_heights):
        px = -total_w * 0.5 + step * (i + 0.5)
        parts.append(make_beveled_box(
            f"Plank_{i}", (plank_w, 0.058, ph), (px, -0.025, ph * 0.5),
            col, mat_wood, bevel=0.022, segments=2,
        ))

    # 2 horizontal rear rails connecting planks cleanly
    parts.append(make_beveled_box("RailLow", (total_w, 0.045, 0.085), (0.0, 0.025, 0.28), col, mat_wood, bevel=0.008, segments=1))
    parts.append(make_beveled_box("RailHigh", (total_w, 0.045, 0.085), (0.0, 0.025, 0.74), col, mat_wood, bevel=0.008, segments=1))

    # Thick rounded capsule/pillowy matte #F4F8FF snow ridge closely following plank tops
    parts.append(make_rounded_fence_snow_ridge("FenceSnowCap", total_w, -0.015, 0.072, plank_heights, 0.105, col, mat_snow))

    merged = join_mesh_objects(parts, "wooden_fence_seg")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "wooden_fence_seg.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
