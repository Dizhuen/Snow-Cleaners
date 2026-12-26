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

    mat_timber = make_pbr_material("MAT_Town_Timber", srgb("#6B4631"), roughness=0.80)
    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#7F8794"), roughness=0.88)
    mat_roof = make_pbr_material("MAT_Town_Roof", srgb("#3A4A5E"), roughness=0.76)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_lamp = make_pbr_material("MAT_Emissive_LampWarm", srgb("#FFD27A"), roughness=0.20, emission=srgb("#FFD27A"), emission_strength=2.8)

    parts = []
    # Octagonal stone base & timber deck
    parts.append(make_beveled_cylinder("Base", 2.35, 0.42, (0.0, 0.0, 0.21), col, mat_stone, vertices=8))
    parts.append(make_beveled_cylinder("Deck", 2.25, 0.14, (0.0, 0.0, 0.48), col, mat_timber, vertices=8))

    # 8 perimeter columns
    for i in range(8):
        ang = i * math.pi * 0.25
        cx = math.cos(ang) * 1.98
        cy = math.sin(ang) * 1.98
        parts.append(make_beveled_cylinder(f"Col_{i}", 0.10, 2.25, (cx, cy, 1.66), col, mat_timber, vertices=8))

    # Steep octagonal roof + snow cap + hanging lantern
    parts.append(make_beveled_cylinder("Roof", 2.48, 1.45, (0.0, 0.0, 3.45), col, mat_roof, vertices=8, radius_top=0.18))
    parts.append(make_snow_pillow("RoofSnow", (4.5, 4.5, 0.48), (0.0, 0.0, 3.85), col, mat_snow, segments=12, ring_count=5))
    parts.append(make_beveled_cylinder("LanternRod", 0.04, 0.52, (0.0, 0.0, 2.58), col, mat_timber, vertices=6))
    parts.append(make_beveled_box("Lantern", (0.38, 0.38, 0.46), (0.0, 0.0, 2.22), col, mat_lamp, bevel=0.03, segments=1))

    merged = join_mesh_objects(parts, "park_gazebo")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "park_gazebo.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
