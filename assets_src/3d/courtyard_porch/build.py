"""High-craft stylized cozy winter courtyard porch for Snow Cleaners (Blender 5.3.1)."""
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
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
)


def make_roof_snow_blanket(
    name: str,
    x_half: float,
    y_front: float,
    y_back: float,
    z_front: float,
    z_back: float,
    thickness: float,
    col,
    mat,
) -> bpy.types.Object:
    """Single continuous sculpted quad-grid roof snow blanket with overhanging eave lip."""
    bm = bmesh.new()
    nx, ny = 22, 10
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -x_half + 2.0 * x_half * u
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)  # 0 = front eave (-Y), 1 = back ridge (+Y)
            y = y_front + (y_back - y_front) * v
            z_roof = z_front + (z_back - z_front) * v
            wave = 0.024 * math.sin(u * math.pi * 4.0 + 0.5) * math.sin(v * math.pi)
            edge_x = 0.72 + 0.28 * (math.sin(u * math.pi) ** 0.35)
            lip_drop = -0.042 if iy == 0 else (-0.015 if iy == 1 else 0.0)
            h = thickness * edge_x * (0.85 + 0.25 * math.sin(v * math.pi)) + wave
            top_row.append(bm.verts.new(Vector((x, y, z_roof + h + (lip_drop * 0.3)))))
            bot_row.append(bm.verts.new(Vector((x, y, z_roof - 0.010 + lip_drop))))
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

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_stone = make_pbr_material("Porch_Granite", (0.36, 0.39, 0.44), roughness=0.66)
    mat_plaster = make_pbr_material("Porch_Plaster", (0.82, 0.76, 0.64), roughness=0.72)
    mat_timber = make_pbr_material("Porch_Timber", (0.26, 0.145, 0.075), roughness=0.56)
    mat_walnut = make_pbr_material("Porch_WalnutDoor", (0.38, 0.19, 0.085), roughness=0.44)
    mat_slate = make_pbr_material("Porch_SlateRoof", (0.16, 0.19, 0.24), roughness=0.54)
    mat_iron = make_pbr_material("Porch_WroughtIron", (0.06, 0.07, 0.085), metallic=0.84, roughness=0.38)
    mat_brass = make_pbr_material("Porch_Brass", (0.80, 0.60, 0.20), metallic=0.90, roughness=0.22)
    mat_glass = make_pbr_material(
        "Porch_WarmWindow",
        (1.0, 0.52, 0.06),
        roughness=0.14,
        coat_weight=0.6,
        emission=(1.0, 0.38, 0.03),
        emission_strength=1.80,
    )
    mat_snow = make_pbr_material("Porch_Snow", (0.89, 0.94, 0.99), roughness=0.58, coat_weight=0.14)

    parts: list[bpy.types.Object] = []

    # Porch faces -Y (front = -Y, back wall = +Y)
    # 1. Heavy beveled granite platform + deep bold front entry step
    parts.append(make_beveled_box("PorchDeck", (3.52, 1.32, 0.24), (0.0, 0.10, 0.12), col, mat_stone, bevel=0.022, segments=2))
    parts.append(make_beveled_box("FrontStep", (1.72, 0.46, 0.14), (0.0, -0.60, 0.07), col, mat_stone, bevel=0.018, segments=2))

    # 2. Solid cream plaster back wall extended flush to roof ridge (Z=0.22..2.50)
    parts.append(make_beveled_box("BackWall", (3.28, 0.24, 2.28), (0.0, 0.63, 1.36), col, mat_plaster, bevel=0.014, segments=2))
    # Stone wainscot base slightly proud on front, cleanly recessed inside rear pilasters (no coplanar overlap)
    parts.append(make_beveled_box("WallWainscot", (3.00, 0.28, 0.40), (0.0, 0.62, 0.42), col, mat_stone, bevel=0.014, segments=2))

    # 3. Flat-beveled timber corner pilasters & front columns + side timber frieze beams (0 side gaps, 0 overlaps)
    for sx in (-1.58, 1.58):
        # Back corner pilaster proud of both wall & wainscot
        parts.append(make_beveled_box(f"BackPilaster_{sx}", (0.20, 0.33, 2.30), (sx, 0.62, 1.38), col, mat_timber, bevel=0.014, smooth=False))
        # Front porch timber post on granite plinth
        parts.append(make_beveled_box(f"PostPlinth_{sx}", (0.24, 0.24, 0.26), (sx, -0.44, 0.36), col, mat_stone, bevel=0.016, smooth=False))
        parts.append(make_beveled_box(f"FrontPost_{sx}", (0.16, 0.16, 1.60), (sx, -0.44, 1.27), col, mat_timber, bevel=0.014, smooth=False))
        # Side timber frieze beam spanning front post to back pilaster cleanly under roof deck
        parts.append(make_beveled_box(f"SideFrieze_{sx}", (0.14, 1.12, 0.16), (sx, 0.09, 2.06), col, mat_timber, bevel=0.012, smooth=False))
        # Side wooden railing between front post and back wall
        parts.append(make_beveled_box(f"SideRailTop_{sx}", (0.09, 0.96, 0.075), (sx, 0.08, 0.92), col, mat_timber, bevel=0.010, smooth=False))
        for by in (-0.20, 0.06, 0.32):
            parts.append(make_beveled_box(f"Baluster_{sx}_{by}", (0.065, 0.065, 0.64), (sx, by, 0.58), col, mat_timber, bevel=0.008, smooth=False))

    # Front header lintel beam
    parts.append(make_beveled_box("FrontHeader", (3.36, 0.17, 0.18), (0.0, -0.44, 2.04), col, mat_timber, bevel=0.012, smooth=False))

    # 4. Paneled walnut door with crisp un-occluded frame, recessed panels, brass kickplate/knob, and glowing 4-pane window
    # Outer dark timber casing (front face at y = 0.42)
    parts.append(make_beveled_box("DoorFrameL", (0.12, 0.16, 2.02), (-0.57, 0.49, 1.24), col, mat_timber, bevel=0.012, smooth=False))
    parts.append(make_beveled_box("DoorFrameR", (0.12, 0.16, 2.02), (0.57, 0.49, 1.24), col, mat_timber, bevel=0.012, smooth=False))
    parts.append(make_beveled_box("DoorFrameTop", (1.28, 0.17, 0.13), (0.0, 0.485, 2.19), col, mat_timber, bevel=0.012, smooth=False))
    # Main walnut door leaf recessed slightly behind frame (front face at y = 0.47)
    parts.append(make_beveled_box("DoorLeaf", (1.02, 0.08, 1.92), (0.0, 0.51, 1.20), col, mat_walnut, bevel=0.010, smooth=False))
    # Lower raised/framed decorative panels proud of door leaf (front face at y = 0.448)
    for px in (-0.23, 0.23):
        parts.append(make_beveled_box(f"DoorPanel_{px}", (0.34, 0.036, 0.54), (px, 0.466, 0.78), col, mat_timber, bevel=0.008, smooth=False))
    # Brass kickplate & door knob clearly proud of door leaf
    parts.append(make_beveled_box("Kickplate", (0.94, 0.028, 0.19), (0.0, 0.462, 0.34), col, mat_brass, bevel=0.005, smooth=False))
    parts.append(make_sphere_sculpt("DoorKnob", 0.048, (0.37, 0.425, 1.08), col, mat_brass, segments=14, ring_count=10))
    # Warm glowing 4-pane upper door window (proud of door leaf, recessed inside crisp mullions)
    parts.append(make_beveled_box("DoorGlass", (0.68, 0.036, 0.64), (0.0, 0.462, 1.62), col, mat_glass, bevel=0.006, smooth=False))
    parts.append(make_beveled_box("WindowRimL", (0.045, 0.055, 0.68), (-0.35, 0.452, 1.62), col, mat_timber, bevel=0.005, smooth=False))
    parts.append(make_beveled_box("WindowRimR", (0.045, 0.055, 0.68), (0.35, 0.452, 1.62), col, mat_timber, bevel=0.005, smooth=False))
    parts.append(make_beveled_box("WindowRimT", (0.74, 0.055, 0.045), (0.0, 0.452, 1.95), col, mat_timber, bevel=0.005, smooth=False))
    parts.append(make_beveled_box("WindowRimB", (0.74, 0.055, 0.045), (0.0, 0.452, 1.29), col, mat_timber, bevel=0.005, smooth=False))
    parts.append(make_beveled_box("MullionV", (0.042, 0.052, 0.66), (0.0, 0.448, 1.62), col, mat_timber, bevel=0.005, smooth=False))
    parts.append(make_beveled_box("MullionH", (0.70, 0.052, 0.042), (0.0, 0.448, 1.62), col, mat_timber, bevel=0.005, smooth=False))

    # 5. Flanking solid wrought-iron wall sconces with warm glowing lanterns
    for sx in (-0.98, 0.98):
        parts.append(make_beveled_box(f"SconcePlate_{sx}", (0.11, 0.04, 0.22), (sx, 0.49, 1.64), col, mat_iron, bevel=0.006))
        arm_pts = [(sx, 0.48, 1.64), (sx, 0.36, 1.66), (sx, 0.30, 1.60)]
        parts.append(make_swept_tube(f"SconceArm_{sx}", arm_pts, 0.016, col, mat_iron, segments=10))
        parts.append(make_beveled_cylinder(f"SconceGlass_{sx}", 0.075, 0.17, (sx, 0.30, 1.50), col, mat_glass, radius_top=0.088, segments=6, bevel=0.005, smooth=False))
        parts.append(make_beveled_cylinder(f"SconceCap_{sx}", 0.11, 0.075, (sx, 0.30, 1.62), col, mat_iron, radius_top=0.025, segments=6, bevel=0.005, smooth=False))

    # 6. Pitched roof with POSITIVE +14 deg X-rotation (slopes DOWN toward -Y front eave, matching snow blanket!)
    roof_angle = math.radians(14.0)
    tan_r = math.tan(roof_angle)
    y_center_roof = 0.06
    z_center_roof = 2.30
    parts.append(make_beveled_box("RoofDeck", (3.58, 1.54, 0.11), (0.0, y_center_roof, z_center_roof), col, mat_timber, bevel=0.012, rotation=(roof_angle, 0.0, 0.0), smooth=False))
    # 3 stepped slate shingle courses cleanly aligned to +14 deg pitch
    for ci, cy in enumerate([-0.42, 0.04, 0.50]):
        cz = z_center_roof + (cy - y_center_roof) * tan_r + 0.065
        parts.append(make_beveled_box(f"SlateCourse_{ci}", (3.56, 0.52, 0.055), (0.0, cy, cz), col, mat_slate, bevel=0.008, rotation=(roof_angle, 0.0, 0.0), smooth=False))
    # Timber bargeboards aligned to the EXACT same +14 deg pitch, sitting cleanly along left/right edges
    for sx in (-1.77, 1.77):
        parts.append(make_beveled_box(f"Bargeboard_{sx}", (0.08, 1.58, 0.15), (sx, y_center_roof, z_center_roof - 0.01), col, mat_timber, bevel=0.010, rotation=(roof_angle, 0.0, 0.0), smooth=False))

    # 7. Single continuous sculpted roof snow blanket resting cleanly ABOVE the slate shingles
    y_f, y_b = -0.72, 0.80
    z_f = z_center_roof + (y_f - y_center_roof) * tan_r + 0.095
    z_b = z_center_roof + (y_b - y_center_roof) * tan_r + 0.095
    parts.append(make_roof_snow_blanket("RoofSnowBlanket", 1.76, y_f, y_b, z_f, z_b, 0.110, col, mat_snow))

    merged = join_mesh_objects(parts, "courtyard_porch")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "courtyard_porch.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
