"""Modular 2.0m low courtyard stone wall with real 3D interlocking blocks (Blender 5.3.1)."""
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


def _srgb(hex_str: str) -> tuple[float, float, float]:
    h = hex_str.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i : i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2])


def make_rounded_snow_ridge(
    name: str,
    width_x: float,
    y_half: float,
    z_base: float,
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nx: int = 11,
    ny: int = 7,
) -> bpy.types.Object:
    """Thick rounded pillowy snow cap with outward-facing normals and soft rounded lips."""
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        edge_x = math.sin(u * math.pi) ** 0.30 if (ix == 0 or ix == nx - 1) else 1.0
        wave_h = 1.0 + 0.10 * math.sin(u * math.pi * 3.0 + 0.4)
        wave_w = 1.0 + 0.05 * math.sin(u * math.pi * 2.0 + 0.8)
        eff_y = y_half * wave_w * (0.88 + 0.12 * edge_x)
        eff_h = height * wave_h * (0.72 + 0.28 * edge_x)
        # Closed rounded capsule cross-section in (Y, Z)
        ring: list[bmesh.types.BMVert] = []
        pts_in_ring = ny * 2 - 2
        for s in range(pts_in_ring):
            ang = 2.0 * math.pi * s / pts_in_ring
            ly = math.cos(ang) * eff_y
            sz = math.sin(ang)
            if sz >= 0.0:
                lz = z_base + (sz ** 0.72) * eff_h
            else:
                lz = z_base + sz * 0.022
            ring.append(bm.verts.new(Vector((x, ly, lz))))
        rings.append(ring)

    n_ring = len(rings[0])
    for ix in range(nx - 1):
        r0, r1 = rings[ix], rings[ix + 1]
        for s in range(n_ring):
            sn = (s + 1) % n_ring
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    # End caps with outward normals
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay stone palette (linear RGB)
    mat_stone_a = make_pbr_material("Wall_StoneWarm", (0.6584, 0.5711, 0.4564), roughness=0.82)
    mat_stone_b = make_pbr_material("Wall_StoneTaupe", _srgb("#BDB09F"), roughness=0.85)
    mat_mortar = make_pbr_material("Wall_Mortar", _srgb("#8C8073"), roughness=0.92)
    mat_snow = make_pbr_material("Wall_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Recessed mortar core (slightly narrower & thinner than stone courses so zero coplanar z-fighting)
    parts.append(make_beveled_box("MortarCore", (1.92, 0.24, 0.64), (0.0, 0.0, 0.32), col, mat_mortar, bevel=0.0))

    # 3 staggered interlocking courses of real 3D beveled stone blocks
    courses = [
        # (z_center, height, widths, y_jitters)
        (0.11, 0.20, [0.46, 0.56, 0.44, 0.52], [0.012, -0.010, 0.014, -0.008]),
        (0.33, 0.20, [0.34, 0.52, 0.48, 0.38, 0.26], [-0.012, 0.012, -0.008, 0.010, -0.010]),
        (0.55, 0.20, [0.50, 0.42, 0.56, 0.50], [0.010, -0.012, 0.008, -0.010]),
    ]
    total_w = 1.98
    for ci, (cz, ch, widths, jitters) in enumerate(courses):
        sum_w = sum(widths)
        x_cur = -total_w * 0.5
        for bi, (w_raw, yj) in enumerate(zip(widths, jitters)):
            bw = (w_raw / sum_w) * total_w
            bx = x_cur + bw * 0.5
            x_cur += bw
            mat_b = mat_stone_a if (ci + bi) % 2 == 0 else mat_stone_b
            parts.append(make_beveled_box(
                f"Stone_{ci}_{bi}", (bw - 0.022, 0.32 + abs(yj), ch - 0.016),
                (bx, yj, cz), col, mat_b, bevel=0.018, segments=1,
            ))

    # Projecting stone coping cap (slightly wider & deeper)
    parts.append(make_beveled_box(
        "CopingCap", (2.06, 0.39, 0.105), (0.0, 0.0, 0.71),
        col, mat_stone_a, bevel=0.022, segments=1,
    ))

    # Thick rounded pillowy matte #F4F8FF snow cap
    parts.append(make_rounded_snow_ridge("WallSnowCap", 2.04, 0.205, 0.765, 0.115, col, mat_snow, nx=11, ny=7))

    merged = join_mesh_objects(parts, "stone_wall_seg")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "stone_wall_seg.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
