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

    mat_plaster = make_pbr_material("MAT_Town_Plaster", srgb("#D9C5AD"), roughness=0.84)
    mat_brick = make_pbr_material("MAT_Town_Brick", srgb("#9A503E"), roughness=0.86)
    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#78808C"), roughness=0.88)
    mat_timber = make_pbr_material("MAT_Town_Timber", srgb("#593B2A"), roughness=0.80)
    mat_roof = make_pbr_material("MAT_Town_Roof", srgb("#3A475A"), roughness=0.78)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_window = make_pbr_material("MAT_Emissive_WindowWarm", srgb("#FFA83E"), roughness=0.25, emission=srgb("#FFA83E"), emission_strength=2.2)

    parts = []
    # Stone plinth & 2-story solid body (full 4-sided 3D)
    parts.append(make_beveled_box("Plinth", (7.3, 6.0, 0.75), (0.0, 0.0, 0.375), col, mat_stone, bevel=0.03, segments=1))
    parts.append(make_beveled_box("GroundFloor", (7.0, 5.7, 2.55), (0.0, 0.0, 2.025), col, mat_brick, bevel=0.025, segments=1))
    parts.append(make_beveled_box("BeltCourse", (7.25, 5.95, 0.22), (0.0, 0.0, 3.35), col, mat_stone, bevel=0.02, segments=1))
    parts.append(make_beveled_box("UpperFloor", (6.95, 5.65, 2.35), (0.0, 0.0, 4.62), col, mat_plaster, bevel=0.025, segments=1))

    # Corner timber quoins
    for sx in (-3.45, 3.45):
        for sy in (-2.80, 2.80):
            parts.append(make_beveled_box("Quoin", (0.28, 0.28, 5.10), (sx, sy, 3.25), col, mat_timber, bevel=0.015, segments=1))

    # Front shopfront canopy & door (facing -Y in Blender -> +Z in Godot)
    parts.append(make_beveled_box("DoorFrame", (1.35, 0.22, 2.25), (0.0, -2.86, 1.85), col, mat_timber, bevel=0.02, segments=1))
    parts.append(make_beveled_box("Canopy", (4.8, 0.95, 0.18), (0.0, -3.22, 3.05), col, mat_roof, bevel=0.02, segments=1))
    parts.append(make_snow_pillow("CanopySnow", (4.7, 0.90, 0.18), (0.0, -3.22, 3.18), col, mat_snow, segments=10, ring_count=5))

    # Ground floor shopfront glowing windows (front & sides)
    for wx in (-2.05, 2.05):
        parts.append(make_beveled_box("ShopFrame", (1.65, 0.18, 1.45), (wx, -2.85, 1.90), col, mat_timber, bevel=0.015, segments=1))
        parts.append(make_beveled_box("ShopGlow", (1.40, 0.22, 1.20), (wx, -2.86, 1.90), col, mat_window, bevel=0.01, segments=1))
        parts.append(make_beveled_box("Sill", (1.75, 0.28, 0.12), (wx, -2.92, 1.15), col, mat_stone, bevel=0.012, segments=1))

    # Upper floor windows on front (-Y), back (+Y), and sides (±X)
    for wx in (-2.0, 0.0, 2.0):
        for sy in (-2.83, 2.83):
            parts.append(make_beveled_box("WinFrame", (1.05, 0.16, 1.25), (wx, sy, 4.60), col, mat_timber, bevel=0.012, segments=1))
            parts.append(make_beveled_box("WinGlow", (0.84, 0.20, 1.04), (wx, sy, 4.60), col, mat_window, bevel=0.008, segments=1))
    for wy in (-1.2, 1.2):
        for sx in (-3.48, 3.48):
            parts.append(make_beveled_box("SideWinFrame", (0.16, 1.05, 1.20), (sx, wy, 4.60), col, mat_timber, bevel=0.012, segments=1))
            parts.append(make_beveled_box("SideWinGlow", (0.20, 0.84, 0.98), (sx, wy, 4.60), col, mat_window, bevel=0.008, segments=1))

    # Stepped pitched roof + thick pillowy snow cap
    parts.append(make_beveled_box("RoofLower", (7.45, 6.15, 0.72), (0.0, 0.0, 6.12), col, mat_roof, bevel=0.03, segments=1, taper_top=(0.94, 0.76)))
    parts.append(make_beveled_box("RoofUpper", (7.25, 4.55, 0.92), (0.0, 0.0, 6.82), col, mat_roof, bevel=0.03, segments=1, taper_top=(0.94, 0.35)))
    parts.append(make_snow_pillow("RoofSnowMain", (7.35, 5.85, 0.55), (0.0, 0.0, 7.12), col, mat_snow, segments=12, ring_count=6))

    # Chimney + snow crown
    parts.append(make_beveled_box("Chimney", (0.80, 0.80, 1.75), (2.25, 1.15, 6.70), col, mat_brick, bevel=0.02, segments=1))
    parts.append(make_snow_pillow("ChimneySnow", (0.88, 0.88, 0.20), (2.25, 1.15, 7.58), col, mat_snow, segments=8, ring_count=4))

    merged = join_mesh_objects(parts, "townhouse_corner_shop")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "townhouse_corner_shop.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
