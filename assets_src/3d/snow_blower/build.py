"""High-craft stylized 6-bone rigged & animated snow blower for Snow Cleaners (Blender 5.3.1)."""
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
    make_pbr_material,
    make_swept_tube,
    push_pose_action_to_nla,
)


def make_auger_hood(name: str, width_x: float, col, mat) -> bpy.types.Object:
    """Curved open-front steel snow-blower auger intake housing (faces -Y)."""
    bm = bmesh.new()
    nx, na = 14, 12
    half_x = width_x * 0.5
    r_in = 0.215
    r_out = 0.242
    cy, cz = -0.17, 0.245
    inner_grid = []
    outer_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -half_x + width_x * u
        in_row = []
        out_row = []
        for ia in range(na):
            ang = math.radians(-70.0 + 185.0 * ia / (na - 1))
            dy = math.cos(ang)
            dz = math.sin(ang)
            in_row.append(bm.verts.new(Vector((x, cy + dy * r_in, cz + dz * r_in))))
            out_row.append(bm.verts.new(Vector((x, cy + dy * r_out, cz + dz * r_out))))
        inner_grid.append(in_row)
        outer_grid.append(out_row)

    for ix in range(nx - 1):
        for ia in range(na - 1):
            bm.faces.new((outer_grid[ix][ia], outer_grid[ix + 1][ia], outer_grid[ix + 1][ia + 1], outer_grid[ix][ia + 1]))
            bm.faces.new((inner_grid[ix][ia], inner_grid[ix][ia + 1], inner_grid[ix + 1][ia + 1], inner_grid[ix + 1][ia]))

    for ix in range(nx - 1):
        bm.faces.new((inner_grid[ix][0], inner_grid[ix + 1][0], outer_grid[ix + 1][0], outer_grid[ix][0]))
        bm.faces.new((outer_grid[ix][na - 1], outer_grid[ix + 1][na - 1], inner_grid[ix + 1][na - 1], inner_grid[ix][na - 1]))
    for ia in range(na - 1):
        bm.faces.new((inner_grid[0][ia], outer_grid[0][ia], outer_grid[0][ia + 1], inner_grid[0][ia + 1]))
        bm.faces.new((outer_grid[nx - 1][ia], inner_grid[nx - 1][ia], inner_grid[nx - 1][ia + 1], outer_grid[nx - 1][ia + 1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def make_helical_ribbon(
    name: str,
    x_start: float,
    x_end: float,
    cy: float,
    cz: float,
    r_inner: float,
    r_outer: float,
    turns: float,
    col,
    mat,
) -> bpy.types.Object:
    """Wide chunky industrial helical snow-blower ribbon blade (solid thick ribbon, not a thin wire)."""
    bm = bmesh.new()
    steps = 26
    thick = 0.018
    rings = []
    for i in range(steps + 1):
        t = i / steps
        x = x_start + (x_end - x_start) * t
        ang = t * turns * 2.0 * math.pi
        ca, sa = math.cos(ang), math.sin(ang)
        # 4-point rectangular cross-section of thick ribbon blade
        p0 = Vector((x - thick * 0.5, cy + ca * r_inner, cz + sa * r_inner))
        p1 = Vector((x - thick * 0.5, cy + ca * r_outer, cz + sa * r_outer))
        p2 = Vector((x + thick * 0.5, cy + ca * r_outer, cz + sa * r_outer))
        p3 = Vector((x + thick * 0.5, cy + ca * r_inner, cz + sa * r_inner))
        rings.append([bm.verts.new(p) for p in (p0, p1, p2, p3)])

    for i in range(steps):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=False)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Rich commercial two-tone industrial snow-blower palette (vivid safety orange + dark graphite + brushed steel + hazard yellow)
    mat_orange = make_pbr_material("Blower_Orange", (0.90, 0.20, 0.012), metallic=0.18, roughness=0.30, coat_weight=0.55)
    mat_dark = make_pbr_material("Blower_DarkMetal", (0.065, 0.075, 0.095), metallic=0.76, roughness=0.40)
    mat_steel = make_pbr_material("Blower_Steel", (0.72, 0.76, 0.82), metallic=0.90, roughness=0.24)
    mat_tire = make_pbr_material("Blower_Tire", (0.04, 0.045, 0.052), roughness=0.78)
    mat_yellow = make_pbr_material("Blower_AccentYellow", (0.94, 0.58, 0.015), metallic=0.12, roughness=0.34)
    mat_light = make_pbr_material(
        "Blower_LED",
        (1.0, 0.90, 0.55),
        roughness=0.08,
        coat_weight=0.85,
        emission=(1.0, 0.82, 0.35),
        emission_strength=2.60,
    )

    chassis_parts: list[bpy.types.Object] = []
    auger_parts: list[bpy.types.Object] = []
    chute_parts: list[bpy.types.Object] = []
    wheel_l_parts: list[bpy.types.Object] = []
    wheel_r_parts: list[bpy.types.Object] = []

    auger_y, auger_z = -0.18, 0.245

    # 1. Auger intake hood + crisp FLAT-SHADED beveled side plates with bearing caps, flanges & hazard stripes
    chassis_parts.append(make_auger_hood("AugerHood", 1.22, col, mat_orange))
    for sx in (-0.615, 0.615):
        out_dir_x = -1.0 if sx < 0 else 1.0
        # Flat-shaded beveled side cheek -> zero pillowy shading blobs!
        chassis_parts.append(make_beveled_box(f"HoodSide_{sx}", (0.036, 0.44, 0.46), (sx, -0.14, 0.25), col, mat_orange, bevel=0.012, smooth=False))
        # Dark steel reinforcement flange + outer bearing cap + bolts on side plate
        chassis_parts.append(make_beveled_cylinder(f"SideBearing_{sx}", 0.068, 0.045, (sx + out_dir_x * 0.016, auger_y, auger_z), col, mat_dark, segments=12, bevel=0.008, rotation=(0.0, math.pi * 0.5, 0.0), smooth=False))
        chassis_parts.append(make_beveled_cylinder(f"SideAxleCap_{sx}", 0.034, 0.056, (sx + out_dir_x * 0.022, auger_y, auger_z), col, mat_steel, segments=10, bevel=0.005, rotation=(0.0, math.pi * 0.5, 0.0), smooth=False))
        # Yellow hazard side accent stripe
        chassis_parts.append(make_beveled_box(f"SideStripe_{sx}", (0.044, 0.36, 0.048), (sx, -0.14, 0.41), col, mat_yellow, bevel=0.006, smooth=False))
        # Heavy dark skid shoe at bottom
        chassis_parts.append(make_beveled_box(f"SkidShoe_{sx}", (0.052, 0.32, 0.042), (sx, -0.15, 0.024), col, mat_dark, bevel=0.008, smooth=False))
    # Bottom brushed steel scraper bar
    chassis_parts.append(make_beveled_box("ScraperBar", (1.20, 0.068, 0.030), (0.0, -0.25, 0.020), col, mat_steel, bevel=0.006, smooth=False))
    # Top intake hood reinforcement lip
    chassis_parts.append(make_beveled_box("HoodTopLip", (1.24, 0.045, 0.036), (0.0, -0.26, 0.48), col, mat_dark, bevel=0.008, smooth=False))

    # 2. Detailed industrial engine block: dark chassis, orange cowl, cooling fins, muffler cage, recoil starter & fuel cap
    chassis_parts.append(make_beveled_box("EngineFrame", (0.54, 0.40, 0.16), (0.0, 0.14, 0.24), col, mat_dark, bevel=0.020, smooth=False))
    chassis_parts.append(make_beveled_box("EngineBlock", (0.44, 0.36, 0.28), (0.0, 0.15, 0.44), col, mat_dark, bevel=0.024, smooth=False))
    chassis_parts.append(make_beveled_box("EngineCowl", (0.46, 0.30, 0.14), (0.0, 0.15, 0.58), col, mat_orange, bevel=0.022, smooth=False))
    # Horizontal engine cooling fins on left/right sides
    for fz in (0.37, 0.41, 0.45, 0.49):
        chassis_parts.append(make_beveled_box(f"CoolFin_{fz}", (0.48, 0.22, 0.016), (0.0, 0.15, fz), col, mat_steel, bevel=0.003, smooth=False))
    # Recoil starter housing on right (+X) and perforated muffler box on left (-X)
    chassis_parts.append(make_beveled_cylinder("RecoilHousing", 0.095, 0.055, (0.235, 0.15, 0.45), col, mat_orange, segments=14, bevel=0.010, rotation=(0.0, math.pi * 0.5, 0.0), smooth=False))
    chassis_parts.append(make_beveled_box("PullHandle", (0.035, 0.085, 0.028), (0.275, 0.15, 0.52), col, mat_yellow, bevel=0.006, smooth=False))
    chassis_parts.append(make_beveled_box("MufflerBox", (0.065, 0.18, 0.14), (-0.245, 0.16, 0.46), col, mat_steel, bevel=0.010, smooth=False))
    chassis_parts.append(make_beveled_cylinder("FuelCap", 0.048, 0.045, (0.12, 0.15, 0.66), col, mat_yellow, segments=12, bevel=0.008, smooth=False))

    # 3. Ergonomic twin steel handlebars + rich control console (bail bar, drive/auger levers, deep-bezel LED headlight!)
    for sx in (-0.24, 0.24):
        bar_pts = catmull_rom_sample([
            (sx, 0.22, 0.30),
            (sx, 0.31, 0.58),
            (sx, 0.38, 0.84),
            (sx, 0.41, 0.92),
        ], samples_per_seg=4)
        chassis_parts.append(make_swept_tube(f"Handlebar_{sx}", bar_pts, 0.020, col, mat_dark, segments=10))
        # Chunky yellow rubber grips
        grip_pts = [(sx, 0.39, 0.87), (sx, 0.425, 0.945)]
        chassis_parts.append(make_swept_tube(f"HandleGrip_{sx}", grip_pts, 0.027, col, mat_yellow, segments=10))
    # Crossbar & auger engagement bail loop
    chassis_parts.append(make_swept_tube("CrossBar", [(-0.24, 0.37, 0.82), (0.24, 0.37, 0.82)], 0.018, col, mat_dark, segments=10))
    bail_pts = [(-0.21, 0.40, 0.90), (-0.18, 0.43, 0.95), (0.18, 0.43, 0.95), (0.21, 0.40, 0.90)]
    chassis_parts.append(make_swept_tube("AugerBailBar", bail_pts, 0.012, col, mat_steel, segments=8))
    # Angled industrial control console plate with throttle & chute levers + bold recessed LED work light
    chassis_parts.append(make_beveled_box("ControlPanel", (0.50, 0.11, 0.14), (0.0, 0.35, 0.83), col, mat_dark, bevel=0.016, rotation=(math.radians(-22.0), 0.0, 0.0), smooth=False))
    chassis_parts.append(make_beveled_box("ConsoleFace", (0.42, 0.025, 0.095), (0.0, 0.375, 0.845), col, mat_steel, bevel=0.004, rotation=(math.radians(-22.0), 0.0, 0.0), smooth=False))
    # Throttle & drive levers protruding upward from console
    for lx, lmat in [(-0.14, mat_orange), (0.14, mat_yellow)]:
        chassis_parts.append(make_swept_tube(f"LeverShaft_{lx}", [(lx, 0.35, 0.85), (lx, 0.32, 0.94)], 0.010, col, mat_steel, segments=8))
        chassis_parts.append(make_beveled_cylinder(f"LeverKnob_{lx}", 0.024, 0.042, (lx, 0.32, 0.95), col, lmat, segments=10, bevel=0.008))
    # Prominent deep-bezel LED headlight mounted on front of control panel (highly readable in FRONT/TOP/3/4!)
    chassis_parts.append(make_beveled_box("HeadlightBezel", (0.18, 0.10, 0.11), (0.0, 0.27, 0.84), col, mat_dark, bevel=0.014, smooth=False))
    chassis_parts.append(make_beveled_box("HeadlightLens", (0.145, 0.032, 0.075), (0.0, 0.222, 0.84), col, mat_light, bevel=0.006, smooth=False))

    # 4. Wide chunky helical ribbon auger drum + multi-blade 2nd-stage impeller (Auger bone)
    auger_parts.append(make_beveled_cylinder("AugerShaft", 0.042, 1.18, (0.0, auger_y, auger_z), col, mat_dark, segments=14, bevel=0.005, rotation=(0.0, math.pi * 0.5, 0.0)))
    # Dual opposing wide chunky steel helical ribbons (r_inner=0.075, r_outer=0.178 -> bold industrial profile!)
    auger_parts.append(make_helical_ribbon("AugerRibbon_L", -0.56, -0.09, auger_y, auger_z, 0.078, 0.180, 1.35, col, mat_steel))
    auger_parts.append(make_helical_ribbon("AugerRibbon_R", 0.56, 0.09, auger_y, auger_z, 0.078, 0.180, 1.35, col, mat_steel))
    # Spokes anchoring ribbons to central axle
    for sx in (-0.52, -0.28, 0.28, 0.52):
        auger_parts.append(make_beveled_box(f"AugerSpoke_{sx}", (0.022, 0.28, 0.026), (sx, auger_y, auger_z), col, mat_dark, bevel=0.004, smooth=False))
    # Proper 4-blade central 2nd-stage impeller fan
    auger_parts.append(make_beveled_cylinder("ImpellerHub", 0.068, 0.14, (0.0, auger_y, auger_z), col, mat_dark, segments=12, bevel=0.008, rotation=(0.0, math.pi * 0.5, 0.0)))
    for p in range(4):
        ang = p * math.pi * 0.5
        auger_parts.append(make_beveled_box(
            f"ImpellerBlade_{p}",
            (0.125, 0.145, 0.024),
            (0.0, auger_y + math.cos(ang) * 0.11, auger_z + math.sin(ang) * 0.11),
            col,
            mat_yellow,
            bevel=0.005,
            rotation=(ang, 0.0, 0.0),
            smooth=False,
        ))

    # 5. Contrasting dark graphite discharge chute with geared swivel collar, flange & hinged yellow deflector (Chute bone)
    chute_parts.append(make_beveled_cylinder("ChuteGearCollar", 0.138, 0.065, (0.0, -0.08, 0.49), col, mat_steel, segments=16, bevel=0.010, smooth=False))
    chute_parts.append(make_beveled_cylinder("ChuteBaseFlange", 0.122, 0.065, (0.0, -0.08, 0.54), col, mat_dark, segments=14, bevel=0.008, smooth=False))
    chute_pts = catmull_rom_sample([
        (0.0, -0.08, 0.55),
        (0.0, -0.08, 0.74),
        (0.0, -0.15, 0.86),
        (0.0, -0.25, 0.90),
    ], samples_per_seg=4)
    chute_radii = [0.098 - 0.016 * (i / max(1, len(chute_pts) - 1)) for i in range(len(chute_pts))]
    chute_parts.append(make_swept_tube("ChuteNeck", chute_pts, chute_radii, col, mat_dark, segments=12))
    # Bolted steel band around mid-chute
    chute_parts.append(make_beveled_cylinder("ChuteMidBand", 0.104, 0.036, (0.0, -0.085, 0.69), col, mat_steel, segments=14, bevel=0.005, smooth=False))
    # Bold yellow hinged deflector hood with side brackets
    chute_parts.append(make_beveled_box("ChuteDeflector", (0.19, 0.17, 0.052), (0.0, -0.25, 0.935), col, mat_yellow, bevel=0.012, rotation=(math.radians(22.0), 0.0, 0.0), smooth=False))
    for sx in (-0.092, 0.092):
        chute_parts.append(make_beveled_box(f"DeflectorSide_{sx}", (0.022, 0.13, 0.075), (sx, -0.22, 0.90), col, mat_steel, bevel=0.004, smooth=False))

    # 6. Two chunky treaded winter wheels seated cleanly at Z=0.0 (WheelL / WheelR)
    wheel_r = 0.170
    for is_left, sx, bucket in [(True, -0.33, wheel_l_parts), (False, 0.33, wheel_r_parts)]:
        tag = "L" if is_left else "R"
        bucket.append(make_beveled_cylinder(f"Tire_{tag}", wheel_r, 0.135, (sx, 0.16, wheel_r), col, mat_tire, segments=18, bevel=0.022, rotation=(0.0, math.pi * 0.5, 0.0)))
        bucket.append(make_beveled_cylinder(f"Rim_{tag}", 0.096, 0.146, (sx, 0.16, wheel_r), col, mat_yellow, segments=14, bevel=0.010, rotation=(0.0, math.pi * 0.5, 0.0)))
        bucket.append(make_beveled_cylinder(f"Hub_{tag}", 0.042, 0.158, (sx, 0.16, wheel_r), col, mat_steel, segments=10, bevel=0.005, rotation=(0.0, math.pi * 0.5, 0.0)))
        for t_i in range(8):
            ang = 2.0 * math.pi * t_i / 8.0
            bucket.append(make_beveled_box(
                f"Tread_{tag}_{t_i}",
                (0.118, 0.032, 0.026),
                (sx, 0.16 + math.cos(ang) * (wheel_r - 0.014), wheel_r + math.sin(ang) * (wheel_r - 0.014)),
                col,
                mat_tire,
                bevel=0.004,
                rotation=(ang, 0.0, 0.0),
                smooth=False,
            ))

    # 7. Create 6-bone Armature
    bones_def = [
        ("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.15), None),
        ("Chassis", (0.0, 0.0, 0.24), (0.0, 0.0, 0.50), "Root"),
        ("Auger", (0.0, auger_y, auger_z), (0.25, auger_y, auger_z), "Chassis"),
        ("Chute", (0.0, -0.08, 0.48), (0.0, -0.08, 0.85), "Chassis"),
        ("WheelL", (-0.33, 0.16, wheel_r), (-0.18, 0.16, wheel_r), "Chassis"),
        ("WheelR", (0.33, 0.16, wheel_r), (0.18, 0.16, wheel_r), "Chassis"),
    ]
    arm_obj = create_armature("BlowerRig", bones_def, col)
    bind_meshes_to_bone(
        arm_obj,
        {
            "Chassis": chassis_parts,
            "Auger": auger_parts,
            "Chute": chute_parts,
            "WheelL": wheel_l_parts,
            "WheelR": wheel_r_parts,
        },
        "snow_blower",
    )

    # 8. Push 2 looping NLA clips: Idle & Run
    push_pose_action_to_nla(
        arm_obj,
        "Idle",
        24,
        {
            "Chassis": [
                (1, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
                (12, (0.0, 0.0, 0.006), (0.6, 0.0, 0.0), None),
                (24, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
            ],
            "Chute": [
                (1, None, (0.0, 0.0, -4.0), None),
                (12, None, (0.0, 0.0, 4.0), None),
                (24, None, (0.0, 0.0, -4.0), None),
            ],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "Run",
        24,
        {
            "Chassis": [
                (1, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
                (6, (0.0, 0.0, 0.010), (1.2, 0.0, 0.0), None),
                (12, (0.0, 0.0, 0.0), (-0.8, 0.0, 0.0), None),
                (18, (0.0, 0.0, 0.010), (1.2, 0.0, 0.0), None),
                (24, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), None),
            ],
            "Auger": [
                (1, None, (0.0, 0.0, 0.0), None),
                (7, None, (0.0, 90.0, 0.0), None),
                (13, None, (0.0, 180.0, 0.0), None),
                (19, None, (0.0, 270.0, 0.0), None),
                (24, None, (0.0, 360.0, 0.0), None),
            ],
            "Chute": [
                (1, None, (0.0, 0.0, -14.0), None),
                (12, None, (0.0, 0.0, 14.0), None),
                (24, None, (0.0, 0.0, -14.0), None),
            ],
            "WheelL": [
                (1, None, (0.0, 0.0, 0.0), None),
                (12, None, (0.0, 180.0, 0.0), None),
                (24, None, (0.0, 360.0, 0.0), None),
            ],
            "WheelR": [
                (1, None, (0.0, 0.0, 0.0), None),
                (12, None, (0.0, -180.0, 0.0), None),
                (24, None, (0.0, -360.0, 0.0), None),
            ],
        },
    )

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export_animated_glb(out_dir / "snow_blower.glb")
    for tr in arm_obj.animation_data.nla_tracks:
        tr.mute = True
    arm_obj.data.pose_position = "REST"
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
