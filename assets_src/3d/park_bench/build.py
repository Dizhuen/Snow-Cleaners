"""Cozy curved dark-iron and warm wood park bench with puffy snow blankets (Blender 5.3.1)."""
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
    make_pbr_material,
    make_swept_tube,
)


def make_rounded_snow_cushion(
    name: str,
    width_x: float,
    y_center: float,
    y_half: float,
    z_base: float,
    height: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    nx: int = 15,
    pts_in_ring: int = 10,
    tilt_x_deg: float = 0.0,
    scallop_amp: float = 0.018,
) -> bpy.types.Object:
    """Rounded puffy snow cushion with subtle scalloped edges and wave undulation."""
    bm = bmesh.new()
    rad = math.radians(tilt_x_deg)
    cs, sn = math.cos(rad), math.sin(rad)
    rings: list[list[bmesh.types.BMVert]] = []

    for ix in range(nx):
        u = ix / (nx - 1)
        x = (u - 0.5) * width_x
        end_taper = 0.65 + 0.35 * (math.sin(u * math.pi) ** 0.35)
        scallop = 1.0 + 0.08 * math.sin(u * math.pi * 5.0 + 0.3)
        wave_h = 1.0 + 0.14 * math.sin(u * math.pi * 3.0 + 0.6)
        eff_y = y_half * end_taper * scallop
        eff_h = height * end_taper * wave_h
        y_shift = scallop_amp * math.sin(u * math.pi * 2.5)

        ring: list[bmesh.types.BMVert] = []
        for s in range(pts_in_ring):
            ang = 2.0 * math.pi * s / pts_in_ring
            ly = math.cos(ang) * eff_y + y_shift
            sz = math.sin(ang)
            lz = (sz ** 0.72) * eff_h if sz >= 0.0 else sz * 0.024
            ry = ly * cs - lz * sn
            rz = ly * sn + lz * cs
            ring.append(bm.verts.new(Vector((x, y_center + ry, z_base + rz))))
        rings.append(ring)

    for ix in range(nx - 1):
        r0, r1 = rings[ix], rings[ix + 1]
        for s in range(pts_in_ring):
            sn_i = (s + 1) % pts_in_ring
            bm.faces.new((r0[s], r0[sn_i], r1[sn_i], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_iron = make_pbr_material("Bench_DarkIron", (0.0595, 0.0704, 0.0844), metallic=0.55, roughness=0.52)
    mat_wood = make_pbr_material("Bench_Wood", (0.3278, 0.1812, 0.0865), roughness=0.78)
    mat_snow = make_pbr_material("Bench_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # Bench faces -Y (front = -Y, backrest = +Y)
    for side_idx, sx in enumerate((-0.82, 0.82)):
        front_leg = catmull_rom_sample([
            (sx, -0.28, 0.015),
            (sx, -0.25, 0.22),
            (sx, -0.23, 0.42),
            (sx, -0.23, 0.56),
        ], samples_per_seg=3)
        parts.append(make_swept_tube(f"FrontLeg_{side_idx}", front_leg, 0.030, col, mat_iron, segments=8))

        back_leg = catmull_rom_sample([
            (sx, 0.25, 0.015),
            (sx, 0.21, 0.22),
            (sx, 0.19, 0.42),
            (sx, 0.26, 0.72),
            (sx, 0.30, 0.84),
        ], samples_per_seg=3)
        parts.append(make_swept_tube(f"BackLeg_{side_idx}", back_leg, 0.030, col, mat_iron, segments=8))

        # Smooth continuous gentle arc for iron armrests (no sharp polygonal kink)
        armrest = catmull_rom_sample([
            (sx, -0.23, 0.54),
            (sx, -0.21, 0.605),
            (sx, -0.02, 0.625),
            (sx, 0.16, 0.605),
            (sx, 0.22, 0.58),
        ], samples_per_seg=5)
        parts.append(make_swept_tube(f"Armrest_{side_idx}", armrest, 0.024, col, mat_iron, segments=8))

        seat_rail = [
            (sx, -0.25, 0.39),
            (sx, 0.20, 0.40),
        ]
        parts.append(make_swept_tube(f"SeatRail_{side_idx}", seat_rail, 0.025, col, mat_iron, segments=8))

    # Rear tie bar
    parts.append(make_swept_tube("RearTieBar", [(-0.82, 0.21, 0.22), (0.82, 0.21, 0.22)], 0.018, col, mat_iron, segments=6))

    # Warm weathered wooden slats (#9B7653) — 3 seat slats + 2 wide back slats
    for i, sy in enumerate((-0.18, -0.02, 0.14)):
        parts.append(make_beveled_box(f"SeatSlat_{i}", (1.60, 0.125, 0.038), (0.0, sy, 0.428), col, mat_wood, bevel=0.010, segments=1))
    for i, (by, bz) in enumerate(((0.22, 0.58), (0.26, 0.76))):
        parts.append(make_beveled_box(
            f"BackSlat_{i}", (1.60, 0.038, 0.135), (0.0, by, bz),
            col, mat_wood, bevel=0.010, segments=1, rotation=(math.radians(-14.0), 0.0, 0.0),
        ))

    # Rounded puffy matte #F4F8FF snow cushions with scalloped edges & undulation
    parts.append(make_rounded_snow_cushion(
        "SeatSnowBlanket", 1.56, -0.02, 0.21, 0.452, 0.074, col, mat_snow, nx=15, pts_in_ring=10, tilt_x_deg=0.0, scallop_amp=0.018,
    ))
    parts.append(make_rounded_snow_cushion(
        "BackSnowBlanket", 1.56, 0.276, 0.072, 0.832, 0.070, col, mat_snow, nx=13, pts_in_ring=10, tilt_x_deg=-10.0, scallop_amp=0.008,
    ))

    merged = join_mesh_objects(parts, "park_bench")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "park_bench.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
