#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: unload_station (municipal snow-melter intake + pipe)."""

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
        "Station_ConcreteBase",
        base_color=(0.42, 0.45, 0.48, 1.0),
        metallic=0.0,
        roughness=0.82,
    )
    mat_teal = materials.make_pbr_material(
        "Station_IndustrialTeal",
        base_color=(0.14, 0.46, 0.56, 1.0),
        metallic=0.35,
        roughness=0.40,
        noise_roughness_var=0.06,
    )
    mat_steel = materials.make_pbr_material(
        "Station_DarkSteel",
        base_color=(0.18, 0.21, 0.25, 1.0),
        metallic=0.72,
        roughness=0.38,
    )
    mat_yellow = materials.make_pbr_material(
        "Station_SafetyYellow",
        base_color=(0.94, 0.72, 0.10, 1.0),
        metallic=0.05,
        roughness=0.42,
    )
    mat_core = materials.make_pbr_material(
        "Station_ThermalCore",
        base_color=(0.95, 0.48, 0.12, 1.0),
        metallic=0.0,
        roughness=0.25,
        emission_color=(1.0, 0.52, 0.14, 1.0),
        emission_strength=2.2,
    )
    mat_beacon = materials.make_pbr_material(
        "Station_StatusBeacon",
        base_color=(0.16, 0.88, 0.45, 1.0),
        metallic=0.0,
        roughness=0.20,
        emission_color=(0.18, 0.92, 0.48, 1.0),
        emission_strength=3.0,
    )

    parts: list[bpy.types.Object] = []

    # 1. Heavy concrete base plinth (1.50 x 1.50 m)
    base = mesh.make_box("Station_BasePlinth", (1.50, 1.50, 0.18), col)
    base.location = Vector((0.0, 0.0, 0.09))
    materials.assign_material(base, mat_concrete)
    parts.append(base)

    # 2. Four corner safety bollards
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            tag = f"{'R' if sx > 0 else 'L'}{'B' if sy > 0 else 'F'}"
            bollard = mesh.make_cylinder(f"Station_Bollard_{tag}", radius=0.065, depth=0.42, segments=10, collection=col)
            bollard.location = Vector((sx * 0.62, sy * 0.62, 0.36))
            materials.assign_material(bollard, mat_yellow)
            parts.append(bollard)

            cap = mesh.make_cylinder(f"Station_BollardCap_{tag}", radius=0.070, depth=0.05, segments=10, collection=col)
            cap.location = Vector((sx * 0.62, sy * 0.62, 0.56))
            materials.assign_material(cap, mat_steel)
            parts.append(cap)

    # 3. Main snow-melter drum & funnel rim
    drum = mesh.make_cylinder("Station_MelterDrum", radius=0.52, depth=0.72, segments=16, collection=col)
    drum.location = Vector((0.0, -0.05, 0.52))
    materials.assign_material(drum, mat_teal)
    parts.append(drum)

    rim = mesh.make_cone("Station_HopperRim", radius1=0.53, radius2=0.62, depth=0.20, segments=16, collection=col)
    rim.location = Vector((0.0, -0.05, 0.96))
    materials.assign_material(rim, mat_steel)
    parts.append(rim)

    # Thermal glowing snow-melting grate inside top of hopper
    core = mesh.make_cylinder("Station_ThermalCore", radius=0.52, depth=0.05, segments=16, collection=col)
    core.location = Vector((0.0, -0.05, 1.04))
    materials.assign_material(core, mat_core)
    parts.append(core)

    # Cross grate bars over thermal core
    for idx, angle in enumerate((0.0, 60.0, 120.0)):
        bar = mesh.make_box(f"Station_GrateBar_{idx}", (0.98, 0.045, 0.032), col)
        bar.location = Vector((0.0, -0.05, 1.075))
        bar.rotation_euler = Euler((0.0, 0.0, math.radians(angle)), "XYZ")
        materials.assign_material(bar, mat_steel)
        parts.append(bar)

    # 4. Tall curved exhaust / melter stack at rear (+Y)
    pipe_base = mesh.make_cylinder("Station_PipeBase", radius=0.22, depth=0.65, segments=12, collection=col)
    pipe_base.location = Vector((0.0, 0.42, 0.50))
    materials.assign_material(pipe_base, mat_steel)
    parts.append(pipe_base)

    pipe_mid = mesh.make_cylinder("Station_PipeColumn", radius=0.17, depth=1.35, segments=12, collection=col)
    pipe_mid.location = Vector((0.0, 0.44, 1.45))
    materials.assign_material(pipe_mid, mat_teal)
    parts.append(pipe_mid)

    # Flange rings around pipe
    for idx, fz in enumerate((0.84, 1.45, 2.02)):
        flange = mesh.make_cylinder(f"Station_PipeFlange_{idx}", radius=0.21, depth=0.055, segments=12, collection=col)
        flange.location = Vector((0.0, 0.44, fz))
        materials.assign_material(flange, mat_steel)
        parts.append(flange)

    # Angled upper hood / steam cap at top of stack (reaches ~2.35 m)
    pipe_cap = mesh.make_cone("Station_PipeCap", radius1=0.25, radius2=0.12, depth=0.18, segments=12, collection=col)
    pipe_cap.location = Vector((0.0, 0.44, 2.24))
    materials.assign_material(pipe_cap, mat_steel)
    parts.append(pipe_cap)

    # 5. Side control cabinet + status beacon (visible from top-down camera)
    ctrl_box = mesh.make_box("Station_ControlBox", (0.28, 0.24, 0.52), col)
    ctrl_box.location = Vector((0.52, 0.20, 0.44))
    materials.assign_material(ctrl_box, mat_steel)
    parts.append(ctrl_box)

    beacon_post = mesh.make_cylinder("Station_BeaconPost", radius=0.032, depth=0.52, segments=10, collection=col)
    beacon_post.location = Vector((0.52, 0.20, 0.94))
    materials.assign_material(beacon_post, mat_steel)
    parts.append(beacon_post)

    beacon_lamp = mesh.make_cylinder("Station_StatusBeacon", radius=0.085, depth=0.16, segments=12, collection=col)
    beacon_lamp.location = Vector((0.52, 0.20, 1.26))
    materials.assign_material(beacon_lamp, mat_beacon)
    parts.append(beacon_lamp)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "unload_station", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
