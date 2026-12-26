"""Cozy tapered dark-iron street lamp with hexagonal glowing lantern (Blender 5.3.1)."""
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


def make_scalloped_hex_snow_cap(
    name: str,
    z_base: float,
    radius_outer: float,
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 12,
) -> bpy.types.Object:
    """Pointed hexagonal/scalloped pillowy snow cap resting on lantern roof."""
    bm = bmesh.new()
    rings = []
    for ri, (rf, zf, amp) in enumerate((
        (1.06, -0.025, 0.018),
        (1.02, 0.025, 0.012),
        (0.68, height * 0.56, 0.006),
        (0.24, height * 0.90, 0.0),
    )):
        ring = []
        for s in range(segments):
            ang = 2.0 * math.pi * s / segments
            scallop = amp * math.cos(ang * 6.0)
            r = max(0.01, radius_outer * rf + scallop)
            ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, z_base + zf))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_iron = make_pbr_material("Lamp_DarkIron", (0.0595, 0.0704, 0.0844), metallic=0.55, roughness=0.52)
    mat_glow = make_pbr_material(
        "Lamp_WarmGlow", (1.0, 0.7454, 0.2542),
        roughness=0.28, emission=(1.0, 0.7454, 0.2542), emission_strength=2.2,
    )
    mat_snow = make_pbr_material("Lamp_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 1. Ornate chamfered hexagonal plinth base (Z = 0.0 .. 0.72)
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

    # 3. Hexagonal lantern housing with warm golden #FFE08A glow (Z = 2.72 .. 3.24)
    parts.append(make_beveled_cylinder(
        "LanternBaseRing", 0.175, 0.06, (0.0, 0.0, 2.75),
        col, mat_iron, radius_top=0.145, segments=6, bevel=0.01, bevel_segments=1, smooth=False,
    ))
    parts.append(make_beveled_cylinder(
        "LanternGlass", 0.135, 0.42, (0.0, 0.0, 2.98),
        col, mat_glow, radius_top=0.195, segments=6, bevel=0.0, smooth=False,
    ))
    # 6 slim corner cage ribs framing the glowing panes
    for i in range(6):
        ang = 2.0 * math.pi * i / 6.0
        mx, my = math.cos(ang) * 0.172, math.sin(ang) * 0.172
        parts.append(make_beveled_cylinder(
            f"CageRib_{i}", 0.014, 0.44, (mx, my, 2.98),
            col, mat_iron, segments=5, bevel=0.0,
            rotation=(math.sin(ang) * -0.14, math.cos(ang) * 0.14, 0.0),
            smooth=False,
        ))

    # 4. Pointed hexagonal cap + decorative finial + plush #F4F8FF snow cap
    parts.append(make_beveled_cylinder(
        "LanternRim", 0.255, 0.055, (0.0, 0.0, 3.21),
        col, mat_iron, radius_top=0.22, segments=6, bevel=0.01, bevel_segments=1, smooth=False,
    ))
    parts.append(make_beveled_cylinder(
        "LanternRoof", 0.235, 0.24, (0.0, 0.0, 3.35),
        col, mat_iron, radius_top=0.04, segments=6, bevel=0.008, bevel_segments=1, smooth=False,
    ))
    parts.append(make_sphere_sculpt("Finial", 0.042, (0.0, 0.0, 3.52), col, mat_iron, segments=8, ring_count=6))
    parts.append(make_scalloped_hex_snow_cap("RoofSnowCap", 3.255, 0.255, 0.24, col, mat_snow, segments=12))

    merged = join_mesh_objects(parts, "street_lamp")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "street_lamp.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
