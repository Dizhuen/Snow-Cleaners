"""Winter Snow Robot-Vacuum (helper_worker) — commercial stylized mobile asset.

Faces -Y in Blender (= +Z forward in Godot, FRONT on contact sheet).
Rigid hierarchical parts (zero Skeleton3D skinning overhead):
  Robot_Body (root)
    ├── Brush_L (front-left spinning 4-tuft sweeper brush)
    ├── Brush_R (front-right spinning 4-tuft sweeper brush)
    ├── Wheel_L (left chunky winter-tread drive wheel)
    ├── Wheel_R (right chunky winter-tread drive wheel)
    └── Status_Beacon (top amber beacon dome)
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from craft_helpers import (
    finalize_bmesh,
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
    triangulate_ngons,
)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(filepath: Path) -> None:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_yup=True,
    )


def build_bumper_arc(
    name: str,
    r_inner: float,
    r_outer: float,
    z_bot: float,
    z_top: float,
    start_deg: float,
    end_deg: float,
    segs: int,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Builds a watertight curved wrap-around arc."""
    bm = bmesh.new()
    rings = []
    for i in range(segs + 1):
        a = math.radians(start_deg + (end_deg - start_deg) * (i / segs))
        ca, sa = math.cos(a), math.sin(a)
        v0 = bm.verts.new((r_inner * ca, r_inner * sa, z_bot))
        v1 = bm.verts.new((r_outer * ca, r_outer * sa, z_bot + 0.010))
        v2 = bm.verts.new((r_outer * ca, r_outer * sa, z_top - 0.010))
        v3 = bm.verts.new((r_inner * ca, r_inner * sa, z_top))
        rings.append((v0, v1, v2, v3))

    for i in range(segs):
        a0, a1, a2, a3 = rings[i]
        b0, b1, b2, b3 = rings[i + 1]
        bm.faces.new((a0, b0, b1, a1))
        bm.faces.new((a1, b1, b2, a2))
        bm.faces.new((a2, b2, b3, a3))
        bm.faces.new((a3, b3, b0, a0))

    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build_sweeper_brush(
    name: str,
    col: bpy.types.Collection,
    mat_hub: bpy.types.Material,
    mat_bristle: bpy.types.Material,
    mat_tip: bpy.types.Material,
) -> bpy.types.Object:
    """Builds a chunky 4-tuft spinning side sweeper brush centered at local origin."""
    parts: list[bpy.types.Object] = []
    parts.append(make_beveled_cylinder(
        f"{name}_Hub", 0.048, 0.032, (0.0, 0.0, 0.016), col, mat_hub,
        segments=14, bevel=0.006,
    ))
    parts.append(make_beveled_cylinder(
        f"{name}_Cap", 0.024, 0.016, (0.0, 0.0, 0.034), col, mat_tip,
        segments=12, bevel=0.004,
    ))

    # 4 chunky fanned bristle tufts for strong top-down readability
    for k in range(4):
        ang = math.radians(k * 90.0 + 22.5)
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            Vector((0.028 * ca, 0.028 * sa, 0.018)),
            Vector((0.095 * ca - 0.020 * sa, 0.095 * sa + 0.020 * ca, 0.014)),
            Vector((0.155 * ca - 0.038 * sa, 0.155 * sa + 0.038 * ca, 0.011)),
        ]
        parts.append(make_swept_tube(
            f"{name}_Arm_{k}", pts, [0.018, 0.022, 0.016], col, mat_bristle,
            segments=8, cap_ends=True,
        ))
        parts.append(make_beveled_box(
            f"{name}_Tuft_{k}", (0.046, 0.032, 0.016), tuple(pts[-1]), col, mat_tip,
            bevel=0.005, rotation=(0.0, 0.0, ang + 0.25),
        ))

    obj = join_mesh_objects(parts, name)
    triangulate_ngons(obj)
    return obj


