"""Round dark-green snow-capped winter bush built from soft overlapping puffs (Blender 5.3.1)."""
from __future__ import annotations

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
    make_pbr_material,
    make_sphere_sculpt,
)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_bush = make_pbr_material("Bush_Foliage", (0.0648, 0.1559, 0.0762), roughness=0.86)
    mat_snow = make_pbr_material("Bush_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 3 soft overlapping foliage puffs (~1.05m diameter total)
    parts.append(make_sphere_sculpt(
        "BushPuffMain", 0.42, (0.0, 0.0, 0.34),
        col, mat_bush, scale=(1.12, 1.04, 0.84), segments=10, ring_count=6,
    ))
    parts.append(make_sphere_sculpt(
        "BushPuffL", 0.32, (-0.28, -0.06, 0.28),
        col, mat_bush, scale=(1.02, 0.96, 0.84), segments=8, ring_count=6,
    ))
    parts.append(make_sphere_sculpt(
        "BushPuffR", 0.30, (0.29, 0.08, 0.26),
        col, mat_bush, scale=(1.00, 0.98, 0.82), segments=8, ring_count=6,
    ))

    # Thick round matte #F4F8FF snow pillow resting across the top
    parts.append(make_sphere_sculpt(
        "BushSnowPillow", 0.42, (0.0, -0.01, 0.56),
        col, mat_snow, scale=(1.08, 0.98, 0.40), segments=10, ring_count=6,
    ))

    merged = join_mesh_objects(parts, "snow_bush")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "snow_bush.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
