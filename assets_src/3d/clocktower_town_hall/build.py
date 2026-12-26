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

    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#C8C2B8"), roughness=0.85)
    mat_granite = make_pbr_material("MAT_Town_Granite", srgb("#737B88"), roughness=0.88)
    mat_roof = make_pbr_material("MAT_Town_Copper", srgb("#3E6660"), roughness=0.65, metallic=0.25)
    mat_timber = make_pbr_material("MAT_Town_Timber", srgb("#4D3426"), roughness=0.80)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_window = make_pbr_material("MAT_Emissive_WindowWarm", srgb("#FFA83E"), roughness=0.25, emission=srgb("#FFA83E"), emission_strength=2.2)
    mat_clock = make_pbr_material("MAT_Emissive_LampWarm", srgb("#FFD98A"), roughness=0.20, emission=srgb("#FFD98A"), emission_strength=2.8)

    parts = []
    # Stepped granite podium & symmetrical main wings
    parts.append(make_beveled_box("Podium", (10.4, 8.8, 0.85), (0.0, 0.0, 0.425), col, mat_granite, bevel=0.03, segments=1))
    parts.append(make_beveled_box("MainHall", (9.8, 7.6, 5.2), (0.0, 0.2, 3.45), col, mat_stone, bevel=0.03, segments=1))
    parts.append(make_beveled_box("HallRoof", (10.2, 8.0, 1.35), (0.0, 0.2, 6.72), col, mat_roof, bevel=0.03, segments=1, taper_top=(0.86, 0.62)))
    parts.append(make_snow_pillow("HallRoofSnow", (10.0, 7.6, 0.55), (0.0, 0.2, 7.30), col, mat_snow, segments=12, ring_count=6))

    # Front grand portico
    parts.append(make_beveled_box("PorticoDeck", (4.4, 1.8, 0.70), (0.0, -4.1, 0.35), col, mat_granite, bevel=0.025, segments=1))
    for px in (-1.75, 1.75):
        parts.append(make_beveled_cylinder("Col", 0.24, 3.8, (px, -4.45, 2.60), col, mat_stone, vertices=10, bevel=0.015, segments=1))
    parts.append(make_beveled_box("PorticoRoof", (4.8, 2.2, 0.55), (0.0, -4.15, 4.75), col, mat_roof, bevel=0.025, segments=1, taper_top=(0.85, 0.85)))
    parts.append(make_snow_pillow("PorticoSnow", (4.6, 2.0, 0.25), (0.0, -4.15, 5.05), col, mat_snow, segments=10, ring_count=4))
    parts.append(make_beveled_box("GrandDoor", (1.8, 0.22, 2.7), (0.0, -3.60, 2.2), col, mat_timber, bevel=0.02, segments=1))

    # Wing windows (front & back)
    for wx in (-3.3, 3.3):
        for wz in (2.3, 4.5):
            for sy in (-3.62, 4.02):
                parts.append(make_beveled_box("Win", (1.15, 0.20, 1.35), (wx, sy, wz), col, mat_window, bevel=0.01, segments=1))

    # Central square clocktower shaft + belfry + copper spire
    parts.append(make_beveled_box("TowerLower", (3.6, 3.6, 5.6), (0.0, -0.3, 9.2), col, mat_stone, bevel=0.03, segments=1))
    parts.append(make_beveled_box("TowerCornice", (4.1, 4.1, 0.36), (0.0, -0.3, 12.1), col, mat_granite, bevel=0.02, segments=1))
    parts.append(make_snow_pillow("CorniceSnow", (4.0, 4.0, 0.24), (0.0, -0.3, 12.35), col, mat_snow, segments=10, ring_count=4))

    # 4 glowing clock faces
    parts.append(make_beveled_cylinder("ClockS", 0.95, 0.18, (0.0, -2.14, 10.6), col, mat_clock, vertices=14, rot_euler=(math.pi * 0.5, 0.0, 0.0)))
    parts.append(make_beveled_cylinder("ClockN", 0.95, 0.18, (0.0, 1.54, 10.6), col, mat_clock, vertices=14, rot_euler=(math.pi * 0.5, 0.0, 0.0)))
    parts.append(make_beveled_cylinder("ClockW", 0.95, 0.18, (-1.84, -0.3, 10.6), col, mat_clock, vertices=14, rot_euler=(0.0, math.pi * 0.5, 0.0)))
    parts.append(make_beveled_cylinder("ClockE", 0.95, 0.18, (1.84, -0.3, 10.6), col, mat_clock, vertices=14, rot_euler=(0.0, math.pi * 0.5, 0.0)))

    # Spire
    parts.append(make_beveled_box("SpireBase", (3.2, 3.2, 1.7), (0.0, -0.3, 13.1), col, mat_roof, bevel=0.025, segments=1, taper_top=(0.32, 0.32)))
    parts.append(make_beveled_cylinder("SpireTip", 0.42, 2.0, (0.0, -0.3, 14.8), col, mat_roof, vertices=8, radius_top=0.04))

    merged = join_mesh_objects(parts, "clocktower_town_hall")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "clocktower_town_hall.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