def build_winter_wheel(
    name: str,
    col: bpy.types.Collection,
    mat_tire: bpy.types.Material,
    mat_rim: bpy.types.Material,
    mat_accent: bpy.types.Material,
) -> bpy.types.Object:
    """Builds a chunky winter-tread wheel centered at local origin (axle along X)."""
    parts: list[bpy.types.Object] = []
    parts.append(make_beveled_cylinder(
        f"{name}_Tire", 0.105, 0.074, (0.0, 0.0, 0.0), col, mat_tire,
        segments=20, bevel=0.012, rotation=(0.0, math.pi / 2.0, 0.0),
    ))
    parts.append(make_beveled_cylinder(
        f"{name}_Rim", 0.062, 0.080, (0.0, 0.0, 0.0), col, mat_rim,
        segments=16, bevel=0.008, rotation=(0.0, math.pi / 2.0, 0.0),
    ))
    parts.append(make_beveled_cylinder(
        f"{name}_Bolt", 0.025, 0.086, (0.0, 0.0, 0.0), col, mat_accent,
        segments=10, bevel=0.004, rotation=(0.0, math.pi / 2.0, 0.0),
    ))

    for i in range(10):
        ang = math.radians(i * 36.0)
        ly = math.cos(ang) * 0.106
        lz = math.sin(ang) * 0.106
        parts.append(make_beveled_box(
            f"{name}_Lug_{i}", (0.068, 0.018, 0.024), (0.0, ly, lz), col, mat_tire,
            bevel=0.003, rotation=(ang, 0.0, 0.0),
        ))

    obj = join_mesh_objects(parts, name)
    triangulate_ngons(obj)
    return obj


