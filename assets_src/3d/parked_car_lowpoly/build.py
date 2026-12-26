"""Adorable chibi stylized slate-blue compact hatchback for Snow Cleaners (Blender 5.3.1)."""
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
    make_extruded_profile_x,
    make_pbr_material,
    make_sphere_sculpt,
)


def _srgb(hex_str: str) -> tuple[float, float, float]:
    h = hex_str.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i : i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2])


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy vinyl-toy winter palette (linear RGB)
    mat_paint = make_pbr_material(
        "Car_SlateBlue", (0.2384, 0.3419, 0.4342),
        metallic=0.08, roughness=0.42, coat_weight=0.35, coat_roughness=0.18,
    )
    mat_glass = make_pbr_material(
        "Car_Glass", _srgb("#334455"),
        metallic=0.05, roughness=0.18, coat_weight=0.55,
    )
    mat_tire = make_pbr_material("Car_Tire", _srgb("#2B2E34"), roughness=0.88)
    mat_hub = make_pbr_material("Car_Hubcap", _srgb("#C9D1DA"), metallic=0.55, roughness=0.38)
    mat_trim = make_pbr_material("Car_Trim", _srgb("#454B52"), roughness=0.68)
    mat_plate = make_pbr_material("Car_Plate", _srgb("#F1F4F8"), roughness=0.72)
    mat_headlight = make_pbr_material(
        "Car_Headlight", (1.0, 0.72, 0.22),
        roughness=0.22, emission=(1.0, 0.72, 0.22), emission_strength=2.0,
    )
    mat_taillight = make_pbr_material(
        "Car_Taillight", _srgb("#E05A4E"),
        roughness=0.30, emission=_srgb("#E05A4E"), emission_strength=0.9,
    )
    mat_snow = make_pbr_material("Car_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Car faces -Y forward. Target size: ~2.70m long (Y) x 1.48m wide (X) x 1.42m tall (Z).
    # Fits CarCollider (3.0, 1.4, 1.6) comfortably.

    # 1. Rounded vinyl-toy lower body silhouette extruded along X
    body_prof = [
        (-1.28, 0.24),
        (-1.32, 0.42),
        (-1.26, 0.66),
        (-1.12, 0.74),
        (-0.56, 0.78),
        (1.16, 0.78),
        (1.28, 0.66),
        (1.30, 0.36),
        (1.20, 0.22),
        (-1.14, 0.22),
    ]
    parts.append(make_extruded_profile_x(
        "BodyLower", body_prof, 1.40, col, mat_paint, bevel=0.085, bevel_segments=1, smooth=True,
    ))

    # 2. Cute domed hatchback cabin
    cabin_prof = [
        (-0.62, 0.72),
        (-0.34, 1.24),
        (-0.10, 1.32),
        (0.76, 1.32),
        (1.00, 1.22),
        (1.14, 0.74),
    ]
    parts.append(make_extruded_profile_x(
        "Cabin", cabin_prof, 1.20, col, mat_paint, bevel=0.075, bevel_segments=1, smooth=True,
    ))

    # 3. Recessed glossy stylized windows lying 100% FLUSH inside sloping A- and C-pillars
    # A-pillar: (-0.62, 0.72) -> (-0.34, 1.24): leans toward +Y as Z increases -> negative X rotation
    a_angle = -math.atan2(0.28, 0.52)  # ~ -28.3 deg
    parts.append(make_beveled_box(
        "Windshield", (0.98, 0.06, 0.40), (0.0, -0.49, 0.98),
        col, mat_glass, bevel=0.016, segments=1, rotation=(a_angle, 0.0, 0.0),
    ))
    # C-pillar: (1.14, 0.74) -> (1.00, 1.22): leans toward -Y as Z increases -> positive X rotation
    c_angle = math.atan2(0.14, 0.48)  # ~ +16.3 deg
    parts.append(make_beveled_box(
        "RearGlass", (0.96, 0.06, 0.36), (0.0, 1.08, 0.98),
        col, mat_glass, bevel=0.016, segments=1, rotation=(c_angle, 0.0, 0.0),
    ))
    for side in (-1.0, 1.0):
        parts.append(make_beveled_box(
            f"SideGlass_{side}", (0.06, 1.00, 0.35), (side * 0.585, 0.30, 1.01),
            col, mat_glass, bevel=0.014, segments=1,
        ))
        # Cute rounded side mirrors
        parts.append(make_sphere_sculpt(
            f"Mirror_{side}", 0.075, (side * 0.71, -0.42, 0.80),
            col, mat_paint, scale=(1.15, 0.82, 0.75), segments=8, ring_count=6,
        ))

    # 4. Bumpers & white license plates
    parts.append(make_beveled_box("BumperF", (1.36, 0.16, 0.14), (0.0, -1.29, 0.31), col, mat_trim, bevel=0.03, segments=1))
    parts.append(make_beveled_box("BumperR", (1.34, 0.16, 0.14), (0.0, 1.27, 0.31), col, mat_trim, bevel=0.03, segments=1))
    parts.append(make_beveled_box("PlateF", (0.38, 0.04, 0.10), (0.0, -1.35, 0.42), col, mat_plate, bevel=0.008, segments=1))
    parts.append(make_beveled_box("PlateR", (0.38, 0.04, 0.10), (0.0, 1.32, 0.46), col, mat_plate, bevel=0.008, segments=1))

    # 5. Warm glowing round headlights (#FFE08A) & red taillights
    for side in (-1.0, 1.0):
        parts.append(make_beveled_cylinder(
            f"Headlight_{side}", 0.115, 0.08, (side * 0.44, -1.26, 0.56),
            col, mat_headlight, segments=14, bevel=0.018, bevel_segments=1,
            rotation=(math.radians(82.0), 0.0, 0.0),
        ))
        parts.append(make_beveled_box(
            f"Taillight_{side}", (0.18, 0.08, 0.14), (side * 0.46, 1.26, 0.58),
            col, mat_taillight, bevel=0.02, segments=1,
        ))

    # 6. Matte dark rubber tires with simple flat silver hubcap discs (NO 5-spoke boxes!)
    wheel_positions = [(-0.67, -0.78), (0.67, -0.78), (-0.67, 0.78), (0.67, 0.78)]
    for idx, (wx, wy) in enumerate(wheel_positions):
        side = -1.0 if wx < 0.0 else 1.0
        parts.append(make_beveled_cylinder(
            f"Tire_{idx}", 0.28, 0.18, (wx, wy, 0.28),
            col, mat_tire, segments=14, bevel=0.035, bevel_segments=1,
            rotation=(0.0, math.radians(90.0), 0.0),
        ))
        parts.append(make_beveled_cylinder(
            f"Hubcap_{idx}", 0.145, 0.05, (wx + side * 0.085, wy, 0.28),
            col, mat_hub, segments=12, bevel=0.012, bevel_segments=1,
            rotation=(0.0, math.radians(90.0), 0.0),
        ))

    # 7. Big rounded rectangular matte #F4F8FF snow pillows covering ~80% of roof & hood
    parts.append(make_beveled_box(
        "SnowRoof", (0.98, 0.78, 0.14), (0.0, 0.33, 1.355),
        col, mat_snow, bevel=0.058, segments=2,
    ))
    parts.append(make_beveled_box(
        "SnowHood", (1.10, 0.52, 0.12), (0.0, -0.89, 0.805),
        col, mat_snow, bevel=0.048, segments=2,
    ))
    parts.append(make_beveled_box(
        "SnowTrunk", (1.02, 0.22, 0.09), (0.0, 1.18, 0.79),
        col, mat_snow, bevel=0.036, segments=2,
    ))

    merged = join_mesh_objects(parts, "parked_car_lowpoly")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "parked_car_lowpoly.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
