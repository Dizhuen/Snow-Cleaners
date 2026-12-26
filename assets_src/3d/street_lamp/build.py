#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: street_lamp (classic winter cast-iron lantern)."""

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

    mat_iron = materials.make_pbr_material(
        "Lamp_CastIron",
        base_color=(0.10, 0.12, 0.15, 1.0),
        metallic=0.78,
        roughness=0.42,
    )
    mat_glow = materials.make_pbr_material(
        "Lamp_WarmGlow",
        base_color=(1.0, 0.84, 0.48, 1.0),
        metallic=0.0,
        roughness=0.18,
        emission_color=(1.0, 0.78, 0.36, 1.0),
        emission_strength=3.2,
    )
    mat_snow = materials.make_pbr_material(
        "Lamp_SnowCap",
        base_color=(0.91, 0.95, 0.99, 1.0),
        metallic=0.0,
        roughness=0.82,
    )

    parts: list[bpy.types.Object] = []

    # 1. Stepped octagonal cast-iron pedestal base
    plinth = mesh.make_cylinder("Lamp_Plinth", radius=0.22, depth=0.14, segments=8, collection=col)
    plinth.location = Vector((0.0, 0.0, 0.07))
    materials.assign_material(plinth, mat_iron)
    parts.append(plinth)

    pedestal = mesh.make_cone("Lamp_Pedestal", radius1=0.18, radius2=0.10, depth=0.52, segments=8, collection=col)
    pedestal.location = Vector((0.0, 0.0, 0.39))
    materials.assign_material(pedestal, mat_iron)
    parts.append(pedestal)

    # 2. Tapered main pole + decorative rings
    pole = mesh.make_cone("Lamp_Pole", radius1=0.078, radius2=0.056, depth=2.36, segments=10, collection=col)
    pole.location = Vector((0.0, 0.0, 1.80))
    materials.assign_material(pole, mat_iron)
    parts.append(pole)

    for idx, rz in enumerate((0.66, 1.75, 2.94)):
        ring = mesh.make_cylinder(f"Lamp_Ring_{idx}", radius=0.095 if idx == 0 else 0.082, depth=0.06, segments=10, collection=col)
        ring.location = Vector((0.0, 0.0, rz))
        materials.assign_material(ring, mat_iron)
        parts.append(ring)

    # 3. Lantern saucer + glowing glass core
    saucer = mesh.make_cone("Lamp_LanternBase", radius1=0.11, radius2=0.19, depth=0.10, segments=8, collection=col)
    saucer.location = Vector((0.0, 0.0, 3.01))
    materials.assign_material(saucer, mat_iron)
    parts.append(saucer)

    glass = mesh.make_cone("Lamp_GlassCore", radius1=0.145, radius2=0.195, depth=0.34, segments=8, collection=col)
    glass.location = Vector((0.0, 0.0, 3.22))
    materials.assign_material(glass, mat_glow)
    parts.append(glass)

    # 4 corner iron struts around glass
    for idx in range(4):
        ang = math.radians(45.0 + idx * 90.0)
        rx = math.cos(ang) * 0.175
        ry = math.sin(ang) * 0.175
        strut = mesh.make_box(f"Lamp_CageStrut_{idx}", (0.026, 0.026, 0.35), col)
        strut.location = Vector((rx, ry, 3.22))
        strut.rotation_euler = Euler((0.0, 0.0, ang), "XYZ")
        materials.assign_material(strut, mat_iron)
        parts.append(strut)

    # 4. Pagoda roof + finial + snow cap
    roof = mesh.make_cone("Lamp_Roof", radius1=0.28, radius2=0.04, depth=0.18, segments=8, collection=col)
    roof.location = Vector((0.0, 0.0, 3.46))
    materials.assign_material(roof, mat_iron)
    parts.append(roof)

    snow_roof = mesh.make_cone("Lamp_RoofSnow", radius1=0.25, radius2=0.05, depth=0.12, segments=8, collection=col)
    snow_roof.location = Vector((0.0, 0.0, 3.495))
    materials.assign_material(snow_roof, mat_snow)
    parts.append(snow_roof)

    finial = mesh.make_uv_sphere("Lamp_Finial", radius=0.042, u_segments=10, v_segments=8, collection=col)
    finial.location = Vector((0.0, 0.0, 3.575))
    materials.assign_material(finial, mat_iron)
    parts.append(finial)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "street_lamp", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
