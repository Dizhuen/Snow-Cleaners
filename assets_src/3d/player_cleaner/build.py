"""High-craft stylized 9-bone rigged & animated hero snow cleaner for Snow Cleaners (Blender 5.3.1)."""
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
    """Chunky contoured rounded-toe/heel winter boot sole seated flat at Z=0.0..0.060 (zero thin slab overhang)."""
    bm = bmesh.new()
    segs = 18
    rx, ry = 0.088, 0.138
    cy = -0.030
    z_levels = [
        (0.000, 0.94),
        (0.015, 1.02),
        (0.046, 1.00),
        (0.062, 0.90),
    ]
    rings = []
    for z, sc in z_levels:
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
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


def make_hollow_funnel(name: str, cy: float, z_bot: float, z_top: float, r_bot: float, r_top: float, col, mat) -> bpy.types.Object:
    """Thick-walled hollow concave intake funnel with dark recessed interior cavity."""
    bm = bmesh.new()
    segs = 16
    wall = 0.018
    out_b, out_t, in_t, in_b = [], [], [], []
    for s in range(segs):
        ang = 2.0 * math.pi * s / segs
        ca, sa = math.cos(ang), math.sin(ang)
        out_b.append(bm.verts.new(Vector((ca * r_bot, cy + sa * r_bot, z_bot))))
        out_t.append(bm.verts.new(Vector((ca * r_top, cy + sa * r_top, z_top))))
        in_t.append(bm.verts.new(Vector((ca * (r_top - wall), cy + sa * (r_top - wall), z_top))))
        in_b.append(bm.verts.new(Vector((ca * (r_bot - wall), cy + sa * (r_bot - wall), z_bot + 0.015))))

    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((out_b[s], out_b[sn], out_t[sn], out_t[s]))
        bm.faces.new((out_t[s], out_t[sn], in_t[sn], in_t[s]))
        bm.faces.new((in_t[s], in_t[sn], in_b[sn], in_b[s]))
    bm.faces.new(list(reversed(out_b)))
    bm.faces.new(in_b)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_parka = make_pbr_material("Hero_OrangeParka", (0.90, 0.22, 0.015), roughness=0.52)
    mat_fur = make_pbr_material("Hero_FurTrim", (0.94, 0.90, 0.82), roughness=0.84)
    mat_scarf = make_pbr_material("Hero_CrimsonScarf", (0.58, 0.025, 0.035), roughness=0.72)
    mat_pants = make_pbr_material("Hero_NavyPants", (0.08, 0.14, 0.26), roughness=0.66)
    mat_boot = make_pbr_material("Hero_WinterBoot", (0.20, 0.095, 0.04), roughness=0.54)
    mat_sole = make_pbr_material("Hero_BootSole", (0.055, 0.065, 0.078), roughness=0.80)
    mat_skin = make_pbr_material("Hero_Skin", (0.88, 0.58, 0.40), roughness=0.48)
    mat_beanie = make_pbr_material("Hero_CobaltBeanie", (0.04, 0.20, 0.62), roughness=0.72)
    mat_steel = make_pbr_material("Hero_BrushedSteel", (0.58, 0.63, 0.70), metallic=0.78, roughness=0.52)
    mat_dark = make_pbr_material("Hero_DarkTrim", (0.055, 0.065, 0.082), roughness=0.58)
    mat_goggle = make_pbr_material(
        "Hero_GoggleCyan",
        (0.08, 0.78, 0.96),
        metallic=0.25,
        roughness=0.12,
        coat_weight=0.90,
        emission=(0.05, 0.48, 0.68),
        emission_strength=0.45,
    )

    pelvis_parts: list[bpy.types.Object] = []
    torso_parts: list[bpy.types.Object] = []
    head_parts: list[bpy.types.Object] = []
    arm_l_parts: list[bpy.types.Object] = []
    arm_r_parts: list[bpy.types.Object] = []
    leg_l_parts: list[bpy.types.Object] = []
    leg_r_parts: list[bpy.types.Object] = []
    pack_parts: list[bpy.types.Object] = []

    # 1. Seamless chunky contoured winter boots seated flat at Z = 0.0 + insulated navy snow pants (LegL / LegR)
    for is_left, sx, bucket in [(True, -0.125, leg_l_parts), (False, 0.125, leg_r_parts)]:
        tag = "L" if is_left else "R"
        bucket.append(make_contoured_sole(f"Sole_{tag}", sx, col, mat_sole))
        bucket.append(make_sphere_sculpt(f"BootToe_{tag}", 0.086, (sx, -0.064, 0.095), col, mat_boot, scale=(0.98, 1.26, 0.84), segments=14, ring_count=10))
        bucket.append(make_beveled_cylinder(f"BootShaft_{tag}", 0.084, 0.155, (sx, 0.0, 0.135), col, mat_boot, radius_top=0.086, segments=14, bevel=0.018))
        bucket.append(make_beveled_cylinder(f"BootFur_{tag}", 0.094, 0.058, (sx, 0.0, 0.205), col, mat_fur, segments=14, bevel=0.018))
        bucket.append(make_beveled_cylinder(f"Leg_{tag}", 0.086, 0.36, (sx, 0.0, 0.39), col, mat_pants, radius_top=0.094, segments=14, bevel=0.018))

    # 2. Smoothly draped puffy parka coat hem covering hips/pelvis
    skirt_prof = [
        (0.246, 0.54),
        (0.248, 0.62),
        (0.232, 0.70),
    ]
    pelvis_parts.append(make_lathe_profile("ParkaCoatHem", skirt_prof, (0.0, 0.0, 0.0), col, mat_parka, segments=18, scale_xy=(1.05, 0.82)))
    pelvis_parts.append(make_lathe_profile("HemFurTrim", [(0.252, 0.535), (0.254, 0.585)], (0.0, 0.0, 0.0), col, mat_fur, segments=18, scale_xy=(1.055, 0.825)))
    pelvis_parts.append(make_beveled_cylinder("UtilityBelt", 0.236, 0.062, (0.0, 0.0, 0.69), col, mat_dark, segments=18, bevel=0.015))
    pelvis_parts.append(make_beveled_box("BeltBuckle", (0.082, 0.036, 0.068), (0.0, -0.200, 0.69), col, mat_steel, bevel=0.008))

    # 3. Boldly quilted heroic orange winter parka with deep puffer baffles, dark-trimmed cargo pockets, FLAT harness straps & prominent fluffy fur collar!
    torso_profile = [
        (0.222, 0.69),
        (0.248, 0.75),  # pronounced baffle 1
        (0.220, 0.80),
        (0.254, 0.88),  # pronounced baffle 2
        (0.224, 0.94),
        (0.250, 1.02),  # pronounced baffle 3
        (0.212, 1.10),
        (0.148, 1.17),
    ]
    torso_parts.append(make_lathe_profile("ParkaTorso", torso_profile, (0.0, 0.0, 0.0), col, mat_parka, segments=18, scale_xy=(1.06, 0.80)))
    # Front storm zipper placket + silver pull + dark-trimmed cargo pockets
    torso_parts.append(make_beveled_box("ZipperFlap", (0.044, 0.022, 0.42), (0.0, -0.194, 0.93), col, mat_dark, bevel=0.006))
    torso_parts.append(make_beveled_box("ZipperPull", (0.024, 0.018, 0.040), (0.0, -0.206, 1.04), col, mat_steel, bevel=0.004))
    for px in (-0.128, 0.128):
        torso_parts.append(make_beveled_box(f"Pocket_{px}", (0.105, 0.034, 0.112), (px, -0.188, 0.775), col, mat_parka, bevel=0.012))
        torso_parts.append(make_beveled_box(f"PocketFlap_{px}", (0.110, 0.038, 0.028), (px, -0.192, 0.822), col, mat_dark, bevel=0.006))
    # Flat contoured shoulder harness straps with brushed-steel buckle clips
    for sx in (-0.128, 0.128):
        torso_parts.append(make_beveled_box(f"StrapTop_{sx}", (0.046, 0.25, 0.018), (sx, 0.0, 1.125), col, mat_dark, bevel=0.005, rotation=(math.radians(8.0), 0.0, 0.0)))
        torso_parts.append(make_beveled_box(f"StrapFrontU_{sx}", (0.046, 0.018, 0.195), (sx, -0.182, 1.03), col, mat_dark, bevel=0.005, rotation=(math.radians(-14.0), 0.0, 0.0)))
        torso_parts.append(make_beveled_box(f"StrapFrontL_{sx}", (0.046, 0.018, 0.195), (sx, -0.196, 0.82), col, mat_dark, bevel=0.005, rotation=(math.radians(6.0), 0.0, 0.0)))
        torso_parts.append(make_beveled_box(f"StrapBuckle_{sx}", (0.054, 0.024, 0.038), (sx, -0.200, 0.925), col, mat_steel, bevel=0.005))
    # Prominent fluffy sculpted fur collar framing shoulders & neck cleanly (10 soft overlapping fur puffs, cleared from backpack funnel!)
    for fi in range(10):
        ang = 2.0 * math.pi * fi / 10.0
        # Keep rear puffs slightly tighter in +Y so backpack intake funnel stays 100% clear
        ry_puff = 0.145 if math.sin(ang) > 0.0 else 0.175
        rx_puff = 0.195
        torso_parts.append(make_sphere_sculpt(
            f"FurCollarPuff_{fi}",
            0.056,
            (math.cos(ang) * rx_puff, -0.015 + math.sin(ang) * ry_puff, 1.135),
            col,
            mat_fur,
            scale=(1.15, 1.0, 0.92),
            segments=12,
            ring_count=8,
        ))
    # Deep crimson scarf tucked above the prominent fur collar
    torso_parts.append(make_beveled_cylinder("ScarfWrap", 0.142, 0.068, (0.0, -0.012, 1.202), col, mat_scarf, radius_top=0.135, segments=18, bevel=0.022))
    torso_parts.append(make_beveled_box("ScarfTail", (0.092, 0.036, 0.185), (0.052, -0.194, 1.075), col, mat_scarf, bevel=0.014, rotation=(math.radians(-6.0), 0.0, math.radians(-8.0))))

    # 4. Expressive stylized hero head, big bright eyes/brows/smile, cobalt knit beanie with pom-pom & WIDE hero ski goggles!
    head_parts.append(make_sphere_sculpt("HeadBase", 0.174, (0.0, -0.01, 1.365), col, mat_skin, scale=(1.02, 0.98, 1.04), segments=20, ring_count=14))
    head_parts.append(make_sphere_sculpt("Nose", 0.032, (0.0, -0.176, 1.350), col, mat_skin, scale=(1.0, 1.15, 0.88), segments=12, ring_count=8))
    for sx in (-0.062, 0.062):
        head_parts.append(make_sphere_sculpt(f"EyeWhite_{sx}", 0.038, (sx, -0.152, 1.380), col, mat_fur, scale=(0.95, 0.55, 1.12), segments=12, ring_count=8))
        head_parts.append(make_sphere_sculpt(f"Pupil_{sx}", 0.025, (sx, -0.170, 1.380), col, mat_dark, scale=(1.0, 0.60, 1.05), segments=10, ring_count=8))
        head_parts.append(make_beveled_box(f"Brow_{sx}", (0.066, 0.026, 0.022), (sx, -0.162, 1.430), col, mat_boot, bevel=0.005, rotation=(0.0, 0.0, -0.10 if sx < 0 else 0.10)))
    smile_pts = [(-0.052, -0.165, 1.300), (0.0, -0.176, 1.284), (0.052, -0.165, 1.300)]
    head_parts.append(make_swept_tube("Smile", smile_pts, 0.011, col, mat_boot, segments=8))

    head_parts.append(make_sphere_sculpt("BeanieCrown", 0.186, (0.0, 0.005, 1.455), col, mat_beanie, scale=(1.02, 1.04, 0.94), segments=20, ring_count=14))
    head_parts.append(make_beveled_cylinder("BeanieCuff", 0.190, 0.072, (0.0, -0.002, 1.445), col, mat_beanie, segments=20, bevel=0.022))
    head_parts.append(make_sphere_sculpt("PomPom", 0.068, (0.0, 0.02, 1.630), col, mat_fur, segments=14, ring_count=10))
    head_parts.append(make_beveled_cylinder("GoggleStrap", 0.192, 0.044, (0.0, 0.002, 1.462), col, mat_dark, segments=20, bevel=0.008))
    head_parts.append(make_beveled_box("GoggleFrame", (0.265, 0.075, 0.105), (0.0, -0.172, 1.468), col, mat_dark, bevel=0.024))
    head_parts.append(make_beveled_box("GoggleLens", (0.225, 0.036, 0.075), (0.0, -0.200, 1.468), col, mat_goggle, bevel=0.014))

    # 5. Natural A-pose sleeves (~16 deg outward abduction, seamless raglan shoulder) + sculpted mittens with thumbs
    for is_left, sgn, bucket in [(True, -1.0, arm_l_parts), (False, 1.0, arm_r_parts)]:
        tag = "L" if is_left else "R"
        arm_pts = catmull_rom_sample([
            (sgn * 0.210, 0.0, 1.075),
            (sgn * 0.275, -0.018, 0.985),
            (sgn * 0.330, -0.052, 0.855),
            (sgn * 0.362, -0.095, 0.720),
        ], samples_per_seg=3)
        arm_radii = [0.092 - 0.024 * (i / max(1, len(arm_pts) - 1)) for i in range(len(arm_pts))]
        bucket.append(make_swept_tube(f"Sleeve_{tag}", arm_pts, arm_radii, col, mat_parka, segments=14))
        bucket.append(make_beveled_cylinder(f"ArmFurCuff_{tag}", 0.072, 0.050, (sgn * 0.365, -0.100, 0.705), col, mat_fur, segments=12, bevel=0.012, rotation=(math.radians(10.0), sgn * math.radians(-16.0), 0.0)))
        bucket.append(make_sphere_sculpt(f"Mitten_{tag}", 0.068, (sgn * 0.376, -0.116, 0.648), col, mat_dark, scale=(0.92, 1.15, 0.95), segments=14, ring_count=10))
        bucket.append(make_sphere_sculpt(f"Thumb_{tag}", 0.030, (sgn * 0.328, -0.148, 0.658), col, mat_dark, scale=(0.9, 1.1, 0.9), segments=10, ring_count=8))

    # 6. Matte brushed-steel snow-collector backpack with glowing cyan snow-level gauge & HOLLOW recessed intake funnel!
    pack_parts.append(make_beveled_box("SnowTank", (0.34, 0.20, 0.42), (0.0, 0.285, 0.93), col, mat_steel, bevel=0.034, smooth=False))
    pack_parts.append(make_beveled_box("TankBandTop", (0.36, 0.215, 0.052), (0.0, 0.285, 1.05), col, mat_dark, bevel=0.010, smooth=False))
    pack_parts.append(make_beveled_box("TankBandBot", (0.36, 0.215, 0.052), (0.0, 0.285, 0.80), col, mat_dark, bevel=0.010, smooth=False))
    pack_parts.append(make_beveled_box("GaugeFrame", (0.11, 0.032, 0.20), (0.0, 0.382, 0.925), col, mat_dark, bevel=0.008, smooth=False))
    pack_parts.append(make_beveled_box("GaugeWindow", (0.072, 0.024, 0.16), (0.0, 0.392, 0.925), col, mat_goggle, bevel=0.005, smooth=False))
    pack_parts.append(make_hollow_funnel("IntakeFunnel", 0.295, 1.135, 1.240, 0.088, 0.128, col, mat_steel))
    pack_parts.append(make_beveled_cylinder("FunnelDarkCavity", 0.072, 0.022, (0.0, 0.295, 1.158), col, mat_dark, segments=14, bevel=0.002))
    pack_parts.append(make_beveled_box("GrateX", (0.23, 0.020, 0.020), (0.0, 0.295, 1.232), col, mat_dark, bevel=0.004))
    pack_parts.append(make_beveled_box("GrateY", (0.020, 0.23, 0.020), (0.0, 0.295, 1.232), col, mat_dark, bevel=0.004))

    # 7. Create 9-bone Armature
    bones_def = [
        ("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.22), None),
        ("Pelvis", (0.0, 0.0, 0.60), (0.0, 0.0, 0.72), "Root"),
        ("Torso", (0.0, 0.0, 0.72), (0.0, 0.0, 1.17), "Pelvis"),
        ("Head", (0.0, 0.0, 1.20), (0.0, 0.0, 1.62), "Torso"),
        ("ArmL", (-0.23, 0.0, 1.07), (-0.376, -0.116, 0.648), "Torso"),
        ("ArmR", (0.23, 0.0, 1.07), (0.376, -0.116, 0.648), "Torso"),
        ("LegL", (-0.125, 0.0, 0.57), (-0.125, 0.0, 0.05), "Pelvis"),
        ("LegR", (0.125, 0.0, 0.57), (0.125, 0.0, 0.05), "Pelvis"),
        ("Backpack", (0.0, 0.285, 0.93), (0.0, 0.285, 1.20), "Torso"),
    ]
    arm_obj = create_armature("HeroRig", bones_def, col)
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
        "player_cleaner",
    )

    # 8. Push 4 looping NLA clips: Idle, Walk, PushShovel, PushBlower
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
                (7, (0.0, 0.0, 0.036), (0.0, 4.0, 0.0), None),
                (13, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
                (19, (0.0, 0.0, 0.036), (0.0, -4.0, 0.0), None),
                (24, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
            ],
            "LegL": [(1, None, (-26.0, 0.0, 0.0), None), (13, None, (26.0, 0.0, 0.0), None), (24, None, (-26.0, 0.0, 0.0), None)],
            "LegR": [(1, None, (26.0, 0.0, 0.0), None), (13, None, (-26.0, 0.0, 0.0), None), (24, None, (26.0, 0.0, 0.0), None)],
            "ArmL": [(1, None, (22.0, 0.0, 0.0), None), (13, None, (-22.0, 0.0, 0.0), None), (24, None, (22.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (-22.0, 0.0, 0.0), None), (13, None, (22.0, 0.0, 0.0), None), (24, None, (-22.0, 0.0, 0.0), None)],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "PushShovel",
        24,
        {
            "Torso": [(1, None, (16.0, 0.0, 0.0), None), (12, None, (24.0, 0.0, 0.0), None), (24, None, (16.0, 0.0, 0.0), None)],
            "ArmL": [(1, None, (40.0, 0.0, 0.0), None), (12, None, (52.0, 0.0, 0.0), None), (24, None, (40.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (40.0, 0.0, 0.0), None), (12, None, (52.0, 0.0, 0.0), None), (24, None, (40.0, 0.0, 0.0), None)],
            "LegL": [(1, None, (-22.0, 0.0, 0.0), None), (12, None, (22.0, 0.0, 0.0), None), (24, None, (-22.0, 0.0, 0.0), None)],
            "LegR": [(1, None, (22.0, 0.0, 0.0), None), (12, None, (-22.0, 0.0, 0.0), None), (24, None, (22.0, 0.0, 0.0), None)],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "PushBlower",
        24,
        {
            "Torso": [(1, None, (10.0, 0.0, 0.0), None), (12, None, (14.0, 0.0, 0.0), None), (24, None, (10.0, 0.0, 0.0), None)],
            "ArmL": [(1, None, (58.0, 0.0, 0.0), None), (12, None, (62.0, 0.0, 0.0), None), (24, None, (58.0, 0.0, 0.0), None)],
            "ArmR": [(1, None, (58.0, 0.0, 0.0), None), (12, None, (62.0, 0.0, 0.0), None), (24, None, (58.0, 0.0, 0.0), None)],
            "LegL": [(1, None, (-20.0, 0.0, 0.0), None), (12, None, (20.0, 0.0, 0.0), None), (24, None, (-20.0, 0.0, 0.0), None)],
            "LegR": [(1, None, (20.0, 0.0, 0.0), None), (12, None, (-20.0, 0.0, 0.0), None), (24, None, (20.0, 0.0, 0.0), None)],
            "Backpack": [(1, None, (0.0, 0.0, 0.0), None), (12, None, (2.5, 0.0, 0.0), None), (24, None, (0.0, 0.0, 0.0), None)],
        },
    )

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export_animated_glb(out_dir / "player_cleaner.glb")
    for tr in arm_obj.animation_data.nla_tracks:
        tr.mute = True
    arm_obj.data.pose_position = "REST"
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
