"""Matte-clay / vinyl-toy unload_station brick hearth for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, total height ~2.38 m.
ZERO Skeleton3D. Exact 3 rigid hierarchical parts:
  Furnace_Body (root — beveled terracotta hearth mass + 12 sparse hero bricks,
                stone mantle cap + plush snow cap, tapered brick chimney + snow collar,
                recessed lower log cubby with stacked firewood logs)
    ├── Firebox_Embers (glowing arched firebox embers & warm logs)
    └── Chimney_Cap    (pivoted rain hood at (-0.04, 0.50, 2.295))
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ASSETS_3D = Path(__file__).resolve().parents[1]
if str(ASSETS_3D) not in sys.path:
    sys.path.insert(0, str(ASSETS_3D))

from craft_helpers import (  # type: ignore
    finalize_and_export,
    finalize_bmesh,
    make_beveled_box,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_pivoted_part,
    make_snow_pillow,
    make_sphere_sculpt,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_firewood_log(
    name: str,
    x: float,
    y: float,
    z: float,
    radius: float,
    length: float,
    col: bpy.types.Collection,
    mat_bark: bpy.types.Material,
    mat_cut: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Cute rounded firewood log oriented along Y with lighter cut ends."""
    rot = (math.pi * 0.5, 0.0, 0.0)
    bark = make_beveled_cylinder(
        f"{name}_Bark", radius, length, (x, y, z), col, mat_bark,
        segments=10, bevel=0.008, bevel_segments=1, rotation=rot,
    )
    end_f = make_beveled_cylinder(
        f"{name}_CutF", radius * 0.84, 0.014, (x, y - length * 0.5, z), col, mat_cut,
        segments=10, bevel=0.004, bevel_segments=1, rotation=rot,
    )
    return [bark, end_f]


