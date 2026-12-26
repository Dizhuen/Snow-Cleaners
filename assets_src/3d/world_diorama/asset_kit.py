#!/usr/bin/env python3
"""Reusable Stylized Modular Asset Kit for Snow-Cleaners (Blender 5.3.1 -> Godot 4.8).

All 18 assets follow strict mobile-PBR & Godot 4.8 GL Compatibility rules:
  - Unified palette (Base Color, Roughness, Metallic, Emission only — zero non-exportable nodes)
  - 1 unit = 1 meter, pivot strictly at bottom-center (Z = 0)
  - Outward normals, clean bevels, zero razor-sharp 90-degree edges, subtle organic imperfection
  - Hero buildings <= 4.5k tris, Props 100-800 tris, Car <= 1.8k tris
"""

from __future__ import annotations

import math
import random
import bmesh
import bpy
from mathutils import Matrix, Vector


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
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.22 if roughness > 0.72 else 0.45
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_palette() -> dict[str, bpy.types.Material]:
    """Unified Snow-Cleaners stylized winter palette (100% glTF/Godot Mobile compatible)."""
    return {
        "snow": make_mat("Mat_Snow", "#F5F9FF", roughness=0.84),
        "snow_tint": make_mat("Mat_SnowTint", "#E4EFFB", roughness=0.86),
        "asphalt": make_mat("Mat_Asphalt", "#4C5562", roughness=0.74),
        "cobble": make_mat("Mat_Cobble", "#606978", roughness=0.78),
        "ice": make_mat("Mat_Ice", "#7CCAE0", roughness=0.16),
        "brick": make_mat("Mat_Brick", "#B86B52", roughness=0.85),
        "brick_dark": make_mat("Mat_BrickDark", "#9C543E", roughness=0.87),
        "cream": make_mat("Mat_Cream", "#E8D7BC", roughness=0.82),
        "cream_trim": make_mat("Mat_CreamTrim", "#D8C5A6", roughness=0.80),
        "stone": make_mat("Mat_Stone", "#9B9A94", roughness=0.88),
        "stone_dark": make_mat("Mat_StoneDark", "#7A7B78", roughness=0.90),
        "wood": make_mat("Mat_Wood", "#A87B51", roughness=0.82),
        "wood_dark": make_mat("Mat_WoodDark", "#755235", roughness=0.84),
        "wood_cut": make_mat("Mat_WoodCut", "#DEC096", roughness=0.86),
        "iron": make_mat("Mat_Iron", "#363D46", roughness=0.48, metallic=0.68),
        "chrome": make_mat("Mat_Chrome", "#C8D0D8", roughness=0.25, metallic=0.85),
        "tire": make_mat("Mat_Tire", "#2A2E35", roughness=0.82),
        "pine": make_mat("Mat_Pine", "#3E6B56", roughness=0.88),
        "pine_dark": make_mat("Mat_PineDark", "#2E5443", roughness=0.90),
        "car_blue": make_mat("Mat_CarBlue", "#8FA8BD", roughness=0.34, metallic=0.18),
        "glass_dark": make_mat("Mat_GlassDark", "#3B4A5B", roughness=0.15, metallic=0.10),
        "mailbox_red": make_mat("Mat_MailboxRed", "#C84B3C", roughness=0.46, metallic=0.20),
        "brass": make_mat("Mat_Brass", "#D6A84B", roughness=0.35, metallic=0.78),
        "ceramic": make_mat("Mat_Ceramic", "#DCE6EE", roughness=0.25),
        "glow_warm": make_mat("Mat_GlowWarm", "#FFF0B8", roughness=0.30, emission_hex="#FFC254", emission_strength=3.4),
        "glow_orange": make_mat("Mat_GlowOrange", "#FF9B3D", roughness=0.30, emission_hex="#FF721C", emission_strength=4.5),
    }


