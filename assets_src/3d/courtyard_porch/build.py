"""Cozy matte-clay 2-story courtyard apartment facade & stone porch (Blender 5.3.1)."""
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
    make_beveled_cylinder,
    make_extruded_profile_x,
    make_pbr_material,
    make_sphere_sculpt,
)


def _srgb(hex_str: str) -> tuple[float, float, float]:
    h = hex_str.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i : i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2])


def make_scalloped_snow_blanket(
    name: str,
    width_x: float,
    y_front: float,
    y_back: float,
    z_front: float,
    z_back: float,
    thickness: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nx: int = 15,
    ny: int = 5,
    scallop_amp: float = 0.045,
) -> bpy.types.Object:
    """Pillowy sloped snow blanket with gently scalloped front overhanging lip."""
    bm = bmesh.new()
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        edge_x = math.sin(u * math.pi) ** 0.35
        scallop = scallop_amp * (0.5 + 0.5 * math.cos(u * math.pi * 6.0))
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            y = y_front + (y_back - y_front) * v - (scallop * (1.0 - v))
            z_base = z_front + (z_back - z_front) * v
            dome_y = math.sin(v * math.pi) ** 0.38
            h = thickness * (0.45 + 0.55 * dome_y) * (0.55 + 0.45 * edge_x)
            top_row.append(bm.verts.new(Vector((x, y, z_base + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base - 0.025))))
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


def make_full_pitched_roof_snow(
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
    nx: int = 15,
    ny: int = 7,
    scallop_amp: float = 0.045,
) -> bpy.types.Object:
    """Full-depth pitched roof snow blanket covering both front and rear slopes with soft rounded lips."""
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
                y = (y_front - scallop_f * (1.0 - t)) + (y_ridge - y_front) * t
                z_base = z_eave + (z_ridge - z_eave) * t
            else:
                t = (v - 0.5) * 2.0
                y = y_ridge + ((y_back + scallop_b * t) - y_ridge) * t
                z_base = z_ridge + (z_eave - z_ridge) * t
            dome_y = math.sin(v * math.pi) ** 0.35
            h = thickness * (0.52 + 0.48 * dome_y) * edge_x
            top_row.append(bm.verts.new(Vector((x, y, z_base + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base - 0.025))))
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


