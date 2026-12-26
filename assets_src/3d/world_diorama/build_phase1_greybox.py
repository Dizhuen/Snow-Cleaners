#!/usr/bin/env python3
"""Phase 1 (v2 — 12.25x World Scale): 224x224 m Open World Greybox for Snow-Cleaners.

Full 10-district open world aligned to Snow-Cleaners OPEN_WORLD_MASTER_PLAN.md:
  - Playable footprint: 224 x 224 m (50,176 m^2 — 12.25x larger than 64x64 m)
  - Grid alignment: 7x7 Prop Sectors (32x32 m), 28x28 Snow Chunks (8x8 m)
  - Framing perimeter: 340 x 340 m rolling alpine snow ridges
  - Uses instanced mesh data-blocks (Linked Duplicates) for mobile-ready efficiency
  - Renders 3 EEVEE views:
      1. phase1_game_cam.png        (20:9 smartphone + 16:9 safe frame)
      2. phase1_overview_iso.png    (full 224x224 m 10-district isometric plan)
      3. phase1_character_scale.png (character-level scale check with skyline depth)
"""

from __future__ import annotations

import math
import random
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector

REPO_ROOT = Path("/working_dir/c_26ffec2936dcdb1e/Snow-Cleaners")
MODELS_DIR = REPO_ROOT / "godot" / "assets" / "models"
OUT_DIR = Path("/working_dir/c_26ffec2936dcdb1e/artifacts/file_generation/ttl=63d/output")
WORK_DIR = REPO_ROOT / "assets_src" / "3d" / "world_diorama" / "out"

OUT_DIR.mkdir(parents=True, exist_ok=True)
WORK_DIR.mkdir(parents=True, exist_ok=True)


def srgb_to_linear(hex_str: str) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4))

    def to_lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (to_lin(r), to_lin(g), to_lin(b), 1.0)


def make_mat(
    name: str,
    hex_color: str,
    roughness: float = 0.85,
    metallic: float = 0.0,
    emission_hex: str | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25 if roughness > 0.7 else 0.45
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def get_col(name: str) -> bpy.types.Collection:
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_obj(obj: bpy.types.Object, col: bpy.types.Collection) -> None:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def smooth_mesh(mesh: bpy.types.Mesh) -> None:
    for p in mesh.polygons:
        p.use_smooth = True


def terrain_height(x: float, y: float) -> float:
    """Deterministic heightfield for the 224x224 m world + 340x340 m alpine border.

    Coordinate convention (Blender):
      X = East (+X) / West (-X)
      Y = North (+Y, away from camera) / South (-Y, toward camera)
      Z = Up (+Z)
    """
    z = 0.0

    # D7 Observatory Ridge (North-West: X in [-104..10], Y in [60..118]) -> rises smoothly to +7.5 m
    if y > 54.0 and x < 24.0:
        ty = max(0.0, min(1.0, (y - 54.0) / 52.0))
        tx = max(0.0, min(1.0, (24.0 - x) / 48.0))
        ridge = (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))
        z += 7.5 * ridge

    # D6 Cable Car Ridge (North-East: X in [16..112], Y in [62..118]) -> rises smoothly to +6.0 m
    if y > 58.0 and x > 14.0:
        ty = max(0.0, min(1.0, (y - 58.0) / 54.0))
        tx = max(0.0, min(1.0, (x - 14.0) / 40.0))
        z += 6.0 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))

    # D4 Alpine Chalet Hillside (East: X in [52..112], Y in [-56..58]) -> gentle terrace +3.2 m
    if x > 48.0 and -58.0 < y < 62.0:
        tx = max(0.0, min(1.0, (x - 48.0) / 46.0))
        z += 3.2 * (tx * tx * (3.0 - 2.0 * tx))

    # D2 Frozen Pond depression (West Park: center (-38, 6), radii 12 x 16 m)
    dp = math.hypot((x + 38.0) / 13.0, (y - 6.0) / 17.0)
    if dp < 1.0:
        z -= 0.35 * (1.0 - dp * dp)
    elif -70.0 < x < -14.0 and -42.0 < y < 52.0:
        # Soft park hillocks outside pond
        z += 0.32 * max(0.0, math.sin(x * 0.09) * math.cos(y * 0.08))

    # D8 Western Pine Forest gentle roll
    if x < -68.0 and -48.0 < y < 58.0:
        tx = max(0.0, min(1.0, (-68.0 - x) / 36.0))
        z += 2.0 * tx + 0.55 * math.sin(x * 0.07) * math.cos(y * 0.09) * tx

    # Outer alpine framing mountain rim beyond playable [-112..112] x [-96..128]
    dx = max(0.0, abs(x) - 110.0)
    dy_n = max(0.0, y - 122.0)
    dy_s = max(0.0, -94.0 - y)
    d_out = math.hypot(dx, max(dy_n, dy_s))
    if d_out > 0.0:
        rim = (d_out ** 1.28) * 0.14 + 2.2 * math.sin(x * 0.05) * math.cos(y * 0.06) * min(1.0, d_out / 24.0)
        if y < -92.0:
            rim *= 0.20  # Keep southern border low for camera
        z += max(0.0, rim)

    return z


# ---------------------------------------------------------------------------
# Reusable Shared Mesh Builders (Linked Duplicates -> fast & low memory!)
# ---------------------------------------------------------------------------
def build_box_mesh(name: str, size: tuple[float, float, float], mat: bpy.types.Material, bevel: float = 0.04) -> bpy.types.Mesh:
    sx, sy, sz = size
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0.0, 0.0, sz * 0.5), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=min(bevel, min(sx, sy, sz) * 0.22),
            segments=1,
            affect="EDGES",
            clamp_overlap=True,
        )
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    return mesh


