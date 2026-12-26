"""High-craft stylized ergonomic snow pusher shovel (exact 0.850 m X width) for Snow Cleaners (Blender 5.3.1)."""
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
    catmull_rom_sample,
    finalize_bmesh,
    ground_bottom_center,
    join_mesh_objects,
    make_beveled_box,
    make_beveled_cylinder,
    make_pbr_material,
    make_sphere_sculpt,
    make_swept_tube,
)


def make_curved_blade(name: str, width_x: float, col, mat) -> bpy.types.Object:
    """Closed thick curved ergonomic snow-pusher blade with side containment wings and exact width_x."""
    bm = bmesh.new()
    nx, nz = 20, 10
    half_x = width_x * 0.5
    thick = 0.024
    front_grid = []
    back_grid = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -half_x + width_x * u
        edge_t = abs(2.0 * u - 1.0)
        wing_fwd = -0.046 * (edge_t ** 2.3)
        top_height = 0.258 - 0.026 * (edge_t ** 2.0)
        f_row = []
        b_row = []
        for iz in range(nz):
            v = iz / (nz - 1)  # 0 = bottom scraping edge, 1 = top lip
            z = 0.016 + top_height * v
            y_curve = -0.22 + 0.140 * math.sin(v * math.pi * 0.80) + 0.035 * v + wing_fwd
            f_row.append(bm.verts.new(Vector((x, y_curve - thick * 0.5, z))))
            b_row.append(bm.verts.new(Vector((x, y_curve + thick * 0.5, z))))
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

    return finalize_bmesh(name, bm, col, mat, smooth=True)


