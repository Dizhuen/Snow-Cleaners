"""Cozy tapered dark-iron street lamp with aligned hexagonal glowing lantern (Blender 5.3.1)."""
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
    make_lathe_profile,
    make_pbr_material,
    make_sphere_sculpt,
)


def make_hex_frustum(
    name: str,
    r_bot: float,
    r_top: float,
    z_bot: float,
    z_top: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 6,
    angle_offset: float = 0.0,
    smooth: bool = False,
) -> bpy.types.Object:
    """Exact hexagonal frustum with explicit angular alignment."""
    bm = bmesh.new()
    bot = []
    top = []
    for s in range(segments):
        ang = angle_offset + 2.0 * math.pi * s / segments
        bot.append(bm.verts.new(Vector((math.cos(ang) * r_bot, math.sin(ang) * r_bot, z_bot))))
        top.append(bm.verts.new(Vector((math.cos(ang) * r_top, math.sin(ang) * r_top, z_top))))
    for s in range(segments):
        sn = (s + 1) % segments
        bm.faces.new((bot[s], bot[sn], top[sn], top[s]))
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_aligned_hex_snow_cap(
    name: str,
    z_base: float,
    radius_outer: float,
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    angle_offset: float = 0.0,
) -> bpy.types.Object:
    """Rounded overhanging hexagonal snow cap aligned 1:1 with the hexagonal lantern roof."""
    bm = bmesh.new()
    segs = 6
    rings_def = [
        (radius_outer * 1.00, z_base - 0.025),
        (radius_outer * 1.09, z_base + 0.015),
        (radius_outer * 1.03, z_base + 0.055),
        (radius_outer * 0.68, z_base + height * 0.56),
        (radius_outer * 0.24, z_base + height * 0.92),
    ]
    rings = []
    for r, z in rings_def:
        ring = []
        for s in range(segs):
            ang = angle_offset + 2.0 * math.pi * s / segs
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_iron = make_pbr_material("Lamp_DarkIron", (0.0595, 0.0704, 0.0844), metallic=0.55, roughness=0.52)
    mat_glow = make_pbr_material(
        "Lamp_WarmGlow", (1.0, 0.66, 0.16),
        roughness=0.26, emission=(1.0, 0.66, 0.16), emission_strength=2.6,
    )
    mat_snow = make_pbr_material("Lamp_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Shared hex orientation so lantern base, glass, ribs, rim, roof & snow cap align 1:1
    hex_angle = 0.0

    # 1. Ornate chamfered octagonal plinth base (Z = 0.0 .. 0.72)
    plinth_profile = [
        (0.28, 0.00),
        (0.28, 0.12),
        (0.22, 0.20),
        (0.19, 0.50),
        (0.22, 0.56),
        (0.13, 0.72),
    ]
    parts.append(make_lathe_profile("PlinthBase", plinth_profile, (0.0, 0.0, 0.0), col, mat_iron, segments=8, smooth=False))

    # 2. Tapered fluted dark-iron post (Z = 0.70 .. 2.74)
    post_profile = [
        (0.105, 0.70),
        (0.088, 1.25),
        (0.105, 1.32),
        (0.080, 1.38),
        (0.068, 2.52),
        (0.098, 2.60),
        (0.086, 2.66),
        (0.130, 2.74),
    ]
    parts.append(make_lathe_profile("TaperedPost", post_profile, (0.0, 0.0, 0.0), col, mat_iron, segments=10, smooth=True))

    # 3. Hexagonal lantern housing with warm amber glow (Z = 2.72 .. 3.24)
    parts.append(make_hex_frustum("LanternBaseRing", 0.175, 0.145, 2.72, 2.78, col, mat_iron, angle_offset=hex_angle))
    parts.append(make_hex_frustum("LanternGlass", 0.135, 0.195, 2.78, 3.19, col, mat_glow, angle_offset=hex_angle))

    # 6 slim corner cage ribs aligned directly with the 6 hex vertices
    for i in range(6):
        ang = hex_angle + 2.0 * math.pi * i / 6.0
        mx, my = math.cos(ang) * 0.170, math.sin(ang) * 0.170
        parts.append(make_beveled_cylinder(
            f"CageRib_{i}", 0.015, 0.44, (mx, my, 2.985),
            col, mat_iron, segments=5, bevel=0.0,
            rotation=(math.sin(ang) * 0.14, -math.cos(ang) * 0.14, 0.0),
            smooth=False,
        ))

    # 4. Pointed hexagonal cap + decorative finial + aligned overhanging snow cap
    parts.append(make_hex_frustum("LanternRim", 0.255, 0.225, 3.185, 3.24, col, mat_iron, angle_offset=hex_angle))
    parts.append(make_hex_frustum("LanternRoof", 0.238, 0.04, 3.24, 3.47, col, mat_iron, angle_offset=hex_angle))
    parts.append(make_sphere_sculpt("Finial", 0.044, (0.0, 0.0, 3.52), col, mat_iron, segments=8, ring_count=6))
    parts.append(make_aligned_hex_snow_cap("RoofSnowCap", 3.245, 0.252, 0.25, col, mat_snow, angle_offset=hex_angle))

    merged = join_mesh_objects(parts, "street_lamp")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "street_lamp.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
