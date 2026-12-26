"""High-craft stylized snow-dusted compact hatchback/SUV for Snow Cleaners (Blender 5.3.1)."""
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
    make_swept_tube,
)


def make_car_snow_blanket(
    name: str,
    x_min: float,
    x_max: float,
    y_half: float,
    z_start: float,
    z_end: float,
    thickness: float,
    col,
    mat,
) -> bpy.types.Object:
    """Continuous fitted quad-grid snow blanket for car roof or hood."""
    bm = bmesh.new()
    nx, ny = 12, 8
    top_grid = []
    bot_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = x_min + (x_max - x_min) * u
        z_base = z_start + (z_end - z_start) * u
        fade_x = math.sin(u * math.pi) ** 0.42
        top_row = []
        bot_row = []
        for iy in range(ny):
            v = iy / (ny - 1)
            y = (v - 0.5) * 2.0 * y_half
            fade_y = math.sin(v * math.pi) ** 0.42
            crown = 0.020 * math.sin(v * math.pi)
            wave = 0.012 * math.sin(u * math.pi * 2.5 + 0.6) * fade_y
            h = max(0.010, thickness * fade_x * fade_y + wave)
            top_row.append(bm.verts.new(Vector((x, y, z_base + crown + h))))
            bot_row.append(bm.verts.new(Vector((x, y, z_base + crown - 0.012))))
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


