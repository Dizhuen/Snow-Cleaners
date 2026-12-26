#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: player_cleaner (stylized low-poly winter cleaner + backpack)."""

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

    mat_parka = materials.make_pbr_material(
        "Cleaner_OrangeParka",
        base_color=(0.88, 0.36, 0.08, 1.0),
        metallic=0.0,
        roughness=0.62,
        noise_roughness_var=0.06,
    )
    mat_stripe = materials.make_pbr_material(
        "Cleaner_ReflectiveStripe",
        base_color=(0.82, 0.86, 0.90, 1.0),
        metallic=0.40,
        roughness=0.25,
    )
    mat_pants = materials.make_pbr_material(
        "Cleaner_DarkPants",
        base_color=(0.12, 0.16, 0.22, 1.0),
        metallic=0.0,
        roughness=0.72,
    )
    mat_boots = materials.make_pbr_material(
        "Cleaner_WinterBoots",
        base_color=(0.07, 0.07, 0.08, 1.0),
        metallic=0.0,
        roughness=0.78,
    )
    mat_skin = materials.make_pbr_material(
        "Cleaner_Skin",
        base_color=(0.86, 0.66, 0.54, 1.0),
        metallic=0.0,
        roughness=0.60,
    )
    mat_beanie = materials.make_pbr_material(
        "Cleaner_TealBeanie",
        base_color=(0.12, 0.44, 0.52, 1.0),
        metallic=0.0,
        roughness=0.76,
    )
    mat_pack = materials.make_pbr_material(
        "Cleaner_BackpackMetal",
        base_color=(0.24, 0.30, 0.38, 1.0),
        metallic=0.35,
        roughness=0.45,
    )
    mat_goggles = materials.make_pbr_material(
        "Cleaner_GogglesLens",
        base_color=(0.15, 0.72, 0.88, 1.0),
        metallic=0.20,
        roughness=0.18,
    )

    parts: list[bpy.types.Object] = []

    # 1. Boots and legs
    for side, sx in (("L", -1.0), ("R", 1.0)):
        boot = mesh.make_box(f"Cleaner_Boot_{side}", (0.16, 0.26, 0.14), col)
        boot.location = Vector((sx * 0.135, -0.03, 0.07))
        materials.assign_material(boot, mat_boots)
        parts.append(boot)

        leg = mesh.make_cylinder(f"Cleaner_Leg_{side}", radius=0.085, depth=0.48, segments=12, collection=col)
        leg.location = Vector((sx * 0.135, 0.0, 0.36))
        materials.assign_material(leg, mat_pants)
        parts.append(leg)

    # 2. Pelvis / lower parka hem
    hips = mesh.make_cylinder("Cleaner_Hips", radius=0.23, depth=0.18, segments=14, collection=col)
    hips.location = Vector((0.0, 0.0, 0.64))
    materials.assign_material(hips, mat_pants)
    parts.append(hips)

    # 3. Puffy winter parka torso
    torso = mesh.make_cone("Cleaner_Torso", radius1=0.26, radius2=0.22, depth=0.52, segments=14, collection=col)
    torso.location = Vector((0.0, 0.0, 0.94))
    materials.assign_material(torso, mat_parka)
    parts.append(torso)

    # Reflective safety band around waist/chest
    band = mesh.make_cylinder("Cleaner_SafetyBand", radius=0.252, depth=0.075, segments=14, collection=col)
    band.location = Vector((0.0, 0.0, 0.86))
    materials.assign_material(band, mat_stripe)
    parts.append(band)

    # Puffy dark scarf / collar
    collar = mesh.make_cylinder("Cleaner_Collar", radius=0.18, depth=0.10, segments=14, collection=col)
    collar.location = Vector((0.0, 0.0, 1.21))
    materials.assign_material(collar, mat_beanie)
    parts.append(collar)

    # 4. Arms angled forward (-Y) ready to hold tool
    for side, sx in (("L", -1.0), ("R", 1.0)):
        shoulder = mesh.make_uv_sphere(f"Cleaner_Shoulder_{side}", radius=0.095, u_segments=12, v_segments=8, collection=col)
        shoulder.location = Vector((sx * 0.26, 0.0, 1.12))
        materials.assign_material(shoulder, mat_parka)
        parts.append(shoulder)

        arm = mesh.make_cylinder(f"Cleaner_Arm_{side}", radius=0.072, depth=0.38, segments=10, collection=col)
        arm.location = Vector((sx * 0.255, -0.11, 0.965))
        arm.rotation_euler = Euler((math.radians(-35.4), 0.0, 0.0), "XYZ")
        materials.assign_material(arm, mat_parka)
        parts.append(arm)

        glove = mesh.make_uv_sphere(f"Cleaner_Glove_{side}", radius=0.078, u_segments=10, v_segments=8, collection=col)
        glove.location = Vector((sx * 0.25, -0.22, 0.81))
        materials.assign_material(glove, mat_boots)
        parts.append(glove)

    # 5. Head, goggles, and knitted beanie with pom-pom
    head = mesh.make_uv_sphere("Cleaner_Head", radius=0.165, u_segments=16, v_segments=12, collection=col)
    head.location = Vector((0.0, -0.01, 1.38))
    materials.assign_material(head, mat_skin)
    parts.append(head)

    beanie_cuff = mesh.make_cylinder("Cleaner_BeanieCuff", radius=0.175, depth=0.075, segments=16, collection=col)
    beanie_cuff.location = Vector((0.0, -0.01, 1.46))
    materials.assign_material(beanie_cuff, mat_beanie)
    parts.append(beanie_cuff)

    beanie_dome = mesh.make_uv_sphere("Cleaner_BeanieDome", radius=0.162, u_segments=14, v_segments=10, collection=col)
    beanie_dome.location = Vector((0.0, -0.01, 1.50))
    materials.assign_material(beanie_dome, mat_beanie)
    parts.append(beanie_dome)

    pom = mesh.make_uv_sphere("Cleaner_BeaniePom", radius=0.055, u_segments=10, v_segments=8, collection=col)
    pom.location = Vector((0.0, 0.02, 1.65))
    materials.assign_material(pom, mat_stripe)
    parts.append(pom)

    goggles = mesh.make_box("Cleaner_Goggles", (0.22, 0.08, 0.068), col)
    goggles.location = Vector((0.0, -0.145, 1.43))
    materials.assign_material(goggles, mat_goggles)
    parts.append(goggles)

    # 6. Snow-collection backpack mounted on back (+Y)
    pack_body = mesh.make_box("Cleaner_Backpack", (0.36, 0.22, 0.44), col)
    pack_body.location = Vector((0.0, 0.26, 0.96))
    materials.assign_material(pack_body, mat_pack)
    parts.append(pack_body)

    pack_lid = mesh.make_box("Cleaner_BackpackLid", (0.38, 0.24, 0.065), col)
    pack_lid.location = Vector((0.0, 0.26, 1.20))
    materials.assign_material(pack_lid, mat_stripe)
    parts.append(pack_lid)

    for side, sx in (("L", -1.0), ("R", 1.0)):
        strap = mesh.make_box(f"Cleaner_PackStrap_{side}", (0.055, 0.08, 0.34), col)
        strap.location = Vector((sx * 0.14, 0.16, 1.02))
        materials.assign_material(strap, mat_boots)
        parts.append(strap)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=40.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "player_cleaner", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
