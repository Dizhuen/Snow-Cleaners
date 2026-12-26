"""Standalone cute tiered conical evergreen winter pine with snow caps (Blender 5.3.1)."""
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
    make_beveled_cylinder,
    make_pbr_material,
)


def make_scalloped_tier_and_snow(
    parts: list[bpy.types.Object],
    prefix: str,
    z_bot: float,
    radius_bot: float,
    radius_top: float,
    height: float,
    lobes: int,
    col: bpy.types.Collection,
    mat_pine: bpy.types.Material,
    mat_snow: bpy.types.Material,
    *,
    rot_offset: float = 0.0,
) -> None:
    """Create one stylized pine tier and its thick scalloped matte snow cap."""
    segs = lobes * 2

    bm_p = bmesh.new()
    bot_ring = []
    top_ring = []
    for s in range(segs):
        ang = rot_offset + 2.0 * math.pi * s / segs
        sc = 1.0 + 0.14 * (1.0 if s % 2 == 0 else -0.55)
        r_b = radius_bot * sc
        z_drop = -0.04 if s % 2 == 0 else 0.02
        bot_ring.append(bm_p.verts.new(Vector((math.cos(ang) * r_b, math.sin(ang) * r_b, z_bot + z_drop))))
        top_ring.append(bm_p.verts.new(Vector((math.cos(ang) * radius_top, math.sin(ang) * radius_top, z_bot + height))))
    for s in range(segs):
        sn = (s + 1) % segs
        bm_p.faces.new((bot_ring[s], bot_ring[sn], top_ring[sn], top_ring[s]))
    bm_p.faces.new(list(reversed(bot_ring)))
    bm_p.faces.new(top_ring)
    parts.append(finalize_bmesh(f"{prefix}_Pine", bm_p, col, mat_pine, smooth=True))

    bm_s = bmesh.new()
    s_bot = []
    s_mid = []
    s_top = []
    for s in range(segs):
        ang = rot_offset + 2.0 * math.pi * s / segs
        sc = 1.0 + 0.15 * (1.0 if s % 2 == 0 else -0.50)
        r0 = radius_bot * 0.90 * sc
        r1 = (radius_bot * 0.50 + radius_top * 0.50) * (0.98 + 0.05 * (1.0 if s % 2 == 0 else -1.0))
        r2 = max(0.022, radius_top * 0.92)
        z0 = z_bot + height * 0.24 - (0.045 if s % 2 == 0 else 0.0)
        z1 = z_bot + height * 0.66
        z2 = z_bot + height + 0.055
        s_bot.append(bm_s.verts.new(Vector((math.cos(ang) * r0, math.sin(ang) * r0, z0))))
        s_mid.append(bm_s.verts.new(Vector((math.cos(ang) * r1, math.sin(ang) * r1, z1))))
        s_top.append(bm_s.verts.new(Vector((math.cos(ang) * r2, math.sin(ang) * r2, z2))))
    for s in range(segs):
        sn = (s + 1) % segs
        bm_s.faces.new((s_bot[s], s_bot[sn], s_mid[sn], s_mid[s]))
        bm_s.faces.new((s_mid[s], s_mid[sn], s_top[sn], s_top[s]))
    bm_s.faces.new(list(reversed(s_bot)))
    bm_s.faces.new(s_top)
    parts.append(finalize_bmesh(f"{prefix}_Snow", bm_s, col, mat_snow, smooth=True))


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_trunk = make_pbr_material("Pine_Trunk", (0.3278, 0.1812, 0.0865), roughness=0.84)
    mat_pine = make_pbr_material("Pine_Foliage", (0.0685, 0.1981, 0.1070), roughness=0.84)
    mat_snow = make_pbr_material("Pine_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Short warm brown trunk grounded at Z=0
    parts.append(make_beveled_cylinder("Trunk", 0.18, 0.64, (0.0, 0.0, 0.32), col, mat_trunk, radius_top=0.14, segments=8, bevel=0.0))

    # 4 cute tiered conical evergreen layers (~3.4m total height) with snow caps on EVERY tier
    tiers = [
        ("Tier0", 0.48, 1.12, 0.34, 0.92, 7, 0.0),
        ("Tier1", 1.18, 0.90, 0.28, 0.86, 7, math.pi / 7.0),
        ("Tier2", 1.84, 0.68, 0.20, 0.80, 6, 0.25),
        ("Tier3", 2.48, 0.48, 0.04, 0.86, 5, 0.55),
    ]
    for prefix, zb, rb, rt, h, lobes, ro in tiers:
        make_scalloped_tier_and_snow(parts, prefix, zb, rb, rt, h, lobes, col, mat_pine, mat_snow, rot_offset=ro)

    merged = join_mesh_objects(parts, "winter_pine_tree")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "winter_pine_tree.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