def build_combined_mesh(name: str, parts: list[tuple[bmesh.types.BMesh, bpy.types.Material]], smooth: bool = False) -> bpy.types.Mesh:
    """Merge multiple (bmesh, material) parts into a single multi-material mesh."""
    mesh = bpy.data.meshes.new(name)
    mat_list: list[bpy.types.Material] = []
    mat_idx_map: dict[str, int] = {}

    master = bmesh.new()
    for part_bm, mat in parts:
        if mat.name not in mat_idx_map:
            mat_idx_map[mat.name] = len(mat_list)
            mat_list.append(mat)
        m_idx = mat_idx_map[mat.name]

        vmap = {}
        for v in part_bm.verts:
            vmap[v] = master.verts.new(v.co)
        for f in part_bm.faces:
            try:
                nf = master.faces.new([vmap[v] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = smooth
            except ValueError:
                pass
        part_bm.free()

    bmesh.ops.recalc_face_normals(master, faces=master.faces)
    master.to_mesh(mesh)
    master.free()
    for m in mat_list:
        mesh.materials.append(m)
    return mesh


def bm_box(size: tuple[float, float, float], center: tuple[float, float, float], bevel: float = 0.03) -> bmesh.types.BMesh:
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=min(bevel, min(sx, sy, sz) * 0.25),
            segments=1,
            affect="EDGES",
            clamp_overlap=True,
        )
    bmesh.ops.translate(bm, vec=center, verts=bm.verts)
    return bm


def bm_snow_cap(size: tuple[float, float, float], base_center: tuple[float, float, float]) -> bmesh.types.BMesh:
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    for v in bm.verts:
        if v.co.z > 0.0:
            v.co.x *= 0.93
            v.co.y *= 0.93
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=min(sz * 0.42, 0.14),
        segments=2,
        affect="EDGES",
        clamp_overlap=True,
    )
    bmesh.ops.translate(bm, vec=(base_center[0], base_center[1], base_center[2] + sz * 0.44), verts=bm.verts)
    return bm


def bm_cone(r1: float, r2: float, h: float, base_z: float, segs: int = 9) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=h)
    bmesh.ops.translate(bm, vec=(0.0, 0.0, base_z + h * 0.5), verts=bm.verts)
    return bm


def build_pine_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Unit-height (4.0 m) stylized 3-tier snow-capped pine mesh for instancing."""
    h, r = 4.0, 1.38
    parts = [(bm_cone(r * 0.18, r * 0.12, h * 0.28, 0.0, segs=7), mats["wood"])]
    for zf, hf, rf in [(0.22, 0.42, 1.00), (0.47, 0.36, 0.78), (0.70, 0.30, 0.54)]:
        th, tr, tz = h * hf, r * rf, h * zf
        parts.append((bm_cone(tr, tr * 0.16, th, tz, segs=9), mats["pine"]))
        parts.append((bm_cone(tr * 0.85, tr * 0.12, th * 0.62, tz + th * 0.42, segs=9), mats["snow"]))
    return build_combined_mesh("Proto_Pine", parts, smooth=True)


def build_townhouse_prototype(
    name: str,
    size: tuple[float, float, float],
    mats: dict[str, bpy.types.Material],
    with_porch: bool = False,
    skip_left_win: bool = False,
    roof_style: str = "flat",
) -> bpy.types.Mesh:
    w, d, h = size
    plinth_h = 0.55
    s1_h = (h - plinth_h) * 0.54
    s2_h = (h - plinth_h) - s1_h
    parts: list[tuple[bmesh.types.BMesh, bpy.types.Material]] = [
        (bm_box((w + 0.18, d + 0.18, plinth_h), (0, 0, plinth_h * 0.5), 0.03), mats["stone"]),
        (bm_box((w, d, s1_h), (0, 0, plinth_h + s1_h * 0.5), 0.04), mats["brick"]),
        (bm_box((w + 0.24, d + 0.24, 0.22), (0, 0, plinth_h + s1_h), 0.02), mats["cream"]),
        (bm_box((w - 0.06, d - 0.06, s2_h), (0, 0, plinth_h + s1_h + s2_h * 0.5), 0.04), mats["cream"]),
        (bm_box((w + 0.36, d + 0.36, 0.26), (0, 0, h - 0.05), 0.03), mats["stone"]),
    ]
    if roof_style == "gable":
        # Pitched alpine chalet roof + snow cap
        gable_h = 1.9
        bm_r = bmesh.new()
        hw, hd = (w + 0.65) * 0.5, (d + 0.65) * 0.5
        v0 = bm_r.verts.new((-hw, -hd, h))
        v1 = bm_r.verts.new((hw, -hd, h))
        v2 = bm_r.verts.new((hw, hd, h))
        v3 = bm_r.verts.new((-hw, hd, h))
        v4 = bm_r.verts.new((-hw, 0.0, h + gable_h))
        v5 = bm_r.verts.new((hw, 0.0, h + gable_h))
        bm_r.faces.new([v0, v1, v5, v4])
        bm_r.faces.new([v2, v3, v4, v5])
        bm_r.faces.new([v3, v0, v4])
        bm_r.faces.new([v1, v2, v5])
        bm_r.faces.new([v0, v3, v2, v1])
        parts.append((bm_r, mats["snow"]))
    else:
        parts.append((bm_snow_cap((w + 0.30, d + 0.30, 0.44), (0, 0, h + 0.06)), mats["snow"]))

    n_win = max(2, int(w // 2.5))
    for i in range(n_win):
        if skip_left_win and i == 0:
            continue
        wx = -w * 0.5 + (i + 0.5) * (w / n_win)
        if not (with_porch and abs(wx) < 1.15):
            parts.append((bm_box((0.95, 0.14, 1.22), (wx, -d * 0.5 - 0.04, plinth_h + 1.25), 0.01), mats["glow_warm"]))
            parts.append((bm_box((1.12, 0.22, 0.14), (wx, -d * 0.5 - 0.07, plinth_h + 0.58), 0.01), mats["cream"]))
        parts.append((bm_box((0.95, 0.14, 1.18), (wx, -d * 0.5 - 0.04, plinth_h + s1_h + 1.20), 0.01), mats["glow_warm"]))

    if with_porch:
        parts.append((bm_box((2.1, 1.35, 0.50), (0, -d * 0.5 - 0.68, 0.25), 0.03), mats["stone"]))
        parts.append((bm_box((1.15, 0.14, 2.15), (0, -d * 0.5 - 0.04, 1.57), 0.01), mats["wood"]))
        parts.append((bm_box((2.25, 1.10, 0.18), (0, -d * 0.5 - 0.52, 2.84), 0.02), mats["cream"]))
        parts.append((bm_snow_cap((2.30, 1.15, 0.26), (0, -d * 0.5 - 0.52, 2.93)), mats["snow"]))

    return build_combined_mesh(name, parts, smooth=False)


def build_chalet_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Alpine timber chalet (8.0 x 6.2 x 5.2 m) with pitched snow roof for D4."""
    w, d, h = 8.0, 6.2, 4.6
    parts = [
        (bm_box((w + 0.2, d + 0.2, 0.7), (0, 0, 0.35), 0.03), mats["stone"]),
        (bm_box((w, d, 2.2), (0, 0, 1.8), 0.04), mats["cream"]),
        (bm_box((w + 0.3, d + 0.3, 1.7), (0, 0, 3.75), 0.04), mats["wood"]),
        (bm_box((1.2, 0.14, 1.3), (-2.1, -d * 0.5 - 0.04, 1.8), 0.01), mats["glow_warm"]),
        (bm_box((1.2, 0.14, 1.3), (2.1, -d * 0.5 - 0.04, 1.8), 0.01), mats["glow_warm"]),
        (bm_box((1.6, 0.14, 1.1), (0.0, -d * 0.5 - 0.18, 3.75), 0.01), mats["glow_warm"]),
        (bm_box((0.9, 0.9, 1.8), (2.6, 1.2, h + 1.4), 0.03), mats["brick"]),
    ]
    bm_r = bmesh.new()
    hw, hd, gh = (w + 1.0) * 0.5, (d + 1.0) * 0.5, 2.4
    v0 = bm_r.verts.new((-hw, -hd, h))
    v1 = bm_r.verts.new((hw, -hd, h))
    v2 = bm_r.verts.new((hw, hd, h))
    v3 = bm_r.verts.new((-hw, hd, h))
    v4 = bm_r.verts.new((-hw, 0.0, h + gh))
    v5 = bm_r.verts.new((hw, 0.0, h + gh))
    bm_r.faces.new([v0, v1, v5, v4])
    bm_r.faces.new([v2, v3, v4, v5])
    bm_r.faces.new([v3, v0, v4])
    bm_r.faces.new([v1, v2, v5])
    bm_r.faces.new([v0, v3, v2, v1])
    parts.append((bm_r, mats["snow"]))
    return build_combined_mesh("Proto_Chalet", parts, smooth=False)


