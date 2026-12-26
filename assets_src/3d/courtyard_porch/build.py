#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: courtyard_porch (residential porch with snow canopy)."""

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

    mat_concrete = materials.make_pbr_material(
        "Porch_Concrete",
        base_color=(0.48, 0.50, 0.54, 1.0),
        metallic=0.0,
        roughness=0.84,
    )
    mat_wall = materials.make_pbr_material(
        "Porch_WarmPlaster",
        base_color=(0.68, 0.54, 0.42, 1.0),
        metallic=0.0,
        roughness=0.78,
        noise_roughness_var=0.06,
    )
    mat_door = materials.make_pbr_material(
        "Porch_OakDoor",
        base_color=(0.30, 0.17, 0.10, 1.0),
        metallic=0.0,
        roughness=0.62,
    )
    mat_iron = materials.make_pbr_material(
        "Porch_RoofIron",
        base_color=(0.14, 0.17, 0.22, 1.0),
        metallic=0.65,
        roughness=0.44,
    )
    mat_gold = materials.make_pbr_material(
        "Porch_BrassHandle",
        base_color=(0.86, 0.68, 0.24, 1.0),
        metallic=0.88,
        roughness=0.28,
    )
    mat_glow = materials.make_pbr_material(
        "Porch_WarmLamp",
        base_color=(1.0, 0.85, 0.50, 1.0),
        metallic=0.0,
        roughness=0.20,
        emission_color=(1.0, 0.80, 0.40, 1.0),
        emission_strength=3.0,
    )
    mat_snow = materials.make_pbr_material(
        "Porch_SnowCanopy",
        base_color=(0.91, 0.95, 0.99, 1.0),
        metallic=0.0,
        roughness=0.84,
    )

    parts: list[bpy.types.Object] = []

    # 1. Two-step concrete landing
    step_low = mesh.make_box("Porch_StepLower", (3.60, 1.56, 0.16), col)
    step_low.location = Vector((0.0, 0.0, 0.08))
    materials.assign_material(step_low, mat_concrete)
    parts.append(step_low)

    step_top = mesh.make_box("Porch_Landing", (3.44, 1.18, 0.18), col)
    step_top.location = Vector((0.0, 0.19, 0.25))
    materials.assign_material(step_top, mat_concrete)
    parts.append(step_top)

    # 2. Entryway facade wall at rear (+Y)
    wall = mesh.make_box("Porch_FacadeWall", (3.30, 0.34, 2.18), col)
    wall.location = Vector((0.0, 0.58, 1.42))
    materials.assign_material(wall, mat_wall)
    parts.append(wall)

    # Door frame + oak door + handle + glowing transom
    door_frame = mesh.make_box("Porch_DoorFrame", (1.24, 0.08, 1.92), col)
    door_frame.location = Vector((0.0, 0.39, 1.30))
    materials.assign_material(door_frame, mat_iron)
    parts.append(door_frame)

    door = mesh.make_box("Porch_OakDoor", (1.06, 0.09, 1.80), col)
    door.location = Vector((0.0, 0.38, 1.24))
    materials.assign_material(door, mat_door)
    parts.append(door)

    handle = mesh.make_box("Porch_DoorHandle", (0.05, 0.08, 0.16), col)
    handle.location = Vector((0.38, 0.32, 1.18))
    materials.assign_material(handle, mat_gold)
    parts.append(handle)

    lamp = mesh.make_box("Porch_SconceLamp", (0.28, 0.12, 0.16), col)
    lamp.location = Vector((0.0, 0.36, 2.34))
    materials.assign_material(lamp, mat_glow)
    parts.append(lamp)

    # 3. Two front iron support columns + side railings
    for side, sx in (("L", -1.0), ("R", 1.0)):
        col_post = mesh.make_box(f"Porch_Column_{side}", (0.14, 0.14, 2.04), col)
        col_post.location = Vector((sx * 1.54, -0.32, 1.34))
        materials.assign_material(col_post, mat_iron)
        parts.append(col_post)

        rail = mesh.make_box(f"Porch_Rail_{side}", (0.08, 0.88, 0.07), col)
        rail.location = Vector((sx * 1.54, 0.14, 1.02))
        materials.assign_material(rail, mat_iron)
        parts.append(rail)

    # 4. Sloped metal canopy roof + winter snow blanket
    canopy = mesh.make_box("Porch_CanopyRoof", (3.60, 1.48, 0.14), col)
    canopy.location = Vector((0.0, 0.08, 2.44))
    canopy.rotation_euler = Euler((math.radians(8.0), 0.0, 0.0), "XYZ")
    materials.assign_material(canopy, mat_iron)
    parts.append(canopy)

    snow_cap = mesh.make_box("Porch_CanopySnow", (3.52, 1.40, 0.14), col)
    snow_cap.location = Vector((0.0, 0.08, 2.57))
    snow_cap.rotation_euler = Euler((math.radians(8.0), 0.0, 0.0), "XYZ")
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
    export.write_manifest(out_dir / "manifest.json", {"asset": "courtyard_porch", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
