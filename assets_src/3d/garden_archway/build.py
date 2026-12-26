"""Snow-draped timber & stone courtyard archway with warm hanging lantern (Blender 5.3.1)."""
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
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_stone = make_pbr_material("Arch_Stone", srgb("#D4C7B4"), roughness=0.82)
    mat_stone_cap = make_pbr_material("Arch_StoneCap", srgb("#BDB09F"), roughness=0.85)
    mat_timber = make_pbr_material("Arch_Timber", srgb("#9B7653"), roughness=0.78)
    mat_iron = make_pbr_material("Arch_DarkIron", srgb("#454B52"), metallic=0.55, roughness=0.52)
    mat_glow = make_pbr_material(
        "Arch_WarmGlow",
        (1.0, 0.66, 0.16),
        roughness=0.26,
        emission=(1.0, 0.66, 0.16),
        emission_strength=2.6,
    )
    mat_snow = make_pbr_material("Arch_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 1. Left & right stone plinths + timber double-posts + trellis slats + inner knee braces
    for side in (-1.0, 1.0):
        px = side * 1.76
        parts.append(make_beveled_box(f"Plinth_{side}", (0.34, 0.86, 0.56), (px, 0.0, 0.28), col, mat_stone, bevel=0.018, segments=1))
        parts.append(make_beveled_box(f"PlinthCap_{side}", (0.40, 0.92, 0.08), (px, 0.0, 0.60), col, mat_stone_cap, bevel=0.014, segments=1))
        parts.append(make_snow_pillow(f"PlinthSnow_{side}", (0.34, 0.24, 0.07), (px, -0.34, 0.66), col, mat_snow, segments=10, ring_count=5))

        for sy in (-0.26, 0.26):
            parts.append(make_beveled_box(f"Post_{side}_{sy}", (0.12, 0.12, 1.88), (px, sy, 1.54), col, mat_timber, bevel=0.012, segments=1))

        for tz in (1.02, 1.48, 1.94):
            parts.append(make_beveled_box(f"Slat_{side}_{tz}", (0.06, 0.50, 0.07), (px, 0.0, tz), col, mat_timber, bevel=0.008, segments=1))

        # Diagonal inner knee braces cleanly connecting post to lintel
        for sy in (-0.26, 0.26):
            parts.append(
                make_beveled_box(
                    f"Brace_{side}_{sy}",
                    (0.09, 0.09, 0.58),
                    (px - side * 0.22, sy, 2.24),
                    col,
                    mat_timber,
                    bevel=0.008,
                    segments=1,
                    rotation=(0.0, -side * math.radians(45.0), 0.0),
                )
            )

    # 2. Main pergola lintel beams + 7 cross rafters
    for sy in (-0.26, 0.26):
        parts.append(make_beveled_box(f"Lintel_{sy}", (3.84, 0.13, 0.15), (0.0, sy, 2.48), col, mat_timber, bevel=0.012, segments=1))

    for i in range(7):
        rx = -1.68 + i * 0.56
        parts.append(make_beveled_box(f"Rafter_{i}", (0.11, 0.98, 0.12), (rx, 0.0, 2.61), col, mat_timber, bevel=0.012, segments=1))

    # 3. Single continuous plush snow cushion draping across the pergola top
    parts.append(
        make_snow_pillow(
            "TopSnow",
            (3.78, 0.92, 0.22),
            (0.0, 0.0, 2.73),
            col,
            mat_snow,
            overhang=0.04,
            droop=0.03,
            wave_amp=0.025,
            wave_freq=5.0,
            segments=20,
            ring_count=8,
        )
    )

    # 4. Warm hanging iron lantern at center span (bottom clearance ~2.18m)
    parts.append(make_beveled_cylinder("LanternRod", 0.016, 0.14, (0.0, 0.0, 2.50), col, mat_iron, segments=8, bevel=0.0))
    parts.append(make_beveled_cylinder("LanternCap", 0.13, 0.05, (0.0, 0.0, 2.41), col, mat_iron, radius_top=0.04, segments=8, bevel=0.005, bevel_segments=1))
    parts.append(make_beveled_cylinder("LanternGlass", 0.085, 0.17, (0.0, 0.0, 2.30), col, mat_glow, radius_top=0.105, segments=6, bevel=0.004, bevel_segments=1))
    parts.append(make_beveled_cylinder("LanternBase", 0.095, 0.04, (0.0, 0.0, 2.20), col, mat_iron, radius_top=0.045, segments=8, bevel=0.004, bevel_segments=1))

    merged = join_mesh_objects(parts, "garden_archway")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "garden_archway.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