def build_asset() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_brick = make_pbr_material("Hearth_Terracotta", srgb("#B86047"), roughness=0.82, coat_weight=0.0)
    mat_brick_alt = make_pbr_material("Hearth_TerracottaDeep", srgb("#A1503A"), roughness=0.84, coat_weight=0.0)
    mat_stone = make_pbr_material("Hearth_StoneMantle", srgb("#8B8E94"), roughness=0.80, coat_weight=0.0)
    mat_snow = make_pbr_material("Hearth_SnowCap", srgb("#F4F8FC"), roughness=0.85, coat_weight=0.0)
    mat_bark = make_pbr_material("Hearth_LogBark", srgb("#6E4B2E"), roughness=0.86, coat_weight=0.0)
    mat_wood_cut = make_pbr_material("Hearth_LogCut", srgb("#D6B485"), roughness=0.78, coat_weight=0.0)
    mat_iron = make_pbr_material("Hearth_DarkIron", srgb("#3A3F47"), metallic=0.32, roughness=0.72, coat_weight=0.0)
    mat_embers = make_pbr_material(
        "Hearth_FireboxEmbers", srgb("#FF9E2C"), roughness=0.45, coat_weight=0.0,
        emission=srgb("#FF9E2C"), emission_strength=3.4,
    )

    body_pv = (0.0, 0.0, 0.0)
    embers_pv = (0.0, -0.26, 0.80)
    cap_pv = (-0.04, 0.50, 2.295)

    cx = 0.0
    cy = -0.02
    chim_x = -0.04
    chim_y = 0.50

    parts: list[bpy.types.Object] = []

    # 1. Grounded chunky stone hearth slab & front apron (-Y)
    parts.append(make_beveled_box(
        "Hearth_BaseSlab", (1.46, 1.38, 0.16), (cx, 0.06, 0.08), col, mat_stone,
        bevel=0.040, segments=3,
    ))
    parts.append(make_beveled_box(
        "Hearth_FrontApron", (0.94, 0.24, 0.10), (cx, -0.62, 0.05), col, mat_stone,
        bevel=0.026, segments=2,
    ))

    # 2. Clean beveled terracotta masonry mass with recessed lower firewood cubby
    # Left, right, and rear walls around the lower cubby (Z=0.16..0.54)
    parts.append(make_beveled_box(
        "Hearth_CubbyWall_L", (0.28, 0.88, 0.42), (-0.42, cy, 0.35), col, mat_brick,
        bevel=0.036, segments=2,
    ))
    parts.append(make_beveled_box(
        "Hearth_CubbyWall_R", (0.28, 0.88, 0.42), (0.42, cy, 0.35), col, mat_brick,
        bevel=0.036, segments=2,
    ))
    parts.append(make_beveled_box(
        "Hearth_CubbyBack", (0.86, 0.26, 0.42), (cx, cy + 0.31, 0.35), col, mat_brick_alt,
        bevel=0.030, segments=2,
    ))
    # Dark recessed interior floor/shadow inside cubby
    parts.append(make_beveled_box(
        "Hearth_CubbyShadow", (0.58, 0.44, 0.34), (cx, cy + 0.08, 0.33), col, mat_iron,
        bevel=0.015, segments=1,
    ))

    # Main upper terracotta hearth body (above cubby, Z=0.52..1.18)
    parts.append(make_beveled_box(
        "Hearth_MainMass", (1.16, 0.92, 0.68), (cx, cy, 0.86), col, mat_brick,
        bevel=0.052, segments=3, taper_top=(0.95, 0.96),
    ))
    # Rounded dark arched firebox surround frame on front face (-Y)
    parts.append(make_beveled_box(
        "Firebox_FrameL", (0.12, 0.14, 0.38), (-0.28, -0.45, 0.74), col, mat_iron,
        bevel=0.028, segments=2,
    ))
    parts.append(make_beveled_box(
        "Firebox_FrameR", (0.12, 0.14, 0.38), (0.28, -0.45, 0.74), col, mat_iron,
        bevel=0.028, segments=2,
    ))
    parts.append(make_beveled_cylinder(
        "Firebox_ArchFrame", 0.31, 0.14, (cx, -0.45, 0.90), col, mat_iron,
        segments=18, bevel=0.028, bevel_segments=2,
        rotation=(math.pi * 0.5, 0.0, 0.0),
    ))

    # 3. Exactly 12 sparse protruding hero bricks for cozy storybook texture (NOT 112!)
    hero_bricks = [
        (-0.56, -0.26, 0.70, (0.09, 0.22, 0.10)),
        (-0.54, 0.18, 0.96, (0.09, 0.20, 0.10)),
        (-0.46, -0.46, 0.98, (0.18, 0.08, 0.10)),
        (-0.44, -0.46, 0.64, (0.16, 0.08, 0.09)),
        (0.56, -0.20, 0.88, (0.09, 0.22, 0.10)),
        (0.55, 0.20, 0.68, (0.09, 0.20, 0.10)),
        (0.45, -0.46, 0.92, (0.18, 0.08, 0.10)),
        (0.42, -0.46, 0.60, (0.15, 0.08, 0.09)),
        (-0.24, 0.45, 0.78, (0.20, 0.08, 0.10)),
        (0.28, 0.45, 0.94, (0.18, 0.08, 0.10)),
        (chim_x - 0.16, chim_y - 0.06, 1.56, (0.12, 0.18, 0.09)),
        (chim_x + 0.16, chim_y + 0.05, 1.84, (0.12, 0.16, 0.09)),
    ]
    for idx, (bx, by, bz, bsize) in enumerate(hero_bricks):
        parts.append(make_beveled_box(
            f"Hero_Brick_{idx}", bsize, (bx, by, bz), col,
            mat_brick_alt if idx % 2 else mat_brick,
            bevel=0.020, segments=2,
        ))

    # 4. Stacked firewood logs inside recessed lower cubby
    log_coords = [
        (-0.18, -0.18, 0.225, 0.068),
        (-0.04, -0.18, 0.220, 0.062),
        (0.10, -0.18, 0.225, 0.066),
        (0.21, -0.18, 0.218, 0.058),
        (-0.11, -0.17, 0.338, 0.064),
        (0.03, -0.17, 0.334, 0.062),
        (0.15, -0.17, 0.330, 0.056),
        (-0.04, -0.16, 0.440, 0.058),
    ]
    for idx, (lx, ly, lz, lrad) in enumerate(log_coords):
        parts.extend(_make_firewood_log(f"Log_{idx}", lx, ly, lz, lrad, 0.46, col, mat_bark, mat_wood_cut))

    # 5. Thick rounded stone mantle cap + plush pillowy snow cap
    parts.append(make_beveled_box(
        "Hearth_StoneMantle", (1.32, 1.08, 0.13), (cx, cy, 1.245), col, mat_stone,
        bevel=0.038, segments=3,
    ))
    parts.append(make_snow_pillow(
        "Mantle_SnowCap", (1.26, 0.98, 0.145), (cx, cy - 0.04, 1.335), col, mat_snow,
        overhang=0.036, droop=0.028, wave_amp=0.014, segments=20, ring_count=8,
    ))

    # 6. Tapered brick chimney at rear (-0.04, 0.50) with plush snow collar
    parts.append(make_beveled_box(
        "Chimney_Pedestal", (0.48, 0.42, 1.24), (chim_x, chim_y - 0.02, 0.72), col, mat_brick_alt,
        bevel=0.040, segments=2,
    ))
    parts.append(make_beveled_box(
        "Chimney_Shaft", (0.44, 0.40, 0.94), (chim_x, chim_y, 1.72), col, mat_brick,
        bevel=0.042, segments=3, taper_top=(0.76, 0.76),
    ))
    parts.append(make_beveled_box(
        "Chimney_Crown", (0.40, 0.36, 0.10), (chim_x, chim_y, 2.20), col, mat_stone,
        bevel=0.028, segments=2,
    ))
    parts.append(make_snow_pillow(
        "Chimney_SnowCollar", (0.44, 0.40, 0.092), (chim_x, chim_y, 2.255), col, mat_snow,
        overhang=0.026, droop=0.022, segments=16, ring_count=7,
    ))
    # Support rods holding pivoted Chimney_Cap cleanly above crown
    for sx in (-0.085, 0.085):
        parts.append(make_beveled_cylinder(
            f"Cap_Post_{sx:+.2f}", 0.014, 0.085, (chim_x + sx, chim_y, 2.275), col, mat_iron,
            segments=8, bevel=0.003, bevel_segments=1,
        ))

    # 7. Firebox_Embers: glowing arched firebox core + rounded cozy ember lumps
    ember_parts = [
        make_beveled_box(
            "Embers_BackArch", (0.46, 0.12, 0.30), (cx, -0.465, 0.73), col, mat_embers,
            bevel=0.036, segments=2,
        ),
        make_beveled_cylinder(
            "Embers_TopArch", 0.23, 0.12, (cx, -0.465, 0.875), col, mat_embers,
            segments=16, bevel=0.030, bevel_segments=2,
            rotation=(math.pi * 0.5, 0.0, 0.0),
        ),
        make_sphere_sculpt(
            "Ember_Lump_1", 0.075, (-0.10, -0.50, 0.65), col, mat_embers,
            scale=(1.2, 0.8, 0.75), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Ember_Lump_2", 0.082, (0.04, -0.51, 0.66), col, mat_embers,
            scale=(1.1, 0.85, 0.80), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Ember_Lump_3", 0.068, (0.14, -0.49, 0.64), col, mat_embers,
            scale=(1.1, 0.75, 0.70), segments=10, ring_count=6,
        ),
    ]

    # 8. Chimney_Cap: pivoted rounded conical rain hood reaching ~2.38 m total height
    cap_profile = [
        (0.01, 0.000),
        (0.185, 0.000),
        (0.192, 0.018),
        (0.120, 0.056),
        (0.048, 0.082),
        (0.01, 0.086),
    ]
    cap_parts = [
        make_lathe_profile(
            "Chimney_RainHood", cap_profile, (chim_x, chim_y, 2.295), col, mat_iron, segments=18,
        ),
    ]

    # Build exact 3 rigid pivoted parts
    furnace_body = make_pivoted_part(parts, "Furnace_Body", body_pv)
    embers_obj = make_pivoted_part(ember_parts, "Firebox_Embers", embers_pv, furnace_body, body_pv)
    chimney_cap = make_pivoted_part(cap_parts, "Chimney_Cap", cap_pv, furnace_body, body_pv)

    # Ground at Z=0
    bpy.context.view_layer.update()
    all_objs = [furnace_body, embers_obj, chimney_cap]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_objs for c in o.bound_box)
    furnace_body.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "unload_station.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build_asset()
