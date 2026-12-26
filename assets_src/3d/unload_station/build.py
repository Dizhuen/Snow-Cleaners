"""High-craft stylized 4-bone rigged & animated thermal snow-melting unload station for Snow Cleaners (Blender 5.3.1)."""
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
    create_armature,
    export_animated_glb,
    finalize_bmesh,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
    push_pose_action_to_nla,
)


def make_beveled_concave_hopper(name: str, cy: float, z_bot: float, z_top: float, r_bot: float, r_top: float, col, mat) -> bpy.types.Object:
    """Chunky beveled 8-sided concave thermal intake hopper with crisp stylized rims."""
    bm = bmesh.new()
    segs = 8
    wall = 0.062
    out_b, out_t, in_t, in_b = [], [], [], []
    for s in range(segs):
        ang = 2.0 * math.pi * (s + 0.5) / segs
        ca, sa = math.cos(ang), math.sin(ang)
        out_b.append(bm.verts.new(Vector((ca * r_bot, cy + sa * r_bot, z_bot))))
        out_t.append(bm.verts.new(Vector((ca * r_top, cy + sa * r_top, z_top))))
        in_t.append(bm.verts.new(Vector((ca * (r_top - wall), cy + sa * (r_top - wall), z_top))))
        in_b.append(bm.verts.new(Vector((ca * (r_bot - wall), cy + sa * (r_bot - wall), z_bot + 0.08))))

    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((out_b[s], out_b[sn], out_t[sn], out_t[s]))
        bm.faces.new((out_t[s], out_t[sn], in_t[sn], in_t[s]))
        bm.faces.new((in_t[s], in_t[sn], in_b[sn], in_b[s]))
    bm.faces.new(list(reversed(out_b)))
    bm.faces.new(in_b)
    return finalize_bmesh(name, bm, col, mat, smooth=False, bevel_width=0.016, bevel_segments=2)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_concrete = make_pbr_material("Station_Concrete", (0.34, 0.38, 0.43), roughness=0.66)
    mat_blue = make_pbr_material("Station_CobaltBody", (0.06, 0.28, 0.64), metallic=0.28, roughness=0.30, coat_weight=0.50)
    mat_steel = make_pbr_material("Station_Steel", (0.70, 0.75, 0.81), metallic=0.88, roughness=0.26)
    mat_dark = make_pbr_material("Station_DarkIron", (0.065, 0.075, 0.095), metallic=0.80, roughness=0.40)
    mat_yellow = make_pbr_material("Station_HazardYellow", (0.94, 0.56, 0.015), metallic=0.10, roughness=0.34)
    mat_glow = make_pbr_material(
        "Station_WarmBeacon",
        (1.0, 0.46, 0.04),
        roughness=0.10,
        coat_weight=0.8,
        emission=(1.0, 0.36, 0.02),
        emission_strength=2.2,
    )
    mat_cyan = make_pbr_material(
        "Station_StatusCyan",
        (0.08, 0.85, 0.96),
        roughness=0.12,
        emission=(0.06, 0.78, 0.96),
        emission_strength=1.70,
    )

    root_parts: list[bpy.types.Object] = []
    hopper_parts: list[bpy.types.Object] = []
    turbine_parts: list[bpy.types.Object] = []
    beacon_parts: list[bpy.types.Object] = []

    # Shift hopper forward (-Y = -0.16) and steam stack tower cleanly behind (+Y = +0.52) -> ZERO interpenetration!
    hop_y = -0.14
    stack_y = 0.52

    # 1. Heavy double-stepped beveled octagonal concrete pad seated at Z=0.0 (1.50 x 1.50 m)
    root_parts.append(make_beveled_cylinder("OctPadBase", 0.75, 0.14, (0.0, 0.0, 0.07), col, mat_concrete, radius_top=0.73, segments=8, bevel=0.024, smooth=False))
    root_parts.append(make_beveled_cylinder("OctPadTrim", 0.67, 0.06, (0.0, 0.0, 0.16), col, mat_dark, radius_top=0.66, segments=8, bevel=0.012, smooth=False))
    # 4 corner hazard bollards with plenty of breathing margin on the pad
    for i in range(4):
        ang = math.pi * 0.25 + i * math.pi * 0.5
        bx, by = math.cos(ang) * 0.64, math.sin(ang) * 0.64
        root_parts.append(make_beveled_cylinder(f"BollardFoot_{i}", 0.068, 0.04, (bx, by, 0.16), col, mat_dark, segments=10, bevel=0.008, smooth=False))
        root_parts.append(make_beveled_cylinder(f"Bollard_{i}", 0.048, 0.34, (bx, by, 0.33), col, mat_yellow, segments=12, bevel=0.010))
        root_parts.append(make_beveled_cylinder(f"BollardCap_{i}", 0.052, 0.05, (bx, by, 0.50), col, mat_dark, segments=12, bevel=0.008))

    # 2. Main cobalt thermal furnace drum centered under hopper (y = -0.14)
    root_parts.append(make_beveled_cylinder("FurnaceDrum", 0.45, 0.46, (0.0, hop_y, 0.40), col, mat_blue, radius_top=0.43, segments=16, bevel=0.022))
    root_parts.append(make_beveled_cylinder("FurnaceBandMid", 0.465, 0.075, (0.0, hop_y, 0.40), col, mat_steel, segments=16, bevel=0.010))
    root_parts.append(make_beveled_cylinder("FurnaceFlangeTop", 0.445, 0.055, (0.0, hop_y, 0.61), col, mat_dark, segments=16, bevel=0.010, smooth=False))

    # 3. Dedicated rear thermal boiler & OPEN vented steam stack tower (y = +0.52 -> completely clear of hopper!)
    root_parts.append(make_beveled_box("BoilerBridge", (0.46, 0.26, 0.40), (0.0, 0.22, 0.38), col, mat_dark, bevel=0.020, smooth=False))
    root_parts.append(make_beveled_box("StackHousing", (0.46, 0.34, 1.24), (0.0, stack_y, 0.79), col, mat_blue, bevel=0.026, smooth=False))
    root_parts.append(make_beveled_box("StackCollarTop", (0.50, 0.38, 0.09), (0.0, stack_y, 1.41), col, mat_dark, bevel=0.016, smooth=False))
    # Steam chimney flue with open top + 3 struts supporting raised rain-cap (steam vents cleanly!)
    root_parts.append(make_beveled_cylinder("SteamPipe", 0.135, 0.72, (0.0, stack_y, 1.80), col, mat_steel, radius_top=0.120, segments=16, bevel=0.014))
    root_parts.append(make_beveled_cylinder("SteamFlueRim", 0.135, 0.045, (0.0, stack_y, 2.16), col, mat_dark, segments=16, bevel=0.008))
    root_parts.append(make_beveled_cylinder("SteamRing1", 0.155, 0.055, (0.0, stack_y, 1.66), col, mat_dark, segments=16, bevel=0.008))
    root_parts.append(make_beveled_cylinder("SteamRing2", 0.150, 0.055, (0.0, stack_y, 1.96), col, mat_dark, segments=16, bevel=0.008))
    # 3 steel struts + elevated rain cap leaving a clear open vent gap at Z=2.18..2.29
    for si in range(3):
        ang = 2.0 * math.pi * si / 3.0
        root_parts.append(make_beveled_cylinder(f"CapStrut_{si}", 0.014, 0.14, (math.cos(ang) * 0.105, stack_y + math.sin(ang) * 0.105, 2.23), col, mat_dark, segments=8, bevel=0.002))
    root_parts.append(make_beveled_cylinder("SteamRainCap", 0.185, 0.065, (0.0, stack_y, 2.31), col, mat_dark, radius_top=0.06, segments=16, bevel=0.010, smooth=False))

    # Twin thermal coolant pipes with flanged mounting collars connecting furnace drum -> rear boiler housing (NEVER touching hopper!)
    for sx in (-0.34, 0.34):
        pipe_pts = [(sx, hop_y + 0.08, 0.40), (sx, 0.18, 0.40), (sx * 0.85, stack_y - 0.06, 0.48), (sx * 0.85, stack_y - 0.06, 0.96)]
        root_parts.append(make_swept_tube(f"CoolantPipe_{sx}", pipe_pts, 0.036, col, mat_steel, segments=12))
        # Bolted steel socket flanges at both pipe terminations
        root_parts.append(make_beveled_cylinder(f"PipeFlangeA_{sx}", 0.056, 0.045, (sx, hop_y + 0.08, 0.40), col, mat_dark, segments=12, bevel=0.006, rotation=(0.0, math.pi * 0.5, 0.0)))
        root_parts.append(make_beveled_cylinder(f"PipeFlangeB_{sx}", 0.056, 0.045, (sx * 0.85, stack_y - 0.06, 0.96), col, mat_dark, segments=12, bevel=0.006))

    # 4. Front control console (-Y side) with glowing cyan screen & buttons
    root_parts.append(make_beveled_box("ConsoleBody", (0.42, 0.20, 0.50), (0.0, -0.58, 0.42), col, mat_dark, bevel=0.020, smooth=False))
    root_parts.append(make_beveled_box("ConsoleBezel", (0.34, 0.035, 0.22), (0.0, -0.68, 0.53), col, mat_steel, bevel=0.008, smooth=False))
    root_parts.append(make_beveled_box("ConsoleScreen", (0.29, 0.028, 0.17), (0.0, -0.692, 0.53), col, mat_cyan, bevel=0.005, smooth=False))
    for bx in (-0.10, 0.0, 0.10):
        root_parts.append(make_beveled_cylinder(f"ConsoleBtn_{bx}", 0.022, 0.032, (bx, -0.685, 0.36), col, mat_yellow, segments=10, bevel=0.004, rotation=(math.pi * 0.5, 0.0, 0.0)))

    # 5. Chunky beveled octagonal concave intake hopper centered cleanly at y=-0.14 (Hopper bone)
    hopper_parts.append(make_beveled_concave_hopper("IntakeHopper", hop_y, 0.62, 1.08, 0.41, 0.54, col, mat_yellow))
    # Dark steel protective top bumper collar + bolted cross-grate brackets
    for bi in range(4):
        ang = bi * math.pi * 0.5
        hopper_parts.append(make_beveled_box(f"GrateBracket_{bi}", (0.08, 0.08, 0.07), (math.cos(ang) * 0.47, hop_y + math.sin(ang) * 0.47, 1.06), col, mat_dark, bevel=0.010, smooth=False))
    hopper_parts.append(make_beveled_box("HopperBarX", (0.96, 0.042, 0.042), (0.0, hop_y, 1.06), col, mat_dark, bevel=0.008, smooth=False))
    hopper_parts.append(make_beveled_box("HopperBarY", (0.042, 0.96, 0.042), (0.0, hop_y, 1.06), col, mat_dark, bevel=0.008, smooth=False))

    # 6. Interior spinning thermal turbine blades centered inside hopper (Turbine bone)
    turbine_parts.append(make_beveled_cylinder("TurbineHub", 0.11, 0.15, (0.0, hop_y, 0.82), col, mat_steel, segments=14, bevel=0.012))
    for bi in range(6):
        ang = 2.0 * math.pi * bi / 6.0
        turbine_parts.append(make_beveled_box(
            f"TurbineBlade_{bi}",
            (0.28, 0.082, 0.026),
            (math.cos(ang) * 0.21, hop_y + math.sin(ang) * 0.21, 0.82),
            col,
            mat_steel,
            bevel=0.005,
            rotation=(math.radians(24.0), 0.0, ang),
            smooth=False,
        ))

    # 7. Dedicated side-mounted CAGED rotating amber status beacon (x=+0.24, y=stack_y, z=1.52..1.98 -> never blocks steam!)
    root_parts.append(make_beveled_cylinder("BeaconMast", 0.032, 0.36, (0.24, stack_y, 1.60), col, mat_dark, segments=10, bevel=0.005))
    beacon_parts.append(make_beveled_cylinder("BeaconBase", 0.082, 0.055, (0.24, stack_y, 1.80), col, mat_yellow, segments=14, bevel=0.008, smooth=False))
    beacon_parts.append(make_sphere_sculpt("BeaconDome", 0.072, (0.24, stack_y, 1.875), col, mat_glow, scale=(1.0, 1.0, 1.25), segments=14, ring_count=10))
    # Protective industrial wire cage around beacon
    beacon_parts.append(make_beveled_cylinder("BeaconCageTop", 0.078, 0.022, (0.24, stack_y, 1.965), col, mat_dark, segments=14, bevel=0.004))
    for ci in range(4):
        ang = ci * math.pi * 0.5
        beacon_parts.append(make_beveled_cylinder(f"CageBar_{ci}", 0.009, 0.16, (0.24 + math.cos(ang) * 0.075, stack_y + math.sin(ang) * 0.075, 1.885), col, mat_dark, segments=6, bevel=0.002))

    # 8. Create 4-bone Armature
    bones_def = [
        ("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.30), None),
        ("Hopper", (0.0, hop_y, 0.62), (0.0, hop_y, 1.08), "Root"),
        ("Turbine", (0.0, hop_y, 0.82), (0.0, hop_y, 1.00), "Root"),
        ("Beacon", (0.24, stack_y, 1.80), (0.24, stack_y, 1.98), "Root"),
    ]
    arm_obj = create_armature("StationRig", bones_def, col)
    bind_meshes_to_bone(
        arm_obj,
        {
            "Root": root_parts,
            "Hopper": hopper_parts,
            "Turbine": turbine_parts,
            "Beacon": beacon_parts,
        },
        "unload_station",
    )

    # 9. Push 2 looping NLA clips: Idle & Active
    push_pose_action_to_nla(
        arm_obj,
        "Idle",
        30,
        {
            "Turbine": [(1, None, (0.0, 0.0, 0.0), None), (15, None, (0.0, 180.0, 0.0), None), (30, None, (0.0, 360.0, 0.0), None)],
            "Beacon": [(1, None, (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)), (15, None, (0.0, 180.0, 0.0), (1.08, 1.08, 1.08)), (30, None, (0.0, 360.0, 0.0), (1.0, 1.0, 1.0))],
        },
    )
    push_pose_action_to_nla(
        arm_obj,
        "Active",
        24,
        {
            "Hopper": [
                (1, (0.0, 0.0, 0.0), None, (1.0, 1.0, 1.0)),
                (6, (0.0, 0.0, -0.025), None, (1.04, 1.04, 0.96)),
                (12, (0.0, 0.0, 0.015), None, (0.98, 0.98, 1.03)),
                (18, (0.0, 0.0, -0.025), None, (1.04, 1.04, 0.96)),
                (24, (0.0, 0.0, 0.0), None, (1.0, 1.0, 1.0)),
            ],
            "Turbine": [
                (1, None, (0.0, 0.0, 0.0), None),
                (7, None, (0.0, 180.0, 0.0), None),
                (13, None, (0.0, 360.0, 0.0), None),
                (19, None, (0.0, 540.0, 0.0), None),
                (24, None, (0.0, 720.0, 0.0), None),
            ],
            "Beacon": [
                (1, None, (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
                (12, None, (0.0, 360.0, 0.0), (1.16, 1.16, 1.16)),
                (24, None, (0.0, 720.0, 0.0), (1.0, 1.0, 1.0)),
            ],
        },
    )

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export_animated_glb(out_dir / "unload_station.glb")
    for tr in arm_obj.animation_data.nla_tracks:
        tr.mute = True
    arm_obj.data.pose_position = "REST"
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
