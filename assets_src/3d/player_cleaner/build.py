"""Matte-clay / vinyl-toy hero player_cleaner for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Exact 8 rigid parts & Blender world pivots:
  Pelvis   (0.0,    0.0,   0.60)
    ├── Torso   (0.0,    0.0,   0.72)
    │     ├── Head     (0.0,    0.0,   1.20)
    │     ├── Arm_L    (-0.23,  0.0,   1.07)
    │     ├── Arm_R    (0.23,   0.0,   1.07)
    │     └── Backpack (0.0,    0.285, 0.93)
    ├── Leg_L   (-0.125, 0.0,   0.57)
    └── Leg_R   (0.125,  0.0,   0.57)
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
    catmull_rom_sample,
    finalize_and_export,
    finalize_bmesh,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_pivoted_part,
    make_snow_pillow,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_torus_ring(
    name: str,
    major_r: float,
    minor_r: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    major_segs: int = 20,
    minor_segs: int = 10,
    scale_xy: tuple[float, float] = (1.0, 1.0),
    rotation_x: float = 0.0,
) -> bpy.types.Object:
    pts = []
    sx, sy = scale_xy
    cx, cy, cz = location
    cos_rx, sin_rx = math.cos(rotation_x), math.sin(rotation_x)
    for i in range(major_segs):
        a = 2.0 * math.pi * i / major_segs
        lx = math.cos(a) * major_r * sx
        ly = math.sin(a) * major_r * sy
        ry = ly * cos_rx
        rz = ly * sin_rx
        pts.append((cx + lx, cy + ry, cz + rz))
    return make_swept_tube(
        name, pts, minor_r, col, mat, segments=minor_segs, closed_loop=True, smooth=True
    )


def _make_chubby_boot(
    name_prefix: str,
    sx: float,
    col: bpy.types.Collection,
    mat_boot: bpy.types.Material,
    mat_fur: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Rounded matte-clay winter boot seated flush on Z=0 with fluffy beige fur cuff."""
    objs: list[bpy.types.Object] = []
    # Main rounded boot sole/foot hull (elongated forward along -Y)
    foot_prof = [
        (0.068, 0.000),
        (0.088, 0.014),
        (0.092, 0.044),
        (0.080, 0.084),
        (0.064, 0.125),
    ]
    objs.append(
        make_lathe_profile(
            f"{name_prefix}_BootFoot",
            foot_prof,
            (sx, -0.028, 0.0),
            col,
            mat_boot,
            segments=16,
            scale_xy=(0.94, 1.38),
        )
    )
    # Soft rounded toe bumper
    objs.append(
        make_sphere_sculpt(
            f"{name_prefix}_BootToe",
            0.072,
            (sx, -0.088, 0.052),
            col,
            mat_boot,
            scale=(1.08, 1.24, 0.72),
            segments=14,
            ring_count=8,
        )
    )
    # Ankle shaft
    objs.append(
        make_beveled_cylinder(
            f"{name_prefix}_BootShaft",
            0.064,
            0.135,
            (sx, -0.006, 0.145),
            col,
            mat_boot,
            radius_top=0.068,
            segments=14,
            bevel=0.014,
            bevel_segments=2,
        )
    )
    # Fluffy beige fur cuff ring around boot top
    objs.append(
        _make_torus_ring(
            f"{name_prefix}_FurCuff",
            0.072,
            0.028,
            (sx, -0.006, 0.212),
            col,
            mat_fur,
            major_segs=16,
            minor_segs=8,
            scale_xy=(1.02, 1.06),
        )
    )
    return objs


