"""Charming matte-clay cozy snowman prop for Snow Cleaners (Blender 5.3.1)."""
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
    catmull_rom_sample,
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_snow_pillow,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_snow = make_pbr_material("Snowman_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)
    mat_scarf_red = make_pbr_material("Snowman_ScarfRed", srgb("#D94A3D"), roughness=0.86)
    mat_scarf_gold = make_pbr_material("Snowman_ScarfGold", srgb("#D8B058"), roughness=0.78)
    mat_carrot = make_pbr_material("Snowman_Carrot", srgb("#E87A2A"), roughness=0.78)
    mat_coal = make_pbr_material("Snowman_Coal", srgb("#24272B"), roughness=0.82)
    mat_hat = make_pbr_material("Snowman_HatFelt", srgb("#454B52"), roughness=0.86)
    mat_twig = make_pbr_material("Snowman_Twig", srgb("#725138"), roughness=0.86)

    parts: list[bpy.types.Object] = []

    # 1. Three stacked plush snow spheres
    parts.append(make_sphere_sculpt("SnowBase", 0.36, (0.0, 0.0, 0.30), col, mat_snow, scale=(1.05, 1.00, 0.86), segments=16, ring_count=10))
    parts.append(make_sphere_sculpt("SnowTorso", 0.26, (0.0, 0.0, 0.72), col, mat_snow, scale=(1.03, 0.98, 0.90), segments=16, ring_count=10))
    parts.append(make_sphere_sculpt("SnowHead", 0.19, (0.0, 0.0, 1.06), col, mat_snow, scale=(1.02, 0.98, 0.96), segments=14, ring_count=9))

    # 2. Woven scarf neck ring + gold accent ring + trailing draped tails
    ring_pts = [
        (math.cos(2.0 * math.pi * i / 16) * 0.19, math.sin(2.0 * math.pi * i / 16) * 0.185, 0.90)
        for i in range(16)
    ]
    parts.append(make_swept_tube("ScarfNeck", ring_pts, 0.046, col, mat_scarf_red, segments=8, closed_loop=True))
    gold_pts = [
        (math.cos(2.0 * math.pi * i / 14) * 0.194, math.sin(2.0 * math.pi * i / 14) * 0.19, 0.875)
        for i in range(14)
    ]
    parts.append(make_swept_tube("ScarfGoldStripe", gold_pts, 0.018, col, mat_scarf_gold, segments=6, closed_loop=True))

    tail1 = catmull_rom_sample([
        (0.08, -0.18, 0.89),
        (0.13, -0.25, 0.76),
        (0.16, -0.27, 0.60),
        (0.19, -0.26, 0.48),
    ], samples_per_seg=3)
    parts.append(make_swept_tube("ScarfTail1", tail1, [0.038, 0.040, 0.036, 0.028], col, mat_scarf_red, segments=7))

    tail2 = catmull_rom_sample([
        (0.02, -0.19, 0.88),
        (0.05, -0.25, 0.78),
        (0.06, -0.27, 0.66),
    ], samples_per_seg=3)
    parts.append(make_swept_tube("ScarfTail2", tail2, [0.032, 0.034, 0.026], col, mat_scarf_gold, segments=7))

    # 3. Carrot nose pointing South (-Y in Blender) + coal eyes & buttons
    parts.append(
        make_beveled_cylinder(
            "CarrotNose",
            radius=0.032,
            radius_top=0.008,
            depth=0.16,
            location=(0.0, -0.24, 1.06),
            col=col,
            mat=mat_carrot,
            segments=10,
            bevel=0.005,
            bevel_segments=1,
            rotation=(math.radians(84.0), 0.0, 0.0),
        )
    )
    for side in (-1.0, 1.0):
        parts.append(make_sphere_sculpt(f"CoalEye_{side}", 0.024, (side * 0.068, -0.172, 1.11), col, mat_coal, segments=8, ring_count=6))
    for i, bz in enumerate((0.79, 0.69, 0.59)):
        by = -0.252 if i < 2 else -0.265
        parts.append(make_sphere_sculpt(f"CoalBtn_{i}", 0.026, (0.0, by, bz), col, mat_coal, segments=8, ring_count=6))

    # 4. Cozy dark felt top hat + red ribbon + snow puff
    hat_prof = [
        (0.14, 0.00),
        (0.24, 0.00),
        (0.24, 0.028),
        (0.152, 0.032),
        (0.162, 0.195),
        (0.148, 0.210),
    ]
    parts.append(make_lathe_profile("TopHat", hat_prof, (0.0, 0.0, 1.21), col, mat_hat, segments=14, rotation=(math.radians(-6.0), math.radians(5.0), 0.0)))
    parts.append(
        make_beveled_cylinder(
            "HatRibbon",
            radius=0.158,
            radius_top=0.160,
            depth=0.034,
            location=(0.0, 0.0, 1.258),
            col=col,
            mat=mat_scarf_red,
            segments=14,
            bevel=0.004,
            bevel_segments=1,
            rotation=(math.radians(-6.0), math.radians(5.0), 0.0),
        )
    )
    parts.append(make_snow_pillow("HatSnow", (0.20, 0.18, 0.065), (0.02, -0.01, 1.42), col, mat_snow, segments=10, ring_count=5))

    # 5. Forked twig arms
    for side in (-1.0, 1.0):
        arm_pts = [
            (side * 0.22, 0.0, 0.76),
            (side * 0.36, -0.03, 0.86),
            (side * 0.47, -0.06, 0.95),
        ]
        parts.append(make_swept_tube(f"TwigArm_{side}", arm_pts, [0.020, 0.016, 0.011], col, mat_twig, segments=7))
        fork1 = [
            (side * 0.40, -0.04, 0.89),
            (side * 0.48, -0.09, 0.86),
        ]
        parts.append(make_swept_tube(f"TwigFork1_{side}", fork1, [0.012, 0.008], col, mat_twig, segments=6))
        fork2 = [
            (side * 0.42, -0.05, 0.91),
            (side * 0.45, -0.04, 1.01),
        ]
        parts.append(make_swept_tube(f"TwigFork2_{side}", fork2, [0.011, 0.007], col, mat_twig, segments=6))

    merged = join_mesh_objects(parts, "cozy_snowman")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "cozy_snowman.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
