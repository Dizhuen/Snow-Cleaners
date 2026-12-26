"""Matte-clay / vinyl-toy helper_worker tracked mini-snowplow for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Exact 6 rigid hierarchical parts:
  Robot_Body (root — rounded teal dome body, curved flush visor, glowing cyan eyes)
    ├── Brush_L       (left curved steel plow wing, rear-terminated push arm & seamless snow lip)
    ├── Brush_R       (right curved steel plow wing, rear-terminated push arm & seamless snow lip)
    ├── Wheel_L       (left wide chunky black rubber caterpillar track + 3 recessed rollers + axle)
    ├── Wheel_R       (right wide chunky black rubber caterpillar track + 3 recessed rollers + axle)
    └── Status_Beacon (saturated warm amber dome beacon + thin antenna)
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
    make_pbr_material,
    make_pivoted_part,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_curved_dome_patch(
    name: str,
    center: tuple[float, float, float],
    radii: tuple[float, float, float],
    az_deg_range: tuple[float, float],
    el_deg_range: tuple[float, float],
    offset_out: float,
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nu: int = 16,
    nv: int = 8,
    corner_round: float = 0.28,
) -> bpy.types.Object:
    """Build a smooth rounded patch conforming strictly to the dome ellipsoid surface (facing -Y)."""
    cx, cy, cz = center
    rx, ry, rz = radii
    az0, az1 = math.radians(az_deg_range[0]), math.radians(az_deg_range[1])
    el0, el1 = math.radians(el_deg_range[0]), math.radians(el_deg_range[1])

    def _ellipsoid_pt(az: float, el: float, dr: float) -> Vector:
        # az=0 faces -Y (sin(az) along X, -cos(az) along Y)
        cel, sel = math.cos(el), math.sin(el)
        dx = math.sin(az) * cel
        dy = -math.cos(az) * cel
        dz = sel
        return Vector((cx + dx * (rx + dr), cy + dy * (ry + dr), cz + dz * (rz + dr)))

    bm = bmesh.new()
    outer_grid = []
    inner_grid = []
    for iu in range(nu):
        u = iu / (nu - 1)
        su = 2.0 * u - 1.0  # -1..1
        row_out = []
        row_in = []
        for iv in range(nv):
            v = iv / (nv - 1)
            sv = 2.0 * v - 1.0  # -1..1
            # Soft superellipse corner tuck so visor has plush rounded corners
            r_corner = max(abs(su), abs(sv))
            if r_corner > 1e-4:
                mag = (abs(su) ** 4.0 + abs(sv) ** 4.0) ** 0.25
                scale = (1.0 - corner_round * max(0.0, mag - 0.65))
            else:
                scale = 1.0
            uu = 0.5 + 0.5 * su * min(1.0, scale)
            vv = 0.5 + 0.5 * sv * min(1.0, scale)
            az = az0 + (az1 - az0) * uu
            el = el0 + (el1 - el0) * vv
            row_out.append(bm.verts.new(_ellipsoid_pt(az, el, offset_out)))
            row_in.append(bm.verts.new(_ellipsoid_pt(az, el, offset_out - thickness)))
        outer_grid.append(row_out)
        inner_grid.append(row_in)

    for iu in range(nu - 1):
        for iv in range(nv - 1):
            bm.faces.new((outer_grid[iu][iv], outer_grid[iu + 1][iv], outer_grid[iu + 1][iv + 1], outer_grid[iu][iv + 1]))
            bm.faces.new((inner_grid[iu][iv], inner_grid[iu][iv + 1], inner_grid[iu + 1][iv + 1], inner_grid[iu + 1][iv]))

    for iu in range(nu - 1):
        bm.faces.new((inner_grid[iu][0], inner_grid[iu + 1][0], outer_grid[iu + 1][0], outer_grid[iu][0]))
        bm.faces.new((outer_grid[iu][nv - 1], outer_grid[iu + 1][nv - 1], inner_grid[iu + 1][nv - 1], inner_grid[iu][nv - 1]))
    for iv in range(nv - 1):
        bm.faces.new((inner_grid[0][iv], outer_grid[0][iv], outer_grid[0][iv + 1], inner_grid[0][iv + 1]))
        bm.faces.new((outer_grid[nu - 1][iv], inner_grid[nu - 1][iv], inner_grid[nu - 1][iv + 1], outer_grid[nu - 1][iv + 1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _plow_surface_y(x: float, v: float) -> tuple[float, float]:
    """Return (center_y, z) on the curved mini-snowplow blade for x in [-0.34, 0.34], v in [0, 1]."""
    outer = abs(x) / 0.34
    sweep_y = -0.345 + 0.042 * (outer ** 1.6)
    height_scale = 1.0 - 0.10 * (outer ** 3.0)
    # Lowered top edge (~0.155 m max) so visor & cyan eyes stay 100% unobstructed
    z = 0.022 + 0.133 * v * height_scale
    y = sweep_y + 0.046 * math.sin(v * math.pi * 0.85) + 0.016 * v
    return y, z


def _make_continuous_snow_lip_half(
    name: str,
    side: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """One half of a continuous sculpted snow lip meeting flush at X=0.0 with zero center seam."""
    bm = bmesh.new()
    nx = 9
    nt = 10
    x0 = 0.0 if side > 0 else -0.325
    x1 = 0.325 if side > 0 else 0.0
    rings = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = x0 + (x1 - x0) * u
        outer = abs(x) / 0.325
        # Soft pillowy taper only at the OUTER blade tips (NOT at X=0!)
        end_taper = math.sqrt(max(0.18, 1.0 - 0.82 * (outer ** 3.2)))
        cy, cz = _plow_surface_y(x, 1.0)
        ry = 0.024 * end_taper
        rz = 0.020 * end_taper + 0.003 * math.cos(x * 16.0)
        ring = []
        for it in range(nt):
            a = 2.0 * math.pi * it / nt
            py = cy + math.cos(a) * ry - 0.004
            pz = cz + math.sin(a) * rz + 0.004 * end_taper
            ring.append(bm.verts.new(Vector((x, py, pz))))
        rings.append(ring)

    for ix in range(nx - 1):
        r0, r1 = rings[ix], rings[ix + 1]
        for it in range(nt):
            itn = (it + 1) % nt
            bm.faces.new((r0[it], r0[itn], r1[itn], r1[it]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _build_plow_half(
    side: float,
    tag: str,
    col: bpy.types.Collection,
    mat_plow: bpy.types.Material,
    mat_dark: bpy.types.Material,
    mat_snow: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Build one half (left or right) of the curved steel mini-snowplow blade & rear-mounted push arm."""
    objs: list[bpy.types.Object] = []
    bm = bmesh.new()
    nx, nz = 8, 7
    x0 = 0.0 if side > 0 else -0.34
    x1 = 0.34 if side > 0 else 0.0
    thick = 0.022
    front_grid = []
    back_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = x0 + (x1 - x0) * u
        f_row = []
        b_row = []
        for iz in range(nz):
            v = iz / (nz - 1)
            y_c, z = _plow_surface_y(x, v)
            f_row.append(bm.verts.new(Vector((x, y_c - thick * 0.5, z))))
            b_row.append(bm.verts.new(Vector((x, y_c + thick * 0.5, z))))
        front_grid.append(f_row)
        back_grid.append(b_row)

    for ix in range(nx - 1):
        for iz in range(nz - 1):
            bm.faces.new((front_grid[ix][iz], front_grid[ix + 1][iz], front_grid[ix + 1][iz + 1], front_grid[ix][iz + 1]))
            bm.faces.new((back_grid[ix][iz], back_grid[ix][iz + 1], back_grid[ix + 1][iz + 1], back_grid[ix + 1][iz]))
    for ix in range(nx - 1):
        bm.faces.new((back_grid[ix][0], back_grid[ix + 1][0], front_grid[ix + 1][0], front_grid[ix][0]))
        bm.faces.new((front_grid[ix][nz - 1], front_grid[ix + 1][nz - 1], back_grid[ix + 1][nz - 1], back_grid[ix][nz - 1]))
    for iz in range(nz - 1):
        bm.faces.new((back_grid[0][iz], front_grid[0][iz], front_grid[0][iz + 1], back_grid[0][iz + 1]))
        bm.faces.new((front_grid[nx - 1][iz], back_grid[nx - 1][iz], back_grid[nx - 1][iz + 1], front_grid[nx - 1][iz + 1]))

    objs.append(finalize_bmesh(f"{tag}_Blade", bm, col, mat_plow, smooth=True))

    # Rounded outer blade cap sized to lowered blade height
    y_cap, _ = _plow_surface_y(side * 0.34, 0.5)
    objs.append(
        make_beveled_cylinder(
            f"{tag}_EndCap", 0.015, 0.125, (side * 0.34, y_cap, 0.088), col, mat_dark,
            segments=10, bevel=0.005, bevel_segments=1,
        )
    )

    # Rear mounting bracket strictly behind the blade back face (ZERO front poke-through)
    arm_x = side * 0.145
    blade_y_mid, blade_z_mid = _plow_surface_y(arm_x, 0.45)
    back_face_y = blade_y_mid + thick * 0.5
    objs.append(
        make_beveled_box(
            f"{tag}_MountBracket", (0.044, 0.028, 0.056),
            (arm_x, back_face_y + 0.012, blade_z_mid), col, mat_dark,
            bevel=0.008, segments=2,
        )
    )
    # Push arm terminates cleanly inside the rear mounting bracket
    arm_pts = [
        (arm_x, -0.175, 0.105),
        (arm_x, back_face_y + 0.018, blade_z_mid),
    ]
    objs.append(make_swept_tube(f"{tag}_PushArm", arm_pts, 0.018, col, mat_dark, segments=10))

    # Seamless half of the continuous top snow lip
    objs.append(_make_continuous_snow_lip_half(f"{tag}_SnowLip", side, col, mat_snow))
    return objs


