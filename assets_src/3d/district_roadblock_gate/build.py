"""Procedural Blender 5.3.1 architectural asset for Snow Cleaners Open-World City."""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "assets_src" / "3d"))
sys.path.insert(0, str(ROOT / ".blender-studio"))

from blender_kit import export, scene  # type: ignore
from craft_helpers import (  # type: ignore
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_snow_pillow,
    srgb,
)


def build() -> None:
    scene.clear_scene()
    col = scene.ensure_collection("Asset")

    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#77808C"), roughness=0.88)
    mat_red = make_pbr_material("MAT_Gate_Red", srgb("#C93B32"), roughness=0.60)
    mat_white = make_pbr_material("MAT_Gate_White", srgb("#ECEFF4"), roughness=0.65)
    mat_timber = make_pbr_material("MAT_Town_Timber", srgb("#593D2C"), roughness=0.82)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_beacon = make_pbr_material("MAT_Emissive_BeaconAmber", srgb("#FF9A1F"), roughness=0.20, emission=srgb("#FF9A1F"), emission_strength=3.0)

    parts = []
    # Left & right stone/timber gate pillars
    for sx in (-2.85, 2.85):
        parts.append(make_beveled_box("PillarBase", (0.72, 0.72, 1.65), (sx, 0.0, 0.825), col, mat_stone, bevel=0.025, segments=1))
        parts.append(make_beveled_box("PillarTop", (0.82, 0.82, 0.24), (sx, 0.0, 1.75), col, mat_timber, bevel=0.02, segments=1))
        parts.append(make_beveled_cylinder("Beacon", 0.18, 0.34, (sx, 0.0, 2.15), col, mat_beacon, vertices=10))
        parts.append(make_snow_pillow("PillarSnow", (0.86, 0.86, 0.18), (sx, 0.0, 2.42), col, mat_snow, segments=8, ring_count=4))

    # Striped horizontal barrier arm across the road
    for idx in range(7):
        bx = -2.25 + idx * 0.75
        m = mat_red if (idx % 2 == 0) else mat_white
        parts.append(make_beveled_box(f"Stripe_{idx}", (0.76, 0.16, 0.24), (bx, 0.0, 1.15), col, m, bevel=0.015, segments=1))
    parts.append(make_beveled_box("LowerRail", (5.2, 0.12, 0.14), (0.0, 0.0, 0.65), col, mat_timber, bevel=0.012, segments=1))

    # Snowdrift mounds piled against the closed barrier
    parts.append(make_snow_pillow("DriftL", (2.2, 1.05, 0.62), (-1.4, -0.08, 0.30), col, mat_snow, segments=10, ring_count=5))
    parts.append(make_snow_pillow("DriftR", (2.2, 1.05, 0.56), (1.3, 0.06, 0.28), col, mat_snow, segments=10, ring_count=5))

    merged = join_mesh_objects(parts, "district_roadblock_gate")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "district_roadblock_gate.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
