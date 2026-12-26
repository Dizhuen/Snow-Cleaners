#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: snow_blower (stylized low-poly walk-behind snowblower)."""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

from blender_kit import export, materials, mesh, placement, scene, uv

BUCKET_W = 1.25


def build(out_dir: Path) -> None:
    col = scene.reset_scene(seed=42, collection_name="Asset")

    mat_red = materials.make_pbr_material(
        "Blower_CrimsonSteel",
        base_color=(0.76, 0.11, 0.12, 1.0),
        metallic=0.35,
        roughness=0.36,
        noise_roughness_var=0.06,
    )
    mat_dark = materials.make_pbr_material(
        "Blower_CharcoalMetal",
        base_color=(0.11, 0.12, 0.14, 1.0),
        metallic=0.45,
        roughness=0.52,
    )
    mat_steel = materials.make_pbr_material(
        "Blower_AugerSteel",
        base_color=(0.66, 0.70, 0.74, 1.0),
        metallic=0.88,
        roughness=0.28,
    )
    mat_yellow = materials.make_pbr_material(
        "Blower_SafetyYellow",
        base_color=(0.94, 0.74, 0.10, 1.0),
        metallic=0.05,
        roughness=0.38,
    )
    mat_rubber = materials.make_pbr_material(
        "Blower_TireRubber",
        base_color=(0.06, 0.06, 0.07, 1.0),
        metallic=0.0,
        roughness=0.84,
    )

    parts: list[bpy.types.Object] = []
    inner_w = BUCKET_W - 0.06

    # 1. Auger intake housing (top, bottom, back, and two non-coplanar side cheeks)
    b_floor = mesh.make_box("Blower_BucketFloor", (inner_w, 0.28, 0.032), col)
    b_floor.location = Vector((0.0, -0.18, 0.025))
    materials.assign_material(b_floor, mat_dark)
    parts.append(b_floor)

    b_top = mesh.make_box("Blower_BucketTop", (inner_w, 0.26, 0.036), col)
    b_top.location = Vector((0.0, -0.16, 0.345))
    materials.assign_material(b_top, mat_red)
    parts.append(b_top)

    b_back = mesh.make_box("Blower_BucketBack", (inner_w, 0.042, 0.31), col)
    b_back.location = Vector((0.0, -0.04, 0.185))
    materials.assign_material(b_back, mat_red)
    parts.append(b_back)

    for side, sx in (("L", -1.0), ("R", 1.0)):
        cheek = mesh.make_box(f"Blower_SidePlate_{side}", (0.034, 0.30, 0.355), col)
        cheek.location = Vector((sx * (BUCKET_W * 0.5 - 0.017), -0.17, 0.185))
        materials.assign_material(cheek, mat_red)
        parts.append(cheek)

    # Front scraper strip
    scraper = mesh.make_box("Blower_ScraperEdge", (BUCKET_W, 0.036, 0.026), col)
    scraper.location = Vector((0.0, -0.325, 0.014))
    materials.assign_material(scraper, mat_steel)
    parts.append(scraper)

    # 2. Horizontal steel auger shaft + 6 rotating paddle blades
    auger_shaft = mesh.make_cylinder("Blower_AugerShaft", radius=0.032, depth=inner_w + 0.01, segments=12, collection=col)
    auger_shaft.location = Vector((0.0, -0.19, 0.175))
    auger_shaft.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
    materials.assign_material(auger_shaft, mat_steel)
    parts.append(auger_shaft)

    for idx, px in enumerate((-0.46, -0.28, -0.10, 0.10, 0.28, 0.46)):
        paddle = mesh.make_box(f"Blower_AugerBlade_{idx}", (0.045, 0.22, 0.028), col)
        paddle.location = Vector((px, -0.19, 0.175))
        paddle.rotation_euler = Euler((math.radians(idx * 35.0), 0.0, 0.0), "XYZ")
        materials.assign_material(paddle, mat_steel)
        parts.append(paddle)

    # 3. Discharge chute + angled deflector hood
    chute_base = mesh.make_cylinder("Blower_ChuteBase", radius=0.095, depth=0.14, segments=12, collection=col)
    chute_base.location = Vector((0.0, -0.10, 0.42))
    materials.assign_material(chute_base, mat_dark)
    parts.append(chute_base)

    chute_neck = mesh.make_cylinder("Blower_ChuteNeck", radius=0.082, depth=0.26, segments=12, collection=col)
    chute_neck.location = Vector((0.0, -0.10, 0.59))
    materials.assign_material(chute_neck, mat_red)
    parts.append(chute_neck)

    chute_hood = mesh.make_box("Blower_ChuteDeflector", (0.20, 0.16, 0.10), col)
    chute_hood.location = Vector((0.06, -0.10, 0.74))
    chute_hood.rotation_euler = Euler((0.0, math.radians(28.0), 0.0), "XYZ")
    materials.assign_material(chute_hood, mat_yellow)
    parts.append(chute_hood)

    # 4. Rear chassis & engine block
    chassis = mesh.make_box("Blower_Chassis", (0.48, 0.30, 0.14), col)
    chassis.location = Vector((0.0, 0.11, 0.16))
    materials.assign_material(chassis, mat_dark)
    parts.append(chassis)

    engine = mesh.make_box("Blower_EngineBlock", (0.34, 0.24, 0.22), col)
    engine.location = Vector((0.0, 0.12, 0.33))
    materials.assign_material(engine, mat_dark)
    parts.append(engine)

    fuel_tank = mesh.make_box("Blower_FuelTank", (0.26, 0.18, 0.11), col)
    fuel_tank.location = Vector((0.0, 0.13, 0.48))
    materials.assign_material(fuel_tank, mat_yellow)
    parts.append(fuel_tank)

    muffler = mesh.make_cylinder("Blower_Muffler", radius=0.042, depth=0.14, segments=10, collection=col)
    muffler.location = Vector((-0.20, 0.12, 0.34))
    muffler.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
    materials.assign_material(muffler, mat_steel)
    parts.append(muffler)

    # 5. Rear axle and chunky winter wheels
    axle = mesh.make_cylinder("Blower_Axle", radius=0.022, depth=0.72, segments=10, collection=col)
    axle.location = Vector((0.0, 0.14, 0.14))
    axle.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
    materials.assign_material(axle, mat_steel)
    parts.append(axle)

    for side, sx in (("L", -1.0), ("R", 1.0)):
        wheel = mesh.make_cylinder(f"Blower_Wheel_{side}", radius=0.14, depth=0.085, segments=16, collection=col)
        wheel.location = Vector((sx * 0.34, 0.14, 0.14))
        wheel.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
        materials.assign_material(wheel, mat_rubber)
        parts.append(wheel)

        hub = mesh.make_cylinder(f"Blower_Hub_{side}", radius=0.068, depth=0.095, segments=12, collection=col)
        hub.location = Vector((sx * 0.34, 0.14, 0.14))
        hub.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
        materials.assign_material(hub, mat_yellow)
        parts.append(hub)

    # 6. Twin push handlebars + crossbar + control lever
    for side, sx in (("L", -1.0), ("R", 1.0)):
        bar = mesh.make_cylinder(f"Blower_HandleBar_{side}", radius=0.018, depth=0.78, segments=10, collection=col)
        bar.location = Vector((sx * 0.22, 0.25, 0.58))
        bar.rotation_euler = Euler((math.radians(-16.0), 0.0, 0.0), "XYZ")
        materials.assign_material(bar, mat_dark)
        parts.append(bar)

    crossbar = mesh.make_cylinder("Blower_HandleCrossbar", radius=0.020, depth=0.50, segments=10, collection=col)
    crossbar.location = Vector((0.0, 0.35, 0.93))
    crossbar.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
    materials.assign_material(crossbar, mat_rubber)
    parts.append(crossbar)

    panel = mesh.make_box("Blower_ControlPanel", (0.36, 0.05, 0.09), col)
    panel.location = Vector((0.0, 0.32, 0.84))
    panel.rotation_euler = Euler((math.radians(-20.0), 0.0, 0.0), "XYZ")
    materials.assign_material(panel, mat_red)
    parts.append(panel)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "snow_blower", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