def _make_wide_track_belt(
    name: str,
    cx: float,
    width_x: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    """Chunky wide black rubber caterpillar track loop enveloping the 3 rollers."""
    # Oval profile in (Y, Z) plane around rollers at Y=-0.145, 0.0, +0.145, Z=0.090
    r_end = 0.086
    cy_f, cy_b = -0.145, 0.145
    cz = 0.090
    outer_pts: list[tuple[float, float]] = []
    inner_pts: list[tuple[float, float]] = []
    belt_t = 0.024
    segs_end = 8
    # Front semicircle (-Y)
    for i in range(segs_end + 1):
        a = math.pi * 0.5 + math.pi * (i / segs_end)
        outer_pts.append((cy_f + math.cos(a) * r_end, cz + math.sin(a) * r_end))
        inner_pts.append((cy_f + math.cos(a) * (r_end - belt_t), cz + math.sin(a) * (r_end - belt_t)))
    # Rear semicircle (+Y)
    for i in range(segs_end + 1):
        a = -math.pi * 0.5 + math.pi * (i / segs_end)
        outer_pts.append((cy_b + math.cos(a) * r_end, cz + math.sin(a) * r_end))
        inner_pts.append((cy_b + math.cos(a) * (r_end - belt_t), cz + math.sin(a) * (r_end - belt_t)))

    n = len(outer_pts)
    x0 = cx - width_x * 0.5
    x1 = cx + width_x * 0.5
    bm = bmesh.new()
    ol = [bm.verts.new(Vector((x0, y, z))) for y, z in outer_pts]
    or_ = [bm.verts.new(Vector((x1, y, z))) for y, z in outer_pts]
    il = [bm.verts.new(Vector((x0, y, z))) for y, z in inner_pts]
    ir = [bm.verts.new(Vector((x1, y, z))) for y, z in inner_pts]

    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((ol[i], ol[j], or_[j], or_[i]))  # outer tread surface
        bm.faces.new((ir[i], ir[j], il[j], il[i]))  # inner belt surface
        bm.faces.new((il[i], il[j], ol[j], ol[i]))  # left sidewall
        bm.faces.new((or_[i], or_[j], ir[j], ir[i]))  # right sidewall

    return finalize_bmesh(name, bm, col, mat, smooth=True, bevel_width=0.008, bevel_segments=1)


def _build_caterpillar_track(
    side: float,
    tag: str,
    col: bpy.types.Collection,
    mat_track: bpy.types.Material,
    mat_steel: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Wide (~1.7x) chunky black rubber caterpillar track enveloping 3 recessed rollers + solid axle housing."""
    # Pulled inward to eliminate TOP/BACK air gap against chassis
    cx = side * 0.252
    belt_w = 0.130
    objs: list[bpy.types.Object] = []

    objs.append(_make_wide_track_belt(f"{tag}_Belt", cx, belt_w, col, mat_track))

    # Solid inner track frame recessed cleanly inside belt
    objs.append(
        make_beveled_box(
            f"{tag}_Frame", (0.098, 0.30, 0.112), (cx, 0.0, 0.090), col, mat_track,
            bevel=0.022, segments=2,
        )
    )
    # Solid axle bridge housing joining track tightly into lower teal chassis (zero air gap!)
    objs.append(
        make_beveled_box(
            f"{tag}_AxleHousing", (0.120, 0.28, 0.088), (side * 0.190, 0.0, 0.105), col, mat_track,
            bevel=0.018, segments=2,
        )
    )
    # 3 recessed rounded rollers inside the wide belt envelope
    for i, ry in enumerate((-0.145, 0.0, 0.145)):
        r_rad = 0.056 if i != 1 else 0.052
        objs.append(
            make_beveled_cylinder(
                f"{tag}_Roller_{i}", r_rad, 0.112, (cx, ry, 0.090), col, mat_steel,
                segments=14, bevel=0.010, bevel_segments=2,
                rotation=(0.0, math.pi * 0.5, 0.0),
            )
        )
        objs.append(
            make_sphere_sculpt(
                f"{tag}_Hub_{i}", 0.022, (cx + side * 0.058, ry, 0.090), col, mat_track,
                scale=(0.45, 1.0, 1.0), segments=10, ring_count=6,
            )
        )
    return objs


def build_asset() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_teal = make_pbr_material("Bot_TealBody", srgb("#38B59B"), roughness=0.72, coat_weight=0.0)
    mat_visor = make_pbr_material("Bot_DarkVisor", srgb("#202930"), roughness=0.48, coat_weight=0.0)
    mat_bezel = make_pbr_material("Bot_VisorBezel", srgb("#2D3A44"), roughness=0.68, coat_weight=0.0)
    mat_eye = make_pbr_material(
        "Bot_CyanEye", srgb("#E0FFFF"), roughness=0.30, coat_weight=0.0,
        emission=srgb("#C9FFFF"), emission_strength=3.2,
    )
    mat_track = make_pbr_material("Bot_RubberTrack", srgb("#2D3238"), roughness=0.84, coat_weight=0.0)
    mat_plow = make_pbr_material("Bot_SteelPlow", srgb("#9EAAB5"), metallic=0.28, roughness=0.70, coat_weight=0.0)
    mat_beacon = make_pbr_material(
        "Bot_AmberBeacon", srgb("#FFBC36"), roughness=0.36, coat_weight=0.0,
        emission=srgb("#FFBC36"), emission_strength=3.6,
    )
    mat_snow = make_pbr_material("Bot_Snow", srgb("#F4F8FC"), roughness=0.85, coat_weight=0.0)

    # Exact pivots
    body_pv = (0.0, 0.0, 0.0)
    brush_l_pv = (-0.18, -0.25, 0.095)
    brush_r_pv = (0.18, -0.25, 0.095)
    wheel_l_pv = (-0.252, 0.0, 0.090)
    wheel_r_pv = (0.252, 0.0, 0.090)
    beacon_pv = (0.0, 0.055, 0.390)

    dome_center = (0.0, 0.015, 0.245)
    dome_radii = (0.248, 0.228, 0.157)  # 0.238 * (1.04, 0.96, 0.66)

    # 1. Robot_Body: clean rounded teal dome, curved flush visor & bezel, 2 glowing unobstructed cyan eyes
    body_parts = [
        make_beveled_box(
            "Chassis_Base", (0.44, 0.41, 0.165), (0.0, 0.015, 0.158), col, mat_teal,
            bevel=0.052, segments=3, taper_top=(0.95, 0.95),
        ),
        make_sphere_sculpt(
            "Cabin_Dome", 0.238, dome_center, col, mat_teal,
            scale=(1.04, 0.96, 0.66), segments=24, ring_count=14,
        ),
        # Smooth curved bezel & recessed dark visor conforming to exact dome surface
        _make_curved_dome_patch(
            "Visor_Bezel", dome_center, dome_radii,
            (-36.0, 36.0), (5.0, 42.0), offset_out=0.008, thickness=0.018,
            col=col, mat=mat_bezel, nu=14, nv=7, corner_round=0.35,
        ),
        _make_curved_dome_patch(
            "Visor_Glass", dome_center, dome_radii,
            (-32.0, 32.0), (9.0, 38.0), offset_out=0.014, thickness=0.014,
            col=col, mat=mat_visor, nu=14, nv=7, corner_round=0.38,
        ),
    ]

    # 2 glowing white-cyan eyes positioned cleanly on the curved visor surface (fully unobstructed)
    for tag, az_deg in (("Eye_L", -15.5), ("Eye_R", 15.5)):
        az = math.radians(az_deg)
        el = math.radians(23.0)
        cel, sel = math.cos(el), math.sin(el)
        ex = dome_center[0] + math.sin(az) * cel * (dome_radii[0] + 0.018)
        ey = dome_center[1] - math.cos(az) * cel * (dome_radii[1] + 0.018)
        ez = dome_center[2] + sel * (dome_radii[2] + 0.018)
        body_parts.append(
            make_sphere_sculpt(
                tag, 0.027, (ex, ey, ez), col, mat_eye,
                scale=(1.08, 0.55, 1.12), rotation=(el * 0.8, 0.0, az),
                segments=12, ring_count=6,
            )
        )

    # 2 & 3. Split curved steel plow blade + rear-mounted push arms + continuous snow lip
    brush_l_parts = _build_plow_half(-1.0, "Brush_L", col, mat_plow, mat_track, mat_snow)
    brush_r_parts = _build_plow_half(1.0, "Brush_R", col, mat_plow, mat_track, mat_snow)

    # 4 & 5. Wide chunky black rubber caterpillar tracks with 3 recessed rollers + solid axle bridge
    wheel_l_parts = _build_caterpillar_track(-1.0, "Wheel_L", col, mat_track, mat_plow)
    wheel_r_parts = _build_caterpillar_track(1.0, "Wheel_R", col, mat_track, mat_plow)

    # 6. Status_Beacon: saturated glowing warm amber dome beacon + base collar + thin antenna
    beacon_parts = [
        make_beveled_cylinder(
            "Beacon_Base", 0.052, 0.036, (0.0, 0.055, 0.398), col, mat_bezel,
            segments=14, bevel=0.010, bevel_segments=2,
        ),
        make_sphere_sculpt(
            "Beacon_Dome", 0.044, (0.0, 0.055, 0.432), col, mat_beacon,
            scale=(1.0, 1.0, 1.16), segments=14, ring_count=8,
        ),
        make_beveled_cylinder(
            "Beacon_Antenna", 0.008, 0.095, (0.082, 0.095, 0.435), col, mat_bezel,
            segments=8, bevel=0.002, bevel_segments=1,
            rotation=(math.radians(-10.0), math.radians(12.0), 0.0),
        ),
        make_sphere_sculpt(
            "Beacon_Tip", 0.019, (0.092, 0.104, 0.486), col, mat_beacon,
            segments=10, ring_count=6,
        ),
    ]

    # Build exact 6 rigid pivoted parts
    body_obj = make_pivoted_part(body_parts, "Robot_Body", body_pv)
    brush_l_obj = make_pivoted_part(brush_l_parts, "Brush_L", brush_l_pv, body_obj, body_pv)
    brush_r_obj = make_pivoted_part(brush_r_parts, "Brush_R", brush_r_pv, body_obj, body_pv)
    wl_obj = make_pivoted_part(wheel_l_parts, "Wheel_L", wheel_l_pv, body_obj, body_pv)
    wr_obj = make_pivoted_part(wheel_r_parts, "Wheel_R", wheel_r_pv, body_obj, body_pv)
    beacon_obj = make_pivoted_part(beacon_parts, "Status_Beacon", beacon_pv, body_obj, body_pv)

    # Guarantee exact grounding at Z=0
    bpy.context.view_layer.update()
    all_objs = [body_obj, brush_l_obj, brush_r_obj, wl_obj, wr_obj, beacon_obj]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_objs for c in o.bound_box)
    body_obj.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "helper_worker.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build_asset()
