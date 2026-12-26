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

    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#8A929E"), roughness=0.88)
    mat_dome = make_pbr_material("MAT_Town_Copper", srgb("#466D69"), roughness=0.58, metallic=0.28)
    mat_metal = make_pbr_material("MAT_Town_Metal", srgb("#3A424D"), roughness=0.52, metallic=0.35)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_window = make_pbr_material("MAT_Emissive_WindowWarm", srgb("#FFA83E"), roughness=0.25, emission=srgb("#FFA83E"), emission_strength=2.2)

    parts = []
    # Stone rotunda base + cornice
    parts.append(make_beveled_cylinder("Plinth", 4.2, 0.8, (0.0, 0.0, 0.4), col, mat_stone, vertices=18))
    parts.append(make_beveled_cylinder("Rotunda", 3.85, 4.6, (0.0, 0.0, 3.1), col, mat_stone, vertices=18))
    parts.append(make_beveled_cylinder("Cornice", 4.15, 0.42, (0.0, 0.0, 5.55), col, mat_metal, vertices=18))

    # Front entry vestibule
    parts.append(make_beveled_box("Vestibule", (2.6, 2.0, 3.1), (0.0, -3.5, 1.55), col, mat_stone, bevel=0.025, segments=1))
    parts.append(make_snow_pillow("VestSnow", (2.7, 2.1, 0.32), (0.0, -3.5, 3.20), col, mat_snow, segments=10, ring_count=4))

    # Glowing slit windows around rotunda
    for i in range(6):
        ang = i * math.pi / 3.0 + math.pi / 6.0
        wx = math.cos(ang) * 3.82
        wy = math.sin(ang) * 3.82
        parts.append(make_beveled_box(f"Win_{i}", (0.55, 0.25, 1.35), (wx, wy, 3.3), col, mat_window, rot_euler=(0.0, 0.0, ang + math.pi * 0.5), bevel=0.01, segments=1))

    # Stepped hemispherical dome + shutter rib + telescope barrel
    parts.append(make_beveled_cylinder("DomeLow", 3.75, 1.45, (0.0, 0.0, 6.45), col, mat_dome, vertices=18, radius_top=3.35))
    parts.append(make_beveled_cylinder("DomeMid", 3.35, 1.45, (0.0, 0.0, 7.85), col, mat_dome, vertices=18, radius_top=2.25))
    parts.append(make_beveled_cylinder("DomeTop", 2.25, 1.05, (0.0, 0.0, 9.05), col, mat_dome, vertices=18, radius_top=0.45))
    parts.append(make_beveled_box("ShutterRib", (1.15, 4.4, 3.6), (0.0, -0.5, 7.6), col, mat_metal, bevel=0.03, segments=1))
    parts.append(make_beveled_cylinder("Telescope", 0.42, 2.2, (0.0, -2.1, 8.2), col, mat_metal, vertices=12, rot_euler=(math.radians(52.0), 0.0, 0.0)))
    parts.append(make_snow_pillow("DomeSnow", (2.6, 2.6, 0.35), (0.0, 0.6, 9.65), col, mat_snow, segments=12, ring_count=5))

    merged = join_mesh_objects(parts, "observatory_dome")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "observatory_dome.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
