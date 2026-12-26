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

    mat_stone = make_pbr_material("MAT_Town_Stone", srgb("#828A96"), roughness=0.88)
    mat_cobble = make_pbr_material("MAT_Town_Cobble", srgb("#666E7A"), roughness=0.86)
    mat_timber = make_pbr_material("MAT_Town_Timber", srgb("#5A3E2B"), roughness=0.80)
    mat_snow = make_pbr_material("MAT_Town_Snow", srgb("#E7EFFC"), roughness=0.88)
    mat_lamp = make_pbr_material("MAT_Emissive_LampWarm", srgb("#FFD27A"), roughness=0.20, emission=srgb("#FFD27A"), emission_strength=2.6)

    parts = []
    # Flat drivable deck + masonry abutments
    parts.append(make_beveled_box("BridgeDeck", (5.8, 9.8, 0.24), (0.0, 0.0, 0.12), col, mat_cobble, bevel=0.02, segments=1))
    # Left and right stone parapets with snow caps
    for sx in (-2.75, 2.75):
        parts.append(make_beveled_box("Parapet", (0.48, 9.6, 1.05), (sx, 0.0, 0.65), col, mat_stone, bevel=0.025, segments=1))
        parts.append(make_snow_pillow("ParapetSnow", (0.54, 9.4, 0.24), (sx, 0.0, 1.22), col, mat_snow, segments=12, ring_count=4))
        # Corner lantern bollards
        for sy in (-4.6, 4.6):
            parts.append(make_beveled_box("Bollard", (0.64, 0.64, 1.45), (sx, sy, 0.78), col, mat_stone, bevel=0.02, segments=1))
            parts.append(make_beveled_cylinder("LampPost", 0.08, 0.72, (sx, sy, 1.85), col, mat_timber, vertices=8))
            parts.append(make_beveled_box("LampGlobe", (0.34, 0.34, 0.42), (sx, sy, 2.38), col, mat_lamp, bevel=0.03, segments=1))
            parts.append(make_snow_pillow("LampCap", (0.42, 0.42, 0.14), (sx, sy, 2.66), col, mat_snow, segments=8, ring_count=4))

    merged = join_mesh_objects(parts, "canal_arch_bridge")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "canal_arch_bridge.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