def make_flush_wear_strip(name: str, width_x: float, col, mat) -> bpy.types.Object:
    """Wrap-around brushed steel wear strip hugging the curved leading bottom edge flush with zero gap."""
    bm = bmesh.new()
    nx = 20
    half_x = width_x * 0.5
    # Cross-section hugging the bottom edge of the blade (y_base = -0.22 + wing_fwd, z_base = 0.016)
    prof = [
        (-0.022, 0.000),  # front scraping lip on ground
        (-0.024, 0.028),  # front wrap up onto blade face
        (-0.010, 0.036),  # top front bevel
        (0.018, 0.032),   # rear wrap up behind blade
        (0.020, 0.002),   # rear bottom edge
    ]
    rings = []
    for ix in range(nx):
        u = ix / (nx - 1)
        x = -half_x + width_x * u
        edge_t = abs(2.0 * u - 1.0)
        wing_fwd = -0.046 * (edge_t ** 2.3)
        ring = [bm.verts.new(Vector((x, -0.22 + wing_fwd + py, pz))) for py, pz in prof]
        rings.append(ring)

    n_p = len(prof)
    for ix in range(nx - 1):
        r0, r1 = rings[ix], rings[ix + 1]
        for k in range(n_p):
            kn = (k + 1) % n_p
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Rich, vivid safety orange (linear RGB) that pops sharply against white snow under AgX
    mat_blade = make_pbr_material("Shovel_OrangePoly", (0.92, 0.20, 0.012), roughness=0.34, coat_weight=0.38)
    mat_steel = make_pbr_material("Shovel_SteelEdge", (0.72, 0.76, 0.82), metallic=0.90, roughness=0.25)
    mat_alum = make_pbr_material("Shovel_AlumShaft", (0.76, 0.80, 0.85), metallic=0.86, roughness=0.26)
    mat_grip = make_pbr_material("Shovel_DarkRubber", (0.065, 0.075, 0.090), roughness=0.70)

    parts: list[bpy.types.Object] = []

    # 1. Curved polypropylene snow-pusher blade — EXACT 0.850 m X width (BASE_SHOVEL_MESH_WIDTH = 0.85)
    parts.append(make_curved_blade("ShovelBlade", 0.850, col, mat_blade))

    # 2. Flush wrap-around steel wear strip along curved bottom scraping lip (0.848 m so X stays exact 0.850 m)
    parts.append(make_flush_wear_strip("SteelWearStrip", 0.848, col, mat_steel))

    # 3. Four sculpted structural reinforcing ribs contoured along the rear face of the blade
    for rx in (-0.31, -0.13, 0.13, 0.31):
        u = (rx + 0.425) / 0.850
        edge_t = abs(2.0 * u - 1.0)
        wing_fwd = -0.046 * (edge_t ** 2.3)
        rib_pts = catmull_rom_sample([
            (rx, -0.185 + wing_fwd, 0.036),
            (rx, -0.068 + wing_fwd, 0.138),
            (rx, -0.078 + wing_fwd, 0.242),
        ], samples_per_seg=3)
        parts.append(make_swept_tube(f"BackRib_{rx}", rib_pts, [0.012, 0.016, 0.016, 0.016, 0.014, 0.012, 0.010], col, mat_blade, segments=10))

    # 4. Contoured tapered socket strictly BEHIND the blade (zero protrusion onto front scoop face!)
    # At z=0.14 (v~0.48), blade center y is -0.22 + 0.140*sin(0.384*pi) + 0.017 = -0.072; rear face at y=-0.060
    socket_pts = catmull_rom_sample([
        (0.0, -0.056, 0.135),
        (0.0, -0.020, 0.165),
        (0.0, 0.025, 0.205),
    ], samples_per_seg=3)
    socket_radii = [0.044 - 0.014 * (i / max(1, len(socket_pts) - 1)) for i in range(len(socket_pts))]
    parts.append(make_swept_tube("BladeSocketNeck", socket_pts, socket_radii, col, mat_grip, segments=14))
    # Sculpted rear mounting saddle hugging the back of the blade cleanly
    parts.append(make_beveled_box("RearMountPad", (0.115, 0.024, 0.095), (0.0, -0.052, 0.140), col, mat_grip, bevel=0.010, rotation=(math.radians(-16.0), 0.0, 0.0)))
    # Two small flush domed silver carriage bolt heads on the front scoop face (clean authentic detail)
    for rx in (-0.032, 0.032):
        parts.append(make_sphere_sculpt(f"FrontRivet_{rx}", 0.012, (rx, -0.084, 0.140), col, mat_steel, scale=(1.0, 0.45, 1.0), segments=12, ring_count=8))

    # 5. Swept ergonomic bent aluminum shaft rising toward +Y / +Z
    shaft_pts = catmull_rom_sample([
        (0.0, -0.01, 0.175),
        (0.0, 0.08, 0.265),
        (0.0, 0.165, 0.375),
        (0.0, 0.240, 0.480),
    ], samples_per_seg=4)
    parts.append(make_swept_tube("ErgonomicShaft", shaft_pts, 0.022, col, mat_alum, segments=14))

    # Mid-shaft cushioned rubber assist grip
    assist_pts = catmull_rom_sample([
        (0.0, 0.06, 0.245),
        (0.0, 0.125, 0.325),
    ], samples_per_seg=3)
    parts.append(make_swept_tube("AssistGrip", assist_pts, 0.028, col, mat_grip, segments=14))

    # 6. Chunky ergonomic D-grip handle at top of shaft
    d_loop = catmull_rom_sample([
        (0.0, 0.235, 0.475),
        (-0.065, 0.255, 0.515),
        (-0.068, 0.275, 0.545),
        (0.0, 0.280, 0.550),
        (0.068, 0.275, 0.545),
        (0.065, 0.255, 0.515),
        (0.0, 0.235, 0.475),
    ], samples_per_seg=3)
    parts.append(make_swept_tube("DGripHandle", d_loop, 0.019, col, mat_grip, segments=12))
    parts.append(make_beveled_cylinder("DGripBar", 0.023, 0.115, (0.0, 0.278, 0.548), col, mat_blade, segments=14, bevel=0.006, rotation=(0.0, math.pi * 0.5, 0.0)))

    merged = join_mesh_objects(parts, "snow_shovel")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "snow_shovel.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
