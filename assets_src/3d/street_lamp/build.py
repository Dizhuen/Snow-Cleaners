"""High-craft stylized winter street lamp for Snow Cleaners (Blender 5.3.1)."""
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
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
)


def make_hex_snow_cap(name: str, z_base: float, r_outer: float, height: float, col, mat) -> bpy.types.Object:
    """Single continuous closed 6-fold hex-conformal snow cap sitting cleanly above lantern roof."""
    bm = bmesh.new()
    segs = 24
    rings_n = 7
    rings = []
    for ri in range(rings_n):
        t = ri / (rings_n - 1)  # 0 at bottom lip, 1 near apex
        # Smooth dome profile with slight eave overhang at t=0.15
        r_scale = math.cos(t * math.pi * 0.48)
        if ri == 0:
            r_scale *= 0.96
            z_off = -0.018
        else:
            z_off = math.sin(t * math.pi * 0.5) * height
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            # 6-fold hex modulation matching the 6-sided lantern roof
            hex_mod = 1.0 + 0.085 * math.cos(6.0 * ang)
            wave = 0.012 * math.sin(3.0 * ang + 0.7) * (1.0 - t)
            r = max(0.012, r_outer * r_scale * hex_mod)
            z = z_base + z_off + wave
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z))))
        rings.append(ring)

    # Bottom inner ring to make it a closed solid thick snow blanket
    inner_ring = []
    for s in range(segs):
        ang = 2.0 * math.pi * s / segs
        hex_mod = 1.0 + 0.085 * math.cos(6.0 * ang)
        r = r_outer * 0.78 * hex_mod
        inner_ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z_base + 0.012))))

    for ri in range(rings_n - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    # Connect bottom lip to inner ring and close bottom + top
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((inner_ring[s], inner_ring[sn], rings[0][sn], rings[0][s]))
    bm.faces.new(list(reversed(inner_ring)))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_iron = make_pbr_material("Lamp_CastIron", (0.065, 0.075, 0.090), metallic=0.82, roughness=0.38)
    mat_iron_dark = make_pbr_material("Lamp_IronDark", (0.038, 0.044, 0.055), metallic=0.85, roughness=0.44)
    mat_brass = make_pbr_material("Lamp_Brass", (0.76, 0.56, 0.19), metallic=0.90, roughness=0.26)
    mat_glass = make_pbr_material(
        "Lamp_WarmGlass",
        (1.0, 0.52, 0.06),
        metallic=0.0,
        roughness=0.14,
        coat_weight=0.6,
        emission=(1.0, 0.38, 0.03),
        emission_strength=1.75,
    )
    mat_snow = make_pbr_material("Lamp_Snow", (0.88, 0.93, 0.98), metallic=0.0, roughness=0.62, coat_weight=0.15)

    parts: list[bpy.types.Object] = []

    # 1. Chunky chamfered 8-sided cast-iron plinth base (Z=0.00..0.62)
    parts.append(make_beveled_cylinder("PlinthFoot", 0.28, 0.14, (0.0, 0.0, 0.07), col, mat_iron_dark, radius_top=0.26, segments=8, bevel=0.016, smooth=False))
    parts.append(make_beveled_cylinder("PlinthMid", 0.22, 0.36, (0.0, 0.0, 0.30), col, mat_iron, radius_top=0.15, segments=8, bevel=0.014, smooth=False))
    parts.append(make_beveled_cylinder("PlinthCollar", 0.165, 0.09, (0.0, 0.0, 0.51), col, mat_brass, radius_top=0.14, segments=16, bevel=0.012))

    # 2. Fluted tapered lamp post (Z=0.52..2.80)
    post_profile = [
        (0.135, 0.52),
        (0.115, 0.64),
        (0.092, 0.90),
        (0.078, 1.75),
        (0.068, 2.55),
        (0.082, 2.66),
        (0.065, 2.78),
    ]
    parts.append(make_lathe_profile("FlutedPost", post_profile, (0.0, 0.0, 0.0), col, mat_iron, segments=12, smooth=True))

    # 3. Three turned brass decorative collars along post
    for idx, (z_c, r_c) in enumerate([(1.12, 0.098), (1.95, 0.088), (2.68, 0.092)]):
        parts.append(make_beveled_cylinder(f"BrassCollar_{idx}", r_c, 0.055, (0.0, 0.0, z_c), col, mat_brass, segments=20, bevel=0.010))

    # 4. Traditional ladder-rest crossbar with brass end spheres (X = +/-0.31, Z = 2.60)
    parts.append(make_beveled_cylinder("LadderBar", 0.022, 0.56, (0.0, 0.0, 2.60), col, mat_iron_dark, segments=12, bevel=0.005, rotation=(0.0, math.pi * 0.5, 0.0)))
    for side in (-1.0, 1.0):
        parts.append(make_sphere_sculpt(f"LadderBall_{'L' if side < 0 else 'R'}", 0.044, (side * 0.295, 0.0, 2.60), col, mat_brass, segments=16, ring_count=12))
        # Scroll support bracket under crossbar
        scroll_pts = [
            (side * 0.065, 0.0, 2.40),
            (side * 0.145, 0.0, 2.46),
            (side * 0.215, 0.0, 2.58),
        ]
        parts.append(make_swept_tube(f"BarScroll_{'L' if side < 0 else 'R'}", scroll_pts, 0.014, col, mat_iron, segments=10))

    # 5. Enlarged hexagonal Victorian lantern head (Z=2.76..3.52)
    parts.append(make_beveled_cylinder("LanternCup", 0.095, 0.12, (0.0, 0.0, 2.81), col, mat_iron_dark, radius_top=0.19, segments=6, bevel=0.010, smooth=False))
    parts.append(make_beveled_cylinder("LanternBaseRim", 0.205, 0.045, (0.0, 0.0, 2.88), col, mat_brass, radius_top=0.215, segments=6, bevel=0.008, smooth=False))

    # Warm glowing 6-sided inner glass core
    parts.append(make_beveled_cylinder("LanternGlass", 0.168, 0.38, (0.0, 0.0, 3.09), col, mat_glass, radius_top=0.225, segments=6, bevel=0.008, smooth=False))

    # 6 corner iron mullions framing the glass panes
    for i in range(6):
        ang = 2.0 * math.pi * i / 6.0
        p0 = (math.cos(ang) * 0.188, math.sin(ang) * 0.188, 2.88)
        p1 = (math.cos(ang) * 0.252, math.sin(ang) * 0.252, 3.29)
        parts.append(make_swept_tube(f"Mullion_{i}", [p0, p1], 0.017, col, mat_iron_dark, segments=8))

    # Upper cornice & stepped hexagonal lantern roof (Z=3.27..3.50)
    parts.append(make_beveled_cylinder("LanternCornice", 0.275, 0.055, (0.0, 0.0, 3.295), col, mat_iron_dark, radius_top=0.285, segments=6, bevel=0.010, smooth=False))
    parts.append(make_beveled_cylinder("LanternRoof", 0.270, 0.165, (0.0, 0.0, 3.395), col, mat_iron, radius_top=0.085, segments=6, bevel=0.010, smooth=False))
    parts.append(make_beveled_cylinder("FinialBase", 0.065, 0.055, (0.0, 0.0, 3.50), col, mat_brass, radius_top=0.032, segments=12, bevel=0.006))
    parts.append(make_sphere_sculpt("FinialBall", 0.046, (0.0, 0.0, 3.555), col, mat_brass, segments=16, ring_count=12))

    # 6. Centered 6-fold hex-conformal snow cap clearing all 6 roof corners cleanly
    parts.append(make_hex_snow_cap("LanternSnowCap", 3.345, 0.295, 0.135, col, mat_snow))

    # Small snow collar resting cleanly on plinth ledge
    parts.append(make_hex_snow_cap("PlinthSnowRim", 0.125, 0.265, 0.042, col, mat_snow))

    merged = join_mesh_objects(parts, "street_lamp")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "street_lamp.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
