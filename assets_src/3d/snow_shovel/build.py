#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: snow_shovel (stylized low-poly wide snow pusher)."""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

from blender_kit import export, materials, mesh, placement, scene, uv

BLADE_W = 0.85
BLADE_D = 0.24
BLADE_T = 0.028
BLADE_BACK_H = 0.16


def build(out_dir: Path) -> None:
    col = scene.reset_scene(seed=42, collection_name="Asset")

    mat_blade = materials.make_pbr_material(
        "Shovel_OrangePolymer",
        base_color=(0.86, 0.34, 0.08, 1.0),
        metallic=0.0,
        roughness=0.38,
        noise_roughness_var=0.05,
    )
    mat_edge = materials.make_pbr_material(
        "Shovel_AluminumEdge",
        base_color=(0.74, 0.77, 0.80, 1.0),
        metallic=0.88,
        roughness=0.28,
    )
    mat_wood = materials.make_pbr_material(
        "Shovel_WoodShaft",
        base_color=(0.56, 0.37, 0.19, 1.0),
        metallic=0.0,
        roughness=0.55,
    )
    mat_grip = materials.make_pbr_material(
        "Shovel_DarkRubber",
        base_color=(0.09, 0.10, 0.12, 1.0),
        metallic=0.0,
        roughness=0.72,
    )

    parts: list[bpy.types.Object] = []

    inner_w = BLADE_W - 0.036

    # 1. Flat scoop floor tilted slightly down toward front (-Y)
    floor = mesh.make_box("Shovel_BladeFloor", (inner_w, BLADE_D, BLADE_T), col)
    floor.location = Vector((0.0, -0.14, 0.025))
    floor.rotation_euler = Euler((math.radians(8.0), 0.0, 0.0), "XYZ")
    materials.assign_material(floor, mat_blade)
    parts.append(floor)

    # 2. Aluminum cutting strip along front edge (-Y)
    cut_edge = mesh.make_box("Shovel_CuttingEdge", (BLADE_W, 0.042, 0.024), col)
    cut_edge.location = Vector((0.0, -0.258, 0.011))
    cut_edge.rotation_euler = Euler((math.radians(8.0), 0.0, 0.0), "XYZ")
    materials.assign_material(cut_edge, mat_edge)
    parts.append(cut_edge)

    # 3. Angled back wall of scoop
    back_wall = mesh.make_box("Shovel_BackWall", (inner_w, 0.032, BLADE_BACK_H), col)
    back_wall.location = Vector((0.0, -0.020, 0.105))
    back_wall.rotation_euler = Euler((math.radians(-22.0), 0.0, 0.0), "XYZ")
    materials.assign_material(back_wall, mat_blade)
    parts.append(back_wall)

    # 4. Left & right side containment cheeks (no coplanar overlap with inner floor/back)
    for side, sx in (("L", -1.0), ("R", 1.0)):
        cheek = mesh.make_box(f"Shovel_SideWall_{side}", (0.028, BLADE_D * 0.96, 0.135), col)
        cheek.location = Vector((sx * (BLADE_W * 0.5 - 0.014), -0.126, 0.078))
        materials.assign_material(cheek, mat_blade)
        parts.append(cheek)

    # 5. Three reinforcement ribs along scoop floor
    for idx, rx in enumerate((-0.24, 0.0, 0.24)):
        rib = mesh.make_box(f"Shovel_Rib_{idx}", (0.024, BLADE_D * 0.78, 0.036), col)
        rib.location = Vector((rx, -0.115, 0.044))
        rib.rotation_euler = Euler((math.radians(8.0), 0.0, 0.0), "XYZ")
        materials.assign_material(rib, mat_blade)
        parts.append(rib)

    # 6. Socket collar on rear of scoop (cleanly behind back wall)
    collar = mesh.make_cylinder("Shovel_Collar", radius=0.030, depth=0.10, segments=10, collection=col)
    collar.location = Vector((0.0, 0.030, 0.132))
    collar.rotation_euler = Euler((math.radians(-45.0), 0.0, 0.0), "XYZ")
    materials.assign_material(collar, mat_grip)
    parts.append(collar)

    # 7. Angled wooden shaft extending back (+Y) and up (+Z)
    shaft = mesh.make_cylinder("Shovel_Shaft", radius=0.020, depth=0.39, segments=10, collection=col)
    shaft.location = Vector((0.0, 0.145, 0.295))
    shaft.rotation_euler = Euler((math.radians(-42.0), 0.0, 0.0), "XYZ")
    materials.assign_material(shaft, mat_wood)
    parts.append(shaft)

    # 8. Ergonomic D-grip handle (two side arms + crossbar)
    grip_base = mesh.make_box("Shovel_GripBase", (0.14, 0.038, 0.036), col)
    grip_base.location = Vector((0.0, 0.252, 0.435))
    grip_base.rotation_euler = Euler((math.radians(-42.0), 0.0, 0.0), "XYZ")
    materials.assign_material(grip_base, mat_grip)
    parts.append(grip_base)

    for side, sx in (("L", -1.0), ("R", 1.0)):
        arm = mesh.make_box(f"Shovel_GripArm_{side}", (0.026, 0.032, 0.095), col)
        arm.location = Vector((sx * 0.057, 0.282, 0.472))
        arm.rotation_euler = Euler((math.radians(-42.0), 0.0, 0.0), "XYZ")
        materials.assign_material(arm, mat_grip)
        parts.append(arm)

    crossbar = mesh.make_cylinder("Shovel_GripBar", radius=0.018, depth=0.14, segments=10, collection=col)
    crossbar.location = Vector((0.0, 0.308, 0.510))
    crossbar.rotation_euler = Euler((0.0, math.radians(90.0), 0.0), "XYZ")
    materials.assign_material(crossbar, mat_grip)
    parts.append(crossbar)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "snow_shovel", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
