#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: parked_car_lowpoly (stylized winter parked compact car)."""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

from blender_kit import export, materials, mesh, placement, scene, uv


def build(out_dir: Path) -> None:
    col = scene.reset_scene(seed=42, collection_name="Asset")

    mat_paint = materials.make_pbr_material(
        "Car_SlateBluePaint",
        base_color=(0.18, 0.34, 0.52, 1.0),
        metallic=0.42,
        roughness=0.34,
        noise_roughness_var=0.04,
    )
    mat_glass = materials.make_pbr_material(
        "Car_TintedGlass",
        base_color=(0.10, 0.16, 0.24, 1.0),
        metallic=0.10,
        roughness=0.14,
    )
    mat_bumper = materials.make_pbr_material(
        "Car_DarkTrim",
        base_color=(0.09, 0.10, 0.12, 1.0),
        metallic=0.15,
        roughness=0.68,
    )
    mat_tire = materials.make_pbr_material(
        "Car_TireRubber",
        base_color=(0.05, 0.05, 0.06, 1.0),
        metallic=0.0,
        roughness=0.86,
    )
    mat_alloy = materials.make_pbr_material(
        "Car_AlloyRim",
        base_color=(0.72, 0.75, 0.78, 1.0),
        metallic=0.85,
        roughness=0.28,
    )
    mat_headlight = materials.make_pbr_material(
        "Car_Headlight",
        base_color=(0.98, 0.94, 0.80, 1.0),
        metallic=0.0,
        roughness=0.18,
    )
    mat_taillight = materials.make_pbr_material(
        "Car_Taillight",
        base_color=(0.82, 0.12, 0.12, 1.0),
        metallic=0.0,
        roughness=0.22,
    )
    mat_snow = materials.make_pbr_material(
        "Car_SnowCap",
        base_color=(0.91, 0.95, 0.99, 1.0),
        metallic=0.0,
        roughness=0.84,
    )

    parts: list[bpy.types.Object] = []

    # 1. Lower car body + front/rear bumpers (length along X = 2.90, width along Y = 1.46)
    lower_body = mesh.make_box("Car_LowerBody", (2.78, 1.42, 0.58), col)
    lower_body.location = Vector((0.0, 0.0, 0.56))
    materials.assign_material(lower_body, mat_paint)
    parts.append(lower_body)

    bumper_f = mesh.make_box("Car_BumperFront", (0.14, 1.46, 0.22), col)
    bumper_f.location = Vector((-1.38, 0.0, 0.36))
    materials.assign_material(bumper_f, mat_bumper)
    parts.append(bumper_f)

    bumper_r = mesh.make_box("Car_BumperRear", (0.14, 1.46, 0.22), col)
    bumper_r.location = Vector((1.38, 0.0, 0.36))
    materials.assign_material(bumper_r, mat_bumper)
    parts.append(bumper_r)

    # 2. Cabin greenhouse + tinted glass
    cabin = mesh.make_box("Car_Cabin", (1.46, 1.26, 0.54), col)
    cabin.location = Vector((0.18, 0.0, 1.11))
    materials.assign_material(cabin, mat_paint)
    parts.append(cabin)

    windshield_f = mesh.make_box("Car_WindshieldFront", (0.08, 1.16, 0.44), col)
    windshield_f.location = Vector((-0.55, 0.0, 1.08))
    windshield_f.rotation_euler = Euler((0.0, math.radians(0.0), 0.0), "XYZ")
    materials.assign_material(windshield_f, mat_glass)
    parts.append(windshield_f)

    windshield_r = mesh.make_box("Car_WindshieldRear", (0.08, 1.16, 0.42), col)
    windshield_r.location = Vector((0.91, 0.0, 1.08))
    windshield_r.rotation_euler = Euler((0.0, math.radians(0.0), 0.0), "XYZ")
    materials.assign_material(windshield_r, mat_glass)
    parts.append(windshield_r)

    side_glass = mesh.make_box("Car_SideGlass", (1.28, 1.29, 0.38), col)
    side_glass.location = Vector((0.18, 0.0, 1.11))
    materials.assign_material(side_glass, mat_glass)
    parts.append(side_glass)

    # Side mirrors
    for side, sy in (("L", -1.0), ("R", 1.0)):
        mirror = mesh.make_box(f"Car_Mirror_{side}", (0.10, 0.14, 0.09), col)
        mirror.location = Vector((-0.44, sy * 0.72, 0.90))
        materials.assign_material(mirror, mat_bumper)
        parts.append(mirror)

    # 3. Grille, headlights, taillights
    grille = mesh.make_box("Car_FrontGrille", (0.06, 0.62, 0.18), col)
    grille.location = Vector((-1.39, 0.0, 0.56))
    materials.assign_material(grille, mat_bumper)
    parts.append(grille)

    for side, sy in (("L", -1.0), ("R", 1.0)):
        hl = mesh.make_box(f"Car_Headlight_{side}", (0.06, 0.24, 0.14), col)
        hl.location = Vector((-1.39, sy * 0.50, 0.64))
        materials.assign_material(hl, mat_headlight)
        parts.append(hl)

        tl = mesh.make_box(f"Car_Taillight_{side}", (0.06, 0.24, 0.14), col)
        tl.location = Vector((1.39, sy * 0.50, 0.66))
        materials.assign_material(tl, mat_taillight)
        parts.append(tl)

    # 4. Four grounded wheels + alloy rims
    for wx_tag, wx in (("F", -0.84), ("R", 0.84)):
        for wy_tag, sy in (("L", -1.0), ("R", 1.0)):
            wheel = mesh.make_cylinder(f"Car_Wheel_{wx_tag}{wy_tag}", radius=0.29, depth=0.20, segments=16, collection=col)
            wheel.location = Vector((wx, sy * 0.65, 0.29))
            wheel.rotation_euler = Euler((math.radians(90.0), 0.0, 0.0), "XYZ")
            materials.assign_material(wheel, mat_tire)
            parts.append(wheel)

            rim = mesh.make_cylinder(f"Car_Rim_{wx_tag}{wy_tag}", radius=0.16, depth=0.215, segments=12, collection=col)
            rim.location = Vector((wx, sy * 0.65, 0.29))
            rim.rotation_euler = Euler((math.radians(90.0), 0.0, 0.0), "XYZ")
            materials.assign_material(rim, mat_alloy)
            parts.append(rim)

    # 5. Winter snow caps on roof & hood
    roof_snow = mesh.make_box("Car_RoofSnow", (1.38, 1.18, 0.13), col)
    roof_snow.location = Vector((0.18, 0.0, 1.43))
    materials.assign_material(roof_snow, mat_snow)
    parts.append(roof_snow)

    hood_snow = mesh.make_box("Car_HoodSnow", (0.76, 1.24, 0.09), col)
    hood_snow.location = Vector((-0.94, 0.0, 0.88))
    materials.assign_material(hood_snow, mat_snow)
    parts.append(hood_snow)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "parked_car_lowpoly", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
