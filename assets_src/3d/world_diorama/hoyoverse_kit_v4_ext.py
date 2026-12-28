#!/usr/bin/env python3
"""v4 HoYoverse Architectural, Storytelling & Organic Nature Extensions for winter_world."""

from __future__ import annotations

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

import hoyoverse_kit as kit


def _rock_blob(
    radii: tuple[float, float, float],
    center: tuple[float, float, float],
    seed: int = 1,
    subdiv: int = 2,
    jagged: float = 0.24,
) -> bmesh.types.BMesh:
    """Organic faceted alpine crag boulder (zero boxy cubes!)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    rng = random.Random(seed)
    rx, ry, rz = radii
    phase_x = rng.uniform(0.0, 6.28)
    phase_y = rng.uniform(0.0, 6.28)
    phase_z = rng.uniform(0.0, 6.28)
    for v in bm.verts:
        nx, ny, nz = v.co.x, v.co.y, v.co.z
        # Multi-frequency stratified rock displacement
        n1 = math.sin(nx * 3.1 + phase_x) * math.cos(ny * 2.7 + phase_y)
        n2 = math.sin(nz * 4.3 + phase_z) * 0.5
        disp = 1.0 + jagged * (n1 + n2)
        # Flatten bottom slightly so rock seats solidly on terrain
        z_scale = rz * (0.55 if nz < -0.25 else 1.0)
        v.co.x = nx * rx * disp
        v.co.y = ny * ry * disp
        v.co.z = nz * z_scale * disp
    kit._transform_bm(bm, (0.0, 0.0, 0.0), center)
    return bm


def _foliage_cluster(
    radii: tuple[float, float, float],
    center: tuple[float, float, float],
    seed: int = 1,
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    rng = random.Random(seed)
    rx, ry, rz = radii
    px, py = rng.uniform(0.0, 6.28), rng.uniform(0.0, 6.28)
    for v in bm.verts:
        w = 1.0 + 0.18 * math.sin(v.co.x * 3.8 + px) * math.cos(v.co.y * 3.6 + py)
        v.co.x *= rx * w
        v.co.y *= ry * w
        v.co.z *= rz * (0.72 if v.co.z < 0 else 1.0) * w
    kit._transform_bm(bm, (0.0, 0.0, 0.0), center)
    return bm


def build_organic_rock_crag(mats: dict[str, bpy.types.Material], scale: float = 1.0) -> bpy.types.Mesh:
    """Natural stratified alpine crag cluster with contoured snow drifts."""
    parts = [
        (_rock_blob((2.6 * scale, 2.2 * scale, 2.3 * scale), (0.0, 0.0, 1.15 * scale), seed=101, subdiv=2, jagged=0.22), mats["rock"], False),
        (_rock_blob((1.9 * scale, 1.6 * scale, 1.65 * scale), (1.7 * scale, -0.8 * scale, 0.8 * scale), seed=102, subdiv=2, jagged=0.24), mats["rock_dark"], False),
        (_rock_blob((1.5 * scale, 1.4 * scale, 1.25 * scale), (-1.4 * scale, 0.9 * scale, 0.65 * scale), seed=103, subdiv=2, jagged=0.20), mats["rock_dark"], False),
        (_snow_cap_blob((1.95 * scale, 1.65 * scale, 0.55 * scale), (-0.1 * scale, 0.1 * scale, 2.55 * scale), seed=104), mats["snow"], True),
        (_snow_cap_blob((1.35 * scale, 1.15 * scale, 0.38 * scale), (1.65 * scale, -0.75 * scale, 1.85 * scale), seed=105), mats["snow"], True),
    ]
    return kit._merge_parts(f"Kit_Rock_Crag_{scale:.1f}", parts)


def _snow_cap_blob(radii: tuple[float, float, float], center: tuple[float, float, float], seed: int = 1) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    rx, ry, rz = radii
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z *= 0.25
        w = 1.0 + 0.12 * math.sin(v.co.x * 3.2 + seed) * math.cos(v.co.y * 2.9 - seed)
        v.co.x *= rx * w
        v.co.y *= ry * w
        v.co.z *= rz
    kit._transform_bm(bm, (0.0, 0.0, 0.0), center)
    return bm


def build_organic_pine(mats: dict[str, bpy.types.Material], variant: str = "A") -> bpy.types.Mesh:
    """Organic jagged alpine conifer with irregular bough clusters (zero smooth concentric cones!)."""
    parts = [(kit._cyl(0.30, 0.14, 2.3, (0, 0, 0.95), segs=7), mats["wood_dark"], False)]
    if variant == "A":
        # Tall narrow spire spruce
        tiers = [(1.7, 1.95, 2.1, 0.0, 0.0), (3.1, 1.65, 1.95, 0.12, -0.08), (4.5, 1.32, 1.8, -0.10, 0.09), (5.8, 0.96, 1.6, 0.06, -0.04), (7.0, 0.56, 1.35, 0.0, 0.0)]
        mat_list = [mats["pine"], mats["pine_dark"]]
    elif variant == "B":
        # Broad billowing Mondstadt pine
        tiers = [(1.5, 2.45, 1.95, 0.0, 0.0), (2.8, 2.05, 1.8, -0.14, 0.10), (4.1, 1.55, 1.65, 0.12, -0.08), (5.3, 0.95, 1.4, 0.0, 0.0)]
        mat_list = [mats["pine_olive"], mats["pine"]]
    elif variant == "C":
        # Wind-swept Dragonspine ridge pine
        tiers = [(1.8, 1.90, 1.9, 0.22, 0.06), (3.3, 1.60, 1.8, 0.42, -0.10), (4.7, 1.24, 1.65, 0.58, 0.08), (6.0, 0.80, 1.45, 0.72, 0.0)]
        mat_list = [mats["pine_dark"], mats["pine"]]
    else:
        # Compact alpine cedar sapling
        tiers = [(0.9, 1.45, 1.4, 0.0, 0.0), (1.9, 1.05, 1.3, 0.08, -0.06), (2.8, 0.62, 1.05, 0.0, 0.0)]
        mat_list = [mats["pine_olive"], mats["pine_dark"]]

    for i, (tz, r, h, ox, oy) in enumerate(tiers):
        # Create star-like organic bough skirt using 3 overlapping tilted lobes instead of 1 smooth cone
        n_lobes = 3 if i < len(tiers) - 1 else 1
        for k in range(n_lobes):
            ang = (i * 41.0 + k * 120.0) * math.pi / 180.0
            rad_off = r * 0.22 if n_lobes > 1 else 0.0
            lx = ox + math.cos(ang) * rad_off
            ly = oy + math.sin(ang) * rad_off
            lr = r * (0.78 if n_lobes > 1 else 1.0)
            parts.append((kit._cyl(lr, 0.12, h, (lx, ly, tz + h * 0.42), segs=6, rot_deg=(math.sin(ang) * 6.0, -math.cos(ang) * 6.0, k * 37.0 + i * 23.0)), mat_list[(i + k) % 2], False))
            if k == 0 or i >= len(tiers) - 2:
                parts.append((_snow_cap_blob((lr * 0.82, lr * 0.76, h * 0.24), (lx, ly, tz + h * 0.72), seed=300 + i * 11 + k), mats["snow"], True))
    return kit._merge_parts(f"Kit_Pine_Snow_{variant}", parts)


def build_birch_golden(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Tall pale-barked winter birch with lush golden-amber/ochre foliage clusters (Genshin contrast!)."""
    parts = [
        (kit._cyl(0.24, 0.12, 4.8, (0, 0, 2.3), segs=7, rot_deg=(2.5, -3.5, 0)), mats["birch_bark"], False),
        (kit._cyl(0.13, 0.05, 2.8, (0.65, 0.24, 4.5), segs=6, rot_deg=(14.0, 34.0, 0)), mats["birch_bark"], False),
        (kit._cyl(0.12, 0.05, 2.6, (-0.62, -0.28, 4.2), segs=6, rot_deg=(-20.0, -32.0, 0)), mats["birch_bark"], False),
        (kit._cyl(0.10, 0.04, 2.1, (0.18, -0.58, 5.0), segs=6, rot_deg=(-26.0, 10.0, 0)), mats["birch_bark"], False),
        # Golden-amber autumn/winter foliage crowns (direct Mondstadt / Dragonspine warmth!)
        (_foliage_cluster((1.85, 1.65, 1.35), (0.0, 0.0, 5.65), seed=401), mats["foliage_gold"], True),
        (_foliage_cluster((1.55, 1.40, 1.15), (1.15, 0.45, 5.15), seed=402), mats["foliage_amber"], True),
        (_foliage_cluster((1.50, 1.35, 1.10), (-1.10, -0.45, 4.85), seed=403), mats["foliage_gold"], True),
        (_foliage_cluster((1.25, 1.15, 0.95), (0.25, -0.95, 5.35), seed=404), mats["foliage_amber"], True),
        # Soft snow dusting on top of crown
        (_snow_cap_blob((1.35, 1.15, 0.36), (0.05, 0.05, 6.75), seed=405), mats["snow"], True),
        (_snow_cap_blob((0.95, 0.85, 0.28), (1.10, 0.40, 6.05), seed=406), mats["snow"], True),
    ]
    return kit._merge_parts("Kit_Winter_Birch_Golden", parts)


