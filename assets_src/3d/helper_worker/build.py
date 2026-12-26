#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: helper_worker (stylized low-poly helper character)."""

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

    mat_jacket = materials.make_pbr_material(
        "Helper_CobaltJacket",
        base_color=(0.14, 0.36, 0.78, 1.0),
        metallic=0.0,
        roughness=0.58,
        noise_roughness_var=0.06,
    )
    mat_yellow = materials.make_pbr_material(
        "Helper_SafetyYellow",
        base_color=(0.95, 0.78, 0.12, 1.0),
        metallic=0.05,
        roughness=0.36,
    )
    mat_pants = materials.make_pbr_material(
        "Helper_DarkPants",
        base_color=(0.14, 0.16, 0.20, 1.0),
        metallic=0.0,
        roughness=0.74,
    )
    mat_boots = materials.make_pbr_material(
        "Helper_Boots",
        base_color=(0.07, 0.07, 0.08, 1.0),
        metallic=0.0,
        roughness=0.80,
    )
    mat_skin = materials.make_pbr_material(
        "Helper_Skin",
        base_color=(0.86, 0.67, 0.55, 1.0),
        metallic=0.0,
        roughness=0.60,
    )
    mat_pack = materials.make_pbr_material(
        "Helper_PackBody",
        base_color=(0.28, 0.34, 0.42, 1.0),
        metallic=0.30,
        roughness=0.48,
    )

    parts: list[bpy.types.Object] = []

    # 1. Boots and legs
    for side, sx in (("L", -1.0), ("R", 1.0)):
        boot = mesh.make_box(f"Helper_Boot_{side}", (0.14, 0.23, 0.13), col)
        boot.location = Vector((sx * 0.12, -0.025, 0.065))
        materials.assign_material(boot, mat_boots)
        parts.append(boot)

        leg = mesh.make_cylinder(f"Helper_Leg_{side}", radius=0.076, depth=0.42, segments=12, collection=col)
        leg.location = Vector((sx * 0.12, 0.0, 0.32))
        materials.assign_material(leg, mat_pants)
        parts.append(leg)

    # 2. Hips & jacket torso
    hips = mesh.make_cylinder("Helper_Hips", radius=0.20, depth=0.16, segments=14, collection=col)
    hips.location = Vector((0.0, 0.0, 0.57))
    materials.assign_material(hips, mat_pants)
    parts.append(hips)

    torso = mesh.make_cone("Helper_Torso", radius1=0.23, radius2=0.195, depth=0.46, segments=14, collection=col)
    torso.location = Vector((0.0, 0.0, 0.84))
    materials.assign_material(torso, mat_jacket)
    parts.append(torso)

    vest_stripe = mesh.make_cylinder("Helper_VestStripe", radius=0.224, depth=0.07, segments=14, collection=col)
    vest_stripe.location = Vector((0.0, 0.0, 0.78))
    materials.assign_material(vest_stripe, mat_yellow)
    parts.append(vest_stripe)

    collar = mesh.make_cylinder("Helper_Collar", radius=0.155, depth=0.085, segments=14, collection=col)
    collar.location = Vector((0.0, 0.0, 1.09))
    materials.assign_material(collar, mat_pants)
    parts.append(collar)

    # 3. Forward-angled arms + gloves
    for side, sx in (("L", -1.0), ("R", 1.0)):
        shoulder = mesh.make_uv_sphere(f"Helper_Shoulder_{side}", radius=0.082, u_segments=12, v_segments=8, collection=col)
        shoulder.location = Vector((sx * 0.23, 0.0, 1.00))
        materials.assign_material(shoulder, mat_jacket)
        parts.append(shoulder)

        arm = mesh.make_cylinder(f"Helper_Arm_{side}", radius=0.062, depth=0.33, segments=10, collection=col)
        arm.location = Vector((sx * 0.225, -0.095, 0.865))
        arm.rotation_euler = Euler((math.radians(-35.0), 0.0, 0.0), "XYZ")
        materials.assign_material(arm, mat_jacket)
        parts.append(arm)

        glove = mesh.make_uv_sphere(f"Helper_Glove_{side}", radius=0.068, u_segments=10, v_segments=8, collection=col)
        glove.location = Vector((sx * 0.22, -0.19, 0.73))
        materials.assign_material(glove, mat_boots)
        parts.append(glove)

    # 4. Head + yellow winter safety helmet with brim
    head = mesh.make_uv_sphere("Helper_Head", radius=0.15, u_segments=14, v_segments=10, collection=col)
    head.location = Vector((0.0, -0.01, 1.24))
    materials.assign_material(head, mat_skin)
    parts.append(head)

    helmet_dome = mesh.make_uv_sphere("Helper_HelmetDome", radius=0.165, u_segments=14, v_segments=10, collection=col)
    helmet_dome.location = Vector((0.0, -0.005, 1.32))
    materials.assign_material(helmet_dome, mat_yellow)
    parts.append(helmet_dome)

    helmet_brim = mesh.make_box("Helper_HelmetBrim", (0.24, 0.14, 0.032), col)
    helmet_brim.location = Vector((0.0, -0.13, 1.31))
    materials.assign_material(helmet_brim, mat_yellow)
    parts.append(helmet_brim)

    helmet_ridge = mesh.make_box("Helper_HelmetRidge", (0.05, 0.24, 0.045), col)
    helmet_ridge.location = Vector((0.0, 0.0, 1.47))
    materials.assign_material(helmet_ridge, mat_yellow)
    parts.append(helmet_ridge)

    # 5. Compact snow pack on back (+Y)
    pack = mesh.make_box("Helper_Pack", (0.30, 0.18, 0.36), col)
    pack.location = Vector((0.0, 0.23, 0.85))
    materials.assign_material(pack, mat_pack)
    parts.append(pack)

    pack_cap = mesh.make_box("Helper_PackCap", (0.32, 0.20, 0.055), col)
    pack_cap.location = Vector((0.0, 0.23, 1.05))
    materials.assign_material(pack_cap, mat_yellow)
    parts.append(pack_cap)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=40.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "helper_worker", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
