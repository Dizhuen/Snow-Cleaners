"""Cozy matte-clay winter cottage facade for Snow Cleaners North backdrop (Blender 5.3.1)."""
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
    finalize_bmesh,
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_extruded_profile_x,
    make_pbr_material,
    make_snow_pillow,
    srgb,
)


def make_pitched_roof_snow(
    name: str,
    width_x: float,
    y_front: float,
    y_ridge: float,
    y_back: float,
    z_eave: float,
    z_ridge: float,
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nx: int = 13,
    ny: int = 7,
    scallop_amp: float = 0.055,
) -> bpy.types.Object:
    """Closed watertight snow blanket spanning both front and rear pitched roof slopes."""
    bm = bmesh.new()
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        edge_x = 0.65 + 0.35 * (math.sin(u * math.pi) ** 0.35)
        scallop_f = scallop_amp * (0.5 + 0.5 * math.cos(u * math.pi * 6.0))
        scallop_b = scallop_amp * 0.7 * (0.5 + 0.5 * math.sin(u * math.pi * 5.0))
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            if v <= 0.5:
                t = v * 2.0
                y = y_front + (y_ridge - y_front) * t - scallop_f * (1.0 - t)
                z_base = z_eave + (z_ridge - z_eave) * t
            else:
                t = (v - 0.5) * 2.0
                y = y_ridge + (y_back - y_ridge) * t + scallop_b * t
                z_base = z_ridge + (z_eave - z_ridge) * t
            dome = 0.52 + 0.48 * (math.sin(v * math.pi) ** 0.4)
            h = thickness * dome * edge_x
            top_row.append(bm.verts.new(Vector((x, y, z_base + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base - 0.03))))
        top_grid.append(top_row)
        bot_grid.append(bot_row)

    for ix in range(nx - 1):
        for iy in range(ny - 1):
            bm.faces.new((top_grid[ix][iy], top_grid[ix + 1][iy], top_grid[ix + 1][iy + 1], top_grid[ix][iy + 1]))
            bm.faces.new((bot_grid[ix][iy], bot_grid[ix][iy + 1], bot_grid[ix + 1][iy + 1], bot_grid[ix + 1][iy]))
    for ix in range(nx - 1):
        bm.faces.new((bot_grid[ix][0], bot_grid[ix + 1][0], top_grid[ix + 1][0], top_grid[ix][0]))
        bm.faces.new((top_grid[ix][ny - 1], top_grid[ix + 1][ny - 1], bot_grid[ix + 1][ny - 1], bot_grid[ix][ny - 1]))
    for iy in range(ny - 1):
        bm.faces.new((bot_grid[0][iy], top_grid[0][iy], top_grid[0][iy + 1], bot_grid[0][iy + 1]))
        bm.faces.new((top_grid[nx - 1][iy], bot_grid[nx - 1][iy], bot_grid[nx - 1][iy + 1], top_grid[nx - 1][iy + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def add_recessed_window(
    parts: list[bpy.types.Object],
    prefix: str,
    cx: float,
    y_wall: float,
    cz: float,
    w: float,
    h: float,
    col: bpy.types.Collection,
    mat_frame: bpy.types.Material,
    mat_stone: bpy.types.Material,
    mat_glow: bpy.types.Material,
    mat_snow: bpy.types.Material,
) -> None:
    fw = 0.08
    # Outer cream frame
    parts.append(make_beveled_box(f"{prefix}_FrameL", (fw, 0.14, h), (cx - w * 0.5 + fw * 0.5, y_wall - 0.04, cz), col, mat_frame, bevel=0.012, segments=1))
    parts.append(make_beveled_box(f"{prefix}_FrameR", (fw, 0.14, h), (cx + w * 0.5 - fw * 0.5, y_wall - 0.04, cz), col, mat_frame, bevel=0.012, segments=1))
    parts.append(make_beveled_box(f"{prefix}_FrameT", (w, 0.14, fw), (cx, y_wall - 0.04, cz + h * 0.5 - fw * 0.5), col, mat_frame, bevel=0.012, segments=1))
    parts.append(make_beveled_box(f"{prefix}_FrameB", (w, 0.14, fw), (cx, y_wall - 0.04, cz - h * 0.5 + fw * 0.5), col, mat_frame, bevel=0.012, segments=1))
    # Glowing amber glass pane
    parts.append(make_beveled_box(f"{prefix}_Glass", (w - fw * 1.6, 0.04, h - fw * 1.6), (cx, y_wall - 0.01, cz), col, mat_glow, bevel=0.0))
    # Cross mullions
    parts.append(make_beveled_box(f"{prefix}_MulV", (0.04, 0.06, h - fw), (cx, y_wall - 0.045, cz), col, mat_frame, bevel=0.0))
    parts.append(make_beveled_box(f"{prefix}_MulH", (w - fw, 0.06, 0.04), (cx, y_wall - 0.045, cz), col, mat_frame, bevel=0.0))
    # Stone sill + snow cap
    parts.append(make_beveled_box(f"{prefix}_Sill", (w + 0.16, 0.22, 0.09), (cx, y_wall - 0.08, cz - h * 0.5 - 0.03), col, mat_stone, bevel=0.012, segments=1))
    parts.append(make_snow_pillow(f"{prefix}_SillSnow", (w + 0.12, 0.18, 0.09), (cx, y_wall - 0.10, cz - h * 0.5 + 0.04), col, mat_snow, segments=10, ring_count=5))


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_brick = make_pbr_material("Cottage_Brick", srgb("#AD634E"), roughness=0.86)
    mat_stone = make_pbr_material("Cottage_Stone", srgb("#D4C7B4"), roughness=0.82)
    mat_plaster = make_pbr_material("Cottage_Plaster", srgb("#EADBC2"), roughness=0.84)
    mat_timber = make_pbr_material("Cottage_Timber", srgb("#725138"), roughness=0.80)
    mat_roof = make_pbr_material("Cottage_Roof", srgb("#6B4E42"), roughness=0.82)
    mat_frame = make_pbr_material("Cottage_WinFrame", srgb("#F2E8D5"), roughness=0.76)
    mat_glow = make_pbr_material(
        "Cottage_WindowGlow",
        (1.0, 0.62, 0.16),
        roughness=0.32,
        emission=(1.0, 0.62, 0.16),
        emission_strength=2.2,
    )
    mat_snow = make_pbr_material("Cottage_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []
    y_wall = -1.43

    # 1. Stone foundation plinth + corner quoins
    parts.append(make_beveled_box("Plinth", (8.60, 3.00, 0.60), (0.0, 0.0, 0.30), col, mat_stone, bevel=0.025, segments=1))
    for sx in (-4.24, 4.24):
        for sy in (-1.45, 1.45):
            parts.append(make_beveled_box(f"Quoin_{sx}_{sy}", (0.22, 0.22, 2.20), (sx, sy, 1.70), col, mat_stone, bevel=0.015, segments=1))

    # 2. Lower warm brick floor
    parts.append(make_beveled_box("LowerBrick", (8.40, 2.86, 2.15), (0.0, 0.0, 1.675), col, mat_brick, bevel=0.02, segments=1))
    # Stone belt course between floors
    parts.append(make_beveled_box("BeltCourse", (8.58, 3.02, 0.14), (0.0, 0.0, 2.76), col, mat_stone, bevel=0.015, segments=1))

    # 3. Upper cream plaster gable body (extruded along X so closed watertight)
    gable_prof = [
        (-1.43, 2.82),
        (-1.43, 3.62),
        (0.0, 4.88),
        (1.43, 3.62),
        (1.43, 2.82),
    ]
    parts.append(make_extruded_profile_x("UpperGable", gable_prof, 8.40, col, mat_plaster, bevel=0.015, bevel_segments=1, smooth=False))

    # Half-timber framing beams on front face
    for tx in (-4.05, -2.05, 0.0, 2.05, 4.05):
        parts.append(make_beveled_box(f"TimberV_{tx}", (0.14, 0.10, 0.84), (tx, y_wall - 0.02, 3.24), col, mat_timber, bevel=0.01, segments=1))
    parts.append(make_beveled_box("TimberH_Low", (8.44, 0.11, 0.13), (0.0, y_wall - 0.02, 2.88), col, mat_timber, bevel=0.01, segments=1))
    parts.append(make_beveled_box("TimberH_Top", (8.44, 0.11, 0.13), (0.0, y_wall - 0.02, 3.60), col, mat_timber, bevel=0.01, segments=1))

    # 4. Recessed glowing windows (3 lower, 2 upper)
    for idx, wx in enumerate((-3.05, 0.0, 3.05)):
        add_recessed_window(parts, f"WinLow_{idx}", wx, y_wall, 1.62, 1.18, 1.14, col, mat_frame, mat_stone, mat_glow, mat_snow)
    for idx, wx in enumerate((-1.85, 1.85)):
        add_recessed_window(parts, f"WinUp_{idx}", wx, y_wall, 3.24, 1.04, 0.80, col, mat_frame, mat_stone, mat_glow, mat_snow)

    # 5. Pitched roof slabs + ridge beam + scalloped snow blanket
    roof_prof = [
        (-1.76, 3.44),
        (0.0, 5.02),
        (1.76, 3.44),
        (1.76, 3.28),
        (0.0, 4.86),
        (-1.76, 3.28),
    ]
    parts.append(make_extruded_profile_x("RoofShell", roof_prof, 8.96, col, mat_roof, bevel=0.018, bevel_segments=1, smooth=False))
    parts.append(make_beveled_box("RidgeBeam", (9.02, 0.22, 0.18), (0.0, 0.0, 5.04), col, mat_timber, bevel=0.015, segments=1))
    parts.append(
        make_pitched_roof_snow(
            "RoofSnow",
            width_x=9.00,
            y_front=-1.75,
            y_ridge=0.0,
            y_back=1.75,
            z_eave=3.45,
            z_ridge=5.04,
            thickness=0.22,
            col=col,
            mat=mat_snow,
            nx=13,
            ny=7,
            scallop_amp=0.055,
        )
    )

    # 6. Brick chimney with stone crown and snow cap
    parts.append(make_beveled_box("ChimneyShaft", (0.76, 0.76, 1.40), (2.85, 0.55, 4.65), col, mat_brick, bevel=0.02, segments=1, taper_top=(0.94, 0.94)))
    parts.append(make_beveled_box("ChimneyCrown", (0.88, 0.88, 0.14), (2.85, 0.55, 5.36), col, mat_stone, bevel=0.016, segments=1))
    parts.append(make_snow_pillow("ChimneySnow", (0.82, 0.82, 0.16), (2.85, 0.55, 5.45), col, mat_snow, segments=12, ring_count=6))

    merged = join_mesh_objects(parts, "winter_cottage_facade")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "winter_cottage_facade.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