def build() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_jacket = make_pbr_material("Hero_MustardJacket", srgb("#F5B623"), roughness=0.76, coat_weight=0.0)
    mat_red = make_pbr_material("Hero_RedKnit", srgb("#D6453A"), roughness=0.82, coat_weight=0.0)
    mat_skin = make_pbr_material("Hero_PeachSkin", srgb("#F1C29B"), roughness=0.72, coat_weight=0.0)
    mat_eye = make_pbr_material("Hero_DotEye", srgb("#23262B"), roughness=0.45, coat_weight=0.0)
    mat_leg = make_pbr_material("Hero_CharcoalLeg", srgb("#363B42"), roughness=0.80, coat_weight=0.0)
    mat_boot = make_pbr_material("Hero_BrownBoot", srgb("#7C5438"), roughness=0.74, coat_weight=0.0)
    mat_fur = make_pbr_material("Hero_BeigeFur", srgb("#D8C3A5"), roughness=0.85, coat_weight=0.0)
    mat_pack = make_pbr_material("Hero_WovenPack", srgb("#B99164"), roughness=0.82, coat_weight=0.0)
    mat_strap = make_pbr_material("Hero_LeatherStrap", srgb("#6E4B2E"), roughness=0.72, coat_weight=0.0)
    mat_snow = make_pbr_material("Hero_Snowball", srgb("#F4F8FC"), roughness=0.84, coat_weight=0.0)

    # World pivots (preserved verbatim for Godot procedural animation)
    pelvis_pv = (0.0, 0.0, 0.60)
    torso_pv = (0.0, 0.0, 0.72)
    head_pv = (0.0, 0.0, 1.20)
    arm_l_pv = (-0.23, 0.0, 1.07)
    arm_r_pv = (0.23, 0.0, 1.07)
    leg_l_pv = (-0.125, 0.0, 0.57)
    leg_r_pv = (0.125, 0.0, 0.57)
    pack_pv = (0.0, 0.285, 0.93)

    # 1. Pelvis: rounded lower coat hem + dark hip plug
    pelvis_parts = [
        make_sphere_sculpt(
            "Pelvis_Core", 0.175, (0.0, 0.0, 0.61), col, mat_leg,
            scale=(1.02, 0.88, 0.55), segments=16, ring_count=8,
        ),
        make_sphere_sculpt(
            "Coat_BottomBaffle", 0.228, (0.0, 0.0, 0.665), col, mat_jacket,
            scale=(1.10, 0.96, 0.44), segments=20, ring_count=10,
        ),
    ]

    # 2. Torso: chubby mustard puffer jacket with 3 deep rounded horizontal baffles + chunky collar
    torso_parts = [
        # Inner core prevents any gap between deep horizontal baffles
        make_beveled_cylinder(
            "Torso_Core", 0.182, 0.42, (0.0, 0.0, 0.90), col, mat_jacket,
            radius_top=0.160, segments=16, bevel=0.020, bevel_segments=2,
        ),
        # 3 plush horizontal puffer baffles (bottom, mid, chest)
        make_sphere_sculpt(
            "Jacket_Baffle_1", 0.236, (0.0, 0.0, 0.775), col, mat_jacket,
            scale=(1.12, 0.98, 0.42), segments=20, ring_count=10,
        ),
        make_sphere_sculpt(
            "Jacket_Baffle_2", 0.232, (0.0, 0.0, 0.915), col, mat_jacket,
            scale=(1.10, 0.96, 0.42), segments=20, ring_count=10,
        ),
        make_sphere_sculpt(
            "Jacket_Baffle_3", 0.214, (0.0, 0.0, 1.050), col, mat_jacket,
            scale=(1.08, 0.94, 0.42), segments=20, ring_count=10,
        ),
        # Chunky rolled torus collar hugging neck
        _make_torus_ring(
            "Jacket_Collar", 0.145, 0.048, (0.0, -0.005, 1.158), col, mat_jacket,
            major_segs=18, minor_segs=9, scale_xy=(1.05, 1.0),
        ),
        # Front leather strap loops bridging torso to backpack
        make_swept_tube(
            "ChestStrap_L",
            catmull_rom_sample([
                (-0.14, 0.18, 1.05),
                (-0.16, 0.06, 1.135),
                (-0.135, -0.175, 1.02),
                (-0.145, -0.195, 0.86),
                (-0.155, 0.19, 0.80),
            ], samples_per_seg=2),
            0.017, col, mat_strap, segments=8,
        ),
        make_swept_tube(
            "ChestStrap_R",
            catmull_rom_sample([
                (0.14, 0.18, 1.05),
                (0.16, 0.06, 1.135),
                (0.135, -0.175, 1.02),
                (0.145, -0.195, 0.86),
                (0.155, 0.19, 0.80),
            ], samples_per_seg=2),
            0.017, col, mat_strap, segments=8,
        ),
    ]

    # 3. Head: rounded peach face, ONLY 2 tiny dark dot eyes, red knit beanie + ribbed cuff + pom-pom
    head_parts = [
        make_sphere_sculpt(
            "Head_Skin", 0.172, (0.0, -0.005, 1.320), col, mat_skin,
            scale=(1.04, 1.00, 0.98), segments=20, ring_count=12,
        ),
        # ONLY 2 tiny dark dot eyes (forward is -Y)
        make_sphere_sculpt(
            "Eye_L", 0.017, (-0.056, -0.168, 1.318), col, mat_eye,
            scale=(1.0, 0.65, 1.15), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Eye_R", 0.017, (0.056, -0.168, 1.318), col, mat_eye,
            scale=(1.0, 0.65, 1.15), segments=10, ring_count=6,
        ),
        # Red knit beanie dome tilted slightly back
        make_sphere_sculpt(
            "Beanie_Dome", 0.180, (0.0, 0.012, 1.402), col, mat_red,
            scale=(1.04, 1.02, 0.88), segments=20, ring_count=10,
            rotation=(math.radians(-10.0), 0.0, 0.0),
        ),
        # Chunky ribbed beanie cuff ring
        _make_torus_ring(
            "Beanie_Cuff", 0.176, 0.044, (0.0, 0.005, 1.392), col, mat_red,
            major_segs=20, minor_segs=9, scale_xy=(1.04, 1.02),
            rotation_x=math.radians(-10.0),
        ),
        # Fluffy red pom-pom
        make_sphere_sculpt(
            "Beanie_PomPom", 0.058, (0.0, 0.036, 1.568), col, mat_red,
            segments=14, ring_count=8,
        ),
    ]

    # 4. Arms: chunky puffer sleeves + rounded red mittens
    def _build_arm(side: float, tag: str) -> list[bpy.types.Object]:
        pts = catmull_rom_sample([
            (side * 0.22, 0.0, 1.06),
            (side * 0.275, -0.02, 0.945),
            (side * 0.285, -0.055, 0.815),
        ], samples_per_seg=2)
        return [
            make_sphere_sculpt(
                f"{tag}_Shoulder", 0.078, (side * 0.23, 0.0, 1.055), col, mat_jacket,
                scale=(1.0, 0.98, 1.02), segments=14, ring_count=8,
            ),
            make_swept_tube(
                f"{tag}_Sleeve", pts, [0.074, 0.072, 0.060], col, mat_jacket,
                segments=12, smooth=True,
            ),
            make_sphere_sculpt(
                f"{tag}_MittenCuff", 0.062, (side * 0.285, -0.055, 0.815), col, mat_red,
                scale=(1.0, 0.96, 0.56), segments=12, ring_count=6,
            ),
            make_sphere_sculpt(
                f"{tag}_Mitten", 0.062, (side * 0.288, -0.070, 0.742), col, mat_red,
                scale=(0.94, 0.98, 1.18), segments=14, ring_count=8,
            ),
            make_sphere_sculpt(
                f"{tag}_Thumb", 0.026, (side * 0.246, -0.095, 0.758), col, mat_red,
                scale=(0.95, 1.0, 1.25), segments=10, ring_count=6,
            ),
        ]

    arm_l_parts = _build_arm(-1.0, "Arm_L")
    arm_r_parts = _build_arm(1.0, "Arm_R")

    # 5. Legs: thin dark charcoal string-legs + chunky rounded brown boots with fluffy beige fur cuffs
    def _build_leg(side: float, tag: str) -> list[bpy.types.Object]:
        sx = side * 0.125
        objs = [
            make_beveled_cylinder(
                f"{tag}_StringLeg", 0.036, 0.365, (sx, 0.0, 0.395), col, mat_leg,
                radius_top=0.042, segments=12, bevel=0.008, bevel_segments=1,
            ),
        ]
        objs.extend(_make_chubby_boot(tag, sx, col, mat_boot, mat_fur))
        return objs

    leg_l_parts = _build_leg(-1.0, "Leg_L")
    leg_r_parts = _build_leg(1.0, "Leg_R")

    # 6. Backpack: tan-brown woven/canvas basket with leather straps & 4 puffy snowballs peeking over rim
    pack_prof = [
        (0.115, 0.74),
        (0.138, 0.77),
        (0.155, 0.90),
        (0.170, 1.08),
        (0.178, 1.12),
    ]
    pack_parts = [
        make_lathe_profile(
            "Backpack_Basket", pack_prof, (0.0, 0.295, 0.0), col, mat_pack,
            segments=18, scale_xy=(1.18, 0.80),
        ),
        _make_torus_ring(
            "Backpack_Rim", 0.174, 0.022, (0.0, 0.295, 1.120), col, mat_strap,
            major_segs=18, minor_segs=8, scale_xy=(1.18, 0.80),
        ),
        # Decorative horizontal woven leather band
        _make_torus_ring(
            "Backpack_Band", 0.158, 0.015, (0.0, 0.295, 0.935), col, mat_strap,
            major_segs=18, minor_segs=8, scale_xy=(1.18, 0.80),
        ),
        # 4 puffy white snowballs peeking cheerfully over the rim
        make_sphere_sculpt(
            "Snowball_1", 0.088, (-0.082, 0.275, 1.155), col, mat_snow,
            scale=(1.04, 0.98, 0.92), segments=12, ring_count=8,
        ),
        make_sphere_sculpt(
            "Snowball_2", 0.092, (0.078, 0.285, 1.162), col, mat_snow,
            scale=(1.02, 1.00, 0.95), segments=12, ring_count=8,
        ),
        make_sphere_sculpt(
            "Snowball_3", 0.084, (0.004, 0.340, 1.195), col, mat_snow,
            scale=(1.05, 0.95, 0.90), segments=12, ring_count=8,
        ),
        make_sphere_sculpt(
            "Snowball_4", 0.076, (-0.012, 0.242, 1.198), col, mat_snow,
            scale=(1.00, 1.02, 0.88), segments=12, ring_count=8,
        ),
    ]

    # Build exact 8 rigid pivoted parts
    pelvis_obj = make_pivoted_part(pelvis_parts, "Pelvis", pelvis_pv)
    torso_obj = make_pivoted_part(torso_parts, "Torso", torso_pv, pelvis_obj, pelvis_pv)
    head_obj = make_pivoted_part(head_parts, "Head", head_pv, torso_obj, torso_pv)
    arm_l_obj = make_pivoted_part(arm_l_parts, "Arm_L", arm_l_pv, torso_obj, torso_pv)
    arm_r_obj = make_pivoted_part(arm_r_parts, "Arm_R", arm_r_pv, torso_obj, torso_pv)
    pack_obj = make_pivoted_part(pack_parts, "Backpack", pack_pv, torso_obj, torso_pv)
    leg_l_obj = make_pivoted_part(leg_l_parts, "Leg_L", leg_l_pv, pelvis_obj, pelvis_pv)
    leg_r_obj = make_pivoted_part(leg_r_parts, "Leg_R", leg_r_pv, pelvis_obj, pelvis_pv)

    # Guarantee exact grounding at Z=0
    bpy.context.view_layer.update()
    all_parts = [pelvis_obj, torso_obj, head_obj, arm_l_obj, arm_r_obj, pack_obj, leg_l_obj, leg_r_obj]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_parts for c in o.bound_box)
    pelvis_obj.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "player_cleaner.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build()