def build_asset() -> None:
    clear_scene()
    col = bpy.context.scene.collection

    # High-contrast winter palette against bright white/blue snow
    mat_teal = make_pbr_material("Robot_TealShell", (0.03, 0.36, 0.35), roughness=0.36, metallic=0.16)
    mat_teal_dark = make_pbr_material("Robot_TealTrim", (0.02, 0.20, 0.22), roughness=0.46, metallic=0.22)
    mat_charcoal = make_pbr_material("Robot_Charcoal", (0.11, 0.13, 0.16), roughness=0.68, metallic=0.18)
    mat_rubber = make_pbr_material("Robot_Rubber", (0.07, 0.08, 0.10), roughness=0.86, metallic=0.04)
    mat_amber = make_pbr_material("Robot_Amber", (0.94, 0.44, 0.03), roughness=0.34, metallic=0.12)
    mat_amber_glow = make_pbr_material(
        "Robot_BeaconGlow", (1.0, 0.50, 0.04), roughness=0.22, metallic=0.05,
        emission=(1.0, 0.48, 0.04), emission_strength=2.6,
    )
    mat_steel = make_pbr_material("Robot_Steel", (0.56, 0.62, 0.68), roughness=0.32, metallic=0.82)
    mat_visor = make_pbr_material("Robot_Visor", (0.03, 0.05, 0.08), roughness=0.12, metallic=0.35)
    mat_eye_glow = make_pbr_material(
        "Robot_EyeCyan", (0.18, 0.90, 1.0), roughness=0.15, metallic=0.0,
        emission=(0.16, 0.88, 1.0), emission_strength=2.8,
    )
    mat_hopper_glass = make_pbr_material("Robot_HopperGlass", (0.32, 0.64, 0.82), roughness=0.22, metallic=0.10)

    body_parts: list[bpy.types.Object] = []

    # Forward is -Y (angles -172 .. -8 deg)
    # 1. Lower dark armored chassis puck
    chassis_profile = [
        (0.0, 0.015),
        (0.28, 0.015),
        (0.34, 0.032),
        (0.365, 0.070),
        (0.365, 0.125),
        (0.345, 0.145),
        (0.0, 0.145),
    ]
    body_parts.append(make_lathe_profile("Chassis_Base", chassis_profile, (0.0, 0.0, 0.0), col, mat_charcoal, segments=32))
    body_parts.append(make_beveled_cylinder(
        "Underside_Skid", 0.22, 0.022, (0.0, 0.0, 0.011), col, mat_rubber,
        segments=20, bevel=0.004,
    ))

    # 2. Wrap-around front rubber snow bumper (-Y is forward: angles -172..-8 deg)
    body_parts.append(build_bumper_arc(
        "Front_Bumper", 0.348, 0.398, 0.022, 0.132, -172.0, -8.0, 24, col, mat_rubber,
    ))
    body_parts.append(build_bumper_arc(
        "Front_Bumper_Stripe", 0.386, 0.405, 0.062, 0.092, -156.0, -24.0, 20, col, mat_amber,
    ))
    for ang_deg in (-150.0, -120.0, -90.0, -60.0, -30.0):
        a = math.radians(ang_deg)
        rx = math.cos(a) * 0.396
        ry = math.sin(a) * 0.396
        body_parts.append(make_beveled_box(
            f"Bumper_Rib_{abs(int(ang_deg))}", (0.022, 0.024, 0.105), (rx, ry, 0.077), col, mat_charcoal,
            bevel=0.004, rotation=(0.0, 0.0, a - math.pi / 2.0),
        ))

    # 3. Sculpted domed industrial-teal upper armored shell
    shell_profile = [
        (0.0, 0.132),
        (0.352, 0.132),
        (0.356, 0.165),
        (0.335, 0.215),
        (0.282, 0.258),
        (0.195, 0.280),
        (0.0, 0.286),
    ]
    body_parts.append(make_lathe_profile("Upper_TealShell", shell_profile, (0.0, 0.0, 0.0), col, mat_teal, segments=32))
    body_parts.append(make_beveled_cylinder(
        "Shell_WaistRing", 0.358, 0.026, (0.0, 0.0, 0.142), col, mat_teal_dark,
        segments=32, bevel=0.005,
    ))

    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        body_parts.append(make_beveled_box(
            f"Fender_{tag}", (0.090, 0.245, 0.095), (sx * 0.325, 0.04, 0.165), col, mat_teal_dark,
            bevel=0.016,
        ))
        body_parts.append(make_beveled_cylinder(
            f"SideBolt_{tag}", 0.018, 0.024, (sx * 0.368, 0.04, 0.172), col, mat_amber,
            segments=10, bevel=0.004, rotation=(0.0, math.pi / 2.0, 0.0),
        ))

    # 4. Crisp proud front visor bezel + dark glossy faceplate (-Y) — zero shell clipping!
    body_parts.append(build_bumper_arc(
        "Front_VisorBezel", 0.305, 0.366, 0.152, 0.236, -130.0, -50.0, 18, col, mat_charcoal,
    ))
    body_parts.append(build_bumper_arc(
        "Front_Visor", 0.320, 0.372, 0.160, 0.228, -126.0, -54.0, 18, col, mat_visor,
    ))
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        body_parts.append(make_sphere_sculpt(
            f"LED_Eye_{tag}", 0.028, (sx * 0.092, -0.364, 0.198), col, mat_eye_glow,
            segments=12, ring_count=8, scale=(1.08, 0.42, 1.18),
        ))
    body_parts.append(make_beveled_box(
        "LED_SmileBar", (0.072, 0.018, 0.013), (0.0, -0.372, 0.172), col, mat_eye_glow,
        bevel=0.004,
    ))

    # 5. Rear-center snow hopper dome with strong dark steel rim + cool cyan-blue glass dome
    body_parts.append(make_beveled_cylinder(
        "Hopper_Collar", 0.168, 0.052, (0.0, 0.055, 0.278), col, mat_charcoal,
        segments=24, bevel=0.008,
    ))
    body_parts.append(make_beveled_cylinder(
        "Hopper_SteelRim", 0.154, 0.022, (0.0, 0.055, 0.304), col, mat_steel,
        segments=24, bevel=0.004,
    ))
    body_parts.append(make_sphere_sculpt(
        "Hopper_SnowDome", 0.136, (0.0, 0.055, 0.288), col, mat_hopper_glass,
        segments=20, ring_count=12, scale=(1.0, 1.0, 0.54),
    ))
    # Cross ribs over dome for industrial contrast
    body_parts.append(make_beveled_box(
        "Hopper_CrossA", (0.28, 0.018, 0.018), (0.0, 0.055, 0.352), col, mat_charcoal, bevel=0.004,
    ))
    body_parts.append(make_beveled_box(
        "Hopper_CrossB", (0.018, 0.28, 0.018), (0.0, 0.055, 0.352), col, mat_charcoal, bevel=0.004,
    ))

    # 6. Front-top amber warning beacon housing + protective steel roll-cage (-Y side)
    body_parts.append(make_beveled_cylinder(
        "Beacon_Base", 0.068, 0.036, (0.0, -0.145, 0.288), col, mat_charcoal,
        segments=16, bevel=0.006,
    ))
    for k in range(4):
        ang = math.radians(45.0 + k * 90.0)
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            Vector((0.062 * ca, -0.145 + 0.062 * sa, 0.298)),
            Vector((0.066 * ca, -0.145 + 0.066 * sa, 0.365)),
            Vector((0.018 * ca, -0.145 + 0.018 * sa, 0.408)),
        ]
        body_parts.append(make_swept_tube(
            f"Beacon_Cage_{k}", pts, [0.007, 0.007, 0.006], col, mat_steel,
            segments=6, cap_ends=True,
        ))
    body_parts.append(make_beveled_cylinder(
        "Beacon_TopCap", 0.032, 0.014, (0.0, -0.145, 0.412), col, mat_steel,
        segments=12, bevel=0.003,
    ))

    # 7. Rear exhaust louver pack & amber carry handle (+Y rear)
    body_parts.append(make_beveled_box(
        "Rear_ExhaustPack", (0.24, 0.075, 0.105), (0.0, 0.338, 0.148), col, mat_charcoal,
        bevel=0.012,
    ))
    for i in range(4):
        body_parts.append(make_beveled_box(
            f"Exhaust_Fin_{i}", (0.19, 0.022, 0.012), (0.0, 0.372, 0.116 + i * 0.022), col, mat_steel,
            bevel=0.002,
        ))
    handle_pts = [
        Vector((-0.11, 0.24, 0.245)),
        Vector((-0.11, 0.31, 0.290)),
        Vector((0.0, 0.325, 0.298)),
        Vector((0.11, 0.31, 0.290)),
        Vector((0.11, 0.24, 0.245)),
    ]
    body_parts.append(make_swept_tube(
        "Rear_Handle", handle_pts, [0.014] * 5, col, mat_amber,
        segments=8, cap_ends=True,
    ))

    robot_body = join_mesh_objects(body_parts, "Robot_Body")
    triangulate_ngons(robot_body)

    beacon_dome = make_sphere_sculpt(
        "Status_Beacon", 0.048, (0.0, 0.0, 0.0), col, mat_amber_glow,
        segments=16, ring_count=10, scale=(1.0, 1.0, 1.32),
    )
    triangulate_ngons(beacon_dome)
    beacon_dome.parent = robot_body
    beacon_dome.location = (0.0, -0.145, 0.342)

    brush_l = build_sweeper_brush("Brush_L", col, mat_amber, mat_teal, mat_amber)
    brush_l.parent = robot_body
    brush_l.location = (-0.255, -0.248, 0.012)

    brush_r = build_sweeper_brush("Brush_R", col, mat_amber, mat_teal, mat_amber)
    brush_r.parent = robot_body
    brush_r.location = (0.255, -0.248, 0.012)

    wheel_l = build_winter_wheel("Wheel_L", col, mat_rubber, mat_steel, mat_amber)
    wheel_l.parent = robot_body
    wheel_l.location = (-0.345, 0.04, 0.116)

    wheel_r = build_winter_wheel("Wheel_R", col, mat_rubber, mat_steel, mat_amber)
    wheel_r.parent = robot_body
    wheel_r.location = (0.345, 0.04, 0.116)

    bpy.context.view_layer.update()
    all_objs = [robot_body, beacon_dome, brush_l, brush_r, wheel_l, wheel_r]
    min_z = min(
        (obj.matrix_world @ Vector(corner)).z
        for obj in all_objs
        for corner in obj.bound_box
    )
    robot_body.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "asset.blend"))
    export_glb(out_dir / "helper_worker.glb")


if __name__ == "__main__":
    build_asset()
