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

    mat_steel = make_pbr_material("MAT_Town_Steel", srgb("#5B6E82"), roughness=0.68, metallic=0.22)
    mat_concrete = make_pbr_material("MAT_Town_Concrete", srgb("#8A9099"), roughness=0.88)
    mat_hazard = make_pbr_material("MAT_Town_Hazard", srgb("#E6A82E"), roughness=0.62)
    mat_door = make_pbr_material("MAT_Town_BayDoor", srgb("#3A434E"), roughness=0.72, metallic=0.18)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_lamp = make_pbr_material("MAT_Emissive_LampWarm", srgb("#FFD27A"), roughness=0.20, emission=srgb("#FFD27A"), emission_strength=2.6)

    parts = []
    # Concrete base + main industrial steel hall
    parts.append(make_beveled_box("Plinth", (13.8, 9.2, 0.65), (0.0, 0.0, 0.325), col, mat_concrete, bevel=0.025, segments=1))
    parts.append(make_beveled_box("MainHall", (13.5, 8.8, 4.35), (0.0, 0.0, 2.82), col, mat_steel, bevel=0.03, segments=1))

    # 3 wide recessed garage bay doors with hazard lintel & overhead beacon
    for bx in (-4.1, 0.0, 4.1):
        parts.append(make_beveled_box("BayFrame", (3.45, 0.28, 3.35), (bx, -4.42, 2.0), col, mat_concrete, bevel=0.02, segments=1))
        parts.append(make_beveled_box("BayDoor", (3.05, 0.20, 3.05), (bx, -4.48, 1.88), col, mat_door, bevel=0.015, segments=1))
        parts.append(make_beveled_box("HazardBar", (3.45, 0.30, 0.28), (bx, -4.50, 3.68), col, mat_hazard, bevel=0.012, segments=1))
        parts.append(make_beveled_box("BayLamp", (0.55, 0.22, 0.22), (bx, -4.56, 4.12), col, mat_lamp, bevel=0.01, segments=1))

    # Angled front canopy + snow lip
    parts.append(make_beveled_box("Canopy", (13.9, 1.35, 0.22), (0.0, -4.95, 4.55), col, mat_door, bevel=0.02, segments=1))
    parts.append(make_snow_pillow("CanopySnow", (13.7, 1.25, 0.22), (0.0, -4.95, 4.72), col, mat_snow, segments=12, ring_count=4))

    # Shallow pitched roof + thick snow + twin industrial roof vents
    parts.append(make_beveled_box("Roof", (13.9, 9.3, 0.72), (0.0, 0.0, 5.32), col, mat_door, bevel=0.03, segments=1, taper_top=(0.98, 0.72)))
    parts.append(make_snow_pillow("RoofSnow", (13.7, 8.9, 0.42), (0.0, 0.0, 5.75), col, mat_snow, segments=12, ring_count=6))
    for vx in (-3.2, 3.2):
        parts.append(make_beveled_cylinder("Vent", 0.58, 0.85, (vx, 0.8, 5.88), col, mat_concrete, vertices=12))

    merged = join_mesh_objects(parts, "municipal_depot_garage")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "municipal_depot_garage.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
