"""Round dark-green snow-capped winter bush built from 5 soft grounded puffs (Blender 5.3.1)."""
from __future__ import annotations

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
    make_sphere_sculpt,
)


def make_grounded_puff(
    name: str,
    radius: float,
    location: tuple[float, float, float],
    scale: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 12,
    ring_count: int = 8,
    floor_z: float = 0.0,
) -> bpy.types.Object:
    """Smoothly shaded rounded sphere puff clamped cleanly flat at Z=floor_z (no dark pinched underside)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=ring_count, radius=radius)
    sx, sy, sz = scale
    lx, ly, lz = location
    for v in bm.verts:
        v.co.x = v.co.x * sx + lx
        v.co.y = v.co.y * sy + ly
        v.co.z = max(floor_z, v.co.z * sz + lz)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def build() -> None:
    scene.reset_scene()
    col = bpy.context.scene.collection

    # Cozy sunlit matte-clay palette (linear RGB)
    mat_bush = make_pbr_material("Bush_Foliage", (0.0648, 0.1559, 0.0762), roughness=0.86)
    mat_snow = make_pbr_material("Bush_Snow", (0.9047, 0.9387, 1.0), roughness=0.88, coat_weight=0.0)

    parts: list[bpy.types.Object] = []

    # 5 overlapping smoothly-shaded grounded foliage puffs (~1.1m diameter, asymmetric cozy cluster)
    puffs = [
        ("PuffCenter", 0.36, (0.00, 0.00, 0.30), (1.14, 1.06, 0.92)),
        ("PuffFrontL", 0.28, (-0.28, -0.14, 0.22), (1.06, 1.00, 0.88)),
        ("PuffFrontR", 0.26, (0.27, -0.12, 0.20), (1.04, 0.98, 0.85)),
        ("PuffBackL", 0.27, (-0.20, 0.21, 0.24), (1.02, 1.04, 0.90)),
        ("PuffBackR", 0.29, (0.24, 0.18, 0.25), (1.08, 1.02, 0.88)),
    ]
    for name, r, loc, scl in puffs:
        parts.append(make_grounded_puff(name, r, loc, scl, col, mat_bush, segments=10, ring_count=7, floor_z=0.0))

    # Multi-lobed thick scalloped smooth-shaded snow cap hugging the upper foliage puffs
    snow_lobes = [
        ("SnowTop", 0.29, (0.00, 0.00, 0.56), (1.14, 1.06, 0.52)),
        ("SnowLobeFL", 0.21, (-0.24, -0.12, 0.43), (1.08, 0.98, 0.48)),
        ("SnowLobeFR", 0.19, (0.23, -0.10, 0.40), (1.05, 0.96, 0.46)),
        ("SnowLobeBL", 0.20, (-0.17, 0.18, 0.45), (1.04, 1.02, 0.48)),
        ("SnowLobeBR", 0.21, (0.21, 0.15, 0.46), (1.06, 1.00, 0.48)),
    ]
    for name, r, loc, scl in snow_lobes:
        parts.append(make_sphere_sculpt(
            name, r, loc, col, mat_snow, scale=scl, segments=10, ring_count=7, smooth=True,
        ))

    merged = join_mesh_objects(parts, "snow_bush")
    ground_bottom_center([merged], center_xy=True)

    out_dir = Path(__file__).resolve().parent / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    export.export_glb(out_dir / "snow_bush.glb")
    export.save_blend(out_dir / "asset.blend")


if __name__ == "__main__":
    build()
