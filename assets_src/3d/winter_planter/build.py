"""High-craft stylized winter stone planter with Nordic spruce for Snow Cleaners (Blender 5.3.1)."""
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
    make_pbr_material,
    make_sphere_sculpt,
)


def make_star_spruce_tier(
    name: str,
    z_bottom: float,
    height: float,
    r_bottom: float,
    r_top: float,
    lobes: int,
    phase_rad: float,
    col,
    mat,
) -> bpy.types.Object:
    """Closed star-fluted stylized Nordic spruce bough tier."""
    bm = bmesh.new()
    segs = lobes * 4
    rings_n = 5
    rings = []
    for ri in range(rings_n):
        t = ri / (rings_n - 1)
        z = z_bottom + height * t
        # Graceful bough flare near bottom
        r_base = r_bottom * ((1.0 - t) ** 0.85) + r_top * (t ** 0.85)
        lobe_amp = 0.22 * (1.0 - 0.55 * t)
        droop = -0.045 * (1.0 - t)
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            star = 1.0 + lobe_amp * math.cos(lobes * ang + phase_rad)
            r = max(0.015, r_base * star)
            z_v = z + droop * max(0.0, math.cos(lobes * ang + phase_rad))
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z_v))))
        rings.append(ring)

    for ri in range(rings_n - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def make_spruce_snow_cap(
    name: str,
    z_bottom: float,
    height: float,
    r_bottom: float,
    lobes: int,
    phase_rad: float,
    col,
    mat,
) -> bpy.types.Object:
    """Fitted star-conformal snow cap draping over a spruce tier."""
    bm = bmesh.new()
    segs = lobes * 4
    rings_n = 5
    rings = []
    for ri in range(rings_n):
        t = ri / (rings_n - 1)
        z = z_bottom + height * t
        r_base = r_bottom * (1.0 - 0.88 * t)
        lobe_amp = 0.20 * (1.0 - 0.5 * t)
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            star = 1.0 + lobe_amp * math.cos(lobes * ang + phase_rad)
            r = max(0.010, r_base * star)
            z_wave = -0.025 * (1.0 - t) * max(0.0, math.cos(lobes * ang + phase_rad))
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z + z_wave))))
        rings.append(ring)

    for ri in range(rings_n - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_limestone = make_pbr_material("Planter_Limestone", (0.76, 0.70, 0.59), roughness=0.68)
    mat_granite = make_pbr_material("Planter_Granite", (0.24, 0.27, 0.31), roughness=0.58)
    mat_bronze = make_pbr_material("Planter_Bronze", (0.64, 0.45, 0.18), metallic=0.88, roughness=0.30)
    mat_bark = make_pbr_material("Planter_Bark", (0.20, 0.12, 0.07), roughness=0.82)
    mat_pine = make_pbr_material("Planter_NordicPine", (0.025, 0.155, 0.065), roughness=0.64)
    mat_snow = make_pbr_material("Planter_Snow", (0.88, 0.93, 0.98), roughness=0.60, coat_weight=0.14)

    parts: list[bpy.types.Object] = []

    # 1. Dark slate-granite chamfered plinth base (1.28 x 1.28 x 0.14)
    parts.append(make_beveled_box("Plinth", (1.26, 1.26, 0.14), (0.0, 0.0, 0.07), col, mat_granite, bevel=0.024, segments=2))

    # 2. Warm ochre-cream limestone main planter body (1.14 x 1.14 x 0.44)
    parts.append(make_beveled_box("PlanterBody", (1.14, 1.14, 0.44), (0.0, 0.0, 0.34), col, mat_limestone, bevel=0.020, segments=2))

    # 3. Four corner granite pilasters
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            parts.append(
                make_beveled_box(
                    f"Pilaster_{sx}_{sy}",
                    (0.16, 0.16, 0.46),
                    (sx * 0.52, sy * 0.52, 0.35),
                    col,
                    mat_granite,
                    bevel=0.016,
                    segments=2,
                )
            )

    # 4. Wide chamfered stone coping rim (1.30 x 1.30 x 0.11)
    parts.append(make_beveled_box("CopingRim", (1.30, 1.30, 0.11), (0.0, 0.0, 0.605), col, mat_granite, bevel=0.022, segments=2))

    # 5. Large framed bronze diamond medallions on all 4 sides
    for side_idx, (px, py, rot_z) in enumerate([
        (0.0, -0.575, 0.0),
        (0.0, 0.575, math.pi),
        (-0.575, 0.0, -math.pi * 0.5),
        (0.575, 0.0, math.pi * 0.5),
    ]):
        # Outer dark frame
        parts.append(make_beveled_box(f"MedFrame_{side_idx}", (0.48, 0.045, 0.28), (px, py, 0.35), col, mat_granite, bevel=0.010, rotation=(0.0, 0.0, rot_z)))
        # Inner bronze diamond rotated 45 deg in face plane
        if abs(py) > 0.1:
            rot_d = (0.0, math.pi * 0.25, rot_z)
            d_loc = (px, py + (-0.024 if py < 0 else 0.024), 0.35)
        else:
            rot_d = (math.pi * 0.25, 0.0, rot_z)
            d_loc = (px + (-0.024 if px < 0 else 0.024), py, 0.35)
        parts.append(make_beveled_box(f"MedBronze_{side_idx}", (0.17, 0.036, 0.17), d_loc, col, mat_bronze, bevel=0.008, rotation=rot_d))

    # 6. Snow mound filling the planter top cleanly
    parts.append(make_sphere_sculpt("PlanterSnowMound", 0.56, (0.0, 0.0, 0.63), col, mat_snow, scale=(1.0, 1.0, 0.26), segments=20, ring_count=12))

    # 7. Visible dark bark trunk (Z=0.62..1.08)
    parts.append(make_beveled_cylinder("Trunk", 0.105, 0.48, (0.0, 0.0, 0.86), col, mat_bark, radius_top=0.075, segments=12, bevel=0.008))

    # 8. Four star-fluted stylized Nordic spruce tiers + crisp pointed crown spire (Z=0.92..2.18)
    tiers = [
        (0.92, 0.44, 0.56, 0.26, 7, 0.0),
        (1.24, 0.40, 0.46, 0.20, 7, 0.45),
        (1.52, 0.36, 0.35, 0.14, 6, 0.20),
        (1.78, 0.38, 0.24, 0.018, 6, 0.65),
    ]
    for idx, (zb, h, rb, rt, lobes, ph) in enumerate(tiers):
        parts.append(make_star_spruce_tier(f"SpruceTier_{idx}", zb, h, rb, rt, lobes, ph, col, mat_pine))

    # Fitted snow caps on upper spruce tiers (tucked cleanly over boughs)
    parts.append(make_spruce_snow_cap("SnowCap_Top", 1.94, 0.25, 0.175, 6, 0.65, col, mat_snow))
    parts.append(make_spruce_snow_cap("SnowCap_Mid", 1.66, 0.16, 0.285, 6, 0.20, col, mat_snow))

    merged = join_mesh_objects(parts, "winter_planter")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "winter_planter.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