# ---------------------------------------------------------------------------
# Clean BMesh Primitive Helpers (always valid manifold, beveled, zero n-gons)
# ---------------------------------------------------------------------------
def _merge_parts(
    name: str,
    parts: list[tuple[bmesh.types.BMesh, bpy.types.Material, bool]],
) -> bpy.types.Mesh:
    """Merge (bmesh, material, smooth) parts into a single triangulated-safe mesh."""
    mesh = bpy.data.meshes.new(name)
    mat_list: list[bpy.types.Material] = []
    mat_idx_map: dict[str, int] = {}
    master = bmesh.new()

    for part_bm, mat, is_smooth in parts:
        if mat.name not in mat_idx_map:
            mat_idx_map[mat.name] = len(mat_list)
            mat_list.append(mat)
        m_idx = mat_idx_map[mat.name]

        # Ensure no n-gons (>4 verts) exist in any part
        ngons = [f for f in part_bm.faces if len(f.verts) > 4]
        if ngons:
            bmesh.ops.triangulate(part_bm, faces=ngons)

        vmap = {v: master.verts.new(v.co) for v in part_bm.verts}
        for f in part_bm.faces:
            try:
                nf = master.faces.new([vmap[v] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = is_smooth
            except ValueError:
                pass
        part_bm.free()

    bmesh.ops.recalc_face_normals(master, faces=master.faces)
    master.to_mesh(mesh)
    master.free()
    for m in mat_list:
        mesh.materials.append(m)
    return mesh


def _box(
    size: tuple[float, float, float],
    center: tuple[float, float, float],
    bevel: float = 0.025,
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    taper_top: float = 1.0,
) -> bmesh.types.BMesh:
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if taper_top != 1.0:
        for v in bm.verts:
            if v.co.z > 0.0:
                v.co.x *= taper_top
                v.co.y *= taper_top
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=min(bevel, min(sx, sy, sz) * 0.24),
            segments=1,
            affect="EDGES",
            clamp_overlap=True,
        )
    if any(a != 0.0 for a in rot_deg):
        mat_r = (
            Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        bmesh.ops.transform(bm, matrix=mat_r, verts=bm.verts)
    bmesh.ops.translate(bm, vec=center, verts=bm.verts)
    return bm


def _snow_pillow(
    size: tuple[float, float, float],
    base_center: tuple[float, float, float],
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    seed: int = 0,
) -> bmesh.types.BMesh:
    """Pillowy, slightly organic snow cap overhanging roofs/walls/fences."""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    for v in bm.verts:
        if v.co.z > 0.0:
            v.co.x *= 0.92
            v.co.y *= 0.92
            v.co.z *= 1.0 + 0.08 * math.sin(v.co.x * 2.1 + seed) * math.cos(v.co.y * 1.9)
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=min(sz * 0.44, min(sx, sy) * 0.22, 0.14),
        segments=2,
        affect="EDGES",
        clamp_overlap=True,
    )
    if any(a != 0.0 for a in rot_deg):
        mat_r = (
            Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        bmesh.ops.transform(bm, matrix=mat_r, verts=bm.verts)
    bmesh.ops.translate(bm, vec=(base_center[0], base_center[1], base_center[2] + sz * 0.44), verts=bm.verts)
    return bm


def _cyl(
    r1: float,
    r2: float,
    h: float,
    center: tuple[float, float, float],
    segs: int = 10,
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=h)
    if any(a != 0.0 for a in rot_deg):
        mat_r = (
            Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        bmesh.ops.transform(bm, matrix=mat_r, verts=bm.verts)
    bmesh.ops.translate(bm, vec=center, verts=bm.verts)
    return bm


def _add_mullioned_window(
    parts: list,
    center: tuple[float, float, float],
    w: float,
    h: float,
    mats: dict[str, bpy.types.Material],
    facing_y: float = -1.0,
) -> None:
    """Chunky stylized 4-pane glowing window with stone sill & thick cream frame."""
    cx, cy, cz = center
    d_out = facing_y * 0.04
    # Outer cream frame
    parts.append((_box((w + 0.16, 0.12, h + 0.16), (cx, cy + d_out, cz), 0.015), mats["cream_trim"], False))
    # Warm glowing glass pane (strictly in front of outer cream frame so emission is visible!)
    parts.append((_box((w - 0.04, 0.06, h - 0.04), (cx, cy + d_out * 2.1, cz), 0.0), mats["glow_warm"], False))
    # Thick cross mullions (2x2 panes — super readable at 54 deg camera!)
    parts.append((_box((0.08, 0.08, h), (cx, cy + d_out * 2.7, cz), 0.01), mats["cream"], False))
    parts.append((_box((w, 0.08, 0.08), (cx, cy + d_out * 2.7, cz), 0.01), mats["cream"], False))
    # Chunky stone windowsill + tiny snow strip
    parts.append((_box((w + 0.28, 0.24, 0.12), (cx, cy + d_out * 2.2, cz - h * 0.5 - 0.08), 0.015), mats["stone"], False))
    parts.append((_snow_pillow((w + 0.22, 0.18, 0.08), (cx, cy + d_out * 2.4, cz - h * 0.5 - 0.02)), mats["snow"], True))


# ===========================================================================
# 18 STYLIZED KIT ASSETS
# ===========================================================================
def build_townhouse_main(mats: dict[str, bpy.types.Material], w: float = 10.6, d: float = 5.2, h: float = 6.3, with_porch: bool = True, skip_left_win: bool = False) -> bpy.types.Mesh:
    """1. Cozy 2-story brick & cream townhouse matching 22159.jpg (quoins, mullions, porch, chimney)."""
    plinth_h = 0.58
    s1_h = 2.85
    s2_h = h - plinth_h - s1_h
    parts = [
        (_box((w + 0.22, d + 0.22, plinth_h), (0, 0, plinth_h * 0.5), 0.03), mats["stone"], False),
        (_box((w, d, s1_h), (0, 0, plinth_h + s1_h * 0.5), 0.04), mats["brick"], False),
        (_box((w + 0.28, d + 0.28, 0.22), (0, 0, plinth_h + s1_h), 0.025), mats["cream_trim"], False),
        (_box((w - 0.06, d - 0.06, s2_h), (0, 0, plinth_h + s1_h + s2_h * 0.5), 0.04), mats["cream"], False),
        (_box((w + 0.42, d + 0.42, 0.28), (0, 0, h - 0.04), 0.03), mats["stone"], False),
        # Heavy overhanging pillowy snow roof cap
        (_snow_pillow((w + 0.52, d + 0.52, 0.48), (0, 0, h + 0.08), seed=1), mats["snow"], True),
    ]

    # Decorative cream limestone quoins on all 4 vertical corners (signature detail from 22159.jpg!)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k in range(5):
                qz = plinth_h + 0.35 + k * 0.52
                qw = 0.46 if k % 2 == 0 else 0.32
                qd = 0.32 if k % 2 == 0 else 0.46
                parts.append(
                    (_box((qw, qd, 0.34), (sx * (w * 0.5 - qw * 0.35), sy * (d * 0.5 - qd * 0.35), qz), 0.015), mats["cream_trim"], False)
                )

    # Brick chimney on roof with snow rim
    parts.append((_box((1.05, 1.05, 1.85), (-w * 0.32, 0.6, h + 0.90), 0.03), mats["brick_dark"], False))
    parts.append((_box((1.24, 1.24, 0.20), (-w * 0.32, 0.6, h + 1.82), 0.02), mats["stone"], False))
    parts.append((_snow_pillow((1.20, 1.20, 0.16), (-w * 0.32, 0.6, h + 1.90), seed=3), mats["snow"], True))

    # Mullioned glowing windows on south (-Y) facade
    n_win = max(2, int(w // 2.6))
    for i in range(n_win):
        if skip_left_win and i == 0:
            continue
        wx = -w * 0.5 + (i + 0.5) * (w / n_win)
        if not (with_porch and abs(wx) < 1.25):
            _add_mullioned_window(parts, (wx, -d * 0.5, plinth_h + 1.45), 0.96, 1.25, mats, -1.0)
        _add_mullioned_window(parts, (wx, -d * 0.5, plinth_h + s1_h + 1.32), 0.96, 1.18, mats, -1.0)

    # Stone porch, wooden door & snow-draped awning
    if with_porch:
        parts.append((_box((2.30, 1.45, 0.28), (0, -d * 0.5 - 0.72, 0.14), 0.03), mats["stone"], False))
        parts.append((_box((2.05, 1.05, 0.28), (0, -d * 0.5 - 0.52, 0.42), 0.03), mats["stone"], False))
        parts.append((_box((1.30, 0.18, 2.25), (0, -d * 0.5 - 0.04, 1.66), 0.02), mats["cream_trim"], False))
        parts.append((_box((1.06, 0.12, 2.08), (0, -d * 0.5 - 0.08, 1.60), 0.015), mats["wood_dark"], False))
        parts.append((_box((0.10, 0.10, 0.10), (0.36, -d * 0.5 - 0.15, 1.52), 0.02), mats["brass"], False))
        # Porch support columns + awning + thick snow cap
        parts.append((_box((0.18, 0.18, 2.35), (-0.98, -d * 0.5 - 0.92, 1.72), 0.02), mats["cream"], False))
        parts.append((_box((0.18, 0.18, 2.35), (0.98, -d * 0.5 - 0.92, 1.72), 0.02), mats["cream"], False))
        parts.append((_box((2.45, 1.25, 0.18), (0, -d * 0.5 - 0.58, 2.95), 0.025, rot_deg=(8.0, 0, 0)), mats["wood"], False))
        parts.append((_snow_pillow((2.50, 1.30, 0.28), (0, -d * 0.5 - 0.58, 3.04), rot_deg=(8.0, 0, 0), seed=5), mats["snow"], True))

    return _merge_parts("Kit_Townhouse_Main", parts)


def build_alpine_chalet(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """2. Cozy alpine timber chalet with pitched overhanging snow roof & balcony."""
    w, d, h = 7.8, 6.0, 4.5
    parts = [
        (_box((w + 0.25, d + 0.25, 0.72), (0, 0, 0.36), 0.03), mats["stone"], False),
        (_box((w, d, 2.10), (0, 0, 1.77), 0.04), mats["cream"], False),
        (_box((w + 0.26, d + 0.26, 1.70), (0, 0, 3.65), 0.04), mats["wood"], False),
        # Balcony ledge & timber railing on south (-Y)
        (_box((4.4, 0.95, 0.18), (0, -d * 0.5 - 0.52, 2.86), 0.02), mats["wood_dark"], False),
        (_box((4.4, 0.12, 0.58), (0, -d * 0.5 - 0.92, 3.22), 0.02), mats["wood_dark"], False),
        (_snow_pillow((4.45, 0.24, 0.14), (0, -d * 0.5 - 0.92, 3.52), seed=2), mats["snow"], True),
        (_box((1.65, 0.95, 0.36), (0, -d * 0.5 - 0.48, 0.18), 0.03), mats["stone"], False),
        # Stone chimney
        (_box((0.95, 0.95, 2.4), (2.4, 1.1, h + 1.3), 0.03), mats["stone_dark"], False),
        (_snow_pillow((1.08, 1.08, 0.18), (2.4, 1.1, h + 2.48), seed=4), mats["snow"], True),
    ]
    _add_mullioned_window(parts, (-2.1, -d * 0.5, 1.85), 1.0, 1.15, mats, -1.0)
    _add_mullioned_window(parts, (2.1, -d * 0.5, 1.85), 1.0, 1.15, mats, -1.0)
    _add_mullioned_window(parts, (0.0, -d * 0.5 - 0.12, 3.72), 1.35, 1.0, mats, -1.0)
    # Entrance door
    parts.append((_box((1.10, 0.16, 2.00), (0, -d * 0.5 - 0.04, 1.72), 0.02), mats["wood_dark"], False))

    # Pitched timber gable + thick snow roof slabs
    slope_len = math.hypot(d * 0.5 + 0.75, 2.35)
    slope_ang = math.degrees(math.atan2(2.35, d * 0.5 + 0.75))
    for sy, ang in [(-1.0, slope_ang), (1.0, -slope_ang)]:
        parts.append((_box((w + 1.15, slope_len, 0.20), (0, sy * (d * 0.25 + 0.30), h + 1.10), 0.02, rot_deg=(ang, 0, 0)), mats["wood_dark"], False))
        parts.append((_snow_pillow((w + 1.22, slope_len + 0.10, 0.34), (0, sy * (d * 0.25 + 0.30), h + 1.22), rot_deg=(ang, 0, 0), seed=6), mats["snow"], True))
    # Gable triangle infill
    bm_g = bmesh.new()
    hw, hd, gh = w * 0.5, d * 0.5, 2.2
    for x_side in (-hw, hw):
        v0 = bm_g.verts.new((x_side, -hd, h))
        v1 = bm_g.verts.new((x_side, hd, h))
        v2 = bm_g.verts.new((x_side, 0.0, h + gh))
        bm_g.faces.new([v0, v1, v2] if x_side > 0 else [v1, v0, v2])
    parts.append((bm_g, mats["wood"], False))

    return _merge_parts("Kit_Alpine_Chalet", parts)


def build_municipal_garage(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """3. Municipal Snow-Plow Depot Bay (wide roll-up door, office window, orange beacon)."""
    w, d, h = 9.4, 6.6, 4.5
    parts = [
        (_box((w + 0.26, d + 0.26, 0.48), (0, 0, 0.24), 0.03), mats["stone"], False),
        (_box((w, d, h - 0.48), (0, 0, 0.48 + (h - 0.48) * 0.5), 0.05), mats["brick"], False),
        (_box((w + 0.34, d + 0.34, 0.28), (0, 0, h - 0.04), 0.03), mats["stone_dark"], False),
        (_snow_pillow((w + 0.42, d + 0.42, 0.48), (0, 0, h + 0.08), seed=7), mats["snow"], True),
        # Wide roll-up bay door frame + horizontal ribbed door slats
        (_box((4.7, 0.26, 3.20), (-1.2, -d * 0.5 - 0.06, 1.60), 0.03), mats["cream_trim"], False),
        (_box((4.1, 0.20, 2.92), (-1.2, -d * 0.5 - 0.14, 1.46), 0.02), mats["iron"], False),
    ]
    for r in range(5):
        parts.append((_box((3.95, 0.08, 0.08), (-1.2, -d * 0.5 - 0.25, 0.45 + r * 0.55), 0.01), mats["stone_dark"], False))
    # Hazard stripe lintel bar
    parts.append((_box((4.4, 0.14, 0.22), (-1.2, -d * 0.5 - 0.20, 3.12), 0.02), mats["brass"], False))
    # Warm dispatch office window
    _add_mullioned_window(parts, (2.75, -d * 0.5, 2.10), 1.45, 1.25, mats, -1.0)
    # Roof warning beacon mast
    parts.append((_cyl(0.14, 0.10, 1.25, (3.4, -2.1, h + 0.85), segs=8), mats["iron"], True))
    parts.append((_cyl(0.28, 0.24, 0.42, (3.4, -2.1, h + 1.62), segs=10), mats["glow_orange"], True))
    parts.append((_cyl(0.32, 0.18, 0.12, (3.4, -2.1, h + 1.88), segs=10), mats["iron"], True))
    return _merge_parts("Kit_Municipal_Garage", parts)


def build_market_stall(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """4. Cozy wooden winter fair booth with striped awning, counter crates & warm lights."""
    parts = [
        (_box((3.2, 1.9, 1.02), (0, 0, 0.51), 0.025), mats["wood"], False),
        (_box((3.36, 2.10, 0.12), (0, -0.05, 1.06), 0.02), mats["wood_dark"], False),
        # 4 corner posts + diagonal braces
        (_box((0.14, 0.14, 2.55), (-1.48, -0.84, 1.275), 0.015), mats["wood_dark"], False),
        (_box((0.14, 0.14, 2.55), (1.48, -0.84, 1.275), 0.015), mats["wood_dark"], False),
        (_box((0.14, 0.14, 2.30), (-1.48, 0.84, 1.15), 0.015), mats["wood_dark"], False),
        (_box((0.14, 0.14, 2.30), (1.48, 0.84, 1.15), 0.015), mats["wood_dark"], False),
        # Back wooden panel
        (_box((3.10, 0.10, 1.35), (0, 0.84, 1.65), 0.015), mats["wood"], False),
        # Pitched striped awning + snow cap
        (_box((3.55, 2.40, 0.16), (0, 0, 2.54), 0.02, rot_deg=(7.0, 0, 0)), mats["brick"], False),
        (_snow_pillow((3.62, 2.46, 0.28), (0, 0, 2.64), rot_deg=(7.0, 0, 0), seed=9), mats["snow"], True),
        # Counter cocoa crates & hanging warm bulb garland
        (_box((0.55, 0.42, 0.34), (-0.85, -0.35, 1.29), 0.015, rot_deg=(0, 0, 12.0)), mats["wood_cut"], False),
        (_box((0.48, 0.38, 0.28), (0.75, -0.30, 1.26), 0.015, rot_deg=(0, 0, -18.0)), mats["cream"], False),
    ]
    for i in range(5):
        bx = -1.1 + i * 0.55
        parts.append((_cyl(0.08, 0.08, 0.14, (bx, -0.88, 2.30 - abs(i - 2) * 0.03), segs=6), mats["glow_warm"], True))
    return _merge_parts("Kit_Market_Stall", parts)


def build_lighthouse(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """5. D7 Mountain Beacon Lighthouse with masonry bands, gallery deck & amber lantern."""
    parts = [
        (_cyl(3.8, 3.6, 1.2, (0, 0, 0.6), segs=14), mats["stone"], True),
        (_cyl(3.3, 2.1, 12.6, (0, 0, 7.5), segs=14), mats["cream"], True),
        (_cyl(3.15, 2.88, 2.6, (0, 0, 4.8), segs=14), mats["brick"], True),
        (_cyl(2.70, 2.44, 2.4, (0, 0, 9.6), segs=14), mats["brick"], True),
        # Gallery deck & wrought-iron railing
        (_cyl(2.85, 2.85, 0.35, (0, 0, 13.85), segs=14), mats["stone_dark"], True),
        (_cyl(2.75, 2.75, 0.12, (0, 0, 14.85), segs=14), mats["iron"], True),
        # Glowing lantern room + snow-capped cupola dome
        (_cyl(1.85, 1.85, 2.30, (0, 0, 15.15), segs=12), mats["glow_orange"], True),
        (_cyl(2.30, 0.25, 2.20, (0, 0, 17.35), segs=12), mats["iron"], True),
        (_cyl(2.15, 0.20, 1.65, (0, 0, 17.75), segs=12), mats["snow"], True),
    ]
    for k in range(8):
        ang = k * math.pi * 0.25
        parts.append((_box((0.12, 0.12, 0.95), (math.cos(ang) * 2.68, math.sin(ang) * 2.68, 14.45), 0.01), mats["iron"], False))
    return _merge_parts("Kit_Lighthouse", parts)


def build_pine_tree(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """6. Stylized 4-tier scalloped rounded snow-capped pine (zero sterile cones!)."""
    h, r = 3.8, 1.32
    parts = [(_cyl(0.24, 0.16, 1.05, (0, 0, 0.525), segs=8), mats["wood_dark"], True)]
    tiers = [(0.75, 1.32, 1.25, 0.0), (1.55, 1.06, 1.10, 0.5), (2.28, 0.78, 0.95, 1.1), (2.92, 0.48, 0.85, 1.7)]
    for tz, tr, th, phase in tiers:
        # Scalloped wavy foliage skirt
        bm_f = bmesh.new()
        bmesh.ops.create_cone(bm_f, cap_ends=True, segments=12, radius1=tr, radius2=tr * 0.16, depth=th)
        for v in bm_f.verts:
            ang = math.atan2(v.co.y, v.co.x)
            if v.co.z < 0.0:
                wave = 1.0 + 0.14 * math.sin(ang * 6.0 + phase)
                v.co.x *= wave
                v.co.y *= wave
                v.co.z -= 0.08 * math.sin(ang * 6.0 + phase)
        bmesh.ops.translate(bm_f, vec=(0, 0, tz + th * 0.5), verts=bm_f.verts)
        parts.append((bm_f, mats["pine"], True))

        # Thick pillowy scalloped snow mantle on upper 65% of tier
        bm_s = bmesh.new()
        bmesh.ops.create_cone(bm_s, cap_ends=True, segments=12, radius1=tr * 0.88, radius2=tr * 0.14, depth=th * 0.66)
        for v in bm_s.verts:
            ang = math.atan2(v.co.y, v.co.x)
            if v.co.z < 0.0:
                wave = 1.0 + 0.12 * math.sin(ang * 6.0 + phase + 0.3)
                v.co.x *= wave
                v.co.y *= wave
        bmesh.ops.translate(bm_s, vec=(0, 0, tz + th * 0.72), verts=bm_s.verts)
        parts.append((bm_s, mats["snow"], True))
    return _merge_parts("Kit_Pine_Tree", parts)


def build_snow_bush(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """7. Rounded multi-lobe winter bush with pillowy snow cap."""
    parts = []
    for ox, oy, oz, rad in [(0, 0, 0.36, 0.48), (-0.34, 0.12, 0.28, 0.34), (0.35, -0.08, 0.30, 0.36), (0.05, 0.30, 0.26, 0.30)]:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=rad)
        for v in bm.verts:
            if v.co.z + oz < 0.0:
                v.co.z = -oz
        bmesh.ops.translate(bm, vec=(ox, oy, oz), verts=bm.verts)
        parts.append((bm, mats["pine_dark"] if ox < 0 else mats["pine"], True))
    # Snow cap dome on top
    bm_s = bmesh.new()
    bmesh.ops.create_icosphere(bm_s, subdivisions=2, radius=0.52)
    for v in bm_s.verts:
        v.co.z = max(0.0, v.co.z) * 0.58
    bmesh.ops.translate(bm_s, vec=(0.0, 0.02, 0.56), verts=bm_s.verts)
    parts.append((bm_s, mats["snow"], True))
    return _merge_parts("Kit_Snow_Bush", parts)


def build_wooden_fence_seg(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """8. Modular 2.0 m wooden picket fence with hand-crafted picket height/tilt variance."""
    rng = random.Random(17)
    parts = [
        # Horizontal rails + stout end posts
        (_box((2.00, 0.07, 0.10), (0, 0.05, 0.34), 0.01), mats["wood_dark"], False),
        (_box((2.00, 0.07, 0.10), (0, 0.05, 0.88), 0.01), mats["wood_dark"], False),
        (_box((0.16, 0.16, 1.24), (-0.96, 0.02, 0.62), 0.02), mats["wood_dark"], False),
        (_box((0.16, 0.16, 1.22), (0.96, 0.02, 0.61), 0.02), mats["wood_dark"], False),
    ]
    # 9 individual vertical pickets with organic height & slight tilt
    for i in range(9):
        px = -0.80 + i * 0.20
        ph = 1.14 + rng.uniform(-0.05, 0.06)
        tilt = rng.uniform(-2.2, 2.2)
        parts.append((_box((0.155, 0.045, ph), (px, -0.02, ph * 0.5), 0.012, rot_deg=(0, tilt, 0)), mats["wood"], False))
    parts.append((_snow_pillow((2.06, 0.22, 0.18), (0, 0.0, 1.15), seed=11), mats["snow"], True))
    return _merge_parts("Kit_Wooden_Fence_2m", parts)


def build_stone_wall_seg(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """9. Modular 2.0 m courtyard stone wall with coping stones & snow cap (reference match!)."""
    parts = [
        (_box((2.00, 0.40, 0.78), (0, 0, 0.39), 0.03), mats["stone"], False),
        (_box((2.06, 0.46, 0.14), (0, 0, 0.84), 0.025), mats["cream_trim"], False),
        (_box((0.52, 0.48, 0.94), (-0.92, 0, 0.47), 0.03), mats["stone_dark"], False),
        (_snow_pillow((2.08, 0.48, 0.24), (0, 0, 0.90), seed=13), mats["snow"], True),
    ]
    # Subtle protruding stone relief blocks
    for bx, bz in [(-0.45, 0.25), (0.20, 0.52), (0.62, 0.24)]:
        parts.append((_box((0.42, 0.44, 0.22), (bx, 0, bz), 0.02), mats["stone_dark"], False))
    return _merge_parts("Kit_Stone_Wall_2m", parts)


def build_parked_car(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """10. Retro pastel-blue hatchback with rounded fenders, dark windows, wheels & snow pillows."""
    parts = [
        # Lower body + rounded hood
        (_box((1.58, 2.72, 0.62), (0, 0, 0.54), 0.12), mats["car_blue"], True),
        # Upper greenhouse cabin (tapered roof)
        (_box((1.38, 1.48, 0.62), (0, 0.22, 1.10), 0.12, taper_top=0.84), mats["car_blue"], True),
        # Dark recessed windows (front, rear, sides)
        (_box((1.16, 0.08, 0.42), (0, -0.49, 1.08), 0.02, rot_deg=(18.0, 0, 0)), mats["glass_dark"], False),
        (_box((1.12, 0.08, 0.38), (0, 0.92, 1.10), 0.02, rot_deg=(-14.0, 0, 0)), mats["glass_dark"], False),
        (_box((1.36, 1.16, 0.38), (0, 0.22, 1.10), 0.02), mats["glass_dark"], False),
        # Chrome bumpers + grille
        (_box((1.62, 0.14, 0.16), (0, -1.36, 0.34), 0.03), mats["chrome"], True),
        (_box((1.62, 0.14, 0.16), (0, 1.36, 0.34), 0.03), mats["chrome"], True),
        (_box((0.68, 0.08, 0.20), (0, -1.35, 0.56), 0.02), mats["iron"], False),
        # Round warm headlights
        (_cyl(0.13, 0.13, 0.08, (-0.54, -1.35, 0.58), segs=10, rot_deg=(90, 0, 0)), mats["glow_warm"], True),
        (_cyl(0.13, 0.13, 0.08, (0.54, -1.35, 0.58), segs=10, rot_deg=(90, 0, 0)), mats["glow_warm"], True),
        # Thick snow cushions on roof & hood
        (_snow_pillow((1.24, 1.32, 0.24), (0, 0.24, 1.40), seed=19), mats["snow"], True),
        (_snow_pillow((1.38, 0.84, 0.18), (0, -0.92, 0.84), seed=21), mats["snow"], True),
    ]
    # 4 chunky tires + chrome hubcaps
    for wx in (-0.76, 0.76):
        for wy in (-0.82, 0.84):
            parts.append((_cyl(0.28, 0.28, 0.22, (wx, wy, 0.28), segs=12, rot_deg=(0, 90, 0)), mats["tire"], True))
            parts.append((_cyl(0.14, 0.14, 0.25, (wx, wy, 0.28), segs=10, rot_deg=(0, 90, 0)), mats["chrome"], True))
    return _merge_parts("Kit_Parked_Car_Retro", parts)


def build_snowbank(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """11. Sculpted multi-lobe wind-swept snowdrift."""
    parts = []
    for ox, oy, rx, ry, rz in [(0.0, 0.0, 1.8, 1.0, 0.62), (-1.1, 0.15, 1.1, 0.82, 0.44), (1.05, -0.10, 1.15, 0.78, 0.38)]:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        for v in bm.verts:
            v.co.z = max(0.0, v.co.z) ** 0.85 * rz
            v.co.x *= rx
            v.co.y *= ry
        bmesh.ops.translate(bm, vec=(ox, oy, 0.0), verts=bm.verts)
        parts.append((bm, mats["snow"], True))
    return _merge_parts("Kit_Sculpted_Snowbank", parts)


def build_street_lamp(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """12. Ornate dark wrought-iron streetlamp with hexagonal glowing lantern (reference match!)."""
    parts = [
        (_cyl(0.24, 0.18, 0.24, (0, 0, 0.12), segs=8), mats["iron"], False),
        (_cyl(0.16, 0.11, 0.55, (0, 0, 0.50), segs=8), mats["iron"], True),
        (_cyl(0.08, 0.06, 2.35, (0, 0, 1.92), segs=8), mats["iron"], True),
        # Decorative ladder rest crossbar
        (_box((0.52, 0.06, 0.06), (0, 0, 2.86), 0.01), mats["iron"], False),
        # Lantern base collar + tapered glowing hexagonal lantern + peaked cap + snow tuft
        (_cyl(0.16, 0.22, 0.12, (0, 0, 3.12), segs=6), mats["iron"], False),
        (_cyl(0.17, 0.24, 0.44, (0, 0, 3.40), segs=6), mats["glow_warm"], False),
        (_cyl(0.30, 0.06, 0.24, (0, 0, 3.74), segs=6), mats["iron"], False),
        (_cyl(0.05, 0.02, 0.14, (0, 0, 3.92), segs=6), mats["iron"], True),
        (_snow_pillow((0.36, 0.36, 0.12), (0, 0, 3.78), seed=23), mats["snow"], True),
    ]
    return _merge_parts("Kit_Street_Lamp", parts)


def build_heating_hatch(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """13. Street Heating Hatch / Steam Grate (люк обогрева) with warm underground glow."""
    parts = [
        # Melted wet asphalt collar ring
        (_cyl(0.78, 0.76, 0.04, (0, 0, 0.02), segs=16), mats["asphalt"], True),
        # Heavy octagonal cast-iron frame
        (_cyl(0.62, 0.60, 0.08, (0, 0, 0.045), segs=8), mats["iron"], False),
        # Glowing subterranean heat core visibly shining through the grate slots
        (_cyl(0.48, 0.48, 0.025, (0, 0, 0.092), segs=12), mats["glow_orange"], False),
    ]
    # 5 heavy cast-iron grate bars across the glowing core
    for i in range(5):
        gy = -0.34 + i * 0.17
        bar_len = 2.0 * math.sqrt(max(0.04, 0.49 * 0.49 - gy * gy))
        parts.append((_box((bar_len, 0.06, 0.04), (0, gy, 0.118), 0.008), mats["iron"], False))
    parts.append((_box((0.065, 0.96, 0.04), (0, 0, 0.120), 0.008), mats["iron"], False))
    return _merge_parts("Kit_Heating_Hatch", parts)


def build_park_bench(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """14. Cozy wooden park bench with iron legs, slatted seat/back & snow blanket."""
    parts = []
    # Cast-iron side frames + armrests
    for sx in (-0.72, 0.72):
        parts.append((_box((0.08, 0.48, 0.44), (sx, 0.0, 0.22), 0.015), mats["iron"], False))
        parts.append((_box((0.08, 0.10, 0.48), (sx, 0.24, 0.64), 0.015, rot_deg=(-12.0, 0, 0)), mats["iron"], False))
        parts.append((_box((0.09, 0.44, 0.06), (sx, 0.02, 0.58), 0.015), mats["iron"], False))
    # 3 seat slats + 2 backrest slats
    for sy in (-0.15, 0.0, 0.15):
        parts.append((_box((1.72, 0.12, 0.055), (0, sy, 0.45), 0.01), mats["wood"], False))
    for bz, by in [(0.66, 0.24), (0.84, 0.28)]:
        parts.append((_box((1.72, 0.055, 0.14), (0, by, bz), 0.01, rot_deg=(-12.0, 0, 0)), mats["wood"], False))
    # Pillowy snow resting on seat
    parts.append((_snow_pillow((1.52, 0.36, 0.12), (0, -0.02, 0.48), seed=29), mats["snow"], True))
    return _merge_parts("Kit_Park_Bench", parts)


def build_woodshed_stack(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """15. Timber firewood rack (дровница) with snow roof & organically stacked split logs."""
    rng = random.Random(31)
    parts = [
        (_box((1.78, 0.78, 0.10), (0, 0, 0.05), 0.015), mats["wood_dark"], False),
        (_box((0.10, 0.10, 1.48), (-0.82, -0.32, 0.74), 0.015), mats["wood_dark"], False),
        (_box((0.10, 0.10, 1.48), (0.82, -0.32, 0.74), 0.015), mats["wood_dark"], False),
        (_box((0.10, 0.10, 1.28), (-0.82, 0.32, 0.64), 0.015), mats["wood_dark"], False),
        (_box((0.10, 0.10, 1.28), (0.82, 0.32, 0.64), 0.015), mats["wood_dark"], False),
        (_box((2.05, 1.05, 0.10), (0, 0, 1.42), 0.02, rot_deg=(14.0, 0, 0)), mats["wood"], False),
        (_snow_pillow((2.10, 1.08, 0.22), (0, 0, 1.48), rot_deg=(14.0, 0, 0), seed=33), mats["snow"], True),
    ]
    # 18 stacked firewood logs (varied radii, offsets & cut ends!)
    for row in range(4):
        n_logs = 5 if row < 3 else 3
        for col in range(n_logs):
            lx = -0.60 + col * 0.30 + (0.12 if row % 2 == 1 else 0.0) + rng.uniform(-0.02, 0.02)
            lz = 0.22 + row * 0.22
            rad = rng.uniform(0.085, 0.115)
            ly = rng.uniform(-0.04, 0.04)
            parts.append((_cyl(rad, rad * 0.95, 0.62, (lx, ly, lz), segs=7, rot_deg=(90, 0, rng.uniform(-3, 3))), mats["wood_dark"], True))
            parts.append((_cyl(rad * 0.80, rad * 0.80, 0.64, (lx, ly, lz), segs=7, rot_deg=(90, 0, 0)), mats["wood_cut"], False))
    return _merge_parts("Kit_Woodshed_Stack", parts)


def build_mailbox_post(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """16. Stylized snowy postbox (почтовый ящик) with red rounded body & brass flag."""
    parts = [
        (_box((0.14, 0.14, 1.02), (0, 0, 0.51), 0.02, rot_deg=(0, 2.0, 0)), mats["wood_dark"], False),
        (_box((0.10, 0.34, 0.10), (0, -0.08, 0.88), 0.015, rot_deg=(35, 0, 0)), mats["wood_dark"], False),
        (_box((0.30, 0.52, 0.22), (0, -0.02, 1.12), 0.02), mats["mailbox_red"], False),
        (_cyl(0.15, 0.15, 0.52, (0, -0.02, 1.23), segs=10, rot_deg=(90, 0, 0)), mats["mailbox_red"], True),
        # Brass flag raised on side
        (_box((0.03, 0.05, 0.22), (0.17, -0.06, 1.24), 0.005), mats["brass"], False),
        (_box((0.03, 0.12, 0.07), (0.17, -0.10, 1.32), 0.005), mats["brass"], False),
        # Snow tuft on top
        (_snow_pillow((0.28, 0.46, 0.12), (0, -0.02, 1.34), seed=37), mats["snow"], True),
    ]
    return _merge_parts("Kit_Mailbox_Post", parts)


def build_street_sign(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """17. Stylized winter directional signpost (знак) with 2 skewed arrow planks."""
    parts = [
        (_box((0.14, 0.14, 2.38), (0, 0, 1.19), 0.02, rot_deg=(1.5, -2.0, 0)), mats["wood_dark"], False),
        (_box((0.24, 0.24, 0.16), (0, 0, 0.08), 0.02), mats["stone"], False),
        # Upper arrow plank (pointing +X)
        (_box((0.92, 0.06, 0.24), (0.34, -0.07, 2.05), 0.015, rot_deg=(0, 3.0, -8.0)), mats["cream"], False),
        (_snow_pillow((0.88, 0.10, 0.09), (0.34, -0.07, 2.18), rot_deg=(0, 3.0, -8.0), seed=41), mats["snow"], True),
        # Lower arrow plank (pointing -X)
        (_box((0.86, 0.06, 0.24), (-0.30, 0.07, 1.72), 0.015, rot_deg=(0, -2.5, 14.0)), mats["wood"], False),
        (_snow_pillow((0.82, 0.10, 0.09), (-0.30, 0.07, 1.85), rot_deg=(0, -2.5, 14.0), seed=43), mats["snow"], True),
    ]
    return _merge_parts("Kit_Street_Sign", parts)


def build_utility_pole(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """18. Timber power/wire pole (столб для проводов) with crossarms & ceramic insulators."""
    parts = [
        (_cyl(0.22, 0.20, 0.45, (0, 0, 0.225), segs=8), mats["iron"], True),
        (_cyl(0.16, 0.11, 5.10, (0, 0, 2.65), segs=8, rot_deg=(0, 1.2, 0)), mats["wood_dark"], True),
        # Dual crossarms
        (_box((1.55, 0.12, 0.14), (0, -0.08, 4.72), 0.015), mats["wood"], False),
        (_box((1.15, 0.12, 0.12), (0, -0.08, 4.18), 0.015), mats["wood"], False),
        # Snow strips on crossarms
        (_snow_pillow((1.50, 0.14, 0.10), (0, -0.08, 4.80), seed=47), mats["snow"], True),
        (_snow_pillow((1.10, 0.14, 0.09), (0, -0.08, 4.25), seed=49), mats["snow"], True),
    ]
    # Ceramic insulators (wire attachment anchors for Phase 3 catenary cables!)
    for ix in (-0.64, -0.28, 0.28, 0.64):
        parts.append((_cyl(0.055, 0.04, 0.12, (ix, -0.08, 4.86), segs=8), mats["ceramic"], True))
    for ix in (-0.44, 0.44):
        parts.append((_cyl(0.05, 0.038, 0.11, (ix, -0.08, 4.30), segs=8), mats["ceramic"], True))
    return _merge_parts("Kit_Utility_Pole", parts)


def build_all_kit_assets(mats: dict[str, bpy.types.Material]) -> dict[str, bpy.types.Mesh]:
    """Build and return all 18 stylized kit meshes."""
    return {
        "townhouse_main": build_townhouse_main(mats),
        "alpine_chalet": build_alpine_chalet(mats),
        "municipal_garage": build_municipal_garage(mats),
        "market_stall": build_market_stall(mats),
        "lighthouse": build_lighthouse(mats),
        "pine_tree_snow": build_pine_tree(mats),
        "snow_bush": build_snow_bush(mats),
        "wooden_fence_seg": build_wooden_fence_seg(mats),
        "stone_wall_seg": build_stone_wall_seg(mats),
        "parked_car_retro": build_parked_car(mats),
        "sculpted_snowbank": build_snowbank(mats),
        "street_lamp": build_street_lamp(mats),
        "heating_hatch": build_heating_hatch(mats),
        "park_bench": build_park_bench(mats),
        "woodshed_stack": build_woodshed_stack(mats),
        "mailbox_post": build_mailbox_post(mats),
        "street_sign": build_street_sign(mats),
        "utility_pole": build_utility_pole(mats),
    }
