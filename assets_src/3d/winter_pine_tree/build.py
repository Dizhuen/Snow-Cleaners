"""Standalone cute tiered conical evergreen winter pine with soft rounded boughs (Blender 5.3.1)."""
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
    make_lathe_profile,
    make_pbr_material,
)


def make_rounded_tier_and_snow(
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
    """Create one plump rounded scalloped clay bough tier plus snow cap exposing green rim underneath."""
    segs = lobes * 4

    # Plump sinusoidal pine bough tier
    bm_p = bmesh.new()
    bot_ring = []
    mid_ring = []
    top_ring = []
    for s in range(segs):
        ang = rot_offset + 2.0 * math.pi * s / segs
        lobe_wave = math.sin(lobes * (ang - rot_offset))
        sc = 1.0 + 0.095 * lobe_wave
        r_b = radius_bot * sc
        r_m = (radius_bot * 0.62 + radius_top * 0.38) * (1.0 + 0.045 * lobe_wave)
        z_drop = -0.028 * lobe_wave
        bot_ring.append(bm_p.verts.new(Vector((math.cos(ang) * r_b, math.sin(ang) * r_b, z_bot + z_drop))))
        mid_ring.append(bm_p.verts.new(Vector((math.cos(ang) * r_m, math.sin(ang) * r_m, z_bot + height * 0.42))))
        top_ring.append(bm_p.verts.new(Vector((math.cos(ang) * radius_top, math.sin(ang) * radius_top, z_bot + height))))
    for s in range(segs):
        sn = (s + 1) % segs
        bm_p.faces.new((bot_ring[s], bot_ring[sn], mid_ring[sn], mid_ring[s]))
        bm_p.faces.new((mid_ring[s], mid_ring[sn], top_ring[sn], top_ring[s]))
    bm_p.faces.new(list(reversed(bot_ring)))
    bm_p.faces.new(top_ring)
    bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
    parts.append(finalize_bmesh(f"{prefix}_Pine", bm_p, col, mat_pine, smooth=True))

    # Rounded scalloped snow cap raised slightly to expose a cozy green foliage rim underneath
    bm_s = bmesh.new()
    s_bot = []
    s_mid = []
    s_top = []
    for s in range(segs):
        ang = rot_offset + 2.0 * math.pi * s / segs
        lobe_wave = math.sin(lobes * (ang - rot_offset))
        r0 = radius_bot * 0.80 * (1.0 + 0.095 * lobe_wave)
        r1 = (radius_bot * 0.46 + radius_top * 0.54) * (1.0 + 0.04 * lobe_wave)
        r2 = max(0.025, radius_top * 0.96)
        z0 = z_bot + height * 0.34 - 0.032 * lobe_wave
        z1 = z_bot + height * 0.72
        z2 = z_bot + height + 0.052
        s_bot.append(bm_s.verts.new(Vector((math.cos(ang) * r0, math.sin(ang) * r0, z0))))
        s_mid.append(bm_s.verts.new(Vector((math.cos(ang) * r1, math.sin(ang) * r1, z1))))
        s_top.append(bm_s.verts.new(Vector((math.cos(ang) * r2, math.sin(ang) * r2, z2))))
    for s in range(segs):
        sn = (s + 1) % segs
        bm_s.faces.new((s_bot[s], s_bot[sn], s_mid[sn], s_mid[s]))
        bm_s.faces.new((s_mid[s], s_mid[sn], s_top[sn], s_top[s]))
    bm_s.faces.new(list(reversed(s_bot)))
    bm_s.faces.new(s_top)
    bmesh.ops.recalc_face_normals(bm_s, faces=bm_s.faces)
    parts.append(finalize_bmesh(f"{prefix}_Snow", bm_s, col, mat_snow, smooth=True))


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_trunk = make_pbr_material("Pine_Trunk", (0.3278, 0.1812, 0.0865), roughness=0.84)
    mat_pine = make_pbr_material("Pine_Foliage", (0.0685, 0.1981, 0.1070), roughness=0.84)
    mat_snow = make_pbr_material("Pine_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Smooth trunk slightly flared at Z=0
    trunk_profile = [
        (0.24, 0.00),
        (0.19, 0.14),
        (0.16, 0.36),
        (0.14, 0.68),
    ]
    parts.append(make_lathe_profile("Trunk", trunk_profile, (0.0, 0.0, 0.0), col, mat_trunk, segments=10, smooth=True))

    # 4 cute plump rounded tiered evergreen layers (~3.4m total height)
    tiers = [
        ("Tier0", 0.48, 1.12, 0.34, 0.92, 6, 0.0),
        ("Tier1", 1.18, 0.90, 0.28, 0.86, 6, math.pi / 6.0),
        ("Tier2", 1.84, 0.68, 0.20, 0.80, 5, 0.25),
        ("Tier3", 2.48, 0.48, 0.04, 0.86, 5, 0.55),
    ]
    for prefix, zb, rb, rt, h, lobes, ro in tiers:
        make_rounded_tier_and_snow(parts, prefix, zb, rb, rt, h, lobes, col, mat_pine, mat_snow, rot_offset=ro)

    merged = join_mesh_objects(parts, "winter_pine_tree")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "winter_pine_tree.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