def build_stall_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Winter market wooden stall (3.2 x 2.2 x 2.8 m) for D3 Town Hall Fair."""
    parts = [
        (bm_box((3.2, 2.0, 1.05), (0, 0, 0.525), 0.02), mats["wood"]),
        (bm_box((0.14, 0.14, 2.5), (-1.45, -0.88, 1.25), 0.01), mats["wood"]),
        (bm_box((0.14, 0.14, 2.5), (1.45, -0.88, 1.25), 0.01), mats["wood"]),
        (bm_box((0.14, 0.14, 2.5), (-1.45, 0.88, 1.25), 0.01), mats["wood"]),
        (bm_box((0.14, 0.14, 2.5), (1.45, 0.88, 1.25), 0.01), mats["wood"]),
        (bm_box((3.5, 2.4, 0.22), (0, 0, 2.58), 0.02), mats["brick"]),
        (bm_snow_cap((3.55, 2.45, 0.26), (0, 0, 2.68)), mats["snow"]),
        (bm_box((2.4, 0.18, 0.28), (0, -0.85, 2.15), 0.02), mats["glow_warm"]),
    ]
    return build_combined_mesh("Proto_MarketStall", parts, smooth=False)


def build_lamp_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (bm_box((0.36, 0.36, 0.45), (0, 0, 0.225), 0.03), mats["iron"]),
        (bm_box((0.14, 0.14, 3.00), (0, 0, 1.95), 0.02), mats["iron"]),
        (bm_box((0.42, 0.42, 0.52), (0, 0, 3.66), 0.04), mats["glow_warm"]),
        (bm_snow_cap((0.50, 0.50, 0.18), (0, 0, 3.92)), mats["snow"]),
    ]
    return build_combined_mesh("Proto_Streetlamp", parts, smooth=False)


def build_car_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (bm_box((1.60, 2.75, 0.68), (0, 0, 0.56), 0.10), mats["car_blue"]),
        (bm_box((1.42, 1.50, 0.62), (0, 0.18, 1.16), 0.12), mats["car_blue"]),
        (bm_snow_cap((1.36, 1.38, 0.22), (0, 0.18, 1.44)), mats["snow"]),
        (bm_snow_cap((1.38, 0.88, 0.16), (0, -0.92, 0.88)), mats["snow"]),
        (bm_box((0.24, 0.08, 0.20), (-0.52, -1.38, 0.60), 0.02), mats["glow_warm"]),
        (bm_box((0.24, 0.08, 0.20), (0.52, -1.38, 0.60), 0.02), mats["glow_warm"]),
    ]
    return build_combined_mesh("Proto_Car", parts, smooth=False)


def build_bench_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (bm_box((1.70, 0.52, 0.10), (0, 0, 0.47), 0.02), mats["wood"]),
        (bm_box((1.70, 0.10, 0.42), (0, 0.24, 0.71), 0.02), mats["wood"]),
        (bm_box((0.12, 0.50, 0.42), (-0.70, 0, 0.21), 0.01), mats["iron"]),
        (bm_box((0.12, 0.50, 0.42), (0.70, 0, 0.21), 0.01), mats["iron"]),
        (bm_snow_cap((1.66, 0.44, 0.12), (0, -0.02, 0.52)), mats["snow"]),
    ]
    return build_combined_mesh("Proto_Bench", parts, smooth=False)


def build_drift_prototype(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    mesh = bpy.data.meshes.new("Proto_Snowdrift")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
        else:
            v.co.z = (v.co.z ** 0.85) * (1.0 + 0.10 * math.sin(v.co.x * 3.0) * math.cos(v.co.y * 2.5))
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mats["snow"])
    smooth_mesh(mesh)
    return mesh


def place_inst(
    name: str,
    mesh: bpy.types.Mesh,
    loc: tuple[float, float, float],
    col: bpy.types.Collection,
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> bpy.types.Object:
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    obj.scale = scale
    link_obj(obj, col)
    return obj


def create_fence_run(
    name: str,
    p0: tuple[float, float],
    p1: tuple[float, float],
    height: float,
    mat_body: bpy.types.Material,
    mat_snow: bpy.types.Material,
    col: bpy.types.Collection,
    thickness: float = 0.20,
) -> bpy.types.Object:
    v0 = Vector((p0[0], p0[1], terrain_height(p0[0], p0[1])))
    v1 = Vector((p1[0], p1[1], terrain_height(p1[0], p1[1])))
    diff = v1 - v0
    length = math.hypot(diff.x, diff.y)
    mid = (v0 + v1) * 0.5
    angle = math.degrees(math.atan2(diff.y, diff.x))

    parts = [
        (bm_box((length, thickness, height), (0, 0, height * 0.5), 0.02), mat_body),
        (bm_snow_cap((length + 0.08, thickness + 0.14, 0.18), (0, 0, height - 0.02)), mat_snow),
    ]
    n_posts = max(2, int(round(length / 3.0)) + 1)
    for i in range(n_posts):
        px = -length * 0.5 + i * (length / max(1, n_posts - 1))
        parts.append((bm_box((thickness * 1.4, thickness * 1.4, height + 0.12), (px, 0, (height + 0.12) * 0.5), 0.02), mat_body))
    mesh = build_combined_mesh(name + "_mesh", parts)
    return place_inst(name, mesh, (mid.x, mid.y, min(v0.z, v1.z)), col, rot_deg=(0.0, 0.0, angle))


def create_road_ribbon(
    name: str,
    p0: tuple[float, float],
    p1: tuple[float, float],
    width: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    segs: int = 12,
) -> bpy.types.Object:
    """Create a terrain-conforming cleared asphalt road ribbon (no floating/clipping!)."""
    v0 = Vector((p0[0], p0[1]))
    v1 = Vector((p1[0], p1[1]))
    d = (v1 - v0).normalized()
    perp = Vector((-d.y, d.x)) * (width * 0.5)

    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    prev_l = prev_r = None
    for i in range(segs + 1):
        t = i / segs
        c = v0.lerp(v1, t)
        pl = c - perp
        pr = c + perp
        zl = terrain_height(pl.x, pl.y) + 0.035
        zr = terrain_height(pr.x, pr.y) + 0.035
        vl = bm.verts.new((pl.x, pl.y, zl))
        vr = bm.verts.new((pr.x, pr.y, zr))
        if prev_l is not None:
            bm.faces.new([prev_l, prev_r, vr, vl])
        prev_l, prev_r = vl, vr
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)
    return obj


def import_glb_at(slug: str, loc: tuple[float, float, float], rot_z: float, col: bpy.types.Collection) -> None:
    glb = MODELS_DIR / slug / f"{slug}.glb"
    if not glb.is_file():
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    holder = bpy.data.objects.new(f"Hero_{slug}", None)
    holder.location = loc
    holder.rotation_euler = (0.0, 0.0, math.radians(rot_z))
    link_obj(holder, col)
    for o in added:
        link_obj(o, col)
    for r in roots:
        r.parent = holder


def build_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    mats = {
        "snow": make_mat("Mat_Snow", "#F5F9FF", roughness=0.82),
        "asphalt": make_mat("Mat_Asphalt", "#4F5865", roughness=0.72),
        "cobble": make_mat("Mat_Cobble", "#606978", roughness=0.78),
        "ice": make_mat("Mat_Ice", "#7CCAE0", roughness=0.18),
        "brick": make_mat("Mat_Brick", "#B86B52", roughness=0.84),
        "brick_alt": make_mat("Mat_BrickAlt", "#A45943", roughness=0.85),
        "cream": make_mat("Mat_Cream", "#E8D7BC", roughness=0.80),
        "stone": make_mat("Mat_Stone", "#9B9A94", roughness=0.88),
        "wood": make_mat("Mat_Wood", "#A87B51", roughness=0.82),
        "iron": make_mat("Mat_Iron", "#3A414A", roughness=0.52, metallic=0.65),
        "pine": make_mat("Mat_Pine", "#3E6B56", roughness=0.88),
        "car_blue": make_mat("Mat_CarBlue", "#8FA8BD", roughness=0.38, metallic=0.15),
        "glow_warm": make_mat("Mat_GlowWarm", "#FFE49E", roughness=0.3, emission_hex="#FFC65C", emission_strength=3.2),
        "glow_orange": make_mat("Mat_GlowOrange", "#FF9A3C", roughness=0.3, emission_hex="#FF7B24", emission_strength=4.2),
    }

    col_terrain = get_col("01_Terrain_Roads")
    col_arch = get_col("02_Architecture_10Districts")
    col_props = get_col("03_Props_Fences_Vehicles")
    col_nature = get_col("04_Nature_Drifts")
    col_heroes = get_col("05_Gameplay_Heroes")
    col_cam = get_col("06_Cameras_Lights")

    # 1. 340 x 340 m Terrain Heightfield (224x224 m playable core + alpine border)
    t_mesh = bpy.data.meshes.new("World_Terrain_340m")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=120, y_segments=120, size=170.0)
    for v in bm.verts:
        v.co.y += 16.0  # Shift center to (0, +16) matching Y in [-96..+128]
        v.co.z = terrain_height(v.co.x, v.co.y)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(t_mesh)
    bm.free()
    t_mesh.materials.append(mats["snow"])
    smooth_mesh(t_mesh)
    t_obj = bpy.data.objects.new("World_Terrain", t_mesh)
    link_obj(t_obj, col_terrain)

    # 2. Road Network linking ALL 10 Districts (wide 4.4 - 6.0 m passable arteries!)
    roads = [
        # D0 Courtyard cleared track + D0b Lantern Alley east to D4
        ("Road_D0_Track", (-0.8, -2.5), (5.8, -0.3), 2.1, mats["asphalt"], 4),
        ("Road_D0b_Alley", (10.0, -2.0), (54.0, -2.0), 4.6, mats["asphalt"], 10),
        # Main North-South Avenue (D5 Depot -> D1 Bakery -> D0 -> D3 Town Hall -> D6/D7 split)
        ("Road_NS_Main_E", (10.5, -72.0), (10.5, 68.0), 5.4, mats["asphalt"], 22),
        ("Road_NS_West", (-12.5, -72.0), (-12.5, 58.0), 4.6, mats["asphalt"], 20),
        # D1 Old Cobblestone & Bakery Row east-west avenues
        ("Road_D1_Upper", (-68.0, -14.0), (58.0, -14.0), 5.2, mats["cobble"], 20),
        ("Road_D1_Lower", (-76.0, -38.0), (62.0, -38.0), 5.0, mats["cobble"], 20),
        # D5 Municipal Depot arterial & yard apron
        ("Road_D5_Arterial", (-88.0, -68.0), (54.0, -68.0), 6.2, mats["asphalt"], 22),
        # D3 Town Hall Square ring & North Promenade
        ("Road_D3_Cross", (-14.0, 22.0), (56.0, 22.0), 5.2, mats["cobble"], 14),
        ("Road_D3_North", (-46.0, 52.0), (68.0, 52.0), 5.0, mats["asphalt"], 20),
        # D4 Alpine Chalet Alley north-south scenic lane
        ("Road_D4_ChaletLane", (68.0, -52.0), (68.0, 62.0), 4.8, mats["asphalt"], 18),
        ("Road_D4_UpperLoop", (68.0, 32.0), (96.0, 32.0), 4.4, mats["asphalt"], 8),
        # D2 Pine Park curved loop around Frozen Pond
        ("Road_D2_ParkN", (-64.0, 28.0), (-12.5, 28.0), 4.0, mats["asphalt"], 12),
        ("Road_D2_ParkW", (-62.0, -38.0), (-62.0, 48.0), 4.0, mats["asphalt"], 14),
        # D8 Western Pine Forest logging trail
        ("Road_D8_Trail", (-96.0, 6.0), (-62.0, 6.0), 3.8, mats["asphalt"], 10),
        # D6 Cable Car ascent road
        ("Road_D6_CableWay", (42.0, 52.0), (66.0, 96.0), 5.0, mats["asphalt"], 14),
        # D7 Observatory Ridge winding mountain ascent
        ("Road_D7_Ascent1", (-22.0, 52.0), (-58.0, 82.0), 4.8, mats["asphalt"], 14),
        ("Road_D7_Ascent2", (-58.0, 82.0), (-78.0, 102.0), 4.6, mats["asphalt"], 10),
    ]
    for rname, p0, p1, rw, rmat, rsegs in roads:
        create_road_ribbon(rname, p0, p1, rw, rmat, col_terrain, segs=rsegs)

    # Large Plazas & Aprons (D3 Fair Plaza, D5 Depot Yard, D6 Cable Car Plaza)
    for pname, sz, loc, pmat in [
        ("Plaza_D3_Fair", (28.0, 22.0, 0.06), (24.0, 34.0, 0.0), mats["cobble"]),
        ("Apron_D5_Depot", (42.0, 18.0, 0.06), (-22.0, -68.0, 0.0), mats["asphalt"]),
        ("Plaza_D6_Gondola", (26.0, 18.0, 0.06), (66.0, 92.0, terrain_height(66.0, 92.0)), mats["cobble"]),
    ]:
        pm = build_box_mesh(pname + "_m", sz, pmat, bevel=0.0)
        place_inst(pname, pm, loc, col_terrain)

    # D2 Frozen Skating Pond (large 24 x 32 m ice sheet!) + D0 Southern Ice Puddles
    pond_m = bpy.data.meshes.new("D2_FrozenPond_mesh")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, radius=1.0, segments=28)
    for v in bm.verts:
        v.co.x *= 12.2
        v.co.y *= 16.0
    bm.to_mesh(pond_m)
    bm.free()
    pond_m.materials.append(mats["ice"])
    place_inst("D2_FrozenPond", pond_m, (-38.0, 6.0, -0.06), col_terrain)

    puddle_m = bpy.data.meshes.new("Proto_IcePuddle")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, radius=1.0, segments=16)
    bm.to_mesh(puddle_m)
    bm.free()
    puddle_m.materials.append(mats["ice"])
    for i, (px, py, sx, sy, rz) in enumerate([
        (-5.2, -5.8, 2.2, 1.3, 18.0),
        (-1.4, -6.9, 2.6, 1.1, -8.0),
        (3.8, -6.5, 1.8, 1.0, 12.0),
    ]):
        place_inst(f"D0_IcePuddle_{i}", puddle_m, (px, py, 0.02), col_terrain, (0, 0, rz), (sx, sy, 1.0))

    # 3. Shared Architectural & Prop Prototypes (Linked Duplicates!)
    proto_th_main = build_townhouse_prototype("Proto_TH_Main", (11.2, 5.2, 6.4), mats, with_porch=True, skip_left_win=True)
    proto_th_wing = build_townhouse_prototype("Proto_TH_Wing", (5.0, 7.6, 6.1), mats, with_porch=False)
    proto_th_med = build_townhouse_prototype("Proto_TH_Med", (9.2, 5.4, 6.0), mats, with_porch=True)
    proto_th_wide = build_townhouse_prototype("Proto_TH_Wide", (12.0, 5.8, 6.6), mats, with_porch=False)
    proto_chalet = build_chalet_prototype(mats)
    proto_stall = build_stall_prototype(mats)
    proto_lamp = build_lamp_prototype(mats)
    proto_car = build_car_prototype(mats)
    proto_bench = build_bench_prototype(mats)
    proto_pine = build_pine_prototype(mats)
    proto_drift = build_drift_prototype(mats)

    # --- DISTRICT D0: Cozy Courtyard Hub (Exact Reference Match!) ---
    place_inst("D0_Townhouse_North", proto_th_main, (-2.2, 10.6, 0.0), col_arch)
    place_inst("D0_Townhouse_WestWing", proto_th_wing, (-8.8, 6.2, 0.0), col_arch)
    create_fence_run("D0_West_StoneWall", (-9.4, -7.2), (-9.4, 2.2), 0.92, mats["stone"], mats["snow"], col_props, 0.36)
    create_fence_run("D0_East_WoodFence_N", (9.6, 1.0), (9.6, 7.8), 1.18, mats["wood"], mats["snow"], col_props, 0.16)
    create_fence_run("D0_East_WoodFence_S", (9.6, -7.6), (9.6, -4.8), 1.18, mats["wood"], mats["snow"], col_props, 0.16)
    curb_m = build_box_mesh("D0_SouthCurb_m", (20.4, 0.45, 0.24), mats["stone"], 0.03)
    place_inst("D0_SouthCurb", curb_m, (0.0, -8.1, -0.04), col_props)

    # --- DISTRICT D0b: Lantern Alley (East of D0) ---
    for i, (bx, by, rz) in enumerate([
        (22.0, 6.5, 0.0), (35.0, 6.5, 0.0), (48.0, 6.5, 0.0),
        (24.0, -9.0, 180.0), (38.0, -9.0, 180.0),
    ]):
        place_inst(f"D0b_House_{i}", proto_th_med if i % 2 == 0 else proto_th_wide, (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))

    # --- DISTRICT D1: Old Cobblestone & Bakery Row (South of D0 & D0b) ---
    for i, (bx, by, rz) in enumerate([
        (-4.0, -24.5, 0.0), (22.0, -24.5, 0.0), (36.0, -24.5, 0.0), (50.0, -24.5, 0.0),
        (-24.0, -25.0, 0.0), (-42.0, -25.0, 0.0),
        (-2.0, -47.0, 180.0), (24.0, -47.0, 180.0), (40.0, -47.0, 180.0),
    ]):
        place_inst(f"D1_Shop_{i}", proto_th_med if i % 2 == 0 else proto_th_wide, (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))

    # --- DISTRICT D3: Town Hall Square & Winter Fair (North of D0) ---
    # Grand Town Hall + Clocktower at (24, 46)
    th_grand = build_townhouse_prototype("Proto_TownHall", (18.0, 8.0, 9.2), mats, with_porch=True)
    place_inst("D3_TownHall", th_grand, (24.0, 48.0, terrain_height(24.0, 48.0)), col_arch)
    ct_parts = [
        (bm_box((4.4, 4.4, 6.2), (0, 0, 3.1), 0.06), mats["cream"]),
        (bm_box((1.8, 0.2, 1.8), (0, -2.22, 4.5), 0.02), mats["glow_warm"]),
        (bm_cone(3.3, 0.15, 3.6, 6.2, segs=4), mats["snow"]),
    ]
    place_inst("D3_Clocktower", build_combined_mesh("D3_Clocktower_m", ct_parts), (24.0, 48.0, 9.2), col_arch)
    # Flanking townhouses around D3 square
    for i, (bx, by, rz) in enumerate([
        (2.0, 44.0, 0.0), (45.0, 44.0, 0.0), (46.0, 30.0, -90.0), (-3.0, 29.0, 90.0),
    ]):
        place_inst(f"D3_House_{i}", proto_th_wide, (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))
    # Winter Fair Market Stalls ring (8 stalls around plaza!)
    for i, (sx, sy, rz) in enumerate([
        (16.0, 38.0, -15.0), (24.0, 39.5, 0.0), (32.0, 38.0, 15.0),
        (15.5, 30.0, 90.0), (32.5, 30.0, -90.0),
        (19.0, 26.5, 180.0), (29.0, 26.5, 180.0),
    ]):
        place_inst(f"D3_Stall_{i}", proto_stall, (sx, sy, terrain_height(sx, sy)), col_props, (0, 0, rz))
    # Giant festive Christmas Pine in center of Town Hall Square!
    place_inst("D3_Festive_Tree", proto_pine, (24.0, 33.0, 0.0), col_nature, scale=(2.1, 2.1, 2.4))

    # --- DISTRICT D4: Alpine Chalet Alley (Elevated East Hillside) ---
    chalet_spots = [
        (82.0, 44.0, -90.0), (84.0, 22.0, -85.0), (82.0, 2.0, -95.0),
        (80.0, -18.0, -80.0), (82.0, -38.0, -90.0),
        (98.0, 42.0, -100.0), (98.0, 14.0, -90.0), (96.0, -14.0, -85.0),
        (56.0, 38.0, 90.0), (56.0, 16.0, 90.0), (56.0, -26.0, 90.0),
    ]
    for i, (cx, cy, rz) in enumerate(chalet_spots):
        place_inst(f"D4_Chalet_{i}", proto_chalet, (cx, cy, terrain_height(cx, cy) - 0.15), col_arch, (0, 0, rz))

    # --- DISTRICT D5: Municipal Snow-Plow Depot & Fleet Yard (South) ---
    depot_parts = [
        (bm_box((22.0, 10.5, 0.55), (0, 0, 0.275), 0.04), mats["stone"]),
        (bm_box((21.6, 10.0, 5.4), (0, 0, 3.25), 0.06), mats["brick"]),
        (bm_snow_cap((22.4, 10.8, 0.65), (0, 0, 5.95)), mats["snow"]),
        # 3 wide truck bays facing south/north (put on +Y north side facing the yard!)
        (bm_box((5.2, 0.30, 3.8), (-6.2, 5.05, 1.9), 0.03), mats["cream"]),
        (bm_box((4.4, 0.24, 3.4), (-6.2, 5.14, 1.7), 0.02), mats["iron"]),
        (bm_box((5.2, 0.30, 3.8), (0.0, 5.05, 1.9), 0.03), mats["cream"]),
        (bm_box((4.4, 0.24, 3.4), (0.0, 5.14, 1.7), 0.02), mats["iron"]),
        (bm_box((5.2, 0.30, 3.8), (6.2, 5.05, 1.9), 0.03), mats["cream"]),
        (bm_box((4.4, 0.24, 3.4), (6.2, 5.14, 1.7), 0.02), mats["iron"]),
        # Orange dispatch beacon on roof
        (bm_box((0.45, 0.45, 2.2), (8.5, 3.2, 7.2), 0.02), mats["iron"]),
        (bm_box((0.95, 0.95, 0.95), (8.5, 3.2, 8.6), 0.20), mats["glow_orange"]),
    ]
    place_inst("D5_Municipal_Depot", build_combined_mesh("D5_Depot_m", depot_parts), (-22.0, -82.0, 0.0), col_arch)
    # Salt storage dome next to Depot
    dome_m = bpy.data.meshes.new("D5_SaltDome_m")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=6.2)
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    bm.to_mesh(dome_m)
    bm.free()
    dome_m.materials.append(mats["cream"])
    smooth_mesh(dome_m)
    place_inst("D5_SaltDome", dome_m, (-48.0, -80.0, 0.0), col_arch)
    place_inst("D5_Dispatch_House", proto_th_med, (2.0, -82.0, 0.0), col_arch, (0, 0, 180.0))

    # --- DISTRICT D6: Cable Car Plaza & Gondola Station (North-East Ridge) ---
    gondola_parts = [
        (bm_box((16.0, 10.0, 5.8), (0, 0, 2.9), 0.06), mats["stone"]),
        (bm_box((14.5, 8.5, 3.6), (0, 0, 7.6), 0.05), mats["wood"]),
        (bm_snow_cap((15.8, 9.8, 0.7), (0, 0, 9.4)), mats["snow"]),
        (bm_box((6.0, 0.3, 3.8), (0, -5.05, 2.4), 0.02), mats["glow_warm"]),
    ]
    gx, gy = 68.0, 104.0
    place_inst("D6_Gondola_Station", build_combined_mesh("D6_Gondola_m", gondola_parts), (gx, gy, terrain_height(gx, gy) - 0.5), col_arch)
    # 3 Gondola Pylons marching down the ridge
    pylon_parts = [
        (bm_box((0.9, 0.9, 9.5), (0, 0, 4.75), 0.04), mats["iron"]),
        (bm_box((5.2, 0.6, 0.6), (0, 0, 9.2), 0.03), mats["iron"]),
        (bm_box((1.5, 1.5, 1.8), (2.2, 0, 7.2), 0.08), mats["glow_orange"]),
    ]
    proto_pylon = build_combined_mesh("Proto_Pylon", pylon_parts)
    for i, (px, py) in enumerate([(56.0, 86.0), (46.0, 70.0), (82.0, 118.0)]):
        place_inst(f"D6_Pylon_{i}", proto_pylon, (px, py, terrain_height(px, py) - 0.3), col_props, (0, 0, 32.0))
    place_inst("D6_SkiLodge_W", proto_chalet, (44.0, 92.0, terrain_height(44.0, 92.0) - 0.2), col_arch, (0, 0, -25.0))
    place_inst("D6_SkiLodge_E", proto_chalet, (92.0, 88.0, terrain_height(92.0, 88.0) - 0.2), col_arch, (0, 0, -110.0))

    # --- DISTRICT D7: Observatory Ridge & Mountain Lighthouse (North-West Peak) ---
    obs_parts = [
        (bm_cone(6.5, 6.2, 5.2, 0.0, segs=16), mats["cream"]),
        (bm_box((2.4, 2.0, 2.6), (0, -6.2, 1.3), 0.04), mats["brick"]),
    ]
    bm_d = bmesh.new()
    bmesh.ops.create_uvsphere(bm_d, u_segments=16, v_segments=10, radius=6.1)
    for v in bm_d.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    bmesh.ops.translate(bm_d, vec=(0, 0, 5.0), verts=bm_d.verts)
    obs_parts.append((bm_d, mats["car_blue"]))
    ox, oy = -42.0, 96.0
    place_inst("D7_Observatory", build_combined_mesh("D7_Obs_m", obs_parts, smooth=True), (ox, oy, terrain_height(ox, oy) - 0.5), col_arch)

    lh_parts = [
        (bm_cone(3.6, 2.2, 14.0, 0.0, segs=12), mats["cream"]),
        (bm_cone(3.2, 2.8, 3.0, 4.0, segs=12), mats["brick"]),
        (bm_cone(2.6, 2.3, 2.8, 9.2, segs=12), mats["brick"]),
        (bm_cone(2.4, 2.4, 2.4, 14.0, segs=12), mats["glow_orange"]),
        (bm_cone(2.8, 0.2, 2.5, 16.4, segs=12), mats["snow"]),
    ]
    lx, ly = -82.0, 106.0
    place_inst("D7_Lighthouse", build_combined_mesh("D7_Lighthouse_m", lh_parts, smooth=True), (lx, ly, terrain_height(lx, ly) - 0.5), col_arch)

    # --- DISTRICT D8: Western Pine Forest Ranger Cabin ---
    place_inst("D8_Ranger_Cabin", proto_chalet, (-88.0, 18.0, terrain_height(-88.0, 18.0) - 0.15), col_arch, (0, 0, 75.0))

    # 4. Props: Streetlamps, Benches, Parked Cars, Snowdrifts
    lamp_pts = [
        (-6.2, 4.6), (7.8, -5.2), (16.5, 0.2), (28.0, 0.2), (42.0, 0.2),
        (-10.8, -6.5), (-15.0, 12.0), (-15.0, 32.0), (-26.0, 16.0), (-50.0, 16.0),
        (13.5, 18.0), (13.5, 36.0), (35.0, 36.0), (35.0, 18.0),
        (-16.0, -17.0), (4.0, -17.0), (28.0, -17.0), (48.0, -17.0),
        (-36.0, -64.0), (-8.0, -64.0), (18.0, -64.0),
        (64.0, -24.0), (64.0, 8.0), (64.0, 38.0),
        (52.0, 72.0), (64.0, 86.0), (-36.0, 68.0), (-62.0, 86.0),
    ]
    for i, (lx, ly) in enumerate(lamp_pts):
        place_inst(f"Lamp_{i:02d}", proto_lamp, (lx, ly, terrain_height(lx, ly)), col_props)

    bench_pts = [
        (-8.1, -1.6, 90.0), (-3.8, 5.2, 0.0),
        (-24.0, 6.0, 90.0), (-52.0, 6.0, -90.0), (-38.0, -11.0, 180.0), (-38.0, 23.0, 0.0),
        (18.0, 34.0, 90.0), (30.0, 34.0, -90.0),
    ]
    for i, (bx, by, rz) in enumerate(bench_pts):
        place_inst(f"Bench_{i:02d}", proto_bench, (bx, by, terrain_height(bx, by)), col_props, (0, 0, rz))

    car_pts = [
        (5.8, -2.6, -18.0), (26.0, -4.2, 90.0), (44.0, -4.2, 86.0),
        (-18.0, -16.2, 90.0), (18.0, -40.2, 88.0), (42.0, -40.2, -92.0),
        (-32.0, -72.0, 0.0), (-26.0, -72.0, 4.0), (-14.0, -72.0, -6.0),
        (71.0, 12.0, 175.0), (71.0, -26.0, 5.0), (62.0, 86.0, 25.0),
    ]
    for i, (cx, cy, rz) in enumerate(car_pts):
        place_inst(f"Car_{i:02d}", proto_car, (cx, cy, terrain_height(cx, cy)), col_props, (0, 0, rz))

    # Organic Snowdrifts along wall joints & park banks
    drifts = [
        ((-5.2, 7.6), (2.4, 1.3, 0.55), 8.0),
        ((3.6, 7.5), (2.2, 1.1, 0.48), -12.0),
        ((-8.6, 1.2), (1.3, 2.1, 0.45), 4.0),
        ((8.7, 5.4), (1.2, 2.4, 0.52), -6.0),
        ((-7.6, -6.8), (2.2, 1.4, 0.46), -14.0),
        ((-26.0, 18.0), (4.5, 2.8, 0.9), 20.0),
        ((-50.0, 18.0), (5.0, 3.2, 1.1), -15.0),
        ((-50.0, -8.0), (4.8, 3.0, 0.95), 12.0),
        ((14.0, 44.0), (3.8, 2.2, 0.85), -8.0),
        ((36.0, 44.0), (4.0, 2.4, 0.90), 14.0),
        ((-60.0, -76.0), (5.5, 3.4, 1.2), 5.0),
    ]
    for i, ((dx, dy), sc, rz) in enumerate(drifts):
        place_inst(f"Drift_{i:02d}", proto_drift, (dx, dy, terrain_height(dx, dy) - 0.05), col_nature, (0, 0, rz), sc)

    # 5. Instanced Winter Pine Forest (~165 varied pines across D2, D8, D4, D6, D7 & alpine border!)
    rng = random.Random(2026)
    pine_coords: list[tuple[float, float, float]] = [
        # D0 signature courtyard pines
        (-10.8, 3.8, 0.82), (11.6, 7.6, 0.88),
    ]
    # D2 Pine Park clusters around pond
    for _ in range(38):
        px = rng.uniform(-64.0, -16.0)
        py = rng.uniform(-34.0, 48.0)
        # Keep out of pond and park roads
        if math.hypot((px + 38.0) / 15.5, (py - 6.0) / 19.5) < 1.0:
            continue
        if abs(py - 28.0) < 4.0 or abs(px + 62.0) < 4.0 or abs(py + 14.0) < 4.5:
            continue
        pine_coords.append((px, py, rng.uniform(0.85, 1.35)))

    # D8 Western Pine Forest (dense!)
    for _ in range(48):
        px = rng.uniform(-108.0, -68.0)
        py = rng.uniform(-44.0, 56.0)
        if abs(py - 6.0) < 4.5 or math.hypot(px + 88.0, py - 18.0) < 10.0:
            continue
        pine_coords.append((px, py, rng.uniform(0.95, 1.65)))

    # D4, D6, D7 alpine slopes & ridges
    for _ in range(42):
        px = rng.uniform(-104.0, 108.0)
        py = rng.uniform(58.0, 122.0)
        if math.hypot(px + 42.0, py - 96.0) < 12.0 or math.hypot(px + 82.0, py - 106.0) < 10.0:
            continue
        if math.hypot(px - 68.0, py - 104.0) < 16.0 or math.hypot(px - 44.0, py - 92.0) < 9.0:
            continue
        pine_coords.append((px, py, rng.uniform(1.0, 1.75)))

    # East chalet hillside & South-West depot buffer pines
    for _ in range(36):
        side = rng.choice(["E", "SW"])
        if side == "E":
            px, py = rng.uniform(74.0, 114.0), rng.uniform(-60.0, 56.0)
            if abs(px - 82.0) < 7.0 or abs(px - 98.0) < 7.0:
                continue
        else:
            px, py = rng.uniform(-108.0, -56.0), rng.uniform(-92.0, -48.0)
            if abs(py + 68.0) < 6.0:
                continue
        pine_coords.append((px, py, rng.uniform(0.95, 1.55)))

    for i, (px, py, sc) in enumerate(pine_coords):
        tz = terrain_height(px, py) - 0.12
        tilt = (rng.uniform(-3.0, 3.0), rng.uniform(-3.0, 3.0), rng.uniform(0.0, 360.0))
        place_inst(f"Pine_{i:03d}", proto_pine, (px, py, tz), col_nature, tilt, (sc, sc, sc * rng.uniform(0.92, 1.12)))

    # 6. Import REAL Gameplay Hero GLBs in D0 Courtyard for 1:1 Scale Verification
    import_glb_at("player_cleaner", (0.25, -1.75, 0.0), -68.0, col_heroes)
    import_glb_at("snow_blower", (-0.65, -2.10, 0.0), -68.0, col_heroes)
    import_glb_at("helper_worker", (2.6, -4.3, 0.0), 120.0, col_heroes)
    import_glb_at("unload_station", (-6.2, -2.2, 0.0), -25.0, col_heroes)

    # 7. EEVEE Lighting & World (calibrated to Godot 4.8 Mobile / GL Compatibility)
    world = bpy.data.worlds.new("WinterWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#9EC0EB")
    bg.inputs["Strength"].default_value = 0.85

    sun_data = bpy.data.lights.new(name="Sun_Key", type="SUN")
    sun_data.energy = 3.9
    sun_data.color = srgb_to_linear("#FFF5E4")[:3]
    sun_data.angle = math.radians(3.5)
    sun_obj = bpy.data.objects.new("Sun_Key", sun_data)
    sun_obj.rotation_euler = Euler((math.radians(46.0), math.radians(12.0), math.radians(-38.0)), "XYZ")
    link_obj(sun_obj, col_cam)

    fill_data = bpy.data.lights.new(name="Sun_CoolFill", type="SUN")
    fill_data.energy = 0.55
    fill_data.color = srgb_to_linear("#8EB8F0")[:3]
    fill_data.use_shadow = False
    fill_obj = bpy.data.objects.new("Sun_CoolFill", fill_data)
    fill_obj.rotation_euler = Euler((math.radians(62.0), math.radians(-10.0), math.radians(140.0)), "XYZ")
    link_obj(fill_obj, col_cam)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 16
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = False
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.view_settings.exposure = 0.0
    scene.render.image_settings.file_format = "PNG"

    blend_path = WORK_DIR / "phase1_greybox.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    def make_cam(name: str, loc: tuple[float, float, float], target: tuple[float, float, float], vfov_deg: float) -> bpy.types.Object:
        cd = bpy.data.cameras.new(name)
        cd.lens_unit = "FOV"
        cd.sensor_fit = "VERTICAL"
        cd.angle_y = math.radians(vfov_deg)
        cd.clip_start = 0.2
        cd.clip_end = 800.0
        co = bpy.data.objects.new(name, cd)
        co.location = loc
        co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        link_obj(co, col_cam)
        return co

    # RENDER 1: Game Camera 2.5D (exact Godot offset (0, -11.25, 15.5), vFOV 28.0 deg)
    scene.camera = make_cam("Cam_Game_2_5D", (0.0, -11.75, 15.5), (0.0, -0.5, 0.0), 28.0)
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 720
    scene.render.filepath = str(WORK_DIR / "phase1_game_cam_raw.png")
    bpy.ops.render.render(write_still=True)

    # RENDER 2: Full 224x224 m 10-District Isometric Overview
    cam_iso = make_cam("Cam_Overview_Iso", (145.0, -210.0, 175.0), (0.0, 12.0, 0.0), 36.0)
    scene.camera = cam_iso
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 960
    scene.render.filepath = str(WORK_DIR / "phase1_overview_iso_raw.png")
    bpy.ops.render.render(write_still=True)

    # Project district 3D labels to 2D pixel coords for clean map annotation!
    from bpy_extras.object_utils import world_to_camera_view
    import json

    district_markers = [
        ("D0: Hub Courtyard", (0.0, 0.0, 3.0)),
        ("D0b: Lantern Alley", (32.0, -1.0, 3.0)),
        ("D1: Bakery Row", (18.0, -28.0, 3.0)),
        ("D2: Pine Park & Pond", (-38.0, 6.0, 2.0)),
        ("D3: Town Hall Fair", (24.0, 36.0, 12.0)),
        ("D4: Alpine Chalets", (84.0, 12.0, 9.0)),
        ("D5: Municipal Depot", (-22.0, -76.0, 9.0)),
        ("D6: Cable Car Plaza", (68.0, 96.0, 15.0)),
        ("D7: Observatory & Lighthouse", (-60.0, 100.0, 18.0)),
        ("D8: West Pine Forest", (-90.0, 10.0, 8.0)),
    ]
    projected = []
    for label, pt in district_markers:
        co = world_to_camera_view(scene, cam_iso, Vector(pt))
        px = int(co.x * 1600)
        py = int((1.0 - co.y) * 960)
        projected.append({"label": label, "x": px, "y": py})
    (WORK_DIR / "district_labels.json").write_text(json.dumps(projected), encoding="utf-8")

    # RENDER 3: Character-Level Scale Check (showing D0 + Town Hall & Ridge skyline!)
    scene.camera = make_cam("Cam_Character_Scale", (4.6, -8.2, 2.10), (-1.4, 0.8, 1.45), 40.0)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = str(OUT_DIR / "phase1_character_scale.png")
    bpy.ops.render.render(write_still=True)

    # Stats: unique mesh tris vs total instanced tris
    unique_tris = 0
    for m in bpy.data.meshes:
        m.calc_loop_triangles()
        unique_tris += len(m.loop_triangles)
    inst_tris = 0
    for o in bpy.data.objects:
        if o.type == "MESH" and o.data:
            inst_tris += len(o.data.loop_triangles)
    print(f"PHASE1_V2_DONE unique_tris={unique_tris} instanced_tris={inst_tris} objects={len(bpy.data.objects)}")


if __name__ == "__main__":
    build_scene()
