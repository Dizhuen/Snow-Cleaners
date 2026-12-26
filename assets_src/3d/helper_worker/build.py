"""High-craft stylized 9-bone rigged & animated helper worker for Snow Cleaners (Blender 5.3.1)."""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "assets_src" / "3d"))
sys.path.insert(0, str(ROOT / ".blender-studio"))

from blender_kit import export, scene  # type: ignore
from craft_helpers import (  # type: ignore
    bind_meshes_to_bone,
    catmull_rom_sample,
    create_armature,
    export_animated_glb,
    finalize_bmesh,
    make_beveled_box,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
    push_pose_action_to_nla,
)


def make_contoured_sole(name: str, sx: float, col, mat) -> bpy.types.Object:
    """Chunky contoured rounded-toe/heel winter boot sole seated flat at Z=0.0..0.056 (zero rectangular slab overhang)."""
    bm = bmesh.new()
    segs = 18
    rx, ry = 0.082, 0.128
    cy = -0.028
    z_levels = [
        (0.000, 0.94),
        (0.014, 1.02),
        (0.044, 1.00),
        (0.058, 0.90),
    ]
    rings = []
    for z, sc in z_levels:
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            # Slightly wider forefoot (-Y) and snugger heel (+Y)
            ca, sa = math.cos(ang), math.sin(ang)
            width_mod = 1.06 if sa < 0.0 else 0.92
            x = sx + ca * rx * sc * width_mod
            y = cy + sa * ry * sc
            ring.append(bm.verts.new(Vector((x, y, z))))
        rings.append(ring)

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_jacket = make_pbr_material("Helper_TealParka", (0.015, 0.32, 0.28), roughness=0.56)
    mat_pants = make_pbr_material("Helper_SlatePants", (0.10, 0.14, 0.22), roughness=0.66)
    mat_boot = make_pbr_material("Helper_BrownBoot", (0.22, 0.10, 0.04), roughness=0.54)
    mat_sole = make_pbr_material("Helper_BootSole", (0.055, 0.062, 0.075), roughness=0.80)
    mat_skin = make_pbr_material("Helper_Skin", (0.86, 0.56, 0.38), roughness=0.50)
    mat_helmet = make_pbr_material("Helper_AmberHat", (0.94, 0.56, 0.015), roughness=0.28, coat_weight=0.55)
    mat_white = make_pbr_material("Helper_ReflectWhite", (0.92, 0.95, 0.99), roughness=0.35)
    mat_dark = make_pbr_material("Helper_DarkGear", (0.055, 0.065, 0.082), roughness=0.60)
    mat_steel = make_pbr_material("Helper_BrushedSteel", (0.58, 0.64, 0.70), metallic=0.80, roughness=0.46)

    pelvis_parts: list[bpy.types.Object] = []
    torso_parts: list[bpy.types.Object] = []
    head_parts: list[bpy.types.Object] = []
    arm_l_parts: list[bpy.types.Object] = []
    arm_r_parts: list[bpy.types.Object] = []
    leg_l_parts: list[bpy.types.Object] = []
    leg_r_parts: list[bpy.types.Object] = []
    pack_parts: list[bpy.types.Object] = []

    # 1. Seamless contoured winter boots seated flat at Z = 0.0 + insulated trousers (LegL / LegR)
    for is_left, sx, bucket in [(True, -0.115, leg_l_parts), (False, 0.115, leg_r_parts)]:
        tag = "L" if is_left else "R"
        bucket.append(make_contoured_sole(f"Sole_{tag}", sx, col, mat_sole))
        bucket.append(make_sphere_sculpt(f"BootToe_{tag}", 0.080, (sx, -0.062, 0.088), col, mat_boot, scale=(0.98, 1.24, 0.82), segments=14, ring_count=10))
        bucket.append(make_beveled_cylinder(f"BootShaft_{tag}", 0.078, 0.150, (sx, 0.0, 0.125), col, mat_boot, radius_top=0.080, segments=14, bevel=0.018))
        bucket.append(make_beveled_cylinder(f"Leg_{tag}", 0.080, 0.34, (sx, 0.0, 0.36), col, mat_pants, radius_top=0.088, segments=14, bevel=0.018))

    # 2. Smoothly draped parka coat skirt covering hips/pelvis
    pelvis_profile = [
        (0.228, 0.49),
        (0.225, 0.56),
        (0.212, 0.64),
    ]
    pelvis_parts.append(make_lathe_profile("ParkaSkirt", pelvis_profile, (0.0, 0.0, 0.0), col, mat_jacket, segments=18, scale_xy=(1.04, 0.82)))
    pelvis_parts.append(make_beveled_cylinder("ParkaBelt", 0.218, 0.056, (0.0, 0.0, 0.625), col, mat_dark, segments=18, bevel=0.014))
    pelvis_parts.append(make_beveled_box("BeltBuckle", (0.072, 0.032, 0.060), (0.0, -0.188, 0.625), col, mat_helmet, bevel=0.008))

    # 3. Sculpted puffy teal parka torso with flush hi-vis band, cargo pockets & FLAT contoured webbing harness straps!
    torso_profile = [
        (0.210, 0.63),
        (0.224, 0.74),
        (0.218, 0.80),
        (0.228, 0.90),
        (0.205, 1.00),
        (0.140, 1.07),
    ]
    torso_parts.append(make_lathe_profile("ParkaTorso", torso_profile, (0.0, 0.0, 0.0), col, mat_jacket, segments=18, scale_xy=(1.06, 0.80)))
    # Flush hi-vis reflective chest band
    torso_parts.append(make_lathe_profile("HiVisBand", [(0.226, 0.77), (0.229, 0.825)], (0.0, 0.0, 0.0), col, mat_white, segments=18, scale_xy=(1.065, 0.805)))
    # Subtle recessed central zipper seam + silver zipper pull tab (no bulky vertical rod!)
    torso_parts.append(make_beveled_box("ZipperSeam", (0.022, 0.012, 0.36), (0.0, -0.176, 0.85), col, mat_dark, bevel=0.004))
    torso_parts.append(make_beveled_box("ZipperPull", (0.024, 0.018, 0.036), (0.0, -0.184, 0.98), col, mat_steel, bevel=0.004))
    # Cargo pockets with dark trim flaps
    for px in (-0.118, 0.118):
        torso_parts.append(make_beveled_box(f"Pocket_{px}", (0.095, 0.028, 0.100), (px, -0.168, 0.705), col, mat_jacket, bevel=0.010))
        torso_parts.append(make_beveled_box(f"PocketFlap_{px}", (0.098, 0.032, 0.024), (px, -0.172, 0.748), col, mat_dark, bevel=0.005))
    # Flat contoured webbing shoulder straps hugging the chest & shoulders cleanly (with amber buckle clips!)
    for sx in (-0.118, 0.118):
        # Shoulder arch flat webbing
        torso_parts.append(make_beveled_box(f"StrapTop_{sx}", (0.044, 0.24, 0.016), (sx, 0.0, 1.035), col, mat_dark, bevel=0.005, rotation=(math.radians(8.0), 0.0, 0.0)))
        # Upper front chest strap hugging parka slope
        torso_parts.append(make_beveled_box(f"StrapFrontU_{sx}", (0.044, 0.016, 0.175), (sx, -0.166, 0.95), col, mat_dark, bevel=0.005, rotation=(math.radians(-16.0), 0.0, 0.0)))
        # Lower front chest strap tucked into belt
        torso_parts.append(make_beveled_box(f"StrapFrontL_{sx}", (0.044, 0.016, 0.185), (sx, -0.178, 0.76), col, mat_dark, bevel=0.005, rotation=(math.radians(6.0), 0.0, 0.0)))
        # Quick-release amber buckle clip on strap
        torso_parts.append(make_beveled_box(f"StrapBuckle_{sx}", (0.052, 0.022, 0.036), (sx, -0.182, 0.855), col, mat_helmet, bevel=0.005))
    # Warm collar
    torso_parts.append(make_beveled_cylinder("ParkaCollar", 0.128, 0.072, (0.0, 0.0, 1.065), col, mat_dark, radius_top=0.120, segments=16, bevel=0.016))

    # 4. Expressive stylized head + rounded curved-brim amber hard-hat & cushioned earmuffs
    head_parts.append(make_sphere_sculpt("HeadBase", 0.158, (0.0, -0.01, 1.230), col, mat_skin, scale=(1.02, 0.98, 1.04), segments=20, ring_count=14))
    head_parts.append(make_sphere_sculpt("Nose", 0.030, (0.0, -0.160, 1.218), col, mat_skin, scale=(1.0, 1.15, 0.88), segments=12, ring_count=8))
    for sx in (-0.056, 0.056):
        head_parts.append(make_sphere_sculpt(f"EyeWhite_{sx}", 0.036, (sx, -0.138, 1.248), col, mat_white, scale=(0.95, 0.55, 1.12), segments=12, ring_count=8))
        head_parts.append(make_sphere_sculpt(f"Pupil_{sx}", 0.024, (sx, -0.155, 1.248), col, mat_dark, scale=(1.0, 0.60, 1.05), segments=10, ring_count=8))
        head_parts.append(make_beveled_box(f"Brow_{sx}", (0.062, 0.024, 0.020), (sx, -0.148, 1.295), col, mat_boot, bevel=0.005, rotation=(0.0, 0.0, -0.10 if sx < 0 else 0.10)))
    smile_pts = [(-0.048, -0.150, 1.174), (0.0, -0.160, 1.158), (0.048, -0.150, 1.174)]
    head_parts.append(make_swept_tube("Smile", smile_pts, 0.010, col, mat_boot, segments=8))

    head_parts.append(make_sphere_sculpt("HardHatDome", 0.175, (0.0, 0.0, 1.335), col, mat_helmet, scale=(1.03, 1.07, 0.90), segments=20, ring_count=14))
    head_parts.append(make_beveled_box("HardHatRidge", (0.056, 0.26, 0.045), (0.0, 0.0, 1.478), col, mat_helmet, bevel=0.016))
    head_parts.append(make_sphere_sculpt("HardHatBrim", 0.175, (0.0, -0.075, 1.328), col, mat_helmet, scale=(1.02, 1.18, 0.14), segments=20, ring_count=10))
    for sx in (-0.168, 0.168):
        head_parts.append(make_beveled_cylinder(f"EarmuffPad_{sx}", 0.058, 0.026, (sx * 0.94, -0.005, 1.238), col, mat_dark, segments=14, bevel=0.008, rotation=(0.0, math.pi * 0.5, 0.0)))
        head_parts.append(make_beveled_cylinder(f"EarmuffCup_{sx}", 0.048, 0.036, (sx * 1.03, -0.005, 1.238), col, mat_helmet, segments=14, bevel=0.010, rotation=(0.0, math.pi * 0.5, 0.0)))

    # 5. Natural A-pose sleeves (~16 deg outward abduction, seamless raglan shoulder blend)
    for is_left, sgn, bucket in [(True, -1.0, arm_l_parts), (False, 1.0, arm_r_parts)]:
        tag = "L" if is_left else "R"
        arm_pts = catmull_rom_sample([
            (sgn * 0.195, 0.0, 0.975),
            (sgn * 0.255, -0.015, 0.895),
            (sgn * 0.305, -0.045, 0.775),
            (sgn * 0.335, -0.085, 0.655),
        ], samples_per_seg=3)
        arm_radii = [0.084 - 0.022 * (i / max(1, len(arm_pts) - 1)) for i in range(len(arm_pts))]
        bucket.append(make_swept_tube(f"Sleeve_{tag}", arm_pts, arm_radii, col, mat_jacket, segments=14))
        bucket.append(make_beveled_cylinder(f"ArmCuff_{tag}", 0.064, 0.044, (sgn * 0.338, -0.090, 0.640), col, mat_white, segments=12, bevel=0.008, rotation=(math.radians(10.0), sgn * math.radians(-16.0), 0.0)))
        bucket.append(make_sphere_sculpt(f"Mitten_{tag}", 0.062, (sgn * 0.348, -0.105, 0.585), col, mat_dark, scale=(0.92, 1.15, 0.95), segments=14, ring_count=10))
        bucket.append(make_sphere_sculpt(f"Thumb_{tag}", 0.028, (sgn * 0.305, -0.135, 0.595), col, mat_dark, scale=(0.9, 1.1, 0.9), segments=10, ring_count=8))

    # 6. Detailed industrial snow-collector backpack with side ribs, pressure dial & recessed intake rim
    pack_parts.append(make_beveled_box("HelperPack", (0.28, 0.16, 0.34), (0.0, 0.245, 0.85), col, mat_steel, bevel=0.028, smooth=False))
    pack_parts.append(make_beveled_box("PackFrameTop", (0.30, 0.18, 0.048), (0.0, 0.245, 0.96), col, mat_dark, bevel=0.010, smooth=False))
    pack_parts.append(make_beveled_box("PackFrameBot", (0.30, 0.18, 0.048), (0.0, 0.245, 0.74), col, mat_dark, bevel=0.010, smooth=False))
    pack_parts.append(make_beveled_box("PackPanel", (0.17, 0.030, 0.13), (0.0, 0.326, 0.85), col, mat_helmet, bevel=0.008, smooth=False))
    pack_parts.append(make_beveled_cylinder("PackDial", 0.042, 0.028, (0.0, 0.338, 0.85), col, mat_white, segments=12, bevel=0.005, rotation=(math.pi * 0.5, 0.0, 0.0)))
    pack_parts.append(make_beveled_cylinder("PackIntake", 0.072, 0.07, (0.0, 0.245, 1.03), col, mat_dark, radius_top=0.092, segments=14, bevel=0.010))

    # 7. Create 9-bone Armature
    bones_def = [
        ("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.20), None),
        ("Pelvis", (0.0, 0.0, 0.55), (0.0, 0.0, 0.65), "Root"),
        ("Torso", (0.0, 0.0, 0.65), (0.0, 0.0, 1.06), "Pelvis"),
        ("Head", (0.0, 0.0, 1.09), (0.0, 0.0, 1.48), "Torso"),
        ("ArmL", (-0.22, 0.0, 0.96), (-0.348, -0.105, 0.585), "Torso"),
        ("ArmR", (0.22, 0.0, 0.96), (0.348, -0.105, 0.585), "Torso"),
        ("LegL", (-0.115, 0.0, 0.52), (-0.115, 0.0, 0.05), "Pelvis"),
        ("LegR", (0.115, 0.0, 0.52), (0.115, 0.0, 0.05), "Pelvis"),
        ("Backpack", (0.0, 0.245, 0.85), (0.0, 0.245, 1.05), "Torso"),
    ]
    arm_obj = create_armature("HelperRig", bones_def, col)
    bind_meshes_to_bone(
        arm_obj,
        {
            "Pelvis": pelvis_parts,
            "Torso": torso_parts,
            "Head": head_parts,
            "ArmL": arm_l_parts,
            "ArmR": arm_r_parts,
            "LegL": leg_l_parts,
            "LegR": leg_r_parts,
            "Backpack": pack_parts,
        },
        "helper_worker",
    )

    # 8. Push 3 looping NLA clips: Idle, Walk, Work
    push_pose_action_to_nla(
        arm_obj,
        "Idle",
        30,
        {
            "Torso": [(1, None, (0.0, 0.0, 0.0), None), (15, None, (2.5, 0.0, 0.0), None), (30, None, (0.0, 0.0, 0.0), None)],
            "Head": [(1, None, (0.0, 0.0, -3.0), None), (15, None, (-2.0, 0.0, 3.0), None), (30, None, (0.0, 0.0, -3.0), None)],
            "ArmL": [(1, None, (0.0, 0.0, 0.0), None), (15, None, (4.0, 0.0, 0.0), None), (30, None, (0.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (0.0, 0.0, 0.0), None), (15, None, (4.0, 0.0, 0.0), None), (30, None, (0.0, 0.0, 0.0), None)],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "Walk",
        24,
        {
            "Pelvis": [
                (1, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
                (7, (0.0, 0.0, 0.032), (0.0, 3.5, 0.0), None),
                (13, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
                (19, (0.0, 0.0, 0.032), (0.0, -3.5, 0.0), None),
                (24, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
            ],
            "LegL": [(1, None, (-24.0, 0.0, 0.0), None), (13, None, (24.0, 0.0, 0.0), None), (24, None, (-24.0, 0.0, 0.0), None)],
            "LegR": [(1, None, (24.0, 0.0, 0.0), None), (13, None, (-24.0, 0.0, 0.0), None), (24, None, (24.0, 0.0, 0.0), None)],
            "ArmL": [(1, None, (20.0, 0.0, 0.0), None), (13, None, (-20.0, 0.0, 0.0), None), (24, None, (20.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (-20.0, 0.0, 0.0), None), (13, None, (20.0, 0.0, 0.0), None), (24, None, (-20.0, 0.0, 0.0), None)],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "Work",
        24,
        {
            "Torso": [(1, None, (14.0, 0.0, 0.0), None), (12, None, (24.0, 0.0, 0.0), None), (24, None, (14.0, 0.0, 0.0), None)],
            "ArmL": [(1, None, (36.0, 0.0, 0.0), None), (12, None, (54.0, 0.0, 0.0), None), (24, None, (36.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (36.0, 0.0, 0.0), None), (12, None, (54.0, 0.0, 0.0), None), (24, None, (36.0, 0.0, 0.0), None)],
            "LegL": [(1, None, (-18.0, 0.0, 0.0), None), (12, None, (18.0, 0.0, 0.0), None), (24, None, (-18.0, 0.0, 0.0), None)],
            "LegR": [(1, None, (18.0, 0.0, 0.0), None), (12, None, (-18.0, 0.0, 0.0), None), (24, None, (18.0, 0.0, 0.0), None)],
        },
    )

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export_animated_glb(out_dir / "helper_worker.glb")
    for tr in arm_obj.animation_data.nla_tracks:
        tr.mute = True
    arm_obj.data.pose_position = "REST"
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
