"""Organic wind-swept multi-lobe snowbank for Snow Cleaners perimeter (Blender 5.3.1)."""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "assets_src" / "3d"))
sys.path.insert(0, str(ROOT / ".blender-studio"))

from blender_kit import export, scene  # type: ignore
from craft_helpers import (  # type: ignore
    finalize_bmesh,
    ground_bottom_center,
    join_mesh_objects,
    make_pbr_material,
    srgb,
)


def make_organic_drift_lobe(
    name: str,
    size: tuple[float, float, float],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    rot_z_deg: float = 0.0,
    skew_y: float = 0.0,
    segments: int = 18,
    rings: int = 8,
) -> bpy.types.Object:
    """Smooth organic rounded snowdrift mound with flat grounded bottom and wind-swept crest."""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        ang = math.atan2(y, x)
        r_xy = math.hypot(x, y)
        # Organic asymmetric perimeter undulation
        wobble = 1.0 + 0.08 * math.sin(ang * 2.0 + 0.7) + 0.05 * math.cos(ang * 3.0 - 0.4)
        nx = x * (sx * 0.5) * wobble
        ny = (y + skew_y * (1.0 - x * x) * 0.25) * (sy * 0.5) * wobble
        if z >= 0.0:
            # Soft wind-sculpted dome with subtle ridge bias
            crest = 1.0 + 0.12 * math.sin(x * 2.1 + 0.4) * (1.0 - r_xy * 0.5)
            nz = (z ** 0.80) * sz * crest
        else:
            # Grounded flat underside tucked smoothly at z = 0
            nz = 0.0
        v.co = Vector((nx, ny, nz))

    rot_m = Euler((0.0, 0.0, math.radians(rot_z_deg)), "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    mat_snow = make_pbr_material("Snowbank_Main", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)
    mat_shade = make_pbr_material("Snowbank_Shade", srgb("#DCE8F8"), roughness=0.90, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 4 overlapping organic wind-swept snowdrift lobes (zero rectangular edges!)
    parts.append(make_organic_drift_lobe("DriftMain", (3.60, 2.25, 1.32), (-0.55, 0.12, 0.0), col, mat_snow, rot_z_deg=6.0, skew_y=0.35, segments=18, rings=8))
    parts.append(make_organic_drift_lobe("DriftEast", (2.85, 2.05, 1.02), (1.35, -0.08, 0.0), col, mat_snow, rot_z_deg=-8.0, skew_y=-0.25, segments=16, rings=7))
    parts.append(make_organic_drift_lobe("DriftWestTail", (2.10, 1.55, 0.72), (-1.85, -0.22, 0.0), col, mat_snow, rot_z_deg=12.0, skew_y=0.20, segments=14, rings=6))
    parts.append(make_organic_drift_lobe("DriftFrontLip", (2.30, 1.20, 0.44), (0.35, -0.68, 0.0), col, mat_shade, rot_z_deg=-4.0, skew_y=-0.15, segments=14, rings=6))

    merged = join_mesh_objects(parts, "sculpted_snowbank")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "sculpted_snowbank.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