def build_townhouse_l_wing(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """L-shaped Mondstadt courtyard townhouse with stone archway & bay window."""
    parts = []
    skirt = 0.65
    # Main east-west wing (9.6 x 5.4)
    w1, d1 = 9.6, 5.4
    parts.append((kit._box((w1 + 0.16, d1 + 0.16, 2.55 + skirt), (0, 0, (2.55 - skirt) * 0.5), 0.03), mats["stone"], False))
    parts.append((kit._box((w1, d1, 3.05), (0, 0, 4.08), 0.025), mats["cream_warm"], False))
    kit._add_quoins(parts, w1, d1, 0.0, 2.55, mats)
    kit._add_fachwerk_beams(parts, w1, d1, 2.55, 3.05, mats)
    kit._add_pitched_roof(parts, w1, d1, 5.60, 2.85, mats, "roof_terracotta", axis="X", snow_cover=0.40, seed=51)
    kit._add_chimney(parts, (3.2, 1.0, 6.8), 2.1, mats)
    kit._add_dormer(parts, (0.0, -2.1, 6.3), mats, "roof_terracotta", facing_y=-1.0)
    # Perpendicular forward L-wing on left side (-3.1, -3.4)
    w2, d2 = 3.8, 3.8
    parts.append((kit._box((w2 + 0.12, d2 + 0.12, 2.55 + skirt), (-3.0, -3.6, (2.55 - skirt) * 0.5), 0.03), mats["stone"], False))
    parts.append((kit._box((w2, d2, 3.05), (-3.0, -3.6, 4.08), 0.025), mats["cream"], False))
    kit._add_pitched_roof(parts, w2, d2, 5.60, 2.30, mats, "roof_terracotta", axis="Y", snow_cover=0.38, center_xy=(-3.0, -3.6), seed=52)
    # Glowing windows on all visible facades
    for wx in (-0.2, 2.8):
        kit._add_window(parts, (wx, -d1 * 0.5 - 0.02, 1.45), 1.30, 1.30, mats, "-Y")
        kit._add_window(parts, (wx, -d1 * 0.5 - 0.02, 4.10), 1.25, 1.30, mats, "-Y")
        kit._add_window(parts, (wx, d1 * 0.5 + 0.02, 4.10), 1.20, 1.25, mats, "+Y")
    kit._add_window(parts, (-3.0, -5.52, 4.10), 1.35, 1.35, mats, "-Y")
    kit._add_window(parts, (-1.08, -3.6, 4.10), 1.15, 1.25, mats, "+X")
    # Stone arched doorway on main wing
    parts.append((kit._box((1.55, 0.35, 2.15), (1.3, -d1 * 0.5 - 0.12, 1.08), 0.02), mats["wood_dark"], False))
    parts.append((kit._box((2.10, 0.45, 0.28), (1.3, -d1 * 0.5 - 0.18, 2.28), 0.02), mats["stone_dark"], False))
    parts.append((kit._box((0.28, 0.28, 0.36), (2.3, -d1 * 0.5 - 0.24, 2.15), 0.02), mats["glow_warm"], False))
    return kit._merge_parts("Kit_Townhouse_LWing", parts)


def build_townhouse_clock_turret(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Tall gabled Mondstadt townhouse with slender octagonal slate clock-tower spire."""
    parts = []
    skirt = 0.65
    w, d = 7.8, 5.6
    parts.append((kit._box((w + 0.14, d + 0.14, 2.65 + skirt), (0, 0, (2.65 - skirt) * 0.5), 0.03), mats["stone"], False))
    parts.append((kit._box((w, d, 3.25), (0, 0, 4.28), 0.025), mats["plaster_peach"], False))
    kit._add_fachwerk_beams(parts, w, d, 2.65, 3.25, mats)
    kit._add_pitched_roof(parts, w, d, 5.90, 2.75, mats, "roof_slate", axis="X", snow_cover=0.40, seed=55)
    # Tall clock spire rising from right corner
    tx, ty = 2.6, -1.6
    parts.append((kit._cyl(1.42, 1.48, 8.8 + skirt, (tx, ty, (8.8 - skirt) * 0.5), segs=8), mats["stone"], False))
    parts.append((kit._cyl(1.62, 1.62, 0.36, (tx, ty, 8.85), segs=8), mats["timber"], False))
    parts.append((kit._cyl(1.78, 0.14, 3.8, (tx, ty, 10.85), segs=8), mats["roof_slate"], False))
    parts.append((kit._cyl(0.08, 0.02, 0.95, (tx, ty, 13.15), segs=6), mats["brass"], False))
    # Glowing clock faces on 4 sides of spire
    for dx, dy, rot in [(0, -1.45, (90, 0, 0)), (0, 1.45, (90, 0, 0)), (-1.45, 0, (0, 90, 0)), (1.45, 0, (0, 90, 0))]:
        parts.append((kit._cyl(0.58, 0.58, 0.12, (tx + dx, ty + dy, 7.65), segs=12, rot_deg=rot), mats["glow_warm"], False))
        parts.append((kit._cyl(0.66, 0.66, 0.06, (tx + dx * 0.97, ty + dy * 0.97, 7.65), segs=12, rot_deg=rot), mats["brass"], False))
    for wx in (-2.2, 0.0):
        kit._add_window(parts, (wx, -d * 0.5 - 0.02, 1.45), 1.25, 1.30, mats, "-Y")
        kit._add_window(parts, (wx, -d * 0.5 - 0.02, 4.30), 1.20, 1.30, mats, "-Y")
        kit._add_window(parts, (wx, d * 0.5 + 0.02, 4.30), 1.15, 1.25, mats, "+Y")
    return kit._merge_parts("Kit_Townhouse_ClockTurret", parts)


def build_snow_plow_truck(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Heavy yellow/orange municipal snow-plow truck with front angled steel blade & amber beacon."""
    parts = [
        # Chassis & cab
        (kit._box((2.35, 5.4, 0.85), (0, 0.1, 0.92), 0.08), mats["iron"], False),
        (kit._box((2.25, 2.05, 1.55), (0, -1.15, 2.05), 0.10), mats["plow_yellow"], True),
        (kit._box((2.10, 0.25, 0.72), (0, -2.14, 2.15), 0.03), mats["glass_dark"], False),
        # Salt spreader hopper bed in rear
        (kit._box((2.28, 3.05, 1.35), (0, 1.45, 1.98), 0.06, taper_top=1.08), mats["plow_orange"], False),
        (kit._box((1.95, 2.65, 0.35), (0, 1.45, 2.65), 0.04), mats["salt_sand"], True),
        # Heavy wide angled steel snow-plow blade mounted prominently in front (unmistakable in 2.5D!)
        (kit._box((4.25, 0.46, 1.28), (0, -3.45, 0.72), 0.05, rot_deg=(16.0, 0.0, 18.0)), mats["plow_yellow"], False),
        (kit._box((4.30, 0.22, 0.24), (0, -3.55, 0.16), 0.02, rot_deg=(0.0, 0.0, 18.0)), mats["tire"], False),
        (kit._box((4.28, 0.16, 0.18), (0, -3.35, 1.32), 0.02, rot_deg=(0.0, 0.0, 18.0)), mats["plow_orange"], False),
        (kit._box((0.28, 1.25, 0.26), (-0.65, -2.75, 0.68), 0.02), mats["chrome"], False),
        (kit._box((0.28, 1.25, 0.26), (0.65, -2.75, 0.68), 0.02), mats["chrome"], False),
        # Roof amber warning beacon + headlights
        (kit._cyl(0.24, 0.20, 0.34, (0, -1.10, 2.98), segs=10), mats["glow_orange"], False),
    ]
    for sx in (-1.15, 1.15):
        for sy in (-1.45, 1.15, 2.15):
            parts.append((kit._cyl(0.52, 0.52, 0.36, (sx, sy, 0.52), segs=12, rot_deg=(0, 90.0, 0)), mats["tire"], True))
        parts.append((kit._cyl(0.16, 0.16, 0.10, (sx * 0.72, -2.62, 1.12), segs=10, rot_deg=(90.0, 0, 0)), mats["glow_warm"], False))
    return kit._merge_parts("Kit_SnowPlow_Truck", parts)


def build_campfire_brazier(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Dragonspine-style stone campfire ring with crossed logs, glowing embers & two log benches."""
    parts = [
        (kit._cyl(1.15, 1.05, 0.42, (0, 0, 0.21), segs=10), mats["stone_dark"], False),
        (kit._cyl(0.86, 0.72, 0.32, (0, 0, 0.34), segs=10), mats["glow_orange"], False),
        (kit._cyl(0.48, 0.12, 0.62, (0, 0, 0.68), segs=8), mats["glow_beacon"], False),
        # Crossed firewood logs
        (kit._cyl(0.11, 0.10, 1.15, (0, 0, 0.48), segs=7, rot_deg=(72.0, 0.0, 25.0)), mats["wood_dark"], False),
        (kit._cyl(0.11, 0.10, 1.15, (0, 0, 0.48), segs=7, rot_deg=(72.0, 0.0, 145.0)), mats["wood_dark"], False),
        # Two cozy rustic log benches flanking the fire
        (kit._cyl(0.24, 0.24, 1.95, (0.0, -2.05, 0.34), segs=8, rot_deg=(0, 90.0, 0)), mats["wood"], True),
        (kit._cyl(0.24, 0.24, 1.95, (2.05, 0.0, 0.34), segs=8, rot_deg=(90.0, 0, 0)), mats["wood"], True),
    ]
    return kit._merge_parts("Kit_Campfire_Brazier", parts)


def build_park_gazebo(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Octagonal Mondstadt timber-and-slate warming gazebo for D2 West Park."""
    skirt = 0.45
    parts = [
        (kit._cyl(2.85, 2.75, 0.48 + skirt, (0, 0, (0.48 - skirt) * 0.5), segs=8), mats["stone"], False),
        (kit._cyl(2.65, 2.65, 0.12, (0, 0, 0.52), segs=8), mats["wood"], False),
        # Pagoda slate roof + partial snow
        (kit._cyl(3.25, 0.22, 1.85, (0, 0, 4.15), segs=8), mats["roof_slate"], False),
        (_snow_cap_blob((2.75, 2.75, 0.55), (0, 0, 4.55), seed=61), mats["snow"], True),
        (kit._cyl(0.14, 0.04, 0.65, (0, 0, 5.25), segs=6), mats["brass"], False),
        # Central warm glowing lantern
        (kit._cyl(0.28, 0.24, 0.48, (0, 0, 2.85), segs=8), mats["glow_warm"], False),
    ]
    for k in range(8):
        a = 2.0 * math.pi * k / 8.0
        px, py = math.cos(a) * 2.35, math.sin(a) * 2.35
        parts.append((kit._cyl(0.13, 0.11, 2.85, (px, py, 1.92), segs=6), mats["timber"], False))
        # Low balustrade between posts (leave 2 sides open for entry)
        if k not in (0, 4):
            a2 = 2.0 * math.pi * (k + 1) / 8.0
            mx, my = (px + math.cos(a2) * 2.35) * 0.5, (py + math.sin(a2) * 2.35) * 0.5
            ang = math.degrees(math.atan2(math.sin(a2) * 2.35 - py, math.cos(a2) * 2.35 - px))
            parts.append((kit._box((1.75, 0.16, 0.78), (mx, my, 0.92), 0.02, rot_deg=(0, 0, ang)), mats["wood_dark"], False))
    return kit._merge_parts("Kit_Park_Gazebo", parts)


def build_ski_rack_booth(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Alpine cable-car ticket booth + ski rack with colorful skis + queue posts for D6 Ridge."""
    skirt = 0.40
    parts = [
        # Cozy timber ticket kiosk
        (kit._box((2.8, 2.2, 2.55 + skirt), (0, 0, (2.55 - skirt) * 0.5), 0.03), mats["wood"], False),
        (kit._box((1.55, 0.14, 0.95), (0, -1.12, 1.55), 0.02), mats["glow_warm"], False),
        (kit._box((1.85, 0.42, 0.12), (0, -1.24, 1.04), 0.02), mats["timber"], False),
        (kit._box((3.4, 2.8, 0.24), (0, 0, 2.75), 0.03, rot_deg=(12.0, 0, 0)), mats["roof_terracotta"], False),
        (_snow_cap_blob((1.55, 1.25, 0.30), (0, 0.05, 3.05), seed=77), mats["snow"], True),
        # Ski rack next to booth with colorful red/blue/gold skis
        (kit._box((2.4, 0.65, 0.14), (2.8, 0.0, 0.08), 0.02), mats["timber"], False),
        (kit._box((2.4, 0.12, 0.12), (2.8, 0.0, 1.05), 0.02), mats["timber"], False),
    ]
    ski_mats = [mats["awning_red"], mats["awning_blue"], mats["awning_gold"], mats["awning_red"], mats["awning_blue"]]
    for i, smat in enumerate(ski_mats):
        sx = 1.95 + i * 0.42
        parts.append((kit._box((0.14, 0.05, 1.82), (sx, -0.06, 0.96), 0.01, rot_deg=(8.0, 0, 0)), smat, False))
        parts.append((kit._box((0.14, 0.05, 1.82), (sx + 0.14, -0.06, 0.96), 0.01, rot_deg=(8.0, 0, 0)), smat, False))
    # Queue barrier stanchions in front
    for qx in (-2.2, -0.8, 0.8, 2.2):
        parts.append((kit._cyl(0.08, 0.06, 0.98, (qx, -2.55, 0.49), segs=6), mats["awning_red"], False))
    parts.append((kit._box((4.4, 0.05, 0.06), (0.0, -2.55, 0.84), 0.01), mats["awning_gold"], False))
    return kit._merge_parts("Kit_SkiRack_Booth", parts)


def build_depot_props(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Orange traffic cones & industrial fuel/salt drums for D5 Municipal Snow-Plow Depot."""
    parts = [
        # 3 bright orange safety cones
        (kit._cyl(0.28, 0.06, 0.72, (-1.1, 0.2, 0.36), segs=8), mats["plow_orange"], False),
        (kit._cyl(0.28, 0.06, 0.72, (-0.2, -0.35, 0.36), segs=8), mats["plow_orange"], False),
        (kit._cyl(0.28, 0.06, 0.72, (0.7, 0.15, 0.36), segs=8), mats["plow_orange"], False),
        # 3 industrial fuel/de-icer drums
        (kit._cyl(0.36, 0.36, 0.96, (1.6, 0.45, 0.48), segs=10), mats["awning_blue"], True),
        (kit._cyl(0.36, 0.36, 0.96, (2.35, 0.25, 0.48), segs=10), mats["awning_red"], True),
        (kit._cyl(0.36, 0.36, 0.96, (1.95, -0.35, 0.48), segs=10), mats["plow_yellow"], True),
    ]
    return kit._merge_parts("Kit_Depot_Props", parts)


def build_stone_terrace_wall(mats: dict[str, bpy.types.Material], length: float = 6.0) -> bpy.types.Mesh:
    """Mondstadt-style heavy ashlar stone retaining wall + parapet pillars with snow cap."""
    skirt = 0.90
    parts = [
        (kit._box((length, 0.95, 1.55 + skirt), (0, 0, (1.55 - skirt) * 0.5), 0.04), mats["stone"], False),
        (kit._box((length + 0.16, 1.12, 0.22), (0, 0, 1.60), 0.03), mats["stone_dark"], False),
        (_snow_cap_blob((length * 0.48, 0.48, 0.22), (0, 0, 1.78), seed=83), mats["snow"], True),
    ]
    for sx in (-length * 0.46, 0.0, length * 0.46):
        parts.append((kit._box((0.82, 1.18, 2.05 + skirt), (sx, 0, (2.05 - skirt) * 0.5), 0.04), mats["stone_dark"], False))
        parts.append((kit._box((0.92, 1.28, 0.18), (sx, 0, 2.12), 0.03), mats["curb"], False))
    return kit._merge_parts(f"Kit_StoneTerrace_{int(length)}m", parts)


def build_noticeboard_kiosk(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Cozy Mondstadt town noticeboard kiosk with snow roof & warm lantern for D0 Hub."""
    parts = [
        (kit._box((0.18, 0.18, 2.55), (-1.15, 0, 1.25), 0.02), mats["timber"], False),
        (kit._box((0.18, 0.18, 2.55), (1.15, 0, 1.25), 0.02), mats["timber"], False),
        (kit._box((2.15, 0.14, 1.35), (0, 0, 1.58), 0.02), mats["wood"], False),
        # Pinned parchment flyers
        (kit._box((0.46, 0.18, 0.52), (-0.58, 0, 1.65), 0.01), mats["cream"], False),
        (kit._box((0.52, 0.18, 0.48), (0.05, 0, 1.52), 0.01), mats["cream_warm"], False),
        (kit._box((0.44, 0.18, 0.54), (0.62, 0, 1.68), 0.01), mats["cream"], False),
        # Small gabled roof + lantern
        (kit._box((2.75, 0.92, 0.18), (0, 0, 2.68), 0.02, rot_deg=(18.0, 0, 0)), mats["roof_terracotta"], False),
        (_snow_cap_blob((1.35, 0.48, 0.24), (0, 0, 2.86), seed=91), mats["snow"], True),
        (kit._box((0.24, 0.24, 0.34), (0.0, -0.35, 2.38), 0.02), mats["glow_warm"], False),
    ]
    return kit._merge_parts("Kit_Noticeboard_Kiosk", parts)
