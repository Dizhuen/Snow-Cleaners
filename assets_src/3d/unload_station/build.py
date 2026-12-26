"""Matte-clay / vinyl-toy unload_station brick hearth for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, total height ~2.38 m.
ZERO Skeleton3D. Exact 3 rigid hierarchical parts:
  Furnace_Body (root — crisp architectural terracotta hearth + shallow staggered corner quoins,
                real recessed dark soot firebox opening + flush iron arch surround,
                sealed full-width back wall, stone mantle cap + mantle-conforming rectangular
                snow blanket, rectangular brick chimney + flared brick crown + organic snow collar,
                recessed lower firewood cubby with stacked logs)
    ├── Firebox_Embers (charred logs, glowing coal bed & layered teardrop flames #FF9E2C -> #FF5A1F)
    └── Chimney_Cap    (pivoted dark iron rain hood at (-0.04, 0.50, 2.295))
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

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
    make_sphere_sculpt,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_rect_snow_blanket(
    name: str,
    size: tuple[float, float, float],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    overhang: float = 0.032,
    droop: float = 0.030,
    nx: int = 12,
    ny: int = 10,
) -> bpy.types.Object:
    """Build a plush rectangular pillowy snow blanket conforming cleanly to a mantle/crown footprint."""
    sx, sy, sz = size
    cx, cy, cz = location
    bm = bmesh.new()

    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        su = 2.0 * u - 1.0  # -1..1
        row_t = []
        row_b = []
        for iy in range(ny):
            v = iy / (ny - 1)
            sv = 2.0 * v - 1.0  # -1..1
            edge = max(abs(su), abs(sv))
            # Soft rounded corners without turning the whole rectangle into an oval
            corner_pull = 1.0 - 0.07 * ((su * sv) ** 2)
            px = su * (sx * 0.5 + overhang * (edge ** 1.6)) * corner_pull
            py = sv * (sy * 0.5 + overhang * (edge ** 1.6)) * corner_pull
            # Soft pillowy dome top tapering smoothly downward at edges
            dome = max(0.0, 1.0 - 0.58 * (su ** 4) - 0.58 * (sv ** 4))
            scallop = 0.008 * math.sin(su * 5.0 + sv * 3.5) * edge
            tz = cz + sz * (0.28 + 0.72 * (dome ** 0.6)) - droop * (edge ** 3.0) + scallop
            bz = cz - 0.018 - droop * 0.85 * (edge ** 3.2)
            row_t.append(bm.verts.new(Vector((cx + px, cy + py, tz))))
            row_b.append(bm.verts.new(Vector((cx + px, cy + py, bz))))
        top_grid.append(row_t)
        bot_grid.append(row_b)

    for ix in range(nx - 1):
        for iy in range(ny - 1):
            bm.faces.new((top_grid[ix][iy], top_grid[ix + 1][iy], top_grid[ix + 1][iy + 1], top_grid[ix][iy + 1]))
            bm.faces.new((bot_grid[ix][iy], bot_grid[ix][iy + 1], bot_grid[ix + 1][iy + 1], bot_grid[ix + 1][iy]))

    for ix in range(nx - 1):
        bm.faces.new((bot_grid[ix][0], bot_grid[ix + 1][0], top_grid[ix + 1][0], top_grid[ix][0]))
        bm.faces.new((top_grid[ix][ny - 1], top_grid[ix + 1][ny - 1], bot_grid[ix + 1][ny - 1], bot_grid[ix][ny - 1]))
    for iy in range(ny - 1):
        bm.faces.new((bot_grid[0][iy], top_grid[0][iy], top_grid[0][iy + 1], bot_grid[0][iy + 1]))
        bm.faces.new((top_grid[nx - 1][iy], bot_grid[nx - 1][iy], bot_grid[nx - 1][iy + 1], bot_grid[nx - 1][iy + 1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _make_rect_arch_surround(
    name: str,
    cx: float,
    y_front: float,
    z_base: float,
    inner_r: float,
    outer_r: float,
    leg_h: float,
    depth_y: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segs: int = 12,
) -> bpy.types.Object:
    """Clean flush-seated iron arch frame with open hollow center (no solid plug!)."""
    bm = bmesh.new()
    # Path points along inner & outer arch from bottom-left, over semicircle, down to bottom-right
    pts_in = [Vector((cx - inner_r, 0.0, z_base))]
    pts_out = [Vector((cx - outer_r, 0.0, z_base))]
    z_spring = z_base + leg_h
    for i in range(segs + 1):
        a = math.pi - math.pi * (i / segs)
        pts_in.append(Vector((cx + math.cos(a) * inner_r, 0.0, z_spring + math.sin(a) * inner_r)))
        pts_out.append(Vector((cx + math.cos(a) * outer_r, 0.0, z_spring + math.sin(a) * outer_r)))
    pts_in.append(Vector((cx + inner_r, 0.0, z_base)))
    pts_out.append(Vector((cx + outer_r, 0.0, z_base)))

    y0 = y_front - depth_y * 0.5
    y1 = y_front + depth_y * 0.5
    n = len(pts_in)
    fi = [bm.verts.new(Vector((p.x, y0, p.z))) for p in pts_in]
    fo = [bm.verts.new(Vector((p.x, y0, p.z))) for p in pts_out]
    bi = [bm.verts.new(Vector((p.x, y1, p.z))) for p in pts_in]
    bo = [bm.verts.new(Vector((p.x, y1, p.z))) for p in pts_out]

    for i in range(n - 1):
        bm.faces.new((fi[i], fi[i + 1], fo[i + 1], fo[i]))  # front face
        bm.faces.new((bo[i], bo[i + 1], bi[i + 1], bi[i]))  # back face
        bm.faces.new((fo[i], fo[i + 1], bo[i + 1], bo[i]))  # outer rim
        bm.faces.new((bi[i], bi[i + 1], fi[i + 1], fi[i]))  # inner rim
    bm.faces.new((bi[0], fi[0], fo[0], bo[0]))
    bm.faces.new((fi[-1], bi[-1], bo[-1], fo[-1]))

    return finalize_bmesh(name, bm, col, mat, smooth=True, bevel_width=0.008, bevel_segments=1)


def _make_teardrop_flame(
    name: str,
    location: tuple[float, float, float],
    radius: float,
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    tilt_x: float = 0.0,
    tilt_y: float = 0.0,
    scale_y: float = 0.65,
) -> bpy.types.Object:
    """Stylized soft teardrop flame tongue rising from the coal bed."""
    prof = [
        (radius * 0.35, 0.000),
        (radius * 0.92, height * 0.18),
        (radius * 1.00, height * 0.36),
        (radius * 0.72, height * 0.62),
        (radius * 0.32, height * 0.85),
        (radius * 0.06, height * 1.00),
    ]
    obj = make_lathe_profile(
        name, prof, location, col, mat,
        segments=10, rotation=(tilt_x, tilt_y, 0.0), scale_xy=(1.0, scale_y),
    )
    return obj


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
    mat_brick_alt = make_pbr_material("Hearth_TerracottaDeep", srgb("#9F4E38"), roughness=0.84, coat_weight=0.0)
    mat_stone = make_pbr_material("Hearth_StoneMantle", srgb("#8B8E94"), roughness=0.80, coat_weight=0.0)
    mat_snow = make_pbr_material("Hearth_SnowCap", srgb("#F4F8FC"), roughness=0.85, coat_weight=0.0)
    mat_bark = make_pbr_material("Hearth_LogBark", srgb("#6E4B2E"), roughness=0.86, coat_weight=0.0)
    mat_wood_cut = make_pbr_material("Hearth_LogCut", srgb("#D6B485"), roughness=0.78, coat_weight=0.0)
    mat_iron = make_pbr_material("Hearth_DarkIron", srgb("#32373E"), metallic=0.35, roughness=0.72, coat_weight=0.0)
    mat_soot = make_pbr_material("Hearth_SootBlack", srgb("#221A18"), roughness=0.92, coat_weight=0.0)
    mat_char = make_pbr_material("Hearth_CharredLog", srgb("#352720"), roughness=0.90, coat_weight=0.0)
    mat_flame_outer = make_pbr_material(
        "Hearth_FlameOrange", srgb("#FF5A1F"), roughness=0.40, coat_weight=0.0,
        emission=srgb("#FF5A1F"), emission_strength=3.8,
    )
    mat_flame_inner = make_pbr_material(
        "Hearth_FlameGold", srgb("#FF9E2C"), roughness=0.35, coat_weight=0.0,
        emission=srgb("#FF9E2C"), emission_strength=4.5,
    )

    body_pv = (0.0, 0.0, 0.0)
    embers_pv = (0.0, -0.26, 0.72)
    cap_pv = (-0.04, 0.50, 2.295)

    cx = 0.0
    cy = 0.02
    chim_x = -0.04
    chim_y = 0.50

    parts: list[bpy.types.Object] = []

    # 1. Crisp beveled stone plinth slab & front apron (-Y)
    parts.append(make_beveled_box(
        "Hearth_BaseSlab", (1.42, 1.36, 0.16), (cx, 0.06, 0.08), col, mat_stone,
        bevel=0.026, segments=2,
    ))
    parts.append(make_beveled_box(
        "Hearth_FrontApron", (0.94, 0.24, 0.10), (cx, -0.60, 0.05), col, mat_stone,
        bevel=0.020, segments=2,
    ))

    # 2. Lower masonry walls around recessed firewood cubby (Z=0.16..0.54)
    parts.append(make_beveled_box(
        "Hearth_CubbyWall_L", (0.29, 0.94, 0.38), (-0.435, cy, 0.35), col, mat_brick,
        bevel=0.026, segments=2,
    ))
    parts.append(make_beveled_box(
        "Hearth_CubbyWall_R", (0.29, 0.94, 0.38), (0.435, cy, 0.35), col, mat_brick,
        bevel=0.026, segments=2,
    ))
    # Full-width sealed rear wall (eliminates ALL back corner gaps!)
    parts.append(make_beveled_box(
        "Hearth_SealedBack", (1.16, 0.36, 1.02), (cx, cy + 0.32, 0.67), col, mat_brick_alt,
        bevel=0.026, segments=2,
    ))
    # Dark soot interior back plate inside firewood cubby
    parts.append(make_beveled_box(
        "Hearth_CubbyBackDark", (0.59, 0.10, 0.36), (cx, cy + 0.12, 0.34), col, mat_soot,
        bevel=0.010, segments=1,
    ))

    # 3. Crisp architectural upper hearth walls flanking a REAL RECESSED firebox opening (Z=0.54..1.18)
    parts.append(make_beveled_box(
        "Hearth_UpperWall_L", (0.35, 0.94, 0.64), (-0.405, cy, 0.86), col, mat_brick,
        bevel=0.028, segments=2,
    ))
    parts.append(make_beveled_box(
        "Hearth_UpperWall_R", (0.35, 0.94, 0.64), (0.405, cy, 0.86), col, mat_brick,
        bevel=0.028, segments=2,
    ))
    # Solid lintel header spanning above firebox opening (Z=0.96..1.18)
    parts.append(make_beveled_box(
        "Hearth_UpperLintel", (0.56, 0.94, 0.24), (cx, cy, 1.06), col, mat_brick,
        bevel=0.026, segments=2,
    ))
    # Dark soot-black firebox interior chamber walls & floor (NO flat pale peach plug!)
    parts.append(make_beveled_box(
        "Firebox_Floor", (0.54, 0.54, 0.08), (cx, -0.18, 0.55), col, mat_soot,
        bevel=0.012, segments=1,
    ))
    parts.append(make_beveled_box(
        "Firebox_BackSoot", (0.54, 0.08, 0.46), (cx, -0.02, 0.78), col, mat_soot,
        bevel=0.010, segments=1,
    ))

    # Flush-seated dark iron arch surround around the real recessed opening
    parts.append(_make_rect_arch_surround(
        "Firebox_IronArch", cx, -0.455, 0.54, inner_r=0.215, outer_r=0.268,
        leg_h=0.22, depth_y=0.075, col=col, mat=mat_iron, segs=12,
    ))
    # Flush iron hearth sill bar at bottom of firebox opening
    parts.append(make_beveled_box(
        "Firebox_IronSill", (0.56, 0.11, 0.044), (cx, -0.465, 0.552), col, mat_iron,
        bevel=0.012, segments=2,
    ))

    # 4. Clean shallow staggered corner quoins (NO random protruding brick warts!)
    quoin_z_levels = (0.28, 0.46, 0.66, 0.84, 1.02)
    for i, qz in enumerate(quoin_z_levels):
        long_x = 0.15 if i % 2 == 0 else 0.11
        long_y = 0.11 if i % 2 == 0 else 0.15
        for sx in (-1.0, 1.0):
            # Front corners
            parts.append(make_beveled_box(
                f"Quoin_F_{sx:+.0f}_{i}", (long_x, long_y, 0.125),
                (sx * (0.58 - long_x * 0.42), -0.45 + long_y * 0.42 - 0.014, qz),
                col, mat_brick_alt, bevel=0.012, segments=1,
            ))
            # Rear corners
            parts.append(make_beveled_box(
                f"Quoin_B_{sx:+.0f}_{i}", (long_x, long_y, 0.125),
                (sx * (0.58 - long_x * 0.42), 0.50 - long_y * 0.42 + 0.014, qz),
                col, mat_brick_alt, bevel=0.012, segments=1,
            ))

    # 5. Stacked firewood logs inside recessed lower cubby
    log_coords = [
        (-0.18, -0.22, 0.225, 0.068),
        (-0.04, -0.22, 0.220, 0.062),
        (0.10, -0.22, 0.225, 0.066),
        (0.21, -0.22, 0.218, 0.056),
        (-0.11, -0.21, 0.338, 0.064),
        (0.03, -0.21, 0.334, 0.062),
        (0.15, -0.21, 0.330, 0.056),
        (-0.04, -0.20, 0.440, 0.058),
    ]
    for idx, (lx, ly, lz, lrad) in enumerate(log_coords):
        parts.extend(_make_firewood_log(f"Log_{idx}", lx, ly, lz, lrad, 0.46, col, mat_bark, mat_wood_cut))

    # 6. Crisp stone mantle cap + mantle-conforming rectangular pillowy snow blanket
    parts.append(make_beveled_box(
        "Hearth_StoneMantle", (1.30, 1.08, 0.12), (cx, cy, 1.24), col, mat_stone,
        bevel=0.024, segments=2,
    ))
    parts.append(_make_rect_snow_blanket(
        "Mantle_SnowBlanket", (1.32, 1.10, 0.115), (cx, cy, 1.305), col, mat_snow,
        overhang=0.036, droop=0.032, nx=12, ny=10,
    ))

    # 7. Crisp rectangular brick chimney embedded seamlessly into sealed back wall
    parts.append(make_beveled_box(
        "Chimney_Base", (0.50, 0.38, 1.14), (chim_x, chim_y - 0.02, 0.72), col, mat_brick_alt,
        bevel=0.024, segments=2,
    ))
    parts.append(make_beveled_box(
        "Chimney_Shaft", (0.44, 0.38, 0.90), (chim_x, chim_y, 1.71), col, mat_brick,
        bevel=0.024, segments=2,
    ))
    # Subtle stepped horizontal brick corbel trim band
    parts.append(make_beveled_box(
        "Chimney_Band", (0.49, 0.43, 0.07), (chim_x, chim_y, 1.98), col, mat_brick_alt,
        bevel=0.016, segments=2,
    ))
    # Flared rectangular brick crown cap
    parts.append(make_beveled_box(
        "Chimney_Crown", (0.52, 0.46, 0.095), (chim_x, chim_y, 2.18), col, mat_brick_alt,
        bevel=0.020, segments=2,
    ))
    # Organic draped pillowy snow collar conforming to rectangular crown
    parts.append(_make_rect_snow_blanket(
        "Chimney_SnowCollar", (0.52, 0.46, 0.075), (chim_x, chim_y, 2.225), col, mat_snow,
        overhang=0.026, droop=0.024, nx=10, ny=8,
    ))
    # Support posts holding pivoted Chimney_Cap cleanly above crown
    for sx in (-0.095, 0.095):
        parts.append(make_beveled_cylinder(
            f"Cap_Post_{sx:+.2f}", 0.014, 0.090, (chim_x + sx, chim_y, 2.268), col, mat_iron,
            segments=8, bevel=0.003, bevel_segments=1,
        ))

    # 8. Firebox_Embers: glowing coal bed, 3 crossed charred logs & layered teardrop flames
    ember_parts = [
        # Glowing coal bed seated inside recessed firebox
        make_sphere_sculpt(
            "Coal_Bed", 0.175, (cx, -0.25, 0.60), col, mat_flame_outer,
            scale=(1.15, 0.80, 0.28), segments=12, ring_count=6,
        ),
        make_sphere_sculpt(
            "Coal_Lump_L", 0.055, (-0.11, -0.28, 0.61), col, mat_flame_inner,
            scale=(1.1, 0.9, 0.65), segments=8, ring_count=5,
        ),
        make_sphere_sculpt(
            "Coal_Lump_R", 0.052, (0.10, -0.27, 0.61), col, mat_flame_inner,
            scale=(1.1, 0.9, 0.65), segments=8, ring_count=5,
        ),
        # 3 crossed charred logs resting on coal bed
        make_beveled_cylinder(
            "CharLog_1", 0.036, 0.34, (-0.03, -0.27, 0.635), col, mat_char,
            segments=9, bevel=0.008, bevel_segments=1,
            rotation=(math.radians(8.0), math.radians(66.0), math.radians(18.0)),
        ),
        make_beveled_cylinder(
            "CharLog_2", 0.034, 0.32, (0.04, -0.24, 0.642), col, mat_char,
            segments=9, bevel=0.008, bevel_segments=1,
            rotation=(math.radians(-6.0), math.radians(-62.0), math.radians(-16.0)),
        ),
        make_beveled_cylinder(
            "CharLog_3", 0.030, 0.26, (0.0, -0.30, 0.628), col, mat_char,
            segments=9, bevel=0.007, bevel_segments=1,
            rotation=(0.0, math.pi * 0.5, math.radians(4.0)),
        ),
        # Layered stylized teardrop flames (#FF5A1F outer -> #FF9E2C bright core)
        _make_teardrop_flame("Flame_Outer_C", (0.0, -0.25, 0.64), 0.092, 0.265, col, mat_flame_outer, tilt_x=0.05),
        _make_teardrop_flame("Flame_Outer_L", (-0.085, -0.26, 0.63), 0.068, 0.195, col, mat_flame_outer, tilt_y=-0.16),
        _make_teardrop_flame("Flame_Outer_R", (0.082, -0.26, 0.63), 0.065, 0.185, col, mat_flame_outer, tilt_y=0.18),
        _make_teardrop_flame("Flame_Inner_C", (0.0, -0.28, 0.645), 0.062, 0.185, col, mat_flame_inner, tilt_x=0.03),
        _make_teardrop_flame("Flame_Inner_L", (-0.065, -0.29, 0.635), 0.044, 0.128, col, mat_flame_inner, tilt_y=-0.10),
        _make_teardrop_flame("Flame_Inner_R", (0.060, -0.29, 0.635), 0.042, 0.122, col, mat_flame_inner, tilt_y=0.12),
    ]

    # 9. Chimney_Cap: pivoted rounded iron rain hood reaching ~2.38 m total height
    cap_profile = [
        (0.01, 0.000),
        (0.205, 0.000),
        (0.212, 0.018),
        (0.130, 0.056),
        (0.050, 0.082),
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

    # Guarantee exact grounding at Z=0
    bpy.context.view_layer.update()
    all_objs = [furnace_body, embers_obj, chimney_cap]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_objs for c in o.bound_box)
    furnace_body.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "unload_station.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build_asset()