def add_window(
    parts: list[bpy.types.Object],
    prefix: str,
    cx: float,
    y_face: float,
    cz: float,
    w: float,
    h: float,
    col: bpy.types.Collection,
    mat_frame: bpy.types.Material,
    mat_stone: bpy.types.Material,
    mat_glow: bpy.types.Material,
    mat_snow: bpy.types.Material,
) -> None:
    """Recessed multi-pane cozy window with golden amber interior glow and snow sill."""
    parts.append(make_beveled_box(
        f"{prefix}_Glow", (w - 0.10, 0.05, h - 0.10), (cx, y_face + 0.015, cz),
        col, mat_glow, bevel=0.0,
    ))
    t = 0.075
    d = 0.10
    parts.append(make_beveled_box(f"{prefix}_Top", (w + 0.06, d, t), (cx, y_face - 0.015, cz + h * 0.5), col, mat_frame, bevel=0.01, segments=1))
    parts.append(make_beveled_box(f"{prefix}_Bot", (w + 0.06, d, t), (cx, y_face - 0.015, cz - h * 0.5), col, mat_frame, bevel=0.01, segments=1))
    parts.append(make_beveled_box(f"{prefix}_L", (t, d, h), (cx - w * 0.5, y_face - 0.015, cz), col, mat_frame, bevel=0.01, segments=1))
    parts.append(make_beveled_box(f"{prefix}_R", (t, d, h), (cx + w * 0.5, y_face - 0.015, cz), col, mat_frame, bevel=0.01, segments=1))
    parts.append(make_beveled_box(f"{prefix}_MulV", (0.045, 0.06, h - 0.08), (cx, y_face - 0.018, cz), col, mat_frame, bevel=0.0))
    parts.append(make_beveled_box(f"{prefix}_MulH", (w - 0.08, 0.06, 0.045), (cx, y_face - 0.018, cz + 0.04), col, mat_frame, bevel=0.0))
    parts.append(make_beveled_box(f"{prefix}_Sill", (w + 0.24, 0.20, 0.095), (cx, y_face - 0.065, cz - h * 0.5 - 0.06), col, mat_stone, bevel=0.015, segments=1))
    parts.append(make_sphere_sculpt(
        f"{prefix}_SillSnow", 0.5, (cx, y_face - 0.085, cz - h * 0.5 - 0.005),
        col, mat_snow, scale=(w + 0.14, 0.16, 0.095), segments=10, ring_count=6,
    ))


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_brick = make_pbr_material("Facade_Brick", (0.4179, 0.1248, 0.0762), roughness=0.86)
    mat_stone = make_pbr_material("Facade_Stone", (0.6584, 0.5711, 0.4564), roughness=0.82)
    mat_plaster = make_pbr_material("Facade_Plaster", (0.8228, 0.7084, 0.5395), roughness=0.84)
    mat_roof = make_pbr_material("Facade_Roof", _srgb("#6B4E42"), roughness=0.82)
    mat_wood = make_pbr_material("Facade_DoorWood", (0.3278, 0.1812, 0.0865), roughness=0.78)
    mat_wood_dark = make_pbr_material("Facade_DoorTrim", _srgb("#725138"), roughness=0.80)
    mat_frame = make_pbr_material("Facade_WinFrame", _srgb("#F2E8D5"), roughness=0.76)
    mat_brass = make_pbr_material("Facade_Brass", _srgb("#D8B058"), metallic=0.82, roughness=0.30)
    mat_glow = make_pbr_material(
        "Facade_WindowGlow", (1.0, 0.62, 0.16),
        roughness=0.32, emission=(1.0, 0.62, 0.16), emission_strength=2.2,
    )
    mat_snow = make_pbr_material("Facade_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    y_wall = -0.10
    y_wall_center = 0.375
    wall_depth = 0.95
    wall_w = 5.88

    # 1. Ground stone plinth
    parts.append(make_beveled_box("Plinth", (wall_w + 0.12, wall_depth + 0.08, 0.36), (0.0, y_wall_center, 0.18), col, mat_stone, bevel=0.02, segments=1))

    # 2. Lower story: terracotta brick (#AD634E)
    parts.append(make_beveled_box("LowerBrick", (wall_w, wall_depth, 2.28), (0.0, y_wall_center, 1.50), col, mat_brick, bevel=0.02, segments=1))

    # Corner quoins on lower floor (#D4C7B4)
    for side in (-1.0, 1.0):
        qx = side * (wall_w * 0.5 - 0.11)
        for qi in range(4):
            qw = 0.36 if qi % 2 == 0 else 0.24
            qz = 0.62 + qi * 0.54
            parts.append(make_beveled_box(
                f"Quoin_{side}_{qi}", (qw, wall_depth + 0.07, 0.38),
                (qx - side * (0.05 if qi % 2 == 0 else 0.0), y_wall_center - 0.015, qz),
                col, mat_stone, bevel=0.018, segments=1,
            ))

    # 3. Belt course stone ledge + snow ledge between stories
    parts.append(make_beveled_box("BeltCourse", (wall_w + 0.24, wall_depth + 0.18, 0.18), (0.0, y_wall_center - 0.05, 2.66), col, mat_stone, bevel=0.02, segments=1))
    parts.append(make_scalloped_snow_blanket(
        "BeltSnow", wall_w + 0.18, y_wall - 0.15, y_wall + 0.05, 2.74, 2.76, 0.072, col, mat_snow, nx=13, ny=4, scallop_amp=0.025,
    ))

    # 4. Upper story: warm cream plaster (#EADBC2)
    parts.append(make_beveled_box("UpperPlaster", (wall_w, wall_depth, 1.98), (0.0, y_wall_center, 3.74), col, mat_plaster, bevel=0.02, segments=1))

    # 5. Roof cornice & pitched roof cap with FULL-DEPTH snow blanket (front + rear slopes)
    parts.append(make_beveled_box("RoofCornice", (wall_w + 0.34, wall_depth + 0.26, 0.16), (0.0, y_wall_center - 0.06, 4.76), col, mat_stone, bevel=0.02, segments=1))
    roof_y_front = y_wall - 0.24
    roof_y_ridge = y_wall + 0.45
    roof_y_back = y_wall + wall_depth + 0.10
    roof_prof = [
        (roof_y_front, 4.82),
        (roof_y_ridge, 5.18),
        (roof_y_back, 4.82),
    ]
    parts.append(make_extruded_profile_x("RoofSlab", roof_prof, wall_w + 0.40, col, mat_roof, bevel=0.02, bevel_segments=1, smooth=False))
    parts.append(make_full_pitched_roof_snow(
        "RoofSnow", wall_w + 0.46, roof_y_front - 0.03, roof_y_ridge, roof_y_back + 0.03,
        4.83, 5.19, 0.12, col, mat_snow, nx=15, ny=7, scallop_amp=0.048,
    ))

    # 6. Cozy Entryway & Stone Porch
    px = -0.95
    parts.append(make_beveled_box("PorchDeck", (2.30, 0.56, 0.34), (px, y_wall - 0.26, 0.17), col, mat_stone, bevel=0.02, segments=1))
    parts.append(make_beveled_box("PorchStep1", (2.06, 0.22, 0.22), (px, y_wall - 0.62, 0.11), col, mat_stone, bevel=0.018, segments=1))
    parts.append(make_beveled_box("PorchStep2", (1.88, 0.22, 0.11), (px, y_wall - 0.82, 0.055), col, mat_stone, bevel=0.016, segments=1))

    # Recessed framed paneled wooden front door + upper warm glass + mullions + threshold
    parts.append(make_beveled_box("DoorOuterFrameL", (0.12, 0.14, 2.02), (px - 0.58, y_wall - 0.03, 1.35), col, mat_stone, bevel=0.015, segments=1))
    parts.append(make_beveled_box("DoorOuterFrameR", (0.12, 0.14, 2.02), (px + 0.58, y_wall - 0.03, 1.35), col, mat_stone, bevel=0.015, segments=1))
    parts.append(make_beveled_box("DoorHeader", (1.32, 0.16, 0.14), (px, y_wall - 0.04, 2.34), col, mat_stone, bevel=0.018, segments=1))
    parts.append(make_beveled_box("DoorThreshold", (1.28, 0.20, 0.06), (px, y_wall - 0.06, 0.37), col, mat_stone, bevel=0.012, segments=1))
    parts.append(make_beveled_box("DoorLeaf", (1.06, 0.08, 1.90), (px, y_wall + 0.01, 1.32), col, mat_wood, bevel=0.012, segments=1))
    # Two lower beveled decorative door panels
    for side_p in (-0.24, 0.24):
        parts.append(make_beveled_box(
            f"DoorPanel_{side_p}", (0.36, 0.04, 0.58), (px + side_p, y_wall - 0.025, 0.84),
            col, mat_wood_dark, bevel=0.012, segments=1,
        ))
    # Upper warm amber glass pane with frame & cross mullions
    parts.append(make_beveled_box("DoorGlass", (0.64, 0.04, 0.56), (px, y_wall - 0.015, 1.72), col, mat_glow, bevel=0.0))
    parts.append(make_beveled_box("DoorGlassMulV", (0.04, 0.055, 0.58), (px, y_wall - 0.03, 1.72), col, mat_frame, bevel=0.0))
    parts.append(make_beveled_box("DoorGlassMulH", (0.66, 0.055, 0.04), (px, y_wall - 0.03, 1.72), col, mat_frame, bevel=0.0))
    parts.append(make_sphere_sculpt("DoorKnob", 0.045, (px + 0.38, y_wall - 0.065, 1.18), col, mat_brass, segments=8, ring_count=6))

    # Two stout chamfered porch columns
    for side in (-1.0, 1.0):
        cx = px + side * 0.96
        cy = y_wall - 0.42
        parts.append(make_beveled_box(f"ColBase_{side}", (0.28, 0.28, 0.16), (cx, cy, 0.42), col, mat_stone, bevel=0.015, segments=1))
        parts.append(make_beveled_cylinder(f"ColShaft_{side}", 0.095, 1.82, (cx, cy, 1.41), col, mat_stone, radius_top=0.085, segments=10, bevel=0.01, bevel_segments=1))
        parts.append(make_beveled_box(f"ColCap_{side}", (0.28, 0.28, 0.12), (cx, cy, 2.36), col, mat_stone, bevel=0.015, segments=1))

    # Pitched entryway awning + plush scalloped snow blanket
    awning_prof = [
        (y_wall - 0.72, 2.38),
        (y_wall + 0.04, 2.68),
        (y_wall + 0.04, 2.54),
        (y_wall - 0.72, 2.28),
    ]
    parts.append(make_extruded_profile_x("PorchAwning", awning_prof, 2.50, col, mat_roof, center_x=px, bevel=0.015, bevel_segments=1, smooth=False))
    snow_awning = make_scalloped_snow_blanket(
        "PorchAwningSnow", 2.56, y_wall - 0.74, y_wall + 0.02, 2.38, 2.68, 0.11, col, mat_snow, nx=13, ny=5, scallop_amp=0.045,
    )
    snow_awning.location.x += px
    parts.append(snow_awning)

    # 7. Warm amber multi-pane windows (1 lower right, 2 upper left/right)
    add_window(parts, "WinLowR", 1.55, y_wall, 1.52, 1.24, 1.18, col, mat_frame, mat_stone, mat_glow, mat_snow)
    add_window(parts, "WinUpL", -1.45, y_wall, 3.70, 1.22, 1.16, col, mat_frame, mat_stone, mat_glow, mat_snow)
    add_window(parts, "WinUpR", 1.50, y_wall, 3.70, 1.22, 1.16, col, mat_frame, mat_stone, mat_glow, mat_snow)

    merged = join_mesh_objects(parts, "courtyard_porch")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "courtyard_porch.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
