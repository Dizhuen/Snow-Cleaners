#!/usr/bin/env python3
"""Snow Cleaners 3D Asset: winter_planter (concrete planter + snow-dusted spruce)."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import bpy
from mathutils import Vector

from blender_kit import export, materials, mesh, placement, scene, uv


def build(out_dir: Path) -> None:
    col = scene.reset_scene(seed=42, collection_name="Asset")

    mat_stone = materials.make_pbr_material(
        "Planter_ConcreteStone",
        base_color=(0.46, 0.48, 0.51, 1.0),
        metallic=0.0,
        roughness=0.84,
    )
    mat_rim = materials.make_pbr_material(
        "Planter_StoneRim",
        base_color=(0.56, 0.58, 0.61, 1.0),
        metallic=0.0,
        roughness=0.78,
    )
    mat_bark = materials.make_pbr_material(
        "Planter_TreeBark",
        base_color=(0.28, 0.17, 0.10, 1.0),
        metallic=0.0,
        roughness=0.86,
    )
    mat_pine = materials.make_pbr_material(
        "Planter_SprucePine",
        base_color=(0.10, 0.30, 0.18, 1.0),
        metallic=0.0,
        roughness=0.74,
    )
    mat_snow = materials.make_pbr_material(
        "Planter_SnowCap",
        base_color=(0.91, 0.95, 0.99, 1.0),
        metallic=0.0,
        roughness=0.82,
    )

    parts: list[bpy.types.Object] = []

    # 1. Concrete planter box + stepped plinth & rim
    plinth = mesh.make_box("Planter_BasePlinth", (1.26, 1.26, 0.10), col)
    plinth.location = Vector((0.0, 0.0, 0.05))
    materials.assign_material(plinth, mat_rim)
    parts.append(plinth)

    body = mesh.make_box("Planter_Body", (1.16, 1.16, 0.42), col)
    body.location = Vector((0.0, 0.0, 0.30))
    materials.assign_material(body, mat_stone)
    parts.append(body)

    rim = mesh.make_box("Planter_Rim", (1.30, 1.30, 0.09), col)
    rim.location = Vector((0.0, 0.0, 0.54))
    materials.assign_material(rim, mat_rim)
    parts.append(rim)

    snow_bed = mesh.make_box("Planter_SnowBed", (1.12, 1.12, 0.06), col)
    snow_bed.location = Vector((0.0, 0.0, 0.575))
    materials.assign_material(snow_bed, mat_snow)
    parts.append(snow_bed)

    # 2. Spruce trunk
    trunk = mesh.make_cylinder("Planter_Trunk", radius=0.09, depth=0.52, segments=10, collection=col)
    trunk.location = Vector((0.0, 0.0, 0.80))
    materials.assign_material(trunk, mat_bark)
    parts.append(trunk)

    # 3. Three tiered pine cones + snow caps
    tiers = [
        (0.56, 0.08, 0.62, 1.18),
        (0.44, 0.06, 0.56, 1.56),
        (0.32, 0.02, 0.48, 1.92),
    ]
    for idx, (r1, r2, h, cz) in enumerate(tiers):
        pine = mesh.make_cone(f"Planter_PineTier_{idx}", radius1=r1, radius2=r2, depth=h, segments=8, collection=col)
        pine.location = Vector((0.0, 0.0, cz))
        materials.assign_material(pine, mat_pine)
        parts.append(pine)

        cap = mesh.make_cone(
            f"Planter_SnowTier_{idx}",
            radius1=r1 * 0.78,
            radius2=max(0.015, r2 * 0.85),
            depth=h * 0.62,
            segments=8,
            collection=col,
        )
        cap.location = Vector((0.0, 0.0, cz + h * 0.21))
        materials.assign_material(cap, mat_snow)
        parts.append(cap)

    placement.center_xy(parts)
    placement.snap_to_ground(parts, z=0.0)

    for obj in parts:
        mesh.apply_transforms(obj, location=False, rotation=True, scale=True)
        mesh.recalc_normals(obj)
        mesh.shade_smooth_by_angle(obj, angle_deg=35.0)
        uv.smart_unwrap(obj)

    export.save_blend(out_dir / "asset.blend")
    export.export_glb(out_dir / "asset.glb")
    export.write_manifest(out_dir / "manifest.json", {"asset": "winter_planter", "objects": len(parts)})


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    args = parser.parse_args(argv)
    build(Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
