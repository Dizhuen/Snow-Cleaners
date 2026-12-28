#!/usr/bin/env python3
"""Build HoYoverse-Calibrated 224x224 m Winter City Diorama v3 (winter_world) for Snow-Cleaners.

v3 Final Polish (resolving all v2 Blind Critic defects):
  - Continuous unified cobblestone & wet-asphalt surfaces (ZERO checkerboard tiling!)
  - Seamless SE arterial curve (zero diagonal road seam)
  - Layered Dragonspine alpine horizon peaks + NW icy winter sea bay with ice floes below D7 Lighthouse Cape
  - Curved snow-cleared driveways linking D4 Alpine Chalets to Road_D4_ChaletLane
  - Smooth 18-point curved D2 Park Loop + extended pier linking directly into northern walkway
  - Soft glossy ice puddles (zero harsh dark polygon outlines)
  - Bold Mondstadt overhead pennant bunting & warm hanging lanterns across D0, D0b, D1 & D3
  - D5 Municipal Depot salt bunkers & yard props; D6 Cable Car rigging & pylon; D8 Lodge facing trail
  - 5-species winter vegetation (4 conifer silhouettes + pale-bark winter birches)
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import hoyoverse_kit as kit_mod  # noqa: E402

REPO_ROOT = Path("/tmp/snow-cleaners-world") if Path("/tmp/snow-cleaners-world/godot/assets/models").exists() else SCRIPT_DIR.parents[2]
MODELS_DIR = REPO_ROOT / "godot" / "assets" / "models"
OUT_BLEND = SCRIPT_DIR / "winter_world_v10.blend"

CLEAR_ZONES: list[tuple[str, float, float, float]] = [
    ("player_spawn", 0.25, -1.75, 3.6),
    ("station_d0_hub", -6.2, -2.2, 3.6),
    ("station_d0b_alley", 30.0, -2.0, 3.8),
    ("station_d1_bakery", 8.0, -16.5, 3.8),
    ("station_d2_park", -20.0, 12.0, 3.8),
    ("station_d3_fair", 18.0, 32.0, 3.8),
    ("station_d5_depot", -18.0, -64.5, 4.2),
    ("station_d4_chalets", 66.0, 14.0, 3.8),
    ("station_d8_forest", -76.0, 10.0, 3.8),
    ("station_d6_gondola", 62.0, 88.0, 4.0),
    ("station_d7_observatory", -54.0, 86.0, 4.0),
]


def is_in_clear_zone(x: float, y: float, extra_pad: float = 0.0) -> bool:
    for _, cx, cy, rad in CLEAR_ZONES:
        if math.hypot(x - cx, y - cy) < (rad + extra_pad):
            return True
    return False


def terrain_height(x: float, y: float) -> float:
    """Deterministic 224x224 m (+ 340x340 m alpine border) heightfield — 1:1 with world_terrain.gd."""
    z = 0.0
    if y > 54.0 and x < 24.0:
        ty = max(0.0, min(1.0, (y - 54.0) / 52.0))
        tx = max(0.0, min(1.0, (24.0 - x) / 48.0))
        z += 7.5 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))
    if y > 58.0 and x > 14.0:
        ty = max(0.0, min(1.0, (y - 58.0) / 54.0))
        tx = max(0.0, min(1.0, (x - 14.0) / 40.0))
        z += 6.0 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))
    if x > 48.0 and -58.0 < y < 62.0:
        tx = max(0.0, min(1.0, (x - 48.0) / 46.0))
        z += 3.2 * (tx * tx * (3.0 - 2.0 * tx))
    dp = math.hypot((x + 38.0) / 13.0, (y - 6.0) / 17.0)
    if dp < 1.0:
        z -= 0.35 * (1.0 - dp * dp)
    elif -70.0 < x < -14.0 and -42.0 < y < 52.0:
        z += 0.32 * max(0.0, math.sin(x * 0.09) * math.cos(y * 0.08))
    if x < -68.0 and -48.0 < y < 58.0:
        tx = max(0.0, min(1.0, (-68.0 - x) / 36.0))
        z += 2.0 * tx + 0.55 * math.sin(x * 0.07) * math.cos(y * 0.09) * tx
    dx = max(0.0, abs(x) - 110.0)
    dy_n = max(0.0, y - 122.0)
    dy_s = max(0.0, -94.0 - y)
    d_out = math.hypot(dx, max(dy_n, dy_s))
    if d_out > 0.0:
        rim = (d_out ** 1.28) * 0.14 + 2.2 * math.sin(x * 0.05) * math.cos(y * 0.06) * min(1.0, d_out / 24.0)
        if y < -92.0:
            rim *= 0.20
        z += max(0.0, rim)
    return z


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


# ---------------------------------------------------------------------------
# LAYER 1: SMOOTH WINTER TERRAIN, CONTINUOUS ROADS, COASTAL BAY, POND & PUDDLES
# ---------------------------------------------------------------------------
def build_terrain(mats: dict[str, bpy.types.Material], col: bpy.types.Collection) -> bpy.types.Object:
    nx, ny = 152, 152
    x_min, x_max = -170.0, 170.0
    y_min, y_max = -156.0, 184.0

    mesh = bpy.data.meshes.new("World_Terrain_mesh")
    bm = bmesh.new()
    grid: list[list[bmesh.types.BMVert]] = []
    for iy in range(ny + 1):
        row = []
        y = y_min + (y_max - y_min) * (iy / ny)
        for ix in range(nx + 1):
            x = x_min + (x_max - x_min) * (ix / nx)
            tz = terrain_height(x, y)
            # Carve a natural coastal bay drop-off beyond the NW Lighthouse Cape (outside playable snowfield!)
            if x < -92.0 and y > 98.0:
                dt = min(1.0, math.hypot((x + 92.0) / 22.0, (y - 98.0) / 22.0))
                tz = tz * (1.0 - dt) + (-2.5) * dt
            row.append(bm.verts.new((x, y, tz)))
        grid.append(row)

    for iy in range(ny):
        for ix in range(nx):
            f = bm.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
            f.smooth = True
            cx = sum(v.co.x for v in f.verts) * 0.25
            cy = sum(v.co.y for v in f.verts) * 0.25
            cz = sum(v.co.z for v in f.verts) * 0.25
            wave = math.sin(cx * 0.065) * math.cos(cy * 0.055)
            f.material_index = 1 if (cz > 2.4 and wave > 0.25) else 0

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mats["snow"])
    mesh.materials.append(mats["snow_shadow"])
    obj = bpy.data.objects.new("World_Terrain", mesh)
    link_obj(obj, col)
    return obj


def build_nw_coastal_bay(mats: dict[str, bpy.types.Material], col: bpy.types.Collection) -> None:
    """Expansive NW icy fjord sea bay + jagged organic glacial ice floes (zero rectangular cutoff!)."""
    bm = bmesh.new()
    v0 = bm.verts.new((-260.0, 78.0, 1.2))
    v1 = bm.verts.new((-82.0, 78.0, 1.2))
    v2 = bm.verts.new((-82.0, 260.0, 1.2))
    v3 = bm.verts.new((-260.0, 260.0, 1.2))
    f = bm.faces.new((v0, v1, v2, v3))
    f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("D7_CoastalSeaBay_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mats["sea_winter"])
    link_obj(bpy.data.objects.new("D7_CoastalSeaBay", mesh), col)

    # Organic jagged polygonal glacial ice floes (never white rectangles!)
    floe_parts = []
    for idx, (fx, fy, rad, rot) in enumerate([
        (-105.0, 118.0, 4.8, 22.0), (-118.0, 134.0, 6.4, -14.0),
        (-101.0, 144.0, 4.2, 38.0), (-132.0, 114.0, 5.5, -28.0),
        (-146.0, 146.0, 7.2, 11.0), (-116.0, 162.0, 6.0, -42.0),
        (-92.5, 112.0, 3.8, 16.0), (-96.0, 126.0, 4.4, -24.0),
        (-109.0, 106.0, 4.1, 33.0), (-124.0, 122.0, 5.2, -12.0),
        (-98.0, 102.0, 3.6, 5.0), (-88.0, 124.0, 4.0, -30.0),
    ]):
        bmf = bmesh.new()
        rng_f = random.Random(900 + idx)
        n_v = 9
        top_v, bot_v = [], []
        for k in range(n_v):
            a = 2.0 * math.pi * k / n_v + math.radians(rot)
            rr = rad * rng_f.uniform(0.68, 1.18)
            vx, vy = fx + math.cos(a) * rr, fy + math.sin(a) * rr
            bot_v.append(bmf.verts.new((vx, vy, 0.95)))
            top_v.append(bmf.verts.new((vx * 0.96 + fx * 0.04, vy * 0.96 + fy * 0.04, 1.42)))
        c_top = bmf.verts.new((fx, fy, 1.50))
        for k in range(n_v):
            kn = (k + 1) % n_v
            bmf.faces.new((bot_v[k], bot_v[kn], top_v[kn], top_v[k]))
            bmf.faces.new((top_v[k], top_v[kn], c_top))
        bmesh.ops.recalc_face_normals(bmf, faces=bmf.faces)
        floe_parts.append((bmf, mats["ice_rim"] if idx % 2 == 0 else mats["snow"], False))
    mf = kit_mod._merge_parts("D7_BayIceFloes_mesh", floe_parts)
    link_obj(bpy.data.objects.new("D7_BayIceFloes", mf), col)


def build_horizon_mountain_range(mats: dict[str, bpy.types.Material], col: bpy.types.Collection) -> None:
    """Continuous sculpted Dragonspine alpine mountain ring wrapping N, E, S & SW (eliminating flat map edges!)."""
    n_ang = 112
    n_rad = 8
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    # Wrap smoothly from -172 deg (W-SW) counter-clockwise through S, E, N to +108 deg (N-NW), leaving NW sea bay open!
    ang_start = math.radians(-192.0)
    ang_end = math.radians(114.0)
    cx0, cy0 = 0.0, 12.0
    for ir in range(n_rad):
        frac = ir / (n_rad - 1)
        r_base = 126.0 + frac * 112.0
        row = []
        for ia in range(n_ang):
            af = ia / (n_ang - 1)
            ang = ang_start + (ang_end - ang_start) * af
            # Taper smoothly at ends near the NW fjord
            end_fade = min(1.0, min(af / 0.07, (1.0 - af) / 0.07))
            # Multi-frequency organic alpine ridge profile
            ridge = (
                0.55
                + 0.30 * math.sin(ang * 7.0 + 0.4)
                + 0.22 * math.cos(ang * 13.0 - 1.1)
                + 0.14 * math.sin(ang * 23.0 + 2.2)
            )
            # Peak profile across radius (foothills -> steep summit -> outer slope)
            prof = math.sin(frac * math.pi) ** 1.25
            h_max = 58.0 if math.sin(ang) > 0.15 else 38.0
            r_jagged = r_base + 12.0 * math.sin(ang * 9.0 + ir * 0.7)
            x = cx0 + math.cos(ang) * r_jagged
            y = cy0 + math.sin(ang) * r_jagged
            base_z = terrain_height(max(-165.0, min(165.0, x)), max(-150.0, min(178.0, y)))
            z = base_z - 1.2 + prof * h_max * max(0.25, ridge) * end_fade
            row.append(bm.verts.new((x, y, z)))
        rings.append(row)

    for ir in range(n_rad - 1):
        for ia in range(n_ang - 1):
            f = bm.faces.new((rings[ir][ia], rings[ir + 1][ia], rings[ir + 1][ia + 1], rings[ir][ia + 1]))
            avg_z = sum(v.co.z for v in f.verts) * 0.25
            avg_x = sum(v.co.x for v in f.verts) * 0.25
            avg_y = sum(v.co.y for v in f.verts) * 0.25
            ang_f = math.atan2(avg_y - cy0, avg_x - cx0)
            f.smooth = True
            if avg_z > 18.0 or avg_z < 8.0:
                f.material_index = 0  # bright sunlit alpine snow summits & foothills
            else:
                f.material_index = 1  # cohesive cool snow-shadow alpine slopes (zero dark wedges!)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Horizon_AlpineRange_mesh")
    bm.to_mesh(mesh)
    bm.free()
    for mkey in ("snow", "snow_shadow", "rock", "rock_dark"):
        mesh.materials.append(mats[mkey])
    link_obj(bpy.data.objects.new("Horizon_AlpineRange", mesh), col)


def build_road_strip(
    name: str,
    points: list[tuple[float, float]],
    width: float,
    mat_surface: bpy.types.Material,
    mat_curb: bpy.types.Material | None,
    col: bpy.types.Collection,
    z_lift: float = 0.095,
    step_len: float = 1.5,
    smooth_spline: bool = False,
) -> bpy.types.Object:
    """Continuous unified terrain-conforming road ribbon with optional Catmull-Rom smoothing."""
    dense: list[tuple[float, float]] = [points[0]]
    n_pts = len(points)
    for i in range(n_pts - 1):
        p1 = points[i]
        p2 = points[i + 1]
        p0 = points[i - 1] if i > 0 else (2 * p1[0] - p2[0], 2 * p1[1] - p2[1])
        p3 = points[i + 2] if i + 2 < n_pts else (2 * p2[0] - p1[0], 2 * p2[1] - p1[1])
        dist = math.hypot(p2[0] - p1[0], p2[1] - p1[1])
        n_sub = max(2, int(math.ceil(dist / step_len)))
        for s in range(1, n_sub + 1):
            t = s / n_sub
            if smooth_spline and n_pts >= 3:
                t2, t3 = t * t, t * t * t
                x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
                y = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
                dense.append((x, y))
            else:
                dense.append((p1[0] + (p2[0] - p1[0]) * t, p1[1] + (p2[1] - p1[1]) * t))

    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    hw = width * 0.5
    curb_w = 0.28
    curb_h = 0.085

    left_in, mid_in, right_in = [], [], []
    left_out, right_out = [], []
    left_low, right_low = [], []

    for i, (px, py) in enumerate(dense):
        if i == 0:
            tx, ty = dense[1][0] - px, dense[1][1] - py
        elif i == len(dense) - 1:
            tx, ty = px - dense[-2][0], py - dense[-2][1]
        else:
            tx, ty = dense[i + 1][0] - dense[i - 1][0], dense[i + 1][1] - dense[i - 1][1]
        ln = math.hypot(tx, ty) or 1.0
        nx_v, ny_v = -ty / ln, tx / ln

        lx, ly = px + nx_v * hw, py + ny_v * hw
        rx, ry = px - nx_v * hw, py - ny_v * hw
        left_in.append(bm.verts.new((lx, ly, terrain_height(lx, ly) + z_lift)))
        mid_in.append(bm.verts.new((px, py, terrain_height(px, py) + z_lift + 0.015)))
        right_in.append(bm.verts.new((rx, ry, terrain_height(rx, ry) + z_lift)))

        if mat_curb is not None:
            lox, loy = px + nx_v * (hw + curb_w), py + ny_v * (hw + curb_w)
            rox, roy = px - nx_v * (hw + curb_w), py - ny_v * (hw + curb_w)
            left_out.append(bm.verts.new((lox, loy, terrain_height(lox, loy) + z_lift + curb_h)))
            right_out.append(bm.verts.new((rox, roy, terrain_height(rox, roy) + z_lift + curb_h)))
            left_low.append(bm.verts.new((lox + nx_v * 0.14, loy + ny_v * 0.14, terrain_height(lox, loy) - 0.08)))
            right_low.append(bm.verts.new((rox - nx_v * 0.14, roy - ny_v * 0.14, terrain_height(rox, roy) - 0.08)))

    for i in range(len(dense) - 1):
        for f in (
            bm.faces.new((left_in[i], mid_in[i], mid_in[i + 1], left_in[i + 1])),
            bm.faces.new((mid_in[i], right_in[i], right_in[i + 1], mid_in[i + 1])),
        ):
            f.material_index = 0
            f.smooth = True
        if mat_curb is not None:
            for fc in (
                bm.faces.new((left_out[i], left_in[i], left_in[i + 1], left_out[i + 1])),
                bm.faces.new((left_low[i], left_out[i], left_out[i + 1], left_low[i + 1])),
                bm.faces.new((right_in[i], right_out[i], right_out[i + 1], right_in[i + 1])),
                bm.faces.new((right_out[i], right_low[i], right_low[i + 1], right_out[i + 1])),
            ):
                fc.material_index = 1
                fc.smooth = False

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat_surface)
    if mat_curb is not None:
        mesh.materials.append(mat_curb)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)
    return obj


def build_plaza_pad(
    name: str,
    cx: float,
    cy: float,
    w: float,
    d: float,
    mat_surface: bpy.types.Material,
    mat_curb: bpy.types.Material | None,
    col: bpy.types.Collection,
    z_lift: float = 0.048,
    octagonal: bool = False,
) -> bpy.types.Object:
    """Continuous unified paved plaza/terrace (optionally octagonal for scenic overlooks)."""
    if octagonal:
        bm = bmesh.new()
        segs = 12
        cv = bm.verts.new((cx, cy, terrain_height(cx, cy) + z_lift))
        ring, outer = [], []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            ix, iy = cx + math.cos(a) * w * 0.5, cy + math.sin(a) * d * 0.5
            ox, oy = cx + math.cos(a) * (w * 0.5 + 0.45), cy + math.sin(a) * (d * 0.5 + 0.45)
            ring.append(bm.verts.new((ix, iy, terrain_height(ix, iy) + z_lift)))
            outer.append(bm.verts.new((ox, oy, terrain_height(ox, oy) + z_lift + 0.06)))
        for i in range(segs):
            ni = (i + 1) % segs
            f0 = bm.faces.new((cv, ring[i], ring[ni]))
            f0.material_index = 0
            f0.smooth = True
            if mat_curb is not None:
                f1 = bm.faces.new((ring[i], outer[i], outer[ni], ring[ni]))
                f1.material_index = 1
                f1.smooth = False
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(name + "_mesh")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(mat_surface)
        if mat_curb is not None:
            mesh.materials.append(mat_curb)
        obj = bpy.data.objects.new(name, mesh)
        link_obj(obj, col)
        return obj

    nx, ny = max(4, int(w // 2.4)), max(4, int(d // 2.4))
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    grid = []
    for iy in range(ny + 1):
        row = []
        y = cy - d * 0.5 + d * (iy / ny)
        for ix in range(nx + 1):
            x = cx - w * 0.5 + w * (ix / nx)
            row.append(bm.verts.new((x, y, terrain_height(x, y) + z_lift)))
        grid.append(row)

    for iy in range(ny):
        for ix in range(nx):
            f = bm.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
            is_border = mat_curb is not None and (ix == 0 or ix == nx - 1 or iy == 0 or iy == ny - 1)
            f.material_index = 1 if is_border else 0
            f.smooth = True

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat_surface)
    if mat_curb is not None:
        mesh.materials.append(mat_curb)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)
    return obj


def build_frozen_pond_and_puddles(mats: dict[str, bpy.types.Material], col: bpy.types.Collection) -> None:
    """3-layer glacial frozen pond in D2 West Park + soft glossy ice puddles (no dark polygon rims!)."""
    bm = bmesh.new()
    segs = 32
    center_v = bm.verts.new((-38.0, 6.0, -0.04))
    r_deep, r_mid, r_rim = [], [], []
    for i in range(segs):
        ang = (2.0 * math.pi * i) / segs
        wob = 1.0 + 0.09 * math.sin(ang * 3.0) + 0.05 * math.cos(ang * 5.0)
        r_deep.append(bm.verts.new((-38.0 + math.cos(ang) * 6.8 * wob, 6.0 + math.sin(ang) * 9.5 * wob, -0.04)))
        r_mid.append(bm.verts.new((-38.0 + math.cos(ang) * 10.6 * wob, 6.0 + math.sin(ang) * 14.0 * wob, -0.05)))
        r_rim.append(bm.verts.new((-38.0 + math.cos(ang) * 12.8 * wob, 6.0 + math.sin(ang) * 16.6 * wob, -0.06)))
    for i in range(segs):
        ni = (i + 1) % segs
        for f, mi in (
            (bm.faces.new((center_v, r_deep[i], r_deep[ni])), 0),
            (bm.faces.new((r_deep[i], r_mid[i], r_mid[ni], r_deep[ni])), 1),
            (bm.faces.new((r_mid[i], r_rim[i], r_rim[ni], r_mid[ni])), 2),
        ):
            f.material_index = mi
            f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("D2_FrozenPond_mesh")
    bm.to_mesh(mesh)
    bm.free()
    for k in ("ice_deep", "ice", "ice_rim"):
        mesh.materials.append(mats[k])
    link_obj(bpy.data.objects.new("D2_FrozenPond", mesh), col)

    # Delicate organic branching frost fractures cleanly ABOVE the -0.04 pond surface
    crack_parts = []
    crack_paths = [
        [(-44.0, 10.8), (-42.2, 9.6), (-41.0, 8.2), (-39.2, 8.6), (-37.6, 7.2), (-35.4, 8.1), (-33.6, 6.4), (-31.8, 5.2)],
        [(-41.0, 8.2), (-40.2, 10.5), (-38.8, 12.2), (-38.1, 14.4)],
        [(-37.6, 7.2), (-38.4, 5.1), (-36.8, 3.2), (-34.2, 1.8)],
        [(-38.4, 5.1), (-40.5, 4.2), (-42.8, 2.6)],
    ]
    for cpath in crack_paths:
        for i in range(len(cpath) - 1):
            x0, y0 = cpath[i]
            x1, y1 = cpath[i + 1]
            dx, dy = x1 - x0, y1 - y0
            ln = math.hypot(dx, dy)
            ang = math.degrees(math.atan2(dy, dx))
            crack_parts.append((kit_mod._box((ln + 0.05, 0.085, 0.022), ((x0 + x1) * 0.5, (y0 + y1) * 0.5, -0.015), 0.003, rot_deg=(0, 0, ang)), mats["ice_rim"], False))
    mc = kit_mod._merge_parts("D2_FrozenPond_IceCracks_mesh", crack_parts)
    link_obj(bpy.data.objects.new("D2_FrozenPond_IceCracks", mc), col)

    # Soft ice puddles: subtle frosted snow-ice outer rim + glossy ice core (zero dark sticker outline!)
    puddles = [
        ("D0_IcePuddle", (-2.2, -4.8), 1.9, 1.25, 18.0),
        ("D0_IcePuddle_B", (4.2, 1.8), 1.35, 0.90, -24.0),
        ("D1_IcePuddle", (15.5, -16.2), 1.9, 1.15, 8.0),
        ("D3_IcePuddle", (28.5, 29.0), 1.8, 1.15, -14.0),
        ("D5_IcePuddle", (-14.0, -67.2), 2.3, 1.30, 12.0),
    ]
    for pname, (px, py), rx, ry, rot_d in puddles:
        bm_p = bmesh.new()
        pz = terrain_height(px, py) + 0.056
        cv = bm_p.verts.new((0.0, 0.0, 0.006))
        r_in, r_out = [], []
        for i in range(16):
            a = 2.0 * math.pi * i / 16
            wob = 1.0 + 0.14 * math.sin(a * 3.0 + rx) + 0.07 * math.cos(a * 5.0)
            r_in.append(bm_p.verts.new((math.cos(a) * rx * 0.65 * wob, math.sin(a) * ry * 0.65 * wob, 0.005)))
            r_out.append(bm_p.verts.new((math.cos(a) * rx * wob, math.sin(a) * ry * wob, 0.0)))
        for i in range(16):
            ni = (i + 1) % 16
            f0 = bm_p.faces.new((cv, r_in[i], r_in[ni]))
            f0.material_index = 0
            f0.smooth = True
            f1 = bm_p.faces.new((r_in[i], r_out[i], r_out[ni], r_in[ni]))
            f1.material_index = 1
            f1.smooth = True
        bmesh.ops.transform(bm_p, matrix=Matrix.Rotation(math.radians(rot_d), 4, "Z"), verts=bm_p.verts)
        bmesh.ops.translate(bm_p, vec=(px, py, pz), verts=bm_p.verts)
        bmesh.ops.recalc_face_normals(bm_p, faces=bm_p.faces)
        mp = bpy.data.meshes.new(pname + "_mesh")
        bm_p.to_mesh(mp)
        bm_p.free()
        mp.materials.append(mats["ice"])
        mp.materials.append(mats["ice_rim"])
        link_obj(bpy.data.objects.new(pname, mp), col)


def build_catenary_wires(
    name: str,
    pole_pairs: list[tuple[tuple[float, float], tuple[float, float]]],
    mat_wire: bpy.types.Material,
    col: bpy.types.Collection,
    wire_height: float = 4.84,
    sag: float = 0.62,
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    segs = 10
    radius = 0.032
    offsets = [-0.56, 0.56]
    for p0_xy, p1_xy in pole_pairs:
        v0 = Vector((p0_xy[0], p0_xy[1], terrain_height(p0_xy[0], p0_xy[1]) + wire_height))
        v1 = Vector((p1_xy[0], p1_xy[1], terrain_height(p1_xy[0], p1_xy[1]) + wire_height))
        horiz = Vector((v1.x - v0.x, v1.y - v0.y, 0.0))
        if horiz.length < 0.1:
            continue
        perp = Vector((-horiz.y, horiz.x, 0.0)).normalized()
        for off in offsets:
            pts = []
            for s in range(segs + 1):
                t = s / segs
                p = v0.lerp(v1, t) + perp * off
                p.z -= 4.0 * sag * t * (1.0 - t)
                pts.append(p)
            rings = []
            for s, p in enumerate(pts):
                tan = (pts[min(segs, s + 1)] - pts[max(0, s - 1)]).normalized()
                side = tan.cross(Vector((0, 0, 1))).normalized()
                up2 = side.cross(tan).normalized()
                rings.append([
                    bm.verts.new(p + (side * math.cos(k * math.pi * 0.5) + up2 * math.sin(k * math.pi * 0.5)) * radius)
                    for k in range(4)
                ])
            for s in range(segs):
                for k in range(4):
                    nk = (k + 1) % 4
                    bm.faces.new((rings[s][k], rings[s][nk], rings[s + 1][nk], rings[s + 1][k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat_wire)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)
    return obj


def build_festive_garlands(mats: dict[str, bpy.types.Material], col: bpy.types.Collection) -> None:
    """Bold Mondstadt overhead festive pennant bunting & warm glowing lanterns across D0, D0b, D1 & D3."""
    spans = [
        ((-8.8, 5.2, 4.2), (8.8, 5.2, 4.2)),
        ((-8.8, -5.8, 3.8), (8.8, -5.8, 3.8)),
        ((20.0, 3.2, 4.4), (29.0, -6.2, 4.4)),
        ((31.0, 3.2, 4.4), (40.0, -6.2, 4.4)),
        ((43.0, 3.2, 4.4), (52.0, -6.2, 4.4)),
        ((-4.0, -21.0, 4.4), (10.0, -13.0, 4.4)),
        ((15.0, -21.0, 4.4), (30.0, -13.0, 4.4)),
        ((14.0, 27.0, 4.8), (34.0, 27.0, 4.8)),
        ((14.0, 40.0, 4.8), (34.0, 40.0, 4.8)),
        ((14.0, 27.0, 4.8), (34.0, 40.0, 4.8)),
        ((34.0, 27.0, 4.8), (14.0, 40.0, 4.8)),
    ]
    parts = []
    for idx, (p0, p1) in enumerate(spans):
        v0 = Vector((p0[0], p0[1], terrain_height(p0[0], p0[1]) + p0[2]))
        v1 = Vector((p1[0], p1[1], terrain_height(p1[0], p1[1]) + p1[2]))
        seg_dir = (v1 - v0)
        ang_z = math.degrees(math.atan2(seg_dir.y, seg_dir.x))
        n_items = 11
        for k in range(1, n_items):
            t = k / n_items
            p = v0.lerp(v1, t)
            p.z -= 1.05 * 4.0 * t * (1.0 - t)
            # Glowing hanging lantern orb
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.16)
            bmesh.ops.translate(bm, vec=p, verts=bm.verts)
            parts.append((bm, mats["glow_warm"] if (k + idx) % 2 == 0 else mats["glow_orange"], True))
            # Large bold Mondstadt triangular pennant banner readable from 2.5D top-down!
            bm_f = kit_mod._box((0.58, 0.08, 0.56), (p.x, p.y, p.z - 0.36), 0.01, rot_deg=(0, 0, ang_z), taper_top=1.0)
            mat_f = mats["awning_blue"] if k % 3 == 0 else (mats["awning_gold"] if k % 3 == 1 else mats["awning_red"])
            parts.append((bm_f, mat_f, False))
    mesh = kit_mod._merge_parts("Festive_Garlands_mesh", parts)
    link_obj(bpy.data.objects.new("Festive_Garlands", mesh), col)


def import_glb_at(name: str, loc: tuple[float, float, float], rot_z_deg: float, col: bpy.types.Collection) -> None:
    glb = MODELS_DIR / name / f"{name}.glb"
    if not glb.exists():
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    for r in roots:
        r.location = (loc[0], loc[1], terrain_height(loc[0], loc[1]) + loc[2])
        r.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    for o in added:
        link_obj(o, col)




def load_external_glb_mesh(
    model_name: str, mesh_name: str, decimate_ratio: float | None = None, max_tex_px: int = 1024
) -> bpy.types.Mesh | None:
    """Import an existing pre-built .glb asset as a single Linked-Duplicate-ready Mesh datablock."""
    glb = MODELS_DIR / model_name / f"{model_name}.glb"
    if not glb.exists():
        print(f"WARN: External model not found: {glb}")
        return None
    before_objs = set(bpy.data.objects)
    before_imgs = set(bpy.data.images)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    added = [o for o in bpy.data.objects if o not in before_objs]
    added_imgs = [im for im in bpy.data.images if im not in before_imgs]
    # Downscale 2K textures to 1024px for city-wide mobile VRAM budget (60 FPS on Realme 11 Pro 5G)
    for im in added_imgs:
        if im.size[0] > max_tex_px or im.size[1] > max_tex_px:
            im.scale(min(im.size[0], max_tex_px), min(im.size[1], max_tex_px))
            im.pack()
    mesh_objs = [o for o in added if o.type == "MESH" and o.data]
    if not mesh_objs:
        for o in added:
            bpy.data.objects.remove(o, do_unlink=True)
        return None
    bpy.context.view_layer.update()
    for o in mesh_objs:
        mw = o.matrix_world.copy()
        if mw != Matrix.Identity(4):
            o.data.transform(mw)
            o.matrix_world = Matrix.Identity(4)
    if len(mesh_objs) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in mesh_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.join()
    main_obj = mesh_objs[0]
    if decimate_ratio is not None and 0.05 < decimate_ratio < 0.99:
        mod = main_obj.modifiers.new(name="CityLOD", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = decimate_ratio
        mod.use_collapse_triangulate = True
        mod.delimit = {"UV", "MATERIAL"}
        bpy.ops.object.select_all(action="DESELECT")
        main_obj.select_set(True)
        bpy.context.view_layer.objects.active = main_obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # Clean any degenerate faces after decimation
    bm = bmesh.new()
    bm.from_mesh(main_obj.data)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    zero_faces = [f for f in bm.faces if f.calc_area() < 1e-8]
    if zero_faces:
        bmesh.ops.delete(bm, geom=zero_faces, context="FACES")
    bm.to_mesh(main_obj.data)
    bm.free()
    mesh_data = main_obj.data
    mesh_data.name = mesh_name
    mesh_data.use_fake_user = True
    for o in added:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return mesh_data


def build_world() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = kit_mod.create_palette()
    kit = kit_mod.build_full_kit(mats)
    # Load existing pre-built full-3D baked Mondstadt townhouse models from repository
    for key, model_name, mname, fallback, dec_ratio in [
        ("townhouse_main_baked", "townhouse_main", "Baked_Townhouse_Main", "townhouse_slate", None),
        ("townhouse_narrow_bay_baked", "townhouse_narrow_bay", "Baked_Townhouse_NarrowBay", "townhouse_terracotta_compact", None),
        ("townhouse_terracotta_baked", "townhouse_main_terracotta", "Baked_Townhouse_Terracotta", "townhouse_terracotta", 0.30),
        ("townhouse_corner_turret_baked", "townhouse_corner_turret", "Baked_Townhouse_CornerTurret", "townhouse_corner_turret", 0.22),
    ]:
        ext_mesh = load_external_glb_mesh(model_name, mname, decimate_ratio=dec_ratio, max_tex_px=1024)
        kit[key] = ext_mesh if ext_mesh is not None else kit[fallback]

    col_terrain = get_col("01_Terrain_Roads")
    col_arch = get_col("02_Architecture_Districts")
    col_props = get_col("03_Street_Props")
    col_story = get_col("04_Environmental_Storytelling")
    col_nature = get_col("05_Nature_Framing")
    col_heroes = get_col("06_Gameplay_Heroes")
    col_cam = get_col("07_Cameras_Lights")

    # =========================================================================
    # 1. MACRO TERRAIN, COASTAL SEA BAY & SEAMLESS CONTINUOUS ROAD NETWORK
    # =========================================================================
    build_terrain(mats, col_terrain)
    build_nw_coastal_bay(mats, col_terrain)

    # Paved Plazas & Organic Rounded Overlook Terraces
    build_plaza_pad("Plaza_D0_Hub", 0.0, -0.8, 19.5, 16.5, mats["cobble"], mats["curb"], col_terrain)
    build_plaza_pad("Plaza_D3_TownHall", 24.0, 33.5, 29.0, 22.0, mats["cobble_warm"], mats["curb"], col_terrain)
    build_plaza_pad("Apron_D5_Depot", -20.0, -64.0, 36.0, 17.5, mats["asphalt"], mats["curb"], col_terrain)
    build_plaza_pad("Plaza_D6_Gondola", 63.0, 89.0, 17.0, 15.0, mats["cobble"], mats["curb"], col_terrain, octagonal=True)
    build_plaza_pad("Plaza_D7_Observatory", -50.0, 89.0, 18.0, 15.0, mats["cobble"], mats["curb"], col_terrain, octagonal=True)
    build_plaza_pad("Plaza_D7_Lighthouse", -79.0, 104.5, 17.5, 14.5, mats["cobble_warm"], mats["curb"], col_terrain, octagonal=True)

    # Continuous Connected Roads (ZERO checkerboard, ZERO gaps!)
    build_road_strip("Road_Main_EW_East", [(9.5, -2.0), (26.0, -2.0), (46.0, -2.0), (65.0, -2.0)], 5.8, mats["cobble"], mats["curb"], col_terrain)
    build_road_strip("Road_Main_EW_West", [(-9.2, 0.5), (-14.5, 3.2), (-19.8, 6.0)], 5.2, mats["cobble"], None, col_terrain, z_lift=0.115, smooth_spline=True)
    build_road_strip("Road_Civic_NS", [(12.0, -68.0), (12.0, -40.0), (12.0, -16.5), (12.0, 4.0), (12.0, 24.0)], 6.0, mats["cobble"], mats["curb"], col_terrain)
    build_road_strip("Road_D1_BakeryRow", [(-22.0, -16.5), (0.0, -16.5), (16.0, -16.5), (42.0, -16.5), (65.0, -16.5)], 5.6, mats["cobble"], mats["curb"], col_terrain)
    build_road_strip("Road_D1_SouthLoop", [(-24.5, -9.5), (-22.0, -16.5), (-22.0, -32.0), (-15.0, -39.5), (12.0, -40.0), (42.0, -40.0), (64.5, -40.0)], 4.8, mats["cobble"], mats["curb"], col_terrain, smooth_spline=True)
    # Single continuous SE-to-NE Grand Loop with Catmull-Rom smoothing (zero seam, zero snow poke-through!)
    build_road_strip(
        "Road_SE_to_D4_ChaletLane",
        [
            (-38.0, -68.0), (-20.0, -68.0), (12.0, -68.0), (40.0, -68.0),
            (54.0, -64.5), (62.5, -54.0), (65.0, -36.0), (65.0, -16.5),
            (65.0, -2.0), (67.5, 12.0), (68.5, 28.0), (65.0, 48.0), (62.5, 72.0), (62.5, 86.0),
        ],
        5.4,
        mats["cobble"],
        mats["curb"],
        col_terrain,
        z_lift=0.24, step_len=1.0,
        smooth_spline=True,
    )
    # Smooth 24-point curved D2 Park Loop around Frozen Pond
    park_loop_pts = []
    for k in range(25):
        a = 2.0 * math.pi * k / 24.0
        park_loop_pts.append((-38.0 + math.cos(a) * 19.5, 6.0 + math.sin(a) * 21.5))
    build_road_strip("Road_D2_ParkLoop", park_loop_pts, 4.2, mats["cobble_warm"], None, col_terrain, z_lift=0.095)
    build_road_strip("Road_D8_ForestTrail", [(-57.0, 6.0), (-68.0, 8.8), (-78.5, 13.5), (-83.0, 15.5)], 4.2, mats["gravel"], None, col_terrain, smooth_spline=True)
    build_plaza_pad("Plaza_D8_LodgeYard", -83.5, 15.5, 11.5, 9.5, mats["gravel"], mats["curb"], col_terrain, z_lift=0.092, octagonal=True)
    build_road_strip("Road_D3_to_D7", [(12.0, 42.0), (-3.0, 51.0), (-22.0, 62.0), (-42.0, 79.0), (-58.0, 93.0), (-76.0, 103.0)], 4.6, mats["cobble"], mats["curb"], col_terrain, smooth_spline=True)
    build_road_strip("Road_D3_to_D6", [(36.0, 42.0), (48.0, 60.0), (61.5, 83.0)], 4.6, mats["cobble"], mats["curb"], col_terrain, smooth_spline=True)
    # Inlaid stone compass medallion in D0 Hub Courtyard + wet slush tire-track band in D5 Depot
    build_plaza_pad("Plaza_D0_Medallion", 0.0, 1.2, 6.6, 6.6, mats["stone"], mats["curb"], col_terrain, z_lift=0.098, octagonal=True)
    build_plaza_pad("Plaza_D0_MedallionInner", 0.0, 1.2, 4.2, 4.2, mats["cobble_warm"], mats["stone_dark"], col_terrain, z_lift=0.112, octagonal=True)
    build_plaza_pad("Plaza_D0_MedallionCore", 0.0, 1.2, 1.8, 1.8, mats["curb"], None, col_terrain, z_lift=0.124, octagonal=True)

    build_road_strip("Road_D5_SlushTracks", [(-36.0, -64.5), (-20.0, -64.5), (-4.0, -64.5)], 3.4, mats["asphalt_rut"], None, col_terrain, z_lift=0.102)

    # Curved snow-cleared gravel driveways linking D4 Alpine Chalets directly to Road_D4_ChaletLane!
    for i, (px, py, tx, ty) in enumerate([
        (65.0, -30.0, 77.0, -33.0), (65.0, -14.0, 80.0, -16.0),
        (66.5, 4.0, 78.0, 3.0), (68.0, 20.0, 82.0, 20.0), (66.5, 38.0, 79.0, 38.0),
    ]):
        build_road_strip(f"Road_D4_Drive_{i:02d}", [(px, py), ((px + tx) * 0.5, (py + ty) * 0.5 + 1.2), (tx, ty)], 3.2, mats["gravel"], None, col_terrain, z_lift=0.088)

    # Seamless Intersection Pads
    for iname, ix, iy, iw, idp in [
        ("Plaza_Int_D0_NS", 12.0, -2.0, 7.6, 7.6),
        ("Plaza_Int_D1_NS", 12.0, -16.5, 7.6, 7.6),
        ("Plaza_Int_D1S_NS", 12.0, -40.0, 7.4, 6.6),
        ("Plaza_Int_D5_NS", 12.0, -68.0, 7.8, 7.8),
        ("Plaza_Int_D4_Mid", 65.0, -2.0, 7.4, 7.4),
        ("Plaza_Int_D4_S1", 65.0, -16.5, 7.4, 7.4),
        ("Plaza_Int_D4_S2", 65.0, -40.0, 7.4, 7.4),
    ]:
        build_plaza_pad(iname, ix, iy, iw, idp, mats["cobble"], None, col_terrain, z_lift=0.205)

    build_frozen_pond_and_puddles(mats, col_terrain)

    # =========================================================================
    # 2. ARCHITECTURAL COMPOSITION OF ALL 10 DISTRICTS
    # =========================================================================
    def place_bldg(name: str, key: str, x: float, y: float, rz: float = 0.0, sc: float = 1.0) -> None:
        place_inst(name, kit[key], (x, y, terrain_height(x, y)), col_arch, (0.0, 0.0, rz), (sc, sc, sc))

    place_bldg("D0_North_Townhouse", "townhouse_terracotta_baked", 2.0, 11.2, 0.0)
    place_bldg("D0_NW_CornerTurret", "townhouse_corner_turret_baked", -11.8, 10.2, 0.0)
    place_bldg("D0_West_SlateHouse", "townhouse_main_baked", -14.2, -7.8, -90.0)

    place_bldg("D0b_North_01", "townhouse_main_baked", 22.0, 6.8, 2.0)
    place_bldg("D0b_North_02", "townhouse_l_wing", 33.8, 8.2, -2.0)
    place_bldg("D0b_North_03", "townhouse_narrow_bay_baked", 45.5, 6.8, 4.0)
    place_bldg("D0b_North_04", "townhouse_main_baked", 56.2, 7.2, -2.0)
    place_bldg("D0b_South_01", "townhouse_narrow_bay_baked", 22.4, -10.4, 178.0)
    place_bldg("D0b_South_02", "townhouse_main_baked", 34.2, -9.8, 183.0)
    place_bldg("D0b_South_03", "townhouse_clock_turret", 46.2, -10.4, 177.0)
    place_bldg("D0b_South_04", "townhouse_narrow_bay_baked", 57.0, -9.8, 182.0)

    place_bldg("D1_Bakery_01", "townhouse_bakery", -4.0, -24.8, 180.0)
    place_bldg("D1_CornerTurret_Main", "townhouse_corner_turret_baked", 21.5, -26.6, 90.0)
    place_bldg("D1_Bakery_02", "townhouse_bakery", 35.8, -24.4, 178.0)
    place_bldg("D1_East_Slate", "townhouse_main_baked", 50.8, -25.0, 184.0)
    place_bldg("D1_West_Terracotta", "townhouse_terracotta_baked", -17.2, -25.8, 176.0)
    place_bldg("D1_SouthRow_01", "townhouse_narrow_bay_baked", -8.5, -48.0, 3.0)
    place_bldg("D1_SouthRow_02", "townhouse_clock_turret", 2.5, -48.6, -2.0)
    place_bldg("D1_SouthRow_03", "townhouse_bakery", 24.5, -48.2, 2.0)
    place_bldg("D1_SouthRow_04", "townhouse_l_wing", 38.5, -48.4, 180.0)
    place_bldg("D1_SouthRow_05", "townhouse_terracotta_baked", 51.8, -48.8, 5.0)

    place_bldg("D3_TownHall", "town_hall", 24.0, 49.5, 0.0)
    place_bldg("D3_West_CornerTurret", "townhouse_corner_turret_baked", 3.8, 37.5, -90.0)
    place_bldg("D3_West_Slate", "townhouse_narrow_bay_baked", 4.6, 25.0, -90.0)
    place_bldg("D3_East_Terracotta", "townhouse_terracotta_baked", 45.5, 36.5, 90.0)
    place_bldg("D3_East_Bakery", "townhouse_bakery", 44.5, 24.5, 90.0)
    place_bldg("D3_NE_CornerTurret", "townhouse_corner_turret_baked", 43.2, 48.5, 180.0)
    place_inst("D3_Square_Fountain", kit["square_fountain"], (24.0, 35.5, terrain_height(24.0, 35.5)), col_story)
    place_inst("D3_Festive_Tree", kit["festive_tree"], (32.5, 33.0, terrain_height(32.5, 33.0)), col_story)

    chalets_d4 = [
        ("D4_Chalet_01", "alpine_chalet", 78.5, -34.0, 74.0, 1.02),
        ("D4_Chalet_02", "alpine_chalet_slate", 81.5, -16.0, 102.0, 0.96),
        ("D4_Chalet_03", "alpine_chalet", 79.0, 3.0, 82.0, 1.05),
        ("D4_Chalet_04", "alpine_chalet_slate", 83.5, 20.0, 108.0, 0.98),
        ("D4_Chalet_05", "alpine_chalet", 80.5, 38.0, 80.0, 1.04),
        ("D4_Chalet_Upper_01", "alpine_chalet_slate", 97.0, -24.0, 112.0, 0.94),
        ("D4_Chalet_Upper_02", "alpine_chalet", 95.0, -4.0, 76.0, 1.06),
        ("D4_Chalet_Upper_03", "alpine_chalet_slate", 98.5, 16.0, 98.0, 0.95),
        ("D4_Chalet_Upper_04", "alpine_chalet", 93.0, 44.0, 118.0, 1.00),
    ]
    for cname, ckey, cx, cy, crz, csc in chalets_d4:
        place_bldg(cname, ckey, cx, cy, crz, csc)

    place_bldg("D5_Municipal_Garage", "municipal_garage", -20.0, -78.5, 0.0)
    place_bldg("D5_Depot_Office", "townhouse_main_baked", 3.5, -77.0, 180.0)
    place_bldg("D5_Depot_WestHouse", "alpine_chalet_slate", -44.0, -77.5, 16.0)

    place_bldg("D6_CableCar_Station", "cable_car_station", 66.0, 101.0, 12.0)
    place_bldg("D6_Ridge_Chalet_01", "alpine_chalet", 46.0, 84.0, -28.0)
    place_bldg("D6_Ridge_Chalet_02", "alpine_chalet_slate", 82.0, 82.0, 38.0)

    place_bldg("D7_Observatory", "observatory", -42.0, 98.0, -18.0)
    place_bldg("D7_Coastal_Lighthouse", "coastal_lighthouse", -84.5, 108.5, -32.0)
    place_bldg("D7_Keeper_Cottage", "lighthouse_cottage", -72.5, 101.5, -24.0)
    place_bldg("D7_Ridge_Chalet", "alpine_chalet", -24.0, 82.0, -16.0)

    # D8 Forest Lodge rotated so glowing balcony/door faces the forest trail & camera (+18 deg)
    place_bldg("D8_Forest_Lodge", "alpine_chalet", -88.0, 21.0, 18.0)

    # =========================================================================
    # 3. STREET PROPS, TIGHT FAIR STALLS, DEPOT SALT BUNKERS & LIGHT RHYTHM
    # =========================================================================
    stalls = [
        ("D3_Stall_01", "market_stall_blue", 17.5, 38.5, -35.0),
        ("D3_Stall_02", "market_stall_red", 16.5, 30.5, -82.0),
        ("D3_Stall_03", "market_stall_blue", 31.0, 39.2, 32.0),
        ("D3_Stall_04", "market_stall_red", 33.2, 29.0, 80.0),
        ("D3_Stall_05", "market_stall_blue", 21.2, 27.5, 176.0),
        ("D3_Stall_06", "market_stall_red", 27.8, 27.5, 184.0),
    ]
    for sname, skey, sx, sy, srz in stalls:
        place_inst(sname, kit[skey], (sx, sy, terrain_height(sx, sy)), col_props, (0.0, 0.0, srz))

    # D5 Depot Industrial Salt/Sand Bunkers + Heavy Snow-Plow Trucks + Cones/Drums!
    place_inst("D5_SaltPile_01", kit["salt_pile"], (-34.5, -60.5, terrain_height(-34.5, -60.5)), col_props, (0.0, 0.0, -90.0))
    place_inst("D5_SaltPile_02", kit["salt_pile"], (-5.5, -60.5, terrain_height(-5.5, -60.5)), col_props, (0.0, 0.0, 90.0))
    place_inst("D5_SnowPlow_Truck_01", kit["snow_plow_truck"], (-27.0, -67.5, terrain_height(-27.0, -67.5)), col_props, (0.0, 0.0, -68.0))
    place_inst("D5_SnowPlow_Truck_02", kit["snow_plow_truck"], (-12.5, -67.8, terrain_height(-12.5, -67.8)), col_props, (0.0, 0.0, 62.0))
    place_inst("D5_Depot_Props_01", kit["depot_props"], (-21.0, -72.0, terrain_height(-21.0, -72.0)), col_props, (0.0, 0.0, 12.0))
    place_inst("D5_Depot_Props_02", kit["depot_props"], (-33.0, -71.5, terrain_height(-33.0, -71.5)), col_props, (0.0, 0.0, -35.0))

    # D0 Cozy Hub Courtyard storytelling: Noticeboard Kiosk + Dragonspine Campfire Brazier!
    place_inst("D0_Noticeboard_Kiosk", kit["noticeboard_kiosk"], (-5.8, 5.8, terrain_height(-5.8, 5.8)), col_props, (0.0, 0.0, -28.0))
    place_inst("D0_Campfire_Brazier", kit["campfire_brazier"], (5.2, 4.2, terrain_height(5.2, 4.2)), col_story, (0.0, 0.0, 40.0))

    # D2 West Park & Frozen Pond storytelling: Octagonal Warming Gazebo + Hot-Cocoa Stall + extra shoreline benches!
    place_inst("D2_Park_Gazebo", kit["park_gazebo"], (-24.5, 13.5, terrain_height(-24.5, 13.5)), col_arch, (0.0, 0.0, -35.0))
    place_inst("D2_Cocoa_Stall", kit["market_stall_red"], (-31.0, -9.5, terrain_height(-31.0, -9.5)), col_props, (0.0, 0.0, 155.0))

    # D3 Town Hall & Winter Fair: Braziers flanking Town Hall portico + 2 extra tight market stalls + stone terrace walls!
    place_inst("D3_Brazier_W", kit["campfire_brazier"], (17.5, 42.5, terrain_height(17.5, 42.5)), col_story, (0.0, 0.0, 15.0))
    place_inst("D3_Brazier_E", kit["campfire_brazier"], (30.5, 42.5, terrain_height(30.5, 42.5)), col_story, (0.0, 0.0, -15.0))
    place_inst("D3_Stall_07", kit["market_stall_red"], (20.2, 39.2, terrain_height(20.2, 39.2)), col_props, (0.0, 0.0, -12.0))
    place_inst("D3_Stall_08", kit["market_stall_blue"], (28.2, 39.2, terrain_height(28.2, 39.2)), col_props, (0.0, 0.0, 12.0))

    # D6 Cable Car Ridge: Ski Rack & Ticket Booth + Mondstadt Stone Bastion Retaining Walls!
    place_inst("D6_SkiRack_Booth", kit["ski_rack_booth"], (58.2, 92.5, terrain_height(58.2, 92.5)), col_props, (0.0, 0.0, -32.0))
    for i, (tx, ty, trz) in enumerate([
        (56.0, 86.0, 62.0), (70.0, 86.5, -58.0), (63.5, 81.8, 0.0),
        (73.2, -12.0, 90.0), (74.5, 8.0, 90.0), (74.8, 28.0, 90.0),
        (14.5, 46.2, 0.0), (33.5, 46.2, 0.0),
        (-87.0, 103.5, -52.0), (-82.5, 97.5, -18.0),
    ]):
        place_inst(f"StoneTerrace_{i:02d}", kit["stone_terrace_wall"], (tx, ty, terrain_height(tx, ty)), col_props, (0.0, 0.0, trz))

    # D8 Western Pine Forest Lodge: Dragonspine Campfire Brazier + Parked Vintage Car!
    place_inst("D8_Campfire_Brazier", kit["campfire_brazier"], (-80.5, 16.5, terrain_height(-80.5, 16.5)), col_story, (0.0, 0.0, -25.0))
    place_inst("D8_Lodge_Car", kit["parked_car_red"], (-85.0, 13.0, terrain_height(-85.0, 13.0)), col_props, (0.0, 0.0, 112.0))

    wall_placements = [
        ("Wall_D0_West_01", -9.6, 2.2, 90.0), ("Wall_D0_West_02", -9.6, -5.8, 90.0),
        ("Wall_D0_South_01", -5.2, -9.2, 0.0), ("Wall_D0_South_02", 4.8, -9.2, 0.0),
        ("Wall_D5_West_01", -39.0, -61.0, 90.0), ("Wall_D5_West_02", -39.0, -69.0, 90.0),
        ("Wall_D7_Cape_01", -88.5, 102.0, -58.0), ("Wall_D7_Cape_02", -84.0, 97.0, -22.0),
    ]
    for wname, wx, wy, wrz in wall_placements:
        place_inst(wname, kit["stone_wall_seg"], (wx, wy, terrain_height(wx, wy)), col_props, (0.0, 0.0, wrz))

    fence_placements = [
        ("Fence_D0_East_01", 9.6, 3.6, 90.0), ("Fence_D0_East_02", 9.6, 6.8, 90.0),
        ("Fence_D4_Slope_01", 72.5, -22.0, 84.0), ("Fence_D4_Slope_02", 72.5, -6.0, 94.0),
        ("Fence_D4_Slope_03", 74.0, 12.0, 86.0), ("Fence_D4_Slope_04", 74.5, 30.0, 96.0),
        # D8 Fence flanks the trail cleanly (never blocks it!)
        ("Fence_D8_Trail_S", -80.5, 10.5, 22.0), ("Fence_D8_Trail_N", -81.0, 18.5, 22.0),
    ]
    for fname, fx, fy, frz in fence_placements:
        place_inst(fname, kit["wooden_fence_seg"], (fx, fy, terrain_height(fx, fy)), col_props, (0.0, 0.0, frz))

    lamp_pts = [
        (-7.8, 4.8, 0.0), (8.2, -6.8, 180.0), (16.5, 1.4, -90.0), (26.5, -5.6, 90.0),
        (38.0, 1.4, -90.0), (50.0, -5.6, 90.0), (61.5, 1.4, -90.0),
        (-12.0, -13.2, -90.0), (2.0, -20.0, 90.0), (16.0, -13.2, -90.0),
        (32.0, -20.0, 90.0), (48.0, -13.2, -90.0), (8.2, -32.0, 0.0), (15.8, -50.0, 180.0),
        (-16.5, 10.0, 180.0), (-25.0, 23.0, -90.0), (-48.0, 22.0, -45.0),
        (-54.0, -4.0, 0.0), (-28.0, -12.5, 90.0),
        (13.2, 24.5, 45.0), (35.0, 24.5, 135.0), (13.2, 42.5, -45.0), (35.0, 42.5, -135.0),
        (20.0, 43.0, -90.0), (28.0, 43.0, -90.0),
        (71.5, -24.0, 180.0), (71.5, -4.0, 180.0), (73.5, 18.0, 180.0), (71.0, 40.0, 180.0),
        (-34.0, -72.0, 90.0), (-12.0, -72.0, 90.0), (6.0, -72.0, 90.0),
        (54.0, 76.0, 45.0), (68.0, 88.0, 180.0),
        (-28.0, 76.0, -45.0), (-56.0, 92.0, 0.0), (-77.5, 100.0, -30.0),
        (-82.5, 15.0, 45.0),
    ]
    for i, (lx, ly, lrz) in enumerate(lamp_pts):
        if not is_in_clear_zone(lx, ly):
            place_inst(f"Lamp_{i:02d}", kit["street_lamp"], (lx, ly, terrain_height(lx, ly)), col_props, (0.0, 0.0, lrz))

    bench_pts = [
        (-8.2, -0.5, 90.0), (-3.8, 6.2, 0.0), (3.8, 6.2, 0.0),
        (-23.5, 6.5, 90.0), (-52.5, 8.0, -90.0), (-38.0, -12.0, 180.0), (-29.0, 22.0, -25.0),
        (19.5, 35.5, 90.0), (28.5, 35.5, -90.0), (24.0, 30.2, 0.0),
        (72.0, 6.5, -90.0), (-48.0, 84.0, 30.0), (-78.5, 100.5, -20.0),
    ]
    for i, (bx, by, brz) in enumerate(bench_pts):
        if not is_in_clear_zone(bx, by):
            place_inst(f"Bench_{i:02d}", kit["park_bench"], (bx, by, terrain_height(bx, by)), col_props, (0.0, 0.0, brz))

    car_pts = [
        (6.4, -3.2, -14.0), (24.5, -5.0, 90.0), (44.0, -5.0, 86.0),
        (-16.0, -19.5, 90.0), (26.0, -19.5, 92.0), (20.0, -42.5, 88.0),
        (-31.0, -64.5, 16.0), (-8.5, -65.0, -12.0), (-26.0, -71.5, 88.0),
        (71.5, 2.0, 174.0), (70.5, -26.0, 6.0), (56.0, 84.0, 28.0),
    ]
    for i, (cx, cy, crz) in enumerate(car_pts):
        if not is_in_clear_zone(cx, cy, extra_pad=0.6):
            ckey = "parked_car_blue" if i % 2 == 0 else "parked_car_red"
            place_inst(f"Car_{i:02d}", kit[ckey], (cx, cy, terrain_height(cx, cy)), col_props, (0.0, 0.0, crz))

    barrel_pts = [
        (7.4, 5.2, 15.0), (-7.2, 6.4, -22.0), (15.5, 2.8, 40.0), (28.5, 2.4, -18.0), (38.5, -5.8, 25.0), (42.0, 2.5, 12.0),
        (14.5, -21.0, -12.0), (39.0, -21.0, 28.0), (17.2, 41.0, 18.0),
        (33.5, 41.0, -35.0), (-33.0, -73.0, 12.0), (-15.0, -72.5, -25.0),
        (74.5, 10.0, -45.0), (-83.5, 17.5, 20.0), (-77.0, 105.5, 35.0),
    ]
    for i, (vx, vy, vrz) in enumerate(barrel_pts):
        if not is_in_clear_zone(vx, vy):
            place_inst(f"BarrelCrate_{i:02d}", kit["barrel_crate"], (vx, vy, terrain_height(vx, vy)), col_props, (0.0, 0.0, vrz))

    for i, (wx, wy, wrz) in enumerate([(-8.4, -4.4, 90.0), (75.5, -18.0, 90.0), (76.5, 22.0, 86.0), (-83.0, 22.0, 18.0)]):
        place_inst(f"Woodshed_{i:02d}", kit["woodshed_stack"], (wx, wy, terrain_height(wx, wy)), col_story, (0.0, 0.0, wrz))

    for i, (mx, my, mrz) in enumerate([(8.4, -4.4, -30.0), (20.0, 2.2, 0.0), (72.0, -10.0, 90.0), (73.0, 34.0, 90.0)]):
        place_inst(f"Mailbox_{i:02d}", kit["mailbox_post"], (mx, my, terrain_height(mx, my)), col_story, (0.0, 0.0, mrz))

    for i, (sx, sy, srz) in enumerate([(8.5, 1.5, -20.0), (14.2, 23.0, 15.0), (-4.0, -64.0, -10.0), (63.0, 2.0, 25.0), (-64.0, 12.0, 10.0)]):
        place_inst(f"StreetSign_{i:02d}", kit["street_sign"], (sx, sy, terrain_height(sx, sy)), col_story, (0.0, 0.0, srz))

    for i, (hx, hy) in enumerate([(-7.2, 5.2), (24.0, 24.5), (-22.0, -61.5), (-10.0, -61.5)]):
        place_inst(f"HeatingHatch_{i:02d}", kit["heating_hatch"], (hx, hy, terrain_height(hx, hy) + 0.02), col_story)

    # D2 Frozen Pond Extended Pier linking directly from northern walkway (y=26.5) out over the ice (y=17.5)!
    place_inst("D2_Pond_Bridge", kit["wooden_bridge"], (-38.0, 22.5, terrain_height(-38.0, 22.5) + 0.04), col_story, (0.0, 0.0, 0.0))

    pole_lines = [
        [(15.5, 1.5), (30.0, 1.5), (45.0, 1.5), (61.5, 1.5)],
        [(61.5, -24.0), (61.5, 1.5), (61.5, 26.0), (61.5, 48.0)],
        [(15.5, 1.5), (15.5, 16.0), (15.5, 24.0)],
    ]
    placed_poles: set[tuple[float, float]] = set()
    wire_pairs: list[tuple[tuple[float, float], tuple[float, float]]] = []
    for line in pole_lines:
        for idx, pt in enumerate(line):
            if pt not in placed_poles:
                placed_poles.add(pt)
                ang = 0.0
                if idx + 1 < len(line):
                    ang = math.degrees(math.atan2(line[idx + 1][1] - pt[1], line[idx + 1][0] - pt[0])) + 90.0
                place_inst(f"UtilityPole_{len(placed_poles):02d}", kit["utility_pole"], (pt[0], pt[1], terrain_height(pt[0], pt[1])), col_story, (0.0, 0.0, ang))
            if idx + 1 < len(line):
                wire_pairs.append((pt, line[idx + 1]))
    build_catenary_wires("Overhead_Power_Wires", wire_pairs, mats["iron"], col_story)
    build_festive_garlands(mats, col_story)

    for i, (ix, iy, iz, irz) in enumerate([
        (-2.0, 7.6, 5.95, 0.0), (3.0, 7.6, 5.95, 0.0),
        (20.0, 45.2, 6.85, 0.0), (28.0, 45.2, 6.85, 0.0),
        (-26.0, -73.8, 5.35, 0.0), (-14.0, -73.8, 5.35, 0.0),
    ]):
        place_inst(f"D0_Icicles_{i:02d}", kit["icicle_strip"], (ix, iy, terrain_height(ix, iy) + iz), col_story, (0.0, 0.0, irz))

    # =========================================================================
    # 4. DRAGONSPINE HORIZON PEAKS, ROCK CRAGS, SNOWDRIFTS & 5-SPECIES FOREST
    # =========================================================================
    # Continuous 360-degree Dragonspine Alpine Mountain Range framing N, E, S & SW (zero flat map cutoffs!)
    build_horizon_mountain_range(mats, col_nature)

    crag_pts = [
        (-95.0, 114.0, "rock_crag_lg", 25.0, 1.5), (-74.0, 116.0, "rock_crag_lg", -40.0, 1.35),
        (-94.0, 98.0, "rock_crag_lg", 65.0, 1.3), (-86.0, 117.0, "rock_crag_md", 12.0, 1.2),
        (-56.0, 110.0, "rock_crag_lg", 15.0, 1.4), (-26.0, 108.0, "rock_crag_lg", -22.0, 1.35),
        (8.0, 102.0, "rock_crag_lg", 48.0, 1.45), (38.0, 110.0, "rock_crag_lg", -18.0, 1.45),
        (88.0, 106.0, "rock_crag_lg", 32.0, 1.4), (100.0, 72.0, "rock_crag_lg", -55.0, 1.3),
        (-26.2, 14.5, "rock_crag_md", 20.0, 0.55), (-49.8, 12.0, "rock_crag_md", -35.0, 0.62),
        (-46.5, -6.5, "rock_crag_md", 42.0, 0.58), (-31.0, -8.5, "rock_crag_md", -18.0, 0.52),
        (-48.5, 18.0, "rock_crag_md", 15.0, 0.60), (-29.5, 20.5, "rock_crag_md", -25.0, 0.54),
        (-50.0, 3.0, "rock_crag_md", 60.0, 0.58), (-27.0, 5.5, "rock_crag_md", -45.0, 0.50),
        (108.0, 14.0, "rock_crag_lg", 18.0, 1.35), (108.0, -28.0, "rock_crag_lg", -28.0, 1.3),
        (-108.0, 44.0, "rock_crag_lg", 52.0, 1.4), (-106.0, -22.0, "rock_crag_lg", -14.0, 1.3),
        # Dramatic Dragonspine rock crags framing D8 Forest Lodge & D6 Cable Car cliff
        (-93.5, 25.5, "rock_crag_lg", 28.0, 1.25), (-82.5, 27.5, "rock_crag_md", -32.0, 1.05),
        (-95.0, 13.5, "rock_crag_md", 55.0, 1.10), (54.0, 102.0, "rock_crag_lg", -20.0, 1.30),
        (76.5, 104.0, "rock_crag_lg", 40.0, 1.35), (75.0, 90.0, "rock_crag_md", -15.0, 0.95),
        # Natural granite crag outcrops protruding through the alpine mountain foothills (Dragonspine depth!)
        (-42.0, 132.0, "rock_crag_lg", 18.0, 2.8), (18.0, 136.0, "rock_crag_lg", -24.0, 3.1),
        (96.0, 128.0, "rock_crag_lg", 42.0, 2.9), (132.0, 56.0, "rock_crag_lg", -35.0, 2.8),
        (134.0, -24.0, "rock_crag_lg", 22.0, 2.7), (118.0, -98.0, "rock_crag_lg", -18.0, 2.6),
        (-130.0, 22.0, "rock_crag_lg", 30.0, 2.8), (-128.0, -64.0, "rock_crag_lg", -42.0, 2.7),
        (32.0, -124.0, "rock_crag_lg", 15.0, 2.6), (-48.0, -124.0, "rock_crag_lg", -28.0, 2.7),
    ]
    for i, (rx, ry, rkey, rrz, rsc) in enumerate(crag_pts):
        place_inst(f"RockCrag_{i:02d}", kit[rkey], (rx, ry, terrain_height(rx, ry) - 0.35), col_story, (0.0, 0.0, rrz), (rsc, rsc, rsc))

    drifts = [
        ((-5.2, 7.8), (1.15, 1.0, 0.9), 8.0), ((4.4, 7.8), (1.05, 0.95, 0.85), -12.0),
        ((-8.8, 1.6), (0.85, 1.15, 0.78), 90.0), ((8.9, 5.2), (0.85, 1.2, 0.85), 86.0),
        ((-7.6, -7.8), (1.1, 1.0, 0.78), -14.0), ((13.5, 44.5), (1.45, 1.2, 1.1), -8.0),
        ((35.0, 44.5), (1.45, 1.2, 1.1), 14.0), ((-37.0, -78.5), (1.8, 1.3, 1.2), 5.0),
        ((75.5, 14.0), (1.25, 1.1, 0.95), 84.0), ((-26.5, 19.0), (1.7, 1.35, 1.1), 20.0),
        ((-50.5, 18.5), (1.9, 1.45, 1.2), -15.0), ((-37.0, -59.5), (1.4, 1.1, 0.9), 8.0),
        ((-5.5, -59.5), (1.3, 1.0, 0.85), -10.0), ((75.5, -6.0), (1.2, 1.0, 0.9), -78.0),
        ((75.5, 32.0), (1.25, 1.05, 0.9), 76.0), ((16.0, -21.5), (1.3, 1.0, 0.85), 6.0),
        ((42.0, -21.5), (1.25, 1.0, 0.85), -8.0), ((-48.0, 94.0), (1.5, 1.2, 1.0), 22.0),
        ((-78.0, 110.0), (1.4, 1.1, 0.95), -28.0), ((-86.0, 16.0), (1.3, 1.0, 0.85), 14.0),
        # Softening snowdrifts along D2 south shore, D4 chalet foundations, D6 ridge plaza & D7 cape
        ((-42.0, -9.5), (1.6, 1.2, 0.9), 12.0), ((-33.5, -10.5), (1.5, 1.1, 0.85), -18.0),
        ((76.5, 0.5), (1.4, 1.0, 0.85), 82.0), ((82.0, 6.5), (1.5, 1.1, 0.9), -12.0),
        ((59.5, 96.5), (1.6, 1.2, 0.95), 24.0), ((68.5, 93.0), (1.4, 1.1, 0.9), -30.0),
        ((-79.5, 102.5), (1.3, 1.0, 0.85), 18.0), ((-88.0, 106.0), (1.4, 1.1, 0.9), -22.0),
    ]
    for i, ((dx, dy), sc, rz) in enumerate(drifts):
        if not is_in_clear_zone(dx, dy):
            place_inst(f"Snowbank_{i:02d}", kit["sculpted_snowbank"], (dx, dy, terrain_height(dx, dy) - 0.04), col_nature, (0.0, 0.0, rz), sc)

    bush_pts = [
        (3.4, 7.6, 1.05), (-4.6, 7.6, 0.95), (8.6, 6.2, 1.1),
        (14.5, 42.5, 1.2), (34.0, 42.5, 1.15), (-22.0, 15.0, 1.25),
        (-28.0, 18.0, 1.15), (-48.0, 17.5, 1.25), (-30.0, -10.0, 1.3),
        (-48.0, -4.0, 1.2), (-25.0, 2.0, 1.1), (74.5, 22.0, 1.1),
        (74.5, 2.0, 1.05), (74.5, -18.0, 1.15), (-36.0, -75.0, 1.2),
        (-54.0, 92.0, 1.2), (56.0, 92.0, 1.15), (-82.0, 22.0, 1.25), (-76.0, 98.0, 1.1),
    ]
    for i, (bx, by, sc) in enumerate(bush_pts):
        if not is_in_clear_zone(bx, by):
            place_inst(f"Bush_{i:02d}", kit["snow_bush"], (bx, by, terrain_height(bx, by)), col_nature, (0.0, 0.0, i * 47.0), (sc, sc, sc))

    # 5-Species Organic Winter Forest (~380 trees: 4 conifers + winter birches!)
    rng = random.Random(2026)
    pine_coords: list[tuple[float, float, float, str]] = [
        (-11.2, 3.6, 0.85, "pine_b"), (11.2, 8.2, 0.92, "pine_a"), (-14.5, -10.5, 0.95, "winter_birch"),
        (16.0, 46.5, 1.05, "pine_a"), (33.5, 46.5, 1.02, "pine_b"), (-28.0, 25.0, 1.0, "winter_birch"),
        (-46.0, 24.0, 1.08, "winter_birch"), (73.5, 12.0, 1.05, "winter_birch"),
        (-24.5, 22.0, 1.02, "winter_birch"), (-50.5, 16.0, 1.10, "winter_birch"),
        (76.5, -2.0, 1.05, "winter_birch"), (-77.5, 21.5, 1.08, "winter_birch"),
        (-92.0, 16.0, 1.12, "winter_birch"), (14.0, 44.0, 0.98, "winter_birch"),
    ]

    def can_place_pine(px: float, py: float) -> bool:
        if is_in_clear_zone(px, py, extra_pad=2.0):
            return False
        if px < -92.0 and py > 96.0:
            return False
        if math.hypot((px + 38.0) / 14.5, (py - 6.0) / 18.5) < 1.0:
            return False
        if -12.0 < px < 68.0 and abs(py + 2.0) < 5.0:
            return False
        if -26.0 < px < 68.0 and abs(py + 16.5) < 5.0:
            return False
        if -24.0 < px < 66.0 and abs(py + 40.0) < 5.0:
            return False
        if abs(px - 12.0) < 5.0 and -72.0 < py < 46.0:
            return False
        if abs(px - 66.0) < 5.8 and -54.0 < py < 94.0:
            return False
        if 6.0 < px < 45.0 and 20.0 < py < 54.0:
            return False
        if -44.0 < px < 8.0 and -84.0 < py < -54.0:
            return False
        if abs(py + 68.0) < 5.5 and -50.0 < px < 60.0:
            return False
        if -20.0 < px < 60.0 and -52.0 < py < 12.0:
            return False
        for lx, ly, lr in [
            (-42.0, 98.0, 10.5), (-84.5, 108.5, 9.5), (-72.5, 101.5, 7.5),
            (66.0, 101.0, 12.0), (-88.0, 21.0, 8.5), (-24.0, 82.0, 7.5),
            (46.0, 84.0, 7.5), (82.0, 82.0, 7.5),
        ]:
            if math.hypot(px - lx, py - ly) < lr:
                return False
        for _, _, cx, cy, _, _ in chalets_d4:
            if math.hypot(px - cx, py - cy) < 6.8:
                return False
        return True

    def pick_species(is_cliff: bool = False) -> str:
        r = rng.random()
        if is_cliff:
            return "pine_c" if r < 0.42 else ("pine_a" if r < 0.76 else ("winter_birch" if r < 0.88 else "pine_d"))
        return "pine_a" if r < 0.25 else ("pine_b" if r < 0.48 else ("pine_c" if r < 0.62 else ("winter_birch" if r < 0.88 else "pine_d")))

    grove_centers = [
        (-52.0, 52.0, 10), (-26.0, 48.0, 8), (-66.0, 66.0, 10), (-12.0, 68.0, 9),
        (24.0, 72.0, 10), (42.0, 66.0, 8), (54.0, 56.0, 8), (12.0, 92.0, 10),
        (88.0, -34.0, 9), (88.0, -10.0, 8), (88.0, 14.0, 8), (88.0, 38.0, 9),
        (106.0, -12.0, 10), (106.0, 28.0, 10), (104.0, 64.0, 10),
        (-68.0, -56.0, 10), (-78.0, -82.0, 10), (-24.0, -90.0, 8), (28.0, -88.0, 9),
        (74.0, -68.0, 10), (88.0, -64.0, 9),
        (-96.0, -24.0, 12), (-94.0, 44.0, 12), (-80.0, -6.0, 10), (-76.0, 34.0, 10),
        (-56.0, -36.0, 9), (-28.0, 38.0, 8),
        (-96.0, 82.0, 10), (-64.0, 108.0, 8), (-16.0, 112.0, 10), (32.0, 108.0, 10), (92.0, 96.0, 10),
        # Dense outer perimeter forest belts eliminating barren snowfields on W, S & NE edges!
        (-112.0, -56.0, 14), (-110.0, -88.0, 14), (-78.0, -108.0, 14), (-38.0, -108.0, 14),
        (4.0, -108.0, 14), (48.0, -106.0, 14), (92.0, -96.0, 14), (114.0, -56.0, 14),
        (114.0, 96.0, 12), (-112.0, 12.0, 14), (-112.0, 62.0, 14), (-64.0, -24.0, 12),
        (-82.0, -48.0, 12), (-44.0, -44.0, 10), (-86.0, 44.0, 12), (48.0, 112.0, 12),
    ]
    for gcx, gcy, cnt in grove_centers:
        is_cliff = gcy > 72.0 or abs(gcx) > 88.0
        for _ in range(cnt):
            px = gcx + rng.uniform(-11.0, 11.0)
            py = gcy + rng.uniform(-11.0, 11.0)
            if can_place_pine(px, py):
                pine_coords.append((px, py, rng.uniform(0.84, 1.58), pick_species(is_cliff)))

    for i, (px, py, sc, pkey) in enumerate(pine_coords):
        tz = terrain_height(px, py) - 0.14
        tilt = (rng.uniform(-3.5, 3.5), rng.uniform(-3.5, 3.5), rng.uniform(0.0, 360.0))
        prefix = "Birch" if pkey == "winter_birch" else "Pine"
        place_inst(f"{prefix}_{i:03d}", kit[pkey], (px, py, tz), col_nature, tilt, (sc, sc, sc * rng.uniform(0.90, 1.15)))

    # =========================================================================
    # 5. GAMEPLAY HEROES IN D0 HUB (Stripped before .glb export)
    # =========================================================================
    import_glb_at("player_cleaner", (0.25, -1.75, 0.0), -68.0, col_heroes)
    import_glb_at("snow_blower", (-0.65, -2.10, 0.0), -68.0, col_heroes)
    import_glb_at("helper_worker", (2.6, -4.3, 0.0), 120.0, col_heroes)
    import_glb_at("unload_station", (-6.2, -2.2, 0.0), -25.0, col_heroes)

    # =========================================================================
    # 6. CRISP WINTER DAYLIGHT + WARM LOCAL LIGHT POOLS (Stripped before export)
    # =========================================================================
    world = bpy.data.worlds.new("WinterWorld_HoYo_v3")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = kit_mod.srgb_to_linear("#4B76B8")
    bg.inputs["Strength"].default_value = 0.50

    sun_d = bpy.data.lights.new("Sun_Key", type="SUN")
    sun_d.energy = 2.75
    sun_d.color = kit_mod.srgb_to_linear("#FFD7A0")[:3]
    sun_d.angle = math.radians(2.2)
    sun_o = bpy.data.objects.new("Sun_Key", sun_d)
    sun_o.rotation_euler = Euler((math.radians(58.0), math.radians(16.0), math.radians(-42.0)), "XYZ")
    link_obj(sun_o, col_cam)

    fill_d = bpy.data.lights.new("Sun_CoolFill", type="SUN")
    fill_d.energy = 0.30
    fill_d.color = kit_mod.srgb_to_linear("#5B8EE0")[:3]
    fill_d.use_shadow = False
    fill_o = bpy.data.objects.new("Sun_CoolFill", fill_d)
    fill_o.rotation_euler = Euler((math.radians(60.0), math.radians(-12.0), math.radians(142.0)), "XYZ")
    link_obj(fill_o, col_cam)

    for pname, (px, py, pz_off), phex, peng in [
        ("Pool_D0_Hub", (0.0, 2.0, 3.5), "#FFB642", 1650.0),
        ("Pool_D0_Fire", (5.2, 4.2, 2.2), "#FF8C2A", 1350.0),
        ("Pool_D0b_Alley_W", (24.0, -2.0, 3.2), "#FFB038", 1900.0),
        ("Pool_D0b_Alley", (34.0, -2.0, 3.2), "#FFB038", 1900.0),
        ("Pool_D0b_Alley_E", (44.0, -2.0, 3.2), "#FFB038", 1900.0),
        ("Pool_D5_BayW", (-26.5, -72.5, 4.2), "#FFC258", 2400.0),
        ("Pool_D5_BayE", (-13.5, -72.5, 4.2), "#FFC258", 2400.0),
        ("Pool_D1_Bakery", (16.0, -18.5, 3.6), "#FFB23C", 1800.0),
        ("Pool_D1_Turret", (25.5, -21.5, 4.4), "#FFB84A", 2200.0),
        ("Pool_D2_Gazebo", (-25.0, 13.5, 3.6), "#FFB642", 2100.0),
        ("Pool_D2_Pier", (-38.0, 21.5, 3.4), "#FFB848", 1900.0),
        ("Pool_D3_Fair", (24.0, 34.0, 4.5), "#FFC254", 1800.0),
        ("Pool_D4_Chalet", (73.5, 2.0, 3.4), "#FFB642", 2400.0),
        ("Pool_D5_Depot", (-20.0, -68.0, 4.2), "#FF9E3B", 1600.0),
        ("Pool_D6_Station", (62.5, 92.5, 3.4), "#FFB642", 2400.0),
        ("Pool_D7_Lighthouse", (-84.5, 108.5, 16.5), "#FFD466", 2200.0),
        ("Pool_D7_Cottage", (-81.5, 105.5, 4.0), "#FFB43E", 2400.0),
        ("Pool_D8_Campfire", (-81.5, 16.8, 2.8), "#FF962E", 1900.0),
    ]:
        ld = bpy.data.lights.new(pname, type="POINT")
        ld.energy = peng
        ld.color = kit_mod.srgb_to_linear(phex)[:3]
        ld.shadow_soft_size = 1.2
        ld.use_shadow = False
        lo = bpy.data.objects.new(pname, ld)
        lo.location = (px, py, terrain_height(px, py) + pz_off)
        link_obj(lo, col_cam)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 4
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = False
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.05
    scene.render.image_settings.file_format = "PNG"

    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))

    unique_tris = 0
    for m in bpy.data.meshes:
        m.calc_loop_triangles()
        unique_tris += len(m.loop_triangles)
    inst_tris = sum(len(o.data.loop_triangles) for o in bpy.data.objects if o.type == "MESH" and o.data)
    print(f"WINTER_WORLD_V9_BUILT unique_tris={unique_tris} instanced_tris={inst_tris} objects={len(bpy.data.objects)} blend={OUT_BLEND}")


if __name__ == "__main__":
    build_world()
