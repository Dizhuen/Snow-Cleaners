#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: park_bench (stylized winter wood & cast-iron bench)."""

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

    mat_wood = materials.make_pbr_material(
        "Bench_CedarWood",
        base_color=(0.48, 0.27, 0.14, 1.0),
        metallic=0.0,
        roughness=0.66,
        noise_roughness_var=0.08,
    )
    mat_iron = materials.make_pbr_material(
        "Bench_CastIron",
        base_color=(0.11, 0.13, 0.16, 1.0),
        metallic=0.72,
        roughness=0.46,
    )
    mat_snow = materials.make_pbr_material(
        "Bench_SnowCap",
        base_color=(0.90, 0.94, 0.98, 1.0),
        metallic=0.0,
        roughness=0.82,
    )

    parts: list[bpy.types.Object] = []

    # 1. Left & right cast-iron frames
    for side, sx in (("L", -1.0), ("R", 1.0)):
        lx = sx * 0.78
        leg_f = mesh.make_box(f"Bench_LegFront_{side}", (0.065, 0.065, 0.44), col)
        leg_f.location = Vector((lx, -0.22, 0.22))
        materials.assign_material(leg_f, mat_iron)
        parts.append(leg_f)

        leg_b = mesh.make_box(f"Bench_LegBack_{side}", (0.065, 0.065, 0.44), col)
        leg_b.location = Vector((lx, 0.20, 0.22))
        materials.assign_material(leg_b, mat_iron)
        parts.append(leg_b)

        rail = mesh.make_box(f"Bench_SideRail_{side}", (0.055, 0.50, 0.06), col)
        rail.location = Vector((lx, -0.01, 0.41))
        materials.assign_material(rail, mat_iron)
        parts.append(rail)

        arm_post = mesh.make_box(f"Bench_ArmPost_{side}", (0.048, 0.048, 0.20), col)
        arm_post.location = Vector((lx, -0.21, 0.52))
        materials.assign_material(arm_post, mat_iron)
        parts.append(arm_post)

        arm_rest = mesh.make_box(f"Bench_ArmRest_{side}", (0.062, 0.46, 0.042), col)
        arm_rest.location = Vector((lx, -0.01, 0.61))
        materials.assign_material(arm_rest, mat_iron)
        parts.append(arm_rest)

        back_strut = mesh.make_box(f"Bench_BackStrut_{side}", (0.052, 0.055, 0.45), col)
        back_strut.location = Vector((lx, 0.24, 0.63))
        back_strut.rotation_euler = Euler((math.radians(-14.0), 0.0, 0.0), "XYZ")
        materials.assign_material(back_strut, mat_iron)
        parts.append(back_strut)

    # Lower cross tie bar
    tie = mesh.make_box("Bench_CrossTie", (1.50, 0.045, 0.045), col)
    tie.location = Vector((0.0, 0.20, 0.20))
    materials.assign_material(tie, mat_iron)
    parts.append(tie)

    # 2. Three wooden seat slats
    for idx, sy in enumerate((-0.18, -0.02, 0.14)):
        slat = mesh.make_box(f"Bench_SeatSlat_{idx}", (1.85, 0.125, 0.042), col)
        slat.location = Vector((0.0, sy, 0.455))
        materials.assign_material(slat, mat_wood)
        parts.append(slat)

    # 3. Two angled backrest wooden slats
    for idx, (by, bz) in enumerate(((0.225, 0.61), (0.265, 0.77))):
        slat = mesh.make_box(f"Bench_BackSlat_{idx}", (1.85, 0.040, 0.125), col)
        slat.location = Vector((0.0, by, bz))
        slat.rotation_euler = Euler((math.radians(-14.0), 0.0, 0.0), "XYZ")
        materials.assign_material(slat, mat_wood)
        parts.append(slat)

    # 4. Subtle snow cap resting on top backrest slat
    snow_cap = mesh.make_box("Bench_SnowCap", (1.76, 0.085, 0.048), col)
    snow_cap.location = Vector((0.0, 0.282, 0.845))
    materials.assign_material(snow_cap, mat_snow)
    parts.append(snow_cap)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "park_bench", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