def make_fender_arch(name: str, cx: float, cy: float, cz: float, radius: float, tube_r: float, col, mat) -> bpy.types.Object:
    """Curved dark graphite fender arch flare framing a wheel well proudly."""
    pts = []
    for i in range(11):
        ang = math.radians(-10.0 + 200.0 * i / 10.0)
        pts.append((cx + math.cos(ang) * radius, cy, cz + math.sin(ang) * radius))
    return make_swept_tube(name, pts, tube_r, col, mat, segments=10, cap_ends=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_paint = make_pbr_material("Car_CobaltPaint", (0.06, 0.24, 0.64), metallic=0.35, roughness=0.24, coat_weight=0.75, coat_roughness=0.10)
    mat_trim = make_pbr_material("Car_GraphiteTrim", (0.075, 0.085, 0.105), metallic=0.15, roughness=0.52)
    mat_glass = make_pbr_material("Car_TintedGlass", (0.04, 0.07, 0.12), metallic=0.10, roughness=0.10, coat_weight=0.85, coat_roughness=0.06)
    mat_chrome = make_pbr_material("Car_Chrome", (0.78, 0.82, 0.86), metallic=0.92, roughness=0.18)
    mat_tire = make_pbr_material("Car_TireRubber", (0.045, 0.048, 0.055), roughness=0.78)
    mat_headlight = make_pbr_material(
        "Car_Headlight",
        (1.0, 0.82, 0.42),
        roughness=0.10,
        coat_weight=0.8,
        emission=(1.0, 0.72, 0.28),
        emission_strength=1.55,
    )
    mat_taillight = make_pbr_material(
        "Car_TaillightRed",
        (0.88, 0.06, 0.05),
        roughness=0.14,
        coat_weight=0.7,
        emission=(0.95, 0.08, 0.05),
        emission_strength=1.35,
    )
    mat_amber = make_pbr_material(
        "Car_AmberSignal",
        (0.95, 0.45, 0.04),
        roughness=0.16,
        coat_weight=0.6,
        emission=(1.0, 0.42, 0.03),
        emission_strength=1.20,
    )
    mat_snow = make_pbr_material("Car_Snow", (0.89, 0.94, 0.99), roughness=0.60, coat_weight=0.14)

    parts: list[bpy.types.Object] = []

    # Car oriented along X (+X = front, -X = rear), matching spec [2.9, 1.5, 1.5]
    # 1. Lower chassis & dark rocker skirt
    parts.append(make_beveled_box("ChassisBase", (2.68, 1.38, 0.20), (0.0, 0.0, 0.34), col, mat_trim, bevel=0.035, segments=2))

    # 2. Main sculpted cobalt-blue lower body (hood + doors + rear)
    parts.append(make_beveled_box("BodyMain", (2.78, 1.44, 0.46), (0.0, 0.0, 0.62), col, mat_paint, bevel=0.065, segments=2, taper_top=(0.96, 0.94)))
    parts.append(make_beveled_box("HoodSculpt", (0.96, 1.32, 0.16), (0.88, 0.0, 0.85), col, mat_paint, bevel=0.050, segments=2, rotation=(0.0, math.radians(7.0), 0.0)))

    # 3. Tapered cabin greenhouse (glass core + painted roof + flush inward-swept A/B/C pillars)
    # CabinGlass: center (-0.22, 0, 1.07), size (1.42, 1.24, 0.50), taper_top=(0.82, 0.84)
    # Bottom X: [-0.93, +0.49], Top X: [-0.80, +0.36]
    # Bottom Y: +/-0.62, Top Y: +/-0.52
    parts.append(make_beveled_box("CabinGlass", (1.42, 1.24, 0.50), (-0.22, 0.0, 1.07), col, mat_glass, bevel=0.050, segments=2, taper_top=(0.82, 0.84)))
    parts.append(make_beveled_box("CabinRoof", (1.22, 1.12, 0.13), (-0.22, 0.0, 1.33), col, mat_paint, bevel=0.040, segments=2, taper_top=(0.94, 0.94)))

    # Flush swept A/B/C pillars using exact bottom->top endpoints along the tapered glass perimeter
    for sy in (-1.0, 1.0):
        # A-pillar: front windshield corner bottom -> roof front corner
        parts.append(make_swept_tube(
            f"APillar_{sy}",
            [(0.47, sy * 0.615, 0.84), (0.34, sy * 0.525, 1.32)],
            0.044,
            col,
            mat_paint,
            segments=8,
        ))
        # B-pillar: mid door frame bottom -> roof mid edge
        parts.append(make_swept_tube(
            f"BPillar_{sy}",
            [(-0.18, sy * 0.615, 0.84), (-0.18, sy * 0.525, 1.32)],
            0.046,
            col,
            mat_paint,
            segments=8,
        ))
        # C-pillar: rear corner bottom -> roof rear corner
        parts.append(make_swept_tube(
            f"CPillar_{sy}",
            [(-0.90, sy * 0.615, 0.84), (-0.78, sy * 0.525, 1.32)],
            0.068,
            col,
            mat_paint,
            segments=8,
        ))
        # Roof rack rails
        parts.append(make_beveled_box(f"RoofRail_{sy}", (0.98, 0.042, 0.042), (-0.22, sy * 0.47, 1.405), col, mat_trim, bevel=0.010))
        # Side mirrors
        parts.append(make_beveled_box(f"MirrorArm_{sy}", (0.07, 0.11, 0.045), (0.36, sy * 0.68, 0.90), col, mat_trim, bevel=0.010))
        parts.append(make_beveled_box(f"MirrorCap_{sy}", (0.12, 0.13, 0.095), (0.34, sy * 0.74, 0.92), col, mat_paint, bevel=0.022))
        # Door handles
        parts.append(make_beveled_box(f"DoorHandleF_{sy}", (0.14, 0.04, 0.032), (0.05, sy * 0.715, 0.74), col, mat_chrome, bevel=0.006))
        parts.append(make_beveled_box(f"DoorHandleR_{sy}", (0.14, 0.04, 0.032), (-0.52, sy * 0.715, 0.74), col, mat_chrome, bevel=0.006))

    # 4. Chunky front & rear bumpers with skid plates + front grille + license plates
    parts.append(make_beveled_box("FrontBumper", (0.24, 1.46, 0.24), (1.34, 0.0, 0.36), col, mat_trim, bevel=0.045, segments=2))
    parts.append(make_beveled_box("FrontSkid", (0.16, 0.76, 0.11), (1.39, 0.0, 0.29), col, mat_chrome, bevel=0.018))
    parts.append(make_beveled_box("RearBumper", (0.24, 1.46, 0.24), (-1.34, 0.0, 0.36), col, mat_trim, bevel=0.045, segments=2))
    parts.append(make_beveled_box("RearSkid", (0.16, 0.76, 0.11), (-1.39, 0.0, 0.29), col, mat_chrome, bevel=0.018))

    parts.append(make_beveled_box("FrontGrille", (0.08, 0.74, 0.22), (1.38, 0.0, 0.62), col, mat_trim, bevel=0.015))
    for gz in (0.57, 0.62, 0.67):
        parts.append(make_beveled_box(f"GrilleBar_{gz}", (0.04, 0.66, 0.022), (1.415, 0.0, gz), col, mat_chrome, bevel=0.005))

    parts.append(make_beveled_box("FrontPlate", (0.03, 0.36, 0.11), (1.455, 0.0, 0.40), col, mat_snow, bevel=0.005))
    parts.append(make_beveled_box("RearPlate", (0.03, 0.36, 0.11), (-1.455, 0.0, 0.46), col, mat_snow, bevel=0.005))

    # 5. Recessed headlight housings with circular glowing lenses + two-zone red/amber taillights
    for sy in (-1.0, 1.0):
        parts.append(make_beveled_box(f"HeadHousing_{sy}", (0.09, 0.26, 0.17), (1.36, sy * 0.50, 0.66), col, mat_trim, bevel=0.018))
        parts.append(make_beveled_cylinder(f"HeadLens_{sy}", 0.072, 0.04, (1.40, sy * 0.50, 0.66), col, mat_headlight, segments=14, bevel=0.008, rotation=(0.0, math.pi * 0.5, 0.0)))
        parts.append(make_beveled_box(f"FrontSignal_{sy}", (0.04, 0.06, 0.09), (1.40, sy * 0.60, 0.66), col, mat_amber, bevel=0.006))
        parts.append(make_beveled_box(f"TailHousing_{sy}", (0.09, 0.28, 0.19), (-1.36, sy * 0.51, 0.68), col, mat_trim, bevel=0.018))
        parts.append(make_beveled_box(f"TailRed_{sy}", (0.04, 0.22, 0.10), (-1.40, sy * 0.51, 0.715), col, mat_taillight, bevel=0.008))
        parts.append(make_beveled_box(f"TailAmber_{sy}", (0.04, 0.22, 0.055), (-1.40, sy * 0.51, 0.635), col, mat_amber, bevel=0.006))

    # 6. Four chunky wheels seated at Z=0.0 with 5-spoke silver alloy rims & proud dark graphite fender arch flares
    wheel_r = 0.295
    for wx in (-0.84, 0.84):
        for sy in (-1.0, 1.0):
            # Proud dark graphite fender arch wrapping over the wheel well
            parts.append(make_fender_arch(f"FenderArch_{wx}_{sy}", wx, sy * 0.725, wheel_r + 0.03, 0.345, 0.048, col, mat_trim))
            # Chunky rubber tire
            parts.append(make_beveled_cylinder(f"Tire_{wx}_{sy}", wheel_r, 0.24, (wx, sy * 0.63, wheel_r), col, mat_tire, segments=18, bevel=0.030, rotation=(math.pi * 0.5, 0.0, 0.0)))
            # Alloy rim dish
            parts.append(make_beveled_cylinder(f"Rim_{wx}_{sy}", 0.175, 0.255, (wx, sy * 0.63, wheel_r), col, mat_chrome, segments=16, bevel=0.012, rotation=(math.pi * 0.5, 0.0, 0.0)))
            # 5 spokes + hub cap
            parts.append(make_beveled_cylinder(f"Hub_{wx}_{sy}", 0.055, 0.275, (wx, sy * 0.63, wheel_r), col, mat_trim, segments=10, bevel=0.008, rotation=(math.pi * 0.5, 0.0, 0.0)))
            for sp in range(5):
                ang = 2.0 * math.pi * sp / 5.0
                sx_off = math.cos(ang) * 0.09
                sz_off = math.sin(ang) * 0.09
                parts.append(make_beveled_box(
                    f"Spoke_{wx}_{sy}_{sp}",
                    (0.14, 0.032, 0.036),
                    (wx + sx_off, sy * 0.748, wheel_r + sz_off),
                    col,
                    mat_chrome,
                    bevel=0.005,
                    rotation=(0.0, -ang, 0.0),
                ))

    # 7. Two continuous fitted quad-grid snow blankets (roof + hood/cowl)
    parts.append(make_car_snow_blanket("RoofSnowBlanket", -0.80, 0.34, 0.51, 1.385, 1.375, 0.105, col, mat_snow))
    parts.append(make_car_snow_blanket("HoodSnowBlanket", 0.44, 1.28, 0.56, 0.94, 0.86, 0.085, col, mat_snow))

    merged = join_mesh_objects(parts, "parked_car_lowpoly")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "parked_car_lowpoly.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
