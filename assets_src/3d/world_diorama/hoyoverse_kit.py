#!/usr/bin/env python3
"""HoYoverse-Calibrated Stylized Winter Modular Asset Kit v3 for Snow-Cleaners.

v3 Polish Upgrades:
  - 4-sided warm windows & fachwerk timber framing on Alpine Chalets (zero blank side walls in D4/D8)
  - Cable Car Station with real overhead steel haul cables, bullwheel pulley frame & downhill support pylon
  - Stylized bare winter birch tree (5th tree silhouette for HoYoverse botanical variety)
  - Sculpted Dragonspine outer alpine mountain peak meshes for natural horizon framing
  - Salt/sand mound + wooden pallet props for D5 Municipal Snow-Plow Depot storytelling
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
    roughness: float = 0.84,
    metallic: float = 0.0,
    emission_hex: str | None = None,
    emission_strength: float = 0.0,
    specular: float | None = None,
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
        if specular is not None:
            bsdf.inputs["Specular IOR Level"].default_value = specular
        else:
            bsdf.inputs["Specular IOR Level"].default_value = 0.24 if roughness > 0.72 else 0.52
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_palette() -> dict[str, bpy.types.Material]:
    return {
        "snow": make_mat("Mat_Snow", "#F2F7FF", roughness=0.82, specular=0.26),
        "snow_shadow": make_mat("Mat_SnowShadow", "#DCE8F7", roughness=0.85, specular=0.22),
        "ice": make_mat("Mat_Ice", "#6EC4E0", roughness=0.09, specular=0.82),
        "ice_deep": make_mat("Mat_IceDeep", "#357BA3", roughness=0.10, specular=0.82),
        "ice_rim": make_mat("Mat_IceRim", "#A6DCF0", roughness=0.20, specular=0.68),
        "sea_winter": make_mat("Mat_SeaWinter", "#24577A", roughness=0.12, specular=0.85),
        "asphalt": make_mat("Mat_Asphalt", "#28313E", roughness=0.34, specular=0.68),
        "asphalt_rut": make_mat("Mat_AsphaltRut", "#323A47", roughness=0.42, specular=0.52),
        "cobble": make_mat("Mat_Cobble", "#3D4756", roughness=0.40, specular=0.60),
        "cobble_warm": make_mat("Mat_CobbleWarm", "#5E5B55", roughness=0.46, specular=0.52),
        "gravel": make_mat("Mat_Gravel", "#6C6D6B", roughness=0.84, specular=0.22),
        "curb": make_mat("Mat_Curb", "#9A9891", roughness=0.82),
        "rock": make_mat("Mat_Rock", "#5C6675", roughness=0.88),
        "rock_dark": make_mat("Mat_RockDark", "#424B59", roughness=0.90),
        "cream": make_mat("Mat_Cream", "#ECE1CD", roughness=0.82),
        "cream_warm": make_mat("Mat_CreamWarm", "#E5D0AE", roughness=0.82),
        "plaster_peach": make_mat("Mat_PlasterPeach", "#E3C3A0", roughness=0.83),
        "stone": make_mat("Mat_Stone", "#A6A096", roughness=0.86),
        "stone_dark": make_mat("Mat_StoneDark", "#787670", roughness=0.88),
        "brick": make_mat("Mat_Brick", "#B56046", roughness=0.84),
        "brick_dark": make_mat("Mat_BrickDark", "#8B4430", roughness=0.86),
        "roof_terracotta": make_mat("Mat_RoofTerracotta", "#C45B3E", roughness=0.70),
        "roof_terracotta_dark": make_mat("Mat_RoofTerracottaDark", "#96402A", roughness=0.76),
        "roof_slate": make_mat("Mat_RoofSlate", "#46617D", roughness=0.68),
        "roof_slate_dark": make_mat("Mat_RoofSlateDark", "#32475E", roughness=0.74),
        "copper": make_mat("Mat_Copper", "#48887B", roughness=0.40, metallic=0.58),
        "timber": make_mat("Mat_Timber", "#543622", roughness=0.82),
        "wood": make_mat("Mat_Wood", "#9C6D44", roughness=0.80),
        "wood_dark": make_mat("Mat_WoodDark", "#634229", roughness=0.84),
        "wood_cut": make_mat("Mat_WoodCut", "#DEC096", roughness=0.86),
        "birch_bark": make_mat("Mat_BirchBark", "#D9D6CE", roughness=0.84),
        "iron": make_mat("Mat_Iron", "#2C333D", roughness=0.44, metallic=0.74),
        "chrome": make_mat("Mat_Chrome", "#CFD7DF", roughness=0.22, metallic=0.88),
        "brass": make_mat("Mat_Brass", "#DBA946", roughness=0.30, metallic=0.82),
        "tire": make_mat("Mat_Tire", "#242830", roughness=0.84),
        "glass_dark": make_mat("Mat_GlassDark", "#304152", roughness=0.14, metallic=0.12),
        "pine": make_mat("Mat_Pine", "#2C5E49", roughness=0.86),
        "pine_dark": make_mat("Mat_PineDark", "#1E4636", roughness=0.88),
        "pine_olive": make_mat("Mat_PineOlive", "#3A6B52", roughness=0.86),
        "awning_blue": make_mat("Mat_AwningBlue", "#3967AA", roughness=0.76),
        "awning_red": make_mat("Mat_AwningRed", "#BC4039", roughness=0.76),
        "awning_gold": make_mat("Mat_AwningGold", "#DDA83F", roughness=0.74),
        "car_blue": make_mat("Mat_CarBlue", "#688CAD", roughness=0.28, metallic=0.24),
        "car_red": make_mat("Mat_CarRed", "#B54840", roughness=0.28, metallic=0.24),
        "salt_sand": make_mat("Mat_SaltSand", "#D9C39A", roughness=0.88),
        "mailbox_red": make_mat("Mat_MailboxRed", "#C84B3C", roughness=0.44, metallic=0.20),
        "ceramic": make_mat("Mat_Ceramic", "#DCE6EE", roughness=0.25),
        "foliage_gold": make_mat("Mat_FoliageGold", "#E09A38", roughness=0.80, specular=0.24),
        "foliage_amber": make_mat("Mat_FoliageAmber", "#C87428", roughness=0.82, specular=0.22),
        "plow_yellow": make_mat("Mat_PlowYellow", "#E6B422", roughness=0.32, metallic=0.22),
        "plow_orange": make_mat("Mat_PlowOrange", "#E06A22", roughness=0.36, metallic=0.18),
        "glow_warm": make_mat("Mat_GlowWarm", "#FFF4CC", roughness=0.22, emission_hex="#FFC654", emission_strength=7.2),
        "glow_orange": make_mat("Mat_GlowOrange", "#FFA440", roughness=0.22, emission_hex="#FF7A1E", emission_strength=7.6),
        "glow_subtle": make_mat("Mat_GlowSubtle", "#D97C36", roughness=0.40, emission_hex="#D96B24", emission_strength=1.1),
        "glow_beacon": make_mat("Mat_GlowBeacon", "#FFF6D0", roughness=0.18, emission_hex="#FFD86E", emission_strength=8.5),
    }


def _merge_parts(
    name: str,
    parts: list[tuple[bmesh.types.BMesh, bpy.types.Material, bool]],
) -> bpy.types.Mesh:
    mesh = bpy.data.meshes.new(name)
    mat_list: list[bpy.types.Material] = []
    mat_idx_map: dict[str, int] = {}
    master = bmesh.new()
    for part_bm, mat, is_smooth in parts:
        if mat.name not in mat_idx_map:
            mat_idx_map[mat.name] = len(mat_list)
            mat_list.append(mat)
        m_idx = mat_idx_map[mat.name]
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


def _transform_bm(bm: bmesh.types.BMesh, rot_deg: tuple[float, float, float], offset: tuple[float, float, float]) -> None:
    if any(a != 0.0 for a in rot_deg):
        mat_r = (
            Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        bmesh.ops.transform(bm, matrix=mat_r, verts=bm.verts)
    if any(c != 0.0 for c in offset):
        bmesh.ops.translate(bm, vec=offset, verts=bm.verts)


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
    _transform_bm(bm, rot_deg, center)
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
    _transform_bm(bm, rot_deg, center)
    return bm


def _gable_prism(
    w: float,
    d: float,
    h: float,
    base_center: tuple[float, float, float],
    axis: str = "X",
    bevel: float = 0.02,
) -> bmesh.types.BMesh:
    bm = bmesh.new()
    hw, hd = w * 0.5, d * 0.5
    if axis == "X":
        v0 = bm.verts.new((-hw, -hd, 0.0))
        v1 = bm.verts.new((hw, -hd, 0.0))
        v2 = bm.verts.new((hw, hd, 0.0))
        v3 = bm.verts.new((-hw, hd, 0.0))
        v4 = bm.verts.new((-hw, 0.0, h))
        v5 = bm.verts.new((hw, 0.0, h))
        bm.faces.new((v0, v3, v2, v1))
        bm.faces.new((v0, v1, v5, v4))
        bm.faces.new((v2, v3, v4, v5))
        bm.faces.new((v0, v4, v3))
        bm.faces.new((v1, v2, v5))
    else:
        v0 = bm.verts.new((-hw, -hd, 0.0))
        v1 = bm.verts.new((hw, -hd, 0.0))
        v2 = bm.verts.new((hw, hd, 0.0))
        v3 = bm.verts.new((-hw, hd, 0.0))
        v4 = bm.verts.new((0.0, -hd, h))
        v5 = bm.verts.new((0.0, hd, h))
        bm.faces.new((v0, v3, v2, v1))
        bm.faces.new((v0, v4, v5, v3))
        bm.faces.new((v1, v2, v5, v4))
        bm.faces.new((v0, v1, v4))
        bm.faces.new((v2, v3, v5))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.translate(bm, vec=base_center, verts=bm.verts)
    return bm


def _snow_pillow(
    size: tuple[float, float, float],
    base_center: tuple[float, float, float],
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    seed: int = 0,
) -> bmesh.types.BMesh:
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    for v in bm.verts:
        if v.co.z > 0.0:
            v.co.x *= 0.90
            v.co.y *= 0.90
            v.co.z *= 1.0 + 0.10 * math.sin(v.co.x * 2.1 + seed) * math.cos(v.co.y * 1.9 + seed * 0.5)
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=min(sz * 0.44, min(sx, sy) * 0.24, 0.16),
        segments=2,
        affect="EDGES",
        clamp_overlap=True,
    )
    _transform_bm(bm, rot_deg, (base_center[0], base_center[1], base_center[2] + sz * 0.42))
    return bm


def _add_pitched_roof(
    parts: list,
    w: float,
    d: float,
    eave_z: float,
    ridge_h: float,
    mats: dict[str, bpy.types.Material],
    roof_mat_key: str = "roof_terracotta",
    axis: str = "X",
    overhang: float = 0.52,
    snow_cover: float = 0.46,
    center_xy: tuple[float, float] = (0.0, 0.0),
    seed: int = 1,
) -> None:
    cx, cy = center_xy
    mat_roof = mats[roof_mat_key]
    mat_roof_dark = mats[roof_mat_key + "_dark"] if (roof_mat_key + "_dark") in mats else mat_roof
    mat_timber = mats["timber"]
    mat_snow = mats["snow"]

    parts.append((_gable_prism(w - 0.08, d - 0.08, ridge_h - 0.08, (cx, cy, eave_z), axis=axis, bevel=0.01), mats["cream"], False))

    if axis == "X":
        span = d * 0.5 + overhang
        slope_len = math.hypot(span, ridge_h)
        pitch_deg = math.degrees(math.atan2(ridge_h, span))
        rw = w + overhang * 1.65
        for sy in (-1.0, 1.0):
            mid_y = cy + sy * (span * 0.5)
            mid_z = eave_z + ridge_h * 0.5
            parts.append((_box((rw, slope_len, 0.22), (cx, mid_y, mid_z), 0.025, rot_deg=(-sy * pitch_deg, 0.0, 0.0)), mat_roof, False))
            for ri in range(3):
                frac = 0.24 + ri * 0.24
                ry_rib = cy + sy * (span * frac)
                rz_rib = eave_z + ridge_h * (1.0 - frac) + 0.11
                parts.append((_box((rw * 0.99, 0.12, 0.09), (cx, ry_rib, rz_rib), 0.015, rot_deg=(-sy * pitch_deg, 0.0, 0.0)), mat_roof_dark, False))
            if snow_cover > 0.1:
                eave_y = cy + sy * (span * 0.72)
                eave_mid_z = eave_z + ridge_h * 0.28 + 0.09
                parts.append((_snow_pillow((rw * 0.96, slope_len * snow_cover, 0.28), (cx, eave_y, eave_mid_z), rot_deg=(-sy * pitch_deg, 0.0, 0.0), seed=seed + (1 if sy > 0 else 2)), mat_snow, True))
        parts.append((_box((rw + 0.14, 0.30, 0.28), (cx, cy, eave_z + ridge_h + 0.06), 0.03), mat_roof_dark, False))
        parts.append((_snow_pillow((rw * 0.76, 0.36, 0.16), (cx, cy, eave_z + ridge_h + 0.14), seed=seed + 7), mat_snow, True))
        for sx in (-1.0, 1.0):
            gx = cx + sx * (w * 0.5 + 0.04)
            parts.append((_box((0.16, 0.18, ridge_h), (gx, cy, eave_z + ridge_h * 0.5), 0.015), mat_timber, False))
            parts.append((_box((0.16, d * 0.62, 0.16), (gx, cy, eave_z + ridge_h * 0.42), 0.015), mat_timber, False))
            parts.append((_cyl(0.07, 0.02, 0.65, (cx + sx * (rw * 0.48), cy, eave_z + ridge_h + 0.38), segs=6), mats["iron"], False))
    else:
        span = w * 0.5 + overhang
        slope_len = math.hypot(span, ridge_h)
        pitch_deg = math.degrees(math.atan2(ridge_h, span))
        rd = d + overhang * 1.65
        for sx in (-1.0, 1.0):
            mid_x = cx + sx * (span * 0.5)
            mid_z = eave_z + ridge_h * 0.5
            parts.append((_box((slope_len, rd, 0.22), (mid_x, cy, mid_z), 0.025, rot_deg=(0.0, sx * pitch_deg, 0.0)), mat_roof, False))
            if snow_cover > 0.1:
                eave_x = cx + sx * (span * 0.72)
                eave_mid_z = eave_z + ridge_h * 0.28 + 0.09
                parts.append((_snow_pillow((slope_len * snow_cover, rd * 0.96, 0.28), (eave_x, cy, eave_mid_z), rot_deg=(0.0, sx * pitch_deg, 0.0), seed=seed + (3 if sx > 0 else 4)), mat_snow, True))
        parts.append((_box((0.30, rd + 0.14, 0.28), (cx, cy, eave_z + ridge_h + 0.06), 0.03), mat_roof_dark, False))
        parts.append((_snow_pillow((0.36, rd * 0.76, 0.16), (cx, cy, eave_z + ridge_h + 0.14), seed=seed + 9), mat_snow, True))


def _add_window(
    parts: list,
    center: tuple[float, float, float],
    w: float,
    h: float,
    mats: dict[str, bpy.types.Material],
    normal_axis: str = "-Y",
    with_shutters: bool = True,
) -> None:
    cx, cy, cz = center
    rot_map = {"-Y": 0.0, "+Y": 180.0, "+X": 90.0, "-X": -90.0}
    mat_r = Matrix.Rotation(math.radians(rot_map[normal_axis]), 4, "Z")

    def place_part(bm: bmesh.types.BMesh, mat: bpy.types.Material, smooth: bool = False) -> None:
        bmesh.ops.transform(bm, matrix=mat_r, verts=bm.verts)
        bmesh.ops.translate(bm, vec=(cx, cy, cz), verts=bm.verts)
        parts.append((bm, mat, smooth))

    place_part(_box((w + 0.20, 0.16, h + 0.20), (0.0, -0.05, 0.0), 0.015), mats["timber"])
    place_part(_box((w - 0.02, 0.06, h - 0.02), (0.0, -0.10, 0.0), 0.0), mats["glow_warm"])
    place_part(_box((0.075, 0.075, h), (0.0, -0.13, 0.0), 0.008), mats["timber"])
    place_part(_box((w, 0.075, 0.075), (0.0, -0.13, 0.04), 0.008), mats["timber"])
    place_part(_box((w + 0.30, 0.26, 0.12), (0.0, -0.11, -h * 0.5 - 0.08), 0.015), mats["stone"])
    place_part(_snow_pillow((w + 0.24, 0.18, 0.09), (0.0, -0.13, -h * 0.5 - 0.02)), mats["snow"], True)
    if with_shutters:
        sw = w * 0.34
        for sx in (-1.0, 1.0):
            place_part(_box((sw, 0.07, h * 0.96), (sx * (w * 0.5 + sw * 0.5 + 0.09), -0.08, 0.0), 0.01), mats["roof_slate"])


def _add_fachwerk_beams(
    parts: list,
    w: float,
    d: float,
    z0: float,
    h: float,
    mats: dict[str, bpy.types.Material],
    n_bays_x: int = 3,
    n_bays_y: int = 2,
    cx: float = 0.0,
    cy: float = 0.0,
) -> None:
    t = 0.18
    proj = 0.06
    for zb in (z0 + t * 0.5, z0 + h - t * 0.5):
        parts.append((_box((w + proj * 2, d + proj * 2, t), (cx, cy, zb), 0.012), mats["timber"], False))
    for sy in (-1.0, 1.0):
        fy = cy + sy * (d * 0.5 + proj * 0.5)
        for i in range(n_bays_x + 1):
            px = cx - w * 0.5 + i * (w / n_bays_x)
            parts.append((_box((t, t * 0.88, h), (px, fy, z0 + h * 0.5), 0.012), mats["timber"], False))
        bay_w = w / n_bays_x
        diag_len = math.hypot(bay_w * 0.72, h * 0.72)
        diag_ang = math.degrees(math.atan2(h * 0.72, bay_w * 0.72))
        parts.append((_box((diag_len, t * 0.72, t * 0.78), (cx - w * 0.5 + bay_w * 0.5, fy, z0 + h * 0.5), 0.01, rot_deg=(0, -diag_ang, 0)), mats["timber"], False))
        parts.append((_box((diag_len, t * 0.72, t * 0.78), (cx + w * 0.5 - bay_w * 0.5, fy, z0 + h * 0.5), 0.01, rot_deg=(0, diag_ang, 0)), mats["timber"], False))
    for sx in (-1.0, 1.0):
        fx = cx + sx * (w * 0.5 + proj * 0.5)
        for i in range(n_bays_y + 1):
            py = cy - d * 0.5 + i * (d / n_bays_y)
            parts.append((_box((t * 0.88, t, h), (fx, py, z0 + h * 0.5), 0.012), mats["timber"], False))


def _add_dormer(parts: list, pos: tuple[float, float, float], mats: dict[str, bpy.types.Material], roof_mat_key: str = "roof_slate", facing_y: float = -1.0) -> None:
    dx, dy, dz = pos
    dw, dd, dh = 1.48, 1.55, 1.25
    parts.append((_box((dw, dd, dh), (dx, dy, dz + dh * 0.5), 0.02), mats["cream"], False))
    _add_window(parts, (dx, dy + facing_y * (dd * 0.5), dz + dh * 0.52), 0.74, 0.78, mats, "-Y" if facing_y < 0 else "+Y", with_shutters=False)
    _add_pitched_roof(parts, dw + 0.16, dd + 0.25, dz + dh - 0.04, 0.82, mats, roof_mat_key=roof_mat_key, axis="Y", overhang=0.22, snow_cover=0.55, center_xy=(dx, dy), seed=19)


def _add_chimney(parts: list, pos: tuple[float, float, float], h: float, mats: dict[str, bpy.types.Material]) -> None:
    cx, cy, cz = pos
    parts.append((_box((0.95, 0.95, h), (cx, cy, cz + h * 0.5), 0.025), mats["stone_dark"], False))
    parts.append((_box((1.16, 1.16, 0.20), (cx, cy, cz + h), 0.02), mats["stone"], False))
    parts.append((_snow_pillow((1.12, 1.12, 0.18), (cx, cy, cz + h + 0.06), seed=23), mats["snow"], True))
    for ox in (-0.22, 0.22):
        parts.append((_cyl(0.12, 0.10, 0.42, (cx + ox, cy, cz + h + 0.28), segs=8), mats["brick_dark"], False))


def _add_quoins(parts: list, w: float, d: float, z0: float, h: float, mats: dict[str, bpy.types.Material]) -> None:
    n = max(3, int(h // 0.55))
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            for k in range(n):
                qz = z0 + 0.28 + k * (h / n)
                qw = 0.46 if k % 2 == 0 else 0.30
                qd = 0.30 if k % 2 == 0 else 0.46
                parts.append((_box((qw, qd, 0.34), (sx * (w * 0.5 - qw * 0.35), sy * (d * 0.5 - qd * 0.35), qz), 0.015), mats["stone"], False))


# ===========================================================================
# ARCHITECTURAL KIT
# ===========================================================================
def build_townhouse_terracotta(mats: dict[str, bpy.types.Material], w: float = 10.2, d: float = 5.8, with_porch: bool = True) -> bpy.types.Mesh:
    skirt = 0.50
    s1_h, s2_h = 3.10, 2.85
    eave_z = s1_h + s2_h
    parts = [
        (_box((w + 0.28, d + 0.28, skirt + 0.55), (0, 0, (0.55 - skirt) * 0.5), 0.025), mats["stone_dark"], False),
        (_box((w, d, s1_h), (0, 0, s1_h * 0.5), 0.03), mats["stone"], False),
        (_box((w + 0.54, d + 0.54, 0.24), (0, 0, s1_h), 0.02), mats["timber"], False),
        (_box((w + 0.36, d + 0.36, s2_h), (0, 0, s1_h + s2_h * 0.5), 0.03), mats["cream"], False),
    ]
    _add_quoins(parts, w, d, 0.35, s1_h - 0.5, mats)
    _add_fachwerk_beams(parts, w + 0.36, d + 0.36, s1_h, s2_h, mats, n_bays_x=3, n_bays_y=2)
    _add_pitched_roof(parts, w + 0.36, d + 0.36, eave_z, 3.15, mats, roof_mat_key="roof_terracotta", axis="X", overhang=0.55, snow_cover=0.46, seed=11)
    _add_dormer(parts, (w * 0.22, -d * 0.26, eave_z + 0.55), mats, roof_mat_key="roof_terracotta", facing_y=-1.0)
    _add_chimney(parts, (-w * 0.30, d * 0.16, eave_z + 1.45), 2.1, mats)

    for wx in (-w * 0.32, 0.0, w * 0.32):
        if not (with_porch and abs(wx) < 1.3):
            _add_window(parts, (wx, -d * 0.5, 1.75), 1.02, 1.30, mats, "-Y", with_shutters=True)
        _add_window(parts, (wx, -(d + 0.36) * 0.5, s1_h + 1.42), 1.02, 1.24, mats, "-Y", with_shutters=True)
        _add_window(parts, (wx, (d + 0.36) * 0.5, s1_h + 1.42), 0.96, 1.18, mats, "+Y", with_shutters=False)
    for sx, ax in ((-1.0, "-X"), (1.0, "+X")):
        _add_window(parts, (sx * (w + 0.36) * 0.5, 0.0, s1_h + 1.42), 0.96, 1.18, mats, ax, with_shutters=False)

    if with_porch:
        parts.append((_box((2.50, 1.55, 0.32 + skirt), (0, -d * 0.5 - 0.72, (0.32 - skirt) * 0.5), 0.025), mats["stone"], False))
        parts.append((_box((2.15, 1.05, 0.26), (0, -d * 0.5 - 0.50, 0.44), 0.025), mats["stone"], False))
        parts.append((_box((1.38, 0.20, 2.25), (0, -d * 0.5 - 0.04, 1.66), 0.02), mats["stone_dark"], False))
        parts.append((_box((1.10, 0.12, 2.08), (0, -d * 0.5 - 0.09, 1.60), 0.015), mats["wood_dark"], False))
        parts.append((_box((0.12, 0.12, 0.12), (0.36, -d * 0.5 - 0.16, 1.52), 0.02), mats["brass"], False))
        for sx in (-1.02, 1.02):
            parts.append((_box((0.18, 0.18, 2.40), (sx, -d * 0.5 - 1.05, 1.72), 0.02), mats["timber"], False))
        parts.append((_box((2.70, 1.45, 0.18), (0, -d * 0.5 - 0.68, 2.98), 0.02, rot_deg=(12.0, 0, 0)), mats["roof_terracotta"], False))
        parts.append((_snow_pillow((2.70, 0.85, 0.22), (0, -d * 0.5 - 0.92, 3.02), rot_deg=(12.0, 0, 0), seed=5), mats["snow"], True))
        parts.append((_box((0.26, 0.26, 0.34), (-1.15, -d * 0.5 - 0.28, 2.38), 0.02), mats["glow_warm"], False))

    return _merge_parts(f"Kit_Townhouse_Terracotta_{int(w)}", parts)


def build_townhouse_slate(mats: dict[str, bpy.types.Material], w: float = 8.4, d: float = 5.6) -> bpy.types.Mesh:
    skirt = 0.50
    s1_h, s2_h = 3.05, 2.95
    eave_z = s1_h + s2_h
    parts = [
        (_box((w + 0.28, d + 0.28, skirt + 0.55), (0, 0, (0.55 - skirt) * 0.5), 0.025), mats["stone_dark"], False),
        (_box((w, d, s1_h), (0, 0, s1_h * 0.5), 0.03), mats["plaster_peach"], False),
        (_box((w + 0.52, d + 0.52, 0.24), (0, 0, s1_h), 0.02), mats["timber"], False),
        (_box((w + 0.34, d + 0.34, s2_h), (0, 0, s1_h + s2_h * 0.5), 0.03), mats["cream_warm"], False),
    ]
    _add_quoins(parts, w, d, 0.35, s1_h - 0.45, mats)
    _add_fachwerk_beams(parts, w + 0.34, d + 0.34, s1_h, s2_h, mats, n_bays_x=3, n_bays_y=2)
    _add_pitched_roof(parts, w + 0.34, d + 0.34, eave_z, 3.30, mats, roof_mat_key="roof_slate", axis="X", overhang=0.52, snow_cover=0.44, seed=21)
    _add_dormer(parts, (-w * 0.22, -d * 0.26, eave_z + 0.55), mats, roof_mat_key="roof_slate", facing_y=-1.0)
    _add_chimney(parts, (w * 0.26, d * 0.14, eave_z + 1.50), 2.1, mats)

    bw, bd, bh = 2.4, 1.05, 2.25
    parts.append((_box((bw, bd, bh), (0, -(d + 0.34) * 0.5 - bd * 0.45, s1_h + 1.45), 0.02), mats["cream"], False))
    parts.append((_box((bw + 0.22, bd + 0.22, 0.22), (0, -(d + 0.34) * 0.5 - bd * 0.45, s1_h + 0.28), 0.02), mats["timber"], False))
    parts.append((_box((bw + 0.36, bd + 0.36, 0.22), (0, -(d + 0.34) * 0.5 - bd * 0.45, s1_h + bh + 0.38), 0.02, rot_deg=(12.0, 0, 0)), mats["roof_slate"], False))
    parts.append((_snow_pillow((bw + 0.30, bd * 0.72, 0.18), (0, -(d + 0.34) * 0.5 - bd * 0.62, s1_h + bh + 0.44), rot_deg=(12.0, 0, 0), seed=9), mats["snow"], True))
    _add_window(parts, (0, -(d + 0.34) * 0.5 - bd * 0.92, s1_h + 1.48), 1.42, 1.25, mats, "-Y", with_shutters=False)

    for wx in (-w * 0.28, w * 0.28):
        _add_window(parts, (wx, -d * 0.5, 1.72), 1.02, 1.28, mats, "-Y", with_shutters=True)
        _add_window(parts, (wx, (d + 0.34) * 0.5, s1_h + 1.45), 0.96, 1.18, mats, "+Y", with_shutters=False)
    for sx, ax in ((-1.0, "-X"), (1.0, "+X")):
        _add_window(parts, (sx * (w + 0.34) * 0.5, 0.0, s1_h + 1.45), 0.96, 1.18, mats, ax, with_shutters=False)

    return _merge_parts("Kit_Townhouse_Slate", parts)


def build_townhouse_corner_turret(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    skirt = 0.50
    s1_h, s2_h = 3.15, 2.95
    eave_z = s1_h + s2_h
    parts = []
    wings = [((10.4, 5.4), (0.6, 1.8), "X"), ((5.4, 9.8), (-1.9, -0.4), "Y")]
    for idx, ((ww, wd), (wx, wy), ax) in enumerate(wings):
        parts.append((_box((ww + 0.24, wd + 0.24, skirt + 0.55), (wx, wy, (0.55 - skirt) * 0.5), 0.025), mats["stone_dark"], False))
        parts.append((_box((ww, wd, s1_h), (wx, wy, s1_h * 0.5), 0.03), mats["stone"], False))
        parts.append((_box((ww + 0.48, wd + 0.48, 0.24), (wx, wy, s1_h), 0.02), mats["timber"], False))
        parts.append((_box((ww + 0.32, wd + 0.32, s2_h), (wx, wy, s1_h + s2_h * 0.5), 0.03), mats["cream"], False))
        _add_fachwerk_beams(parts, ww + 0.32, wd + 0.32, s1_h, s2_h, mats, n_bays_x=3 if ax == "X" else 2, n_bays_y=2 if ax == "X" else 3, cx=wx, cy=wy)
        _add_pitched_roof(parts, ww + 0.32, wd + 0.32, eave_z, 3.25, mats, roof_mat_key="roof_slate", axis=ax, overhang=0.50, snow_cover=0.45, seed=31 + idx * 7, center_xy=(wx, wy))

    tx, ty = 0.85, -0.95
    parts.append((_cyl(2.15, 2.05, s1_h + skirt, (tx, ty, (s1_h - skirt) * 0.5), segs=8), mats["stone"], False))
    parts.append((_cyl(2.32, 2.32, 0.24, (tx, ty, s1_h), segs=8), mats["timber"], False))
    parts.append((_cyl(2.20, 2.20, s2_h + 1.35, (tx, ty, s1_h + (s2_h + 1.35) * 0.5), segs=8), mats["cream"], False))
    parts.append((_cyl(2.36, 2.36, 0.22, (tx, ty, s1_h + s2_h + 1.35), segs=8), mats["timber"], False))
    spire_z = s1_h + s2_h + 1.45
    parts.append((_cyl(2.65, 0.14, 4.95, (tx, ty, spire_z + 2.48), segs=8), mats["roof_slate"], False))
    parts.append((_cyl(2.72, 2.05, 0.58, (tx, ty, spire_z + 0.28), segs=8), mats["snow"], True))
    parts.append((_cyl(0.08, 0.02, 1.35, (tx, ty, spire_z + 5.48), segs=6), mats["iron"], False))
    parts.append((_box((0.55, 0.08, 0.08), (tx, ty, spire_z + 5.58), 0.01), mats["iron"], False))

    for k in range(8):
        ang = k * (math.pi / 4.0)
        ux, uy = math.cos(ang), math.sin(ang)
        for tz in (s1_h + 1.45, s1_h + 3.10):
            bm = _box((0.68, 0.12, 1.05), (0.0, 0.0, 0.0), 0.01)
            _transform_bm(bm, (0, 0, math.degrees(ang) + 90.0), (tx + ux * 2.18, ty + uy * 2.18, tz))
            parts.append((bm, mats["glow_warm"], False))

    for wx in (2.8, 4.8):
        _add_window(parts, (wx, -0.90, 1.75), 1.02, 1.28, mats, "-Y")
        _add_window(parts, (wx, -1.06, s1_h + 1.45), 1.02, 1.22, mats, "-Y")
    for wy in (-3.6, -1.6, 2.2):
        _add_window(parts, (-4.60, wy, 1.75), 1.02, 1.28, mats, "-X")
        _add_window(parts, (-4.76, wy, s1_h + 1.45), 1.02, 1.22, mats, "-X")
    _add_chimney(parts, (4.2, 2.4, eave_z + 1.55), 2.2, mats)
    _add_chimney(parts, (-2.2, -3.8, eave_z + 1.55), 2.2, mats)
    return _merge_parts("Kit_Townhouse_Corner_Turret", parts)


def build_townhouse_bakery(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    w, d = 10.8, 6.0
    skirt = 0.50
    s1_h, s2_h = 3.25, 2.85
    eave_z = s1_h + s2_h
    parts = [
        (_box((w + 0.28, d + 0.28, skirt + 0.55), (0, 0, (0.55 - skirt) * 0.5), 0.025), mats["stone_dark"], False),
        (_box((w, d, s1_h), (0, 0, s1_h * 0.5), 0.03), mats["brick"], False),
        (_box((w + 0.54, d + 0.54, 0.26), (0, 0, s1_h), 0.02), mats["timber"], False),
        (_box((w + 0.36, d + 0.36, s2_h), (0, 0, s1_h + s2_h * 0.5), 0.03), mats["cream_warm"], False),
    ]
    _add_quoins(parts, w, d, 0.35, s1_h - 0.45, mats)
    _add_fachwerk_beams(parts, w + 0.36, d + 0.36, s1_h, s2_h, mats, n_bays_x=4, n_bays_y=2)
    _add_pitched_roof(parts, w + 0.36, d + 0.36, eave_z, 3.25, mats, roof_mat_key="roof_terracotta", axis="X", overhang=0.55, snow_cover=0.44, seed=41)
    _add_dormer(parts, (-2.2, -d * 0.25, eave_z + 0.55), mats, roof_mat_key="roof_terracotta")
    _add_dormer(parts, (2.2, -d * 0.25, eave_z + 0.55), mats, roof_mat_key="roof_terracotta")
    _add_chimney(parts, (0.0, d * 0.18, eave_z + 1.65), 2.3, mats)

    for wx in (-3.1, 3.1):
        _add_window(parts, (wx, -d * 0.5, 1.72), 2.15, 1.45, mats, "-Y", with_shutters=False)
    for wx in (-3.4, -1.1, 1.1, 3.4):
        _add_window(parts, (wx, -(d + 0.36) * 0.5, s1_h + 1.42), 0.98, 1.22, mats, "-Y", with_shutters=True)

    n_stripes = 9
    sw = (w - 0.6) / n_stripes
    for i in range(n_stripes):
        sx = -(w - 0.6) * 0.5 + (i + 0.5) * sw
        mat_s = mats["awning_red"] if i % 2 == 0 else mats["cream"]
        parts.append((_box((sw + 0.01, 1.70, 0.12), (sx, -d * 0.5 - 0.80, 2.88), 0.015, rot_deg=(18.0, 0, 0)), mat_s, False))
    parts.append((_snow_pillow((w - 0.8, 0.72, 0.18), (0, -d * 0.5 - 1.15, 2.82), rot_deg=(18.0, 0, 0), seed=15), mats["snow"], True))
    parts.append((_box((1.85, 0.22, 2.45), (0, -d * 0.5 - 0.05, 1.28), 0.02), mats["wood_dark"], False))
    parts.append((_box((0.95, 0.08, 0.62), (1.45, -d * 0.5 - 1.55, 2.55), 0.015), mats["wood"], False))
    parts.append((_box((0.26, 0.26, 0.34), (1.45, -d * 0.5 - 1.55, 2.08), 0.02), mats["glow_orange"], False))
    return _merge_parts("Kit_Townhouse_Bakery", parts)


def build_town_hall(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    w, d = 15.6, 8.2
    skirt = 0.50
    s1_h, s2_h = 3.60, 3.30
    eave_z = s1_h + s2_h
    parts = [
        (_box((w + 0.40, d + 0.40, skirt + 0.70), (0, 0, (0.70 - skirt) * 0.5), 0.03), mats["stone_dark"], False),
        (_box((w, d, s1_h), (0, 0, s1_h * 0.5), 0.04), mats["stone"], False),
        (_box((w + 0.55, d + 0.55, 0.28), (0, 0, s1_h), 0.025), mats["timber"], False),
        (_box((w + 0.30, d + 0.30, s2_h), (0, 0, s1_h + s2_h * 0.5), 0.04), mats["cream"], False),
    ]
    _add_quoins(parts, w, d, 0.45, s1_h - 0.5, mats)
    _add_fachwerk_beams(parts, w + 0.30, d + 0.30, s1_h, s2_h, mats, n_bays_x=6, n_bays_y=2)
    _add_pitched_roof(parts, w + 0.30, d + 0.30, eave_z, 3.85, mats, roof_mat_key="roof_terracotta", axis="X", overhang=0.60, snow_cover=0.45, seed=55)

    parts.append((_box((5.2, 2.4, 0.55 + skirt), (0, -d * 0.5 - 1.1, (0.55 - skirt) * 0.5), 0.03), mats["stone"], False))
    for sx in (-2.0, -0.95, 0.95, 2.0):
        parts.append((_cyl(0.24, 0.21, 3.3, (sx, -d * 0.5 - 1.75, 2.15), segs=10), mats["stone"], False))
    parts.append((_box((5.4, 2.5, 0.32), (0, -d * 0.5 - 1.15, 3.85), 0.025), mats["stone"], False))
    parts.append((_gable_prism(5.4, 2.4, 1.55, (0, -d * 0.5 - 1.15, 4.00), axis="Y", bevel=0.02), mats["roof_terracotta"], False))
    parts.append((_box((2.1, 0.22, 2.85), (0, -d * 0.5 - 0.06, 1.92), 0.02), mats["wood_dark"], False))

    tw = 4.2
    tz0 = eave_z + 1.2
    parts.append((_box((tw, tw, 6.2), (0, -0.4, tz0 + 3.1), 0.03), mats["stone"], False))
    parts.append((_box((tw + 0.36, tw + 0.36, 0.28), (0, -0.4, tz0 + 6.2), 0.025), mats["timber"], False))
    for dx, dy, rot in ((0, -tw * 0.5 - 0.08, (90, 0, 0)), (0, tw * 0.5 + 0.08, (90, 0, 0)), (-tw * 0.5 - 0.08, 0, (0, 90, 0)), (tw * 0.5 + 0.08, 0, (0, 90, 0))):
        parts.append((_cyl(1.18, 1.18, 0.14, (dx, -0.4 + dy, tz0 + 4.0), segs=16, rot_deg=rot), mats["iron"], False))
        parts.append((_cyl(1.02, 1.02, 0.18, (dx, -0.4 + dy, tz0 + 4.0), segs=16, rot_deg=rot), mats["glow_warm"], False))
    spire_z = tz0 + 6.32
    parts.append((_cyl(2.85, 0.16, 5.40, (0, -0.4, spire_z + 2.70), segs=8), mats["roof_slate"], False))
    parts.append((_cyl(2.92, 2.15, 0.65, (0, -0.4, spire_z + 0.32), segs=8), mats["snow"], True))
    parts.append((_cyl(0.09, 0.02, 1.55, (0, -0.4, spire_z + 6.05), segs=6), mats["brass"], False))

    for wx in (-5.6, -3.5, 3.5, 5.6):
        _add_window(parts, (wx, -d * 0.5, 1.95), 1.12, 1.48, mats, "-Y", with_shutters=True)
        _add_window(parts, (wx, -(d + 0.30) * 0.5, s1_h + 1.60), 1.12, 1.38, mats, "-Y", with_shutters=True)
        _add_window(parts, (wx, (d + 0.30) * 0.5, s1_h + 1.60), 1.06, 1.32, mats, "+Y", with_shutters=False)
    for wx in (-1.2, 1.2):
        _add_window(parts, (wx, -(d + 0.30) * 0.5, s1_h + 1.60), 1.04, 1.32, mats, "-Y", with_shutters=False)
    return _merge_parts("Kit_Town_Hall", parts)


def build_alpine_chalet(mats: dict[str, bpy.types.Material], roof_key: str = "roof_terracotta", variant: int = 0) -> bpy.types.Mesh:
    """Rich 4-sided Springvale alpine chalet with fachwerk beams, glowing windows on ALL 4 facades & balcony."""
    w, d = (8.4, 6.2) if variant == 0 else (7.6, 6.6)
    skirt = 0.75
    s1_h, s2_h = 2.65, 2.55
    eave_z = s1_h + s2_h
    parts = [
        (_box((w + 0.30, d + 0.30, skirt + 0.70), (0, 0, (0.70 - skirt) * 0.5), 0.03), mats["stone_dark"], False),
        (_box((w, d, s1_h), (0, 0, s1_h * 0.5), 0.03), mats["stone"], False),
        (_box((w + 0.42, d + 0.42, s2_h), (0, 0, s1_h + s2_h * 0.5), 0.03), mats["cream_warm"] if variant == 1 else mats["wood"], False),
    ]
    _add_quoins(parts, w, d, 0.35, s1_h - 0.4, mats)
    _add_fachwerk_beams(parts, w + 0.42, d + 0.42, s1_h, s2_h, mats, n_bays_x=3, n_bays_y=2)
    _add_pitched_roof(parts, w + 0.42, d + 0.42, eave_z, 3.05, mats, roof_mat_key=roof_key, axis="Y", overhang=0.85, snow_cover=0.48, seed=63 + variant * 13)
    _add_chimney(parts, (w * 0.28, d * 0.20, eave_z + 1.25), 2.1, mats)

    # Front timber balcony
    parts.append((_box((w * 0.76, 1.35, 0.20), (0, -d * 0.5 - 0.72, s1_h + 0.08), 0.02), mats["timber"], False))
    parts.append((_box((w * 0.76, 0.12, 0.92), (0, -d * 0.5 - 1.32, s1_h + 0.58), 0.015), mats["wood_dark"], False))
    parts.append((_snow_pillow((w * 0.74, 0.20, 0.14), (0, -d * 0.5 - 1.32, s1_h + 1.04), seed=67), mats["snow"], True))
    for sx in (-2.4, 0.0, 2.4):
        parts.append((_box((0.20, 0.20, s1_h + 0.2), (sx, -d * 0.5 - 1.22, s1_h * 0.5), 0.015), mats["timber"], False))

    # Glowing windows on ALL 4 sides (zero blank grey side walls!)
    for wx in (-2.0, 2.0):
        _add_window(parts, (wx, -d * 0.5, 1.55), 0.98, 1.12, mats, "-Y")
        _add_window(parts, (wx, -(d + 0.42) * 0.5, s1_h + 1.35), 1.02, 1.18, mats, "-Y")
        _add_window(parts, (wx, (d + 0.42) * 0.5, s1_h + 1.35), 0.96, 1.12, mats, "+Y", with_shutters=False)
    for sx, ax in ((-1.0, "-X"), (1.0, "+X")):
        _add_window(parts, (sx * w * 0.5, 0.0, 1.55), 0.98, 1.10, mats, ax, with_shutters=True)
        _add_window(parts, (sx * (w + 0.42) * 0.5, -1.2, s1_h + 1.35), 0.94, 1.10, mats, ax, with_shutters=True)
        _add_window(parts, (sx * (w + 0.42) * 0.5, 1.2, s1_h + 1.35), 0.94, 1.10, mats, ax, with_shutters=True)

    _add_window(parts, (0.0, -(d + 0.42) * 0.5, eave_z + 1.20), 0.95, 1.05, mats, "-Y", with_shutters=False)
    parts.append((_box((1.25, 0.16, 2.15), (0, -d * 0.5 - 0.05, 1.12), 0.015), mats["wood_dark"], False))
    parts.append((_box((0.26, 0.26, 0.34), (0.92, -d * 0.5 - 0.32, 2.25), 0.02), mats["glow_warm"], False))
    return _merge_parts(f"Kit_Alpine_Chalet_{variant}", parts)


def build_municipal_garage(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    w, d, h = 21.0, 9.2, 5.4
    skirt = 0.50
    parts = [
        (_box((w + 0.35, d + 0.35, skirt + 0.65), (0, 0, (0.65 - skirt) * 0.5), 0.03), mats["stone_dark"], False),
        (_box((w, d, h), (0, 0, h * 0.5), 0.04), mats["brick"], False),
        (_box((w + 0.45, d + 0.45, 0.26), (0, 0, h), 0.025), mats["timber"], False),
    ]
    _add_quoins(parts, w, d, 0.4, h - 0.6, mats)
    _add_pitched_roof(parts, w, d, h, 3.15, mats, roof_mat_key="roof_slate", axis="X", overhang=0.65, snow_cover=0.44, seed=71)

    for bx in (-6.2, 0.0, 6.2):
        parts.append((_box((4.4, 0.28, 3.7), (bx, d * 0.5 + 0.04, 1.95), 0.025), mats["stone"], False))
        parts.append((_box((3.9, 0.16, 3.35), (bx, d * 0.5 + 0.12, 1.75), 0.015), mats["iron"], False))
        parts.append((_box((0.68, 0.28, 0.40), (bx, d * 0.5 + 0.28, 4.22), 0.02), mats["glow_orange"], False))
        _add_window(parts, (bx, -d * 0.5, 3.45), 2.4, 1.10, mats, "+Y", with_shutters=False)

    parts.append((_box((3.2, 2.6, 1.65), (0, 0, h + 3.0), 0.025), mats["cream"], False))
    parts.append((_box((2.6, 2.75, 0.85), (0, 0, h + 3.05), 0.01), mats["glow_warm"], False))
    _add_pitched_roof(parts, 3.3, 2.7, h + 3.8, 1.35, mats, roof_mat_key="roof_slate", axis="X", overhang=0.35, snow_cover=0.48, seed=75)
    return _merge_parts("Kit_Municipal_Garage", parts)


def build_cable_car_station(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Alpine Gondola Terminal with overhead bullwheel pulley, steel haul cables & downhill pylon."""
    w, d, h = 11.4, 7.6, 5.2
    skirt = 0.85
    parts = [
        (_box((w + 0.4, d + 0.4, skirt + 1.2), (0, 0, (1.2 - skirt) * 0.5), 0.03), mats["stone_dark"], False),
        (_box((w, d, h), (0, 0, h * 0.5), 0.04), mats["cream"], False),
    ]
    _add_fachwerk_beams(parts, w, d, 1.2, h - 1.2, mats, n_bays_x=4, n_bays_y=2)
    _add_pitched_roof(parts, w, d, h, 3.2, mats, roof_mat_key="roof_slate", axis="X", overhang=0.85, snow_cover=0.46, seed=81)
    # Viewing deck + timber railings
    parts.append((_box((w + 2.2, 3.4, 0.30), (0, -d * 0.5 - 1.7, 1.25), 0.025), mats["timber"], False))
    for sx in (-4.4, 4.4):
        parts.append((_box((0.35, 0.35, 5.8), (sx, -d * 0.5 - 2.2, 3.9), 0.02), mats["iron"], False))
    parts.append((_box((9.6, 0.42, 0.42), (0, -d * 0.5 - 2.2, 6.7), 0.02), mats["iron"], False))
    # Overhead steel bullwheel pulley + suspension hanger arm for red gondola
    parts.append((_cyl(1.65, 1.65, 0.24, (0, -d * 0.5 - 2.2, 6.9), segs=16), mats["iron"], False))
    parts.append((_cyl(0.45, 0.45, 0.45, (0, -d * 0.5 - 2.2, 6.9), segs=10), mats["brass"], False))
    parts.append((_box((0.18, 0.18, 1.95), (0, -d * 0.5 - 2.2, 5.75), 0.01), mats["iron"], False))
    parts.append((_box((2.4, 1.8, 2.0), (0, -d * 0.5 - 2.2, 3.9), 0.08), mats["awning_red"], False))
    parts.append((_box((2.0, 1.92, 0.95), (0, -d * 0.5 - 2.2, 4.15), 0.02), mats["glow_warm"], False))
    # Steel haul/track cables extending forward to a support pylon 13 m downhill (-Y)
    pylon_y = -d * 0.5 - 14.5
    parts.append((_box((0.45, 0.45, 9.2), (-1.4, pylon_y, 2.2), 0.02, rot_deg=(0, 8.0, 0)), mats["iron"], False))
    parts.append((_box((0.45, 0.45, 9.2), (1.4, pylon_y, 2.2), 0.02, rot_deg=(0, -8.0, 0)), mats["iron"], False))
    parts.append((_box((5.2, 0.36, 0.36), (0.0, pylon_y, 6.2), 0.02), mats["iron"], False))
    for cx in (-1.55, 1.55):
        parts.append((_cyl(0.055, 0.055, 13.0, (cx, -d * 0.5 - 8.4, 6.5), segs=6, rot_deg=(93.0, 0, 0)), mats["iron"], False))
    for wx in (-3.2, 0.0, 3.2):
        _add_window(parts, (wx, -d * 0.5, 3.1), 1.4, 1.35, mats, "-Y", with_shutters=False)
    return _merge_parts("Kit_CableCar_Station", parts)


def build_observatory(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    skirt = 0.85
    parts = [
        (_cyl(6.2, 5.8, 1.4 + skirt, (0, 0, (1.4 - skirt) * 0.5), segs=12), mats["stone_dark"], False),
        (_cyl(5.4, 5.2, 5.0, (0, 0, 3.5), segs=12), mats["stone"], False),
        (_cyl(5.6, 5.6, 0.32, (0, 0, 6.0), segs=12), mats["timber"], False),
        (_cyl(5.2, 4.3, 1.8, (0, 0, 6.9), segs=12), mats["copper"], True),
        (_cyl(4.3, 2.8, 1.6, (0, 0, 8.6), segs=12), mats["copper"], True),
        (_cyl(2.8, 0.8, 1.1, (0, 0, 9.95), segs=12), mats["snow"], True),
        (_cyl(0.55, 0.42, 4.2, (0, -3.2, 8.2), segs=10, rot_deg=(64.0, 0, 0)), mats["brass"], True),
    ]
    for k in range(6):
        ang = k * (math.pi / 3.0)
        ux, uy = math.cos(ang), math.sin(ang)
        bm = _box((1.05, 0.16, 1.55), (0, 0, 0), 0.015)
        _transform_bm(bm, (0, 0, math.degrees(ang) + 90.0), (ux * 5.25, uy * 5.25, 3.6))
        parts.append((bm, mats["glow_warm"], False))
    return _merge_parts("Kit_Observatory", parts)


def build_coastal_lighthouse(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    skirt = 1.25
    parts = [
        (_cyl(4.1, 3.6, 2.2 + skirt, (0, 0, (2.2 - skirt) * 0.5), segs=12), mats["stone_dark"], False),
        (_cyl(3.2, 2.75, 4.0, (0, 0, 4.1), segs=12), mats["cream"], True),
        (_cyl(2.75, 2.38, 3.4, (0, 0, 7.8), segs=12), mats["awning_red"], True),
        (_cyl(2.38, 2.05, 3.2, (0, 0, 11.1), segs=12), mats["cream"], True),
        (_cyl(2.05, 1.85, 2.0, (0, 0, 13.7), segs=12), mats["awning_red"], True),
        (_cyl(2.65, 2.75, 0.34, (0, 0, 14.8), segs=12), mats["iron"], False),
        (_cyl(2.70, 2.70, 0.95, (0, 0, 15.4), segs=12), mats["iron"], False),
        (_cyl(1.55, 1.55, 2.25, (0, 0, 16.0), segs=12), mats["glow_beacon"], True),
        (_cyl(2.20, 0.12, 2.35, (0, 0, 18.2), segs=12), mats["copper"], False),
        (_cyl(2.24, 1.55, 0.45, (0, 0, 17.3), segs=12), mats["snow"], True),
        (_cyl(0.08, 0.02, 1.15, (0, 0, 19.9), segs=6), mats["brass"], False),
        (_box((1.35, 0.45, 2.35), (0, -3.25, 1.85), 0.02), mats["wood_dark"], False),
        (_box((0.75, 0.32, 1.05), (0, -2.55, 8.2), 0.015), mats["glow_warm"], False),
    ]
    return _merge_parts("Kit_Coastal_Lighthouse", parts)


def build_lighthouse_cottage(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    w, d, h = 5.6, 4.6, 3.2
    skirt = 0.70
    parts = [
        (_box((w + 0.25, d + 0.25, skirt + 0.65), (0, 0, (0.65 - skirt) * 0.5), 0.025), mats["stone_dark"], False),
        (_box((w, d, h), (0, 0, h * 0.5), 0.03), mats["cream"], False),
    ]
    _add_fachwerk_beams(parts, w, d, 0.6, h - 0.6, mats, n_bays_x=2, n_bays_y=2)
    _add_pitched_roof(parts, w, d, h, 2.25, mats, roof_mat_key="roof_terracotta", axis="X", overhang=0.48, snow_cover=0.45, seed=91)
    _add_chimney(parts, (1.6, 0.9, h + 0.9), 1.9, mats)
    _add_window(parts, (-1.3, -d * 0.5, 1.65), 1.05, 1.15, mats, "-Y")
    _add_window(parts, (1.3, -d * 0.5, 1.65), 1.05, 1.15, mats, "-Y")
    _add_window(parts, (-w * 0.5, 0.0, 1.65), 1.05, 1.15, mats, "-X")
    parts.append((_box((1.15, 0.16, 2.05), (0.0, -d * 0.5 - 0.05, 1.08), 0.015), mats["wood_dark"], False))
    return _merge_parts("Kit_Lighthouse_Cottage", parts)


# ===========================================================================
# PLAZA MONUMENTS, STALLS, PROPS & BOTANICAL VARIETY
# ===========================================================================
def build_square_fountain(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(4.0, 3.8, 0.45, (0, 0, 0.22), segs=12), mats["stone_dark"], False),
        (_cyl(3.4, 3.3, 0.78, (0, 0, 0.78), segs=12), mats["stone"], False),
        (_cyl(3.0, 3.0, 0.16, (0, 0, 0.96), segs=12), mats["ice"], True),
        (_cyl(0.80, 0.58, 2.9, (0, 0, 2.25), segs=8), mats["stone"], False),
        (_cyl(1.55, 1.15, 0.44, (0, 0, 2.65), segs=10), mats["stone"], False),
        (_cyl(1.30, 1.30, 0.16, (0, 0, 2.88), segs=10), mats["snow"], True),
        (_cyl(0.45, 0.14, 1.30, (0, 0, 4.20), segs=8), mats["brass"], True),
    ]
    # 4 corner warm fountain rim lanterns
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        lx, ly = math.cos(ang) * 3.45, math.sin(ang) * 3.45
        parts.append((_box((0.28, 0.28, 0.34), (lx, ly, 1.32), 0.02), mats["glow_warm"], False))
    return _merge_parts("Kit_Square_Fountain", parts)


def build_festive_tree(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(0.45, 0.30, 1.8, (0, 0, 0.8), segs=8), mats["wood_dark"], False),
        (_cyl(1.55, 1.45, 0.46, (0, 0, 0.23), segs=8), mats["stone"], False),
    ]
    tiers = [(1.6, 2.95, 2.3), (3.1, 2.40, 2.1), (4.6, 1.85, 1.9), (5.9, 1.30, 1.65), (7.1, 0.78, 1.35)]
    for i, (tz, r, h) in enumerate(tiers):
        n_lobes = 3 if i < 4 else 1
        for lb in range(n_lobes):
            ang = math.radians(i * 37.0 + lb * 120.0)
            ro = r * 0.18 if n_lobes > 1 else 0.0
            lr = r * (0.80 if n_lobes > 1 else 1.0)
            parts.append((_cyl(lr, 0.16, h, (math.cos(ang) * ro, math.sin(ang) * ro, tz + h * 0.44), segs=6, rot_deg=(math.sin(ang) * 5.0, -math.cos(ang) * 5.0, lb * 41.0 + i * 19.0)), mats["pine"] if (i + lb) % 2 == 0 else mats["pine_dark"], False))
    parts.append((_box((0.55, 0.18, 0.55), (0, 0, 8.65), 0.04, rot_deg=(0, 45.0, 0)), mats["glow_beacon"], False))
    for k in range(20):
        t = k / 19.0
        ang = k * 1.42
        r = 2.65 * (1.0 - t * 0.78) + 0.18
        z = 1.85 + t * 5.8
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.14)
        bmesh.ops.translate(bm, vec=(math.cos(ang) * r, math.sin(ang) * r, z), verts=bm.verts)
        parts.append((bm, mats["glow_warm"] if k % 2 == 0 else mats["glow_orange"], True))
    return _merge_parts("Kit_Festive_Tree", parts)


def build_market_stall(mats: dict[str, bpy.types.Material], awning_key: str = "awning_blue") -> bpy.types.Mesh:
    w, d = 3.2, 1.95
    parts = [
        (_box((w, d, 0.98), (0, 0, 0.49), 0.025), mats["wood"], False),
        (_box((w + 0.16, d + 0.16, 0.12), (0, 0, 1.02), 0.015), mats["wood_dark"], False),
    ]
    for sx in (-w * 0.46, w * 0.46):
        for sy in (-d * 0.44, d * 0.44):
            parts.append((_box((0.14, 0.14, 2.55), (sx, sy, 1.28), 0.015), mats["timber"], False))
    n_s = 5
    sw = (w + 0.4) / n_s
    for i in range(n_s):
        sx = -(w + 0.4) * 0.5 + (i + 0.5) * sw
        m_a = mats[awning_key] if i % 2 == 0 else mats["cream"]
        parts.append((_box((sw + 0.01, d + 0.65, 0.12), (sx, 0, 2.58), 0.015, rot_deg=(12.0, 0, 0)), m_a, False))
    parts.append((_snow_pillow((w + 0.18, 0.62, 0.14), (0, -0.78, 2.52), rot_deg=(12.0, 0, 0), seed=3), mats["snow"], True))
    parts.append((_box((0.68, 0.62, 0.48), (-0.82, 0.05, 1.32), 0.02), mats["wood_cut"], False))
    parts.append((_box((0.62, 0.58, 0.44), (0.76, -0.05, 1.30), 0.02, rot_deg=(0, 0, 14.0)), mats["awning_gold"], False))
    parts.append((_box((0.28, 0.28, 0.36), (0.0, -d * 0.46, 2.15), 0.02), mats["glow_warm"], False))
    return _merge_parts(f"Kit_Market_Stall_{awning_key}", parts)


def build_street_lamp(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(0.24, 0.16, 0.65, (0, 0, 0.32), segs=8), mats["iron"], False),
        (_cyl(0.11, 0.075, 3.15, (0, 0, 2.15), segs=8), mats["iron"], False),
        (_box((0.72, 0.08, 0.08), (0.34, 0, 3.55), 0.01), mats["iron"], False),
        (_cyl(0.18, 0.24, 0.44, (0.62, 0, 3.24), segs=6), mats["glow_warm"], False),
        (_cyl(0.32, 0.04, 0.28, (0.62, 0, 3.60), segs=6), mats["iron"], False),
        (_cyl(0.30, 0.10, 0.14, (0.62, 0, 3.70), segs=6), mats["snow"], True),
    ]
    return _merge_parts("Kit_Street_Lamp", parts)


def build_park_bench(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_box((1.95, 0.52, 0.10), (0, 0, 0.48), 0.015), mats["wood"], False),
        (_box((1.95, 0.10, 0.52), (0, 0.24, 0.80), 0.015, rot_deg=(-12.0, 0, 0)), mats["wood"], False),
        (_snow_pillow((1.88, 0.38, 0.12), (0, -0.04, 0.54), seed=7), mats["snow"], True),
    ]
    for sx in (-0.78, 0.78):
        parts.append((_box((0.12, 0.56, 0.50), (sx, 0, 0.25), 0.015), mats["iron"], False))
    return _merge_parts("Kit_Park_Bench", parts)


def build_parked_car_retro(mats: dict[str, bpy.types.Material], body_key: str = "car_blue") -> bpy.types.Mesh:
    parts = [
        (_box((1.85, 4.15, 0.78), (0, 0, 0.68), 0.12), mats[body_key], True),
        (_box((1.58, 2.05, 0.70), (0, 0.18, 1.36), 0.14, taper_top=0.86), mats[body_key], True),
        (_box((1.46, 1.88, 0.52), (0, 0.18, 1.36), 0.04, taper_top=0.88), mats["glass_dark"], False),
        (_snow_pillow((1.42, 1.82, 0.20), (0, 0.18, 1.72), seed=12), mats["snow"], True),
        (_snow_pillow((1.54, 1.05, 0.15), (0, -1.35, 1.06), seed=14), mats["snow"], True),
        (_box((1.90, 0.18, 0.16), (0, -2.10, 0.42), 0.03), mats["chrome"], False),
        (_box((1.90, 0.18, 0.16), (0, 2.10, 0.42), 0.03), mats["chrome"], False),
    ]
    for sx in (-0.88, 0.88):
        for sy in (-1.28, 1.28):
            parts.append((_cyl(0.36, 0.36, 0.26, (sx, sy, 0.36), segs=12, rot_deg=(0, 90.0, 0)), mats["tire"], True))
        parts.append((_cyl(0.14, 0.14, 0.10, (sx * 0.72, -2.06, 0.76), segs=10, rot_deg=(90.0, 0, 0)), mats["glow_warm"], False))
    return _merge_parts(f"Kit_Retro_Car_{body_key}", parts)


def build_pine_tree(mats: dict[str, bpy.types.Material], variant: str = "A") -> bpy.types.Mesh:
    parts = [(_cyl(0.32, 0.18, 2.2, (0, 0, 0.85), segs=7), mats["wood_dark"], False)]
    if variant == "A":
        tiers = [(1.5, 2.10, 2.3, 0.0, 0.0), (3.2, 1.72, 2.2, 0.08, -0.06), (4.8, 1.30, 2.0, -0.06, 0.05), (6.2, 0.88, 1.75, 0.04, 0.0), (7.4, 0.48, 1.30, 0.0, 0.0)]
        mat_list = [mats["pine"], mats["pine_dark"]]
    elif variant == "B":
        tiers = [(1.2, 2.55, 2.1, 0.0, 0.0), (2.7, 2.00, 1.9, -0.10, 0.08), (4.0, 1.45, 1.75, 0.08, -0.05), (5.2, 0.88, 1.45, 0.0, 0.0)]
        mat_list = [mats["pine_olive"], mats["pine"]]
    elif variant == "C":
        tiers = [(1.7, 1.95, 2.1, 0.18, 0.05), (3.3, 1.62, 2.0, 0.34, -0.10), (4.8, 1.22, 1.85, 0.46, 0.08), (6.1, 0.78, 1.55, 0.56, 0.0)]
        mat_list = [mats["pine_dark"], mats["pine"]]
    else:
        tiers = [(0.7, 1.35, 1.5, 0.0, 0.0), (1.7, 0.98, 1.35, 0.05, -0.04), (2.6, 0.58, 1.10, 0.0, 0.0)]
        mat_list = [mats["pine_olive"], mats["pine_dark"]]
    for i, (tz, r, h, ox, oy) in enumerate(tiers):
        parts.append((_cyl(r, 0.14, h, (ox, oy, tz + h * 0.45), segs=7, rot_deg=(i * 2.5, -i * 2.0, i * 28.0)), mat_list[i % 2], False))
        parts.append((_cyl(r * 0.84, 0.09, h * 0.46, (ox, oy, tz + h * 0.66), segs=7, rot_deg=(i * 2.5, -i * 2.0, i * 28.0)), mats["snow"], True))
    return _merge_parts(f"Kit_Pine_Snow_{variant}", parts)


def build_winter_birch(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Bare winter birch tree with pale bark & golden-amber/snow-dusted winter branches (Dragonspine accent)."""
    parts = [
        (_cyl(0.22, 0.12, 4.6, (0, 0, 2.2), segs=7, rot_deg=(2.0, -3.0, 0)), mats["birch_bark"], False),
        (_cyl(0.12, 0.05, 2.4, (0.55, 0.20, 4.4), segs=6, rot_deg=(12.0, 32.0, 0)), mats["birch_bark"], False),
        (_cyl(0.11, 0.05, 2.2, (-0.52, -0.25, 4.1), segs=6, rot_deg=(-18.0, -30.0, 0)), mats["birch_bark"], False),
        (_cyl(0.09, 0.04, 1.8, (0.15, -0.45, 4.9), segs=6, rot_deg=(-28.0, 8.0, 0)), mats["birch_bark"], False),
        (_snow_pillow((1.4, 1.2, 0.45), (0.6, 0.2, 5.1), seed=71), mats["snow"], True),
        (_snow_pillow((1.2, 1.1, 0.40), (-0.5, -0.2, 4.8), seed=72), mats["snow"], True),
    ]
    return _merge_parts("Kit_Winter_Birch", parts)


def build_alpine_rock_crag(mats: dict[str, bpy.types.Material], scale: float = 1.0) -> bpy.types.Mesh:
    parts = [
        (_box((4.4 * scale, 3.6 * scale, 3.8 * scale), (0, 0, 1.4 * scale), 0.35 * scale, rot_deg=(8, -6, 15), taper_top=0.58), mats["rock"], False),
        (_box((3.2 * scale, 2.8 * scale, 2.6 * scale), (1.8 * scale, -0.9 * scale, 0.9 * scale), 0.28 * scale, rot_deg=(-5, 10, -22), taper_top=0.62), mats["rock_dark"], False),
        (_snow_pillow((3.4 * scale, 2.8 * scale, 0.72 * scale), (-0.1 * scale, 0.0, 3.05 * scale), rot_deg=(8, -6, 15), seed=44), mats["snow"], True),
    ]
    return _merge_parts(f"Kit_Rock_Crag_{scale:.1f}", parts)


def build_horizon_peak(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Sculpted Dragonspine-style distant alpine mountain peak for natural horizon silhouettes."""
    parts = [
        (_cyl(24.0, 3.5, 34.0, (0, 0, 14.0), segs=7, rot_deg=(0, 0, 18.0)), mats["rock"], False),
        (_cyl(16.0, 2.2, 24.0, (14.0, -6.0, 9.0), segs=6, rot_deg=(0, 0, -25.0)), mats["rock_dark"], False),
        (_cyl(15.5, 2.5, 18.0, (0, 0, 22.0), segs=7, rot_deg=(0, 0, 18.0)), mats["snow"], True),
    ]
    return _merge_parts("Kit_Horizon_Peak", parts)


def build_salt_pile(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Industrial road-salt/sand mound + wooden retaining bunker for D5 Municipal Snow-Plow Depot."""
    parts = [
        (_box((3.8, 0.24, 1.1), (0, 1.6, 0.55), 0.02), mats["timber"], False),
        (_box((0.24, 3.2, 1.1), (-1.8, 0.0, 0.55), 0.02), mats["timber"], False),
        (_box((0.24, 3.2, 1.1), (1.8, 0.0, 0.55), 0.02), mats["timber"], False),
        (_cyl(1.65, 0.25, 1.45, (0, 0.1, 0.72), segs=10), mats["salt_sand"], True),
    ]
    return _merge_parts("Kit_Salt_Pile", parts)


def build_stone_wall_seg(mats: dict[str, bpy.types.Material], length: float = 4.0) -> bpy.types.Mesh:
    skirt = 0.40
    parts = [
        (_box((length, 0.58, 1.15 + skirt), (0, 0, (1.15 - skirt) * 0.5), 0.03), mats["stone"], False),
        (_box((length + 0.10, 0.68, 0.16), (0, 0, 1.18), 0.02), mats["stone_dark"], False),
        (_snow_pillow((length + 0.06, 0.66, 0.22), (0, 0, 1.24), seed=17), mats["snow"], True),
        (_box((0.72, 0.72, 1.38 + skirt), (-length * 0.5, 0, (1.38 - skirt) * 0.5), 0.03), mats["stone_dark"], False),
        (_snow_pillow((0.74, 0.74, 0.22), (-length * 0.5, 0, 1.38), seed=19), mats["snow"], True),
    ]
    return _merge_parts("Kit_Stone_Wall_Seg", parts)


def build_wooden_fence_seg(mats: dict[str, bpy.types.Material], length: float = 3.2) -> bpy.types.Mesh:
    parts = [
        (_box((length, 0.10, 0.14), (0, 0, 0.45), 0.015), mats["wood"], False),
        (_box((length, 0.10, 0.14), (0, 0, 1.05), 0.015), mats["wood"], False),
        (_snow_pillow((length, 0.16, 0.14), (0, 0, 1.12), seed=29), mats["snow"], True),
    ]
    for sx in (-length * 0.5, 0.0, length * 0.5):
        parts.append((_box((0.18, 0.18, 1.35), (sx, 0, 0.58), 0.015), mats["timber"], False))
    return _merge_parts("Kit_Wooden_Fence_Seg", parts)


def build_sculpted_snowbank(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_snow_pillow((3.6, 1.75, 0.78), (0, 0, 0.0), seed=31), mats["snow"], True),
        (_snow_pillow((2.2, 1.25, 0.55), (0.95, -0.35, -0.02), rot_deg=(0, 0, -18.0), seed=33), mats["snow_shadow"], True),
    ]
    return _merge_parts("Kit_Sculpted_Snowbank", parts)


def build_snow_bush(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = []
    for ox, oy, oz, r in ((0, 0, 0.42, 0.62), (0.45, 0.22, 0.34, 0.48), (-0.42, -0.18, 0.32, 0.46)):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        bmesh.ops.scale(bm, vec=(1.1, 1.0, 0.78), verts=bm.verts)
        bmesh.ops.translate(bm, vec=(ox, oy, oz), verts=bm.verts)
        parts.append((bm, mats["pine"], True))
    parts.append((_snow_pillow((1.25, 1.05, 0.32), (0, 0, 0.62), seed=39), mats["snow"], True))
    return _merge_parts("Kit_Snow_Bush", parts)


def build_heating_hatch(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_box((1.45, 1.45, 0.12), (0, 0, 0.04), 0.02), mats["stone_dark"], False),
        (_box((1.22, 1.22, 0.09), (0, 0, 0.07), 0.015), mats["iron"], False),
        (_box((0.96, 0.96, 0.04), (0, 0, 0.095), 0.005), mats["glow_subtle"], False),
    ]
    for i in range(-3, 4):
        parts.append((_box((1.05, 0.07, 0.06), (0, i * 0.16, 0.115), 0.008), mats["iron"], False))
    return _merge_parts("Kit_Heating_Hatch", parts)


def build_woodshed_stack(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_box((2.1, 1.0, 0.12), (0, 0, 0.06), 0.015), mats["timber"], False),
        (_box((2.3, 1.25, 0.12), (0, 0, 1.68), 0.015, rot_deg=(10.0, 0, 0)), mats["roof_terracotta"], False),
        (_snow_pillow((2.30, 0.75, 0.18), (0, -0.22, 1.72), rot_deg=(10.0, 0, 0), seed=41), mats["snow"], True),
    ]
    for sx in (-0.98, 0.98):
        for sy in (-0.44, 0.44):
            parts.append((_box((0.12, 0.12, 1.65), (sx, sy, 0.85), 0.01), mats["timber"], False))
    for row in range(4):
        for col in range(6):
            lx = -0.78 + col * 0.31
            lz = 0.24 + row * 0.26
            parts.append((_cyl(0.11, 0.11, 0.82, (lx, 0, lz), segs=6, rot_deg=(90.0, 0, 0)), mats["wood_cut"] if (row + col) % 2 == 0 else mats["wood"], False))
    return _merge_parts("Kit_Woodshed_Stack", parts)


def build_barrel_crate_cluster(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(0.36, 0.34, 0.88, (-0.42, 0.0, 0.44), segs=10), mats["wood"], True),
        (_cyl(0.38, 0.38, 0.07, (-0.42, 0.0, 0.22), segs=10), mats["iron"], False),
        (_cyl(0.38, 0.38, 0.07, (-0.42, 0.0, 0.66), segs=10), mats["iron"], False),
        (_snow_pillow((0.62, 0.62, 0.14), (-0.42, 0.0, 0.86), seed=51), mats["snow"], True),
        (_box((0.78, 0.72, 0.68), (0.38, 0.12, 0.34), 0.02, rot_deg=(0, 0, 16.0)), mats["wood_cut"], False),
        (_snow_pillow((0.70, 0.64, 0.12), (0.38, 0.12, 0.68), rot_deg=(0, 0, 16.0), seed=52), mats["snow"], True),
    ]
    return _merge_parts("Kit_Barrel_Crate", parts)


def build_mailbox_post(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_box((0.14, 0.14, 1.25), (0, 0, 0.62), 0.015), mats["timber"], False),
        (_box((0.36, 0.56, 0.34), (0, 0, 1.38), 0.04), mats["mailbox_red"], False),
        (_snow_pillow((0.38, 0.58, 0.12), (0, 0, 1.54), seed=57), mats["snow"], True),
    ]
    return _merge_parts("Kit_Mailbox_Post", parts)


def build_street_sign(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(0.08, 0.06, 2.75, (0, 0, 1.38), segs=8), mats["iron"], False),
        (_box((0.95, 0.08, 0.26), (0.42, 0, 2.48), 0.015), mats["cream"], False),
        (_box((0.08, 0.88, 0.26), (0, 0.38, 2.18), 0.015), mats["cream"], False),
    ]
    return _merge_parts("Kit_Street_Sign", parts)


def build_utility_pole(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    parts = [
        (_cyl(0.16, 0.11, 5.4, (0, 0, 2.65), segs=8), mats["wood_dark"], False),
        (_box((1.45, 0.12, 0.12), (0, 0, 4.82), 0.015), mats["timber"], False),
        (_cyl(0.06, 0.06, 0.16, (-0.56, 0, 4.94), segs=6), mats["ceramic"], False),
        (_cyl(0.06, 0.06, 0.16, (0.56, 0, 4.94), segs=6), mats["ceramic"], False),
    ]
    return _merge_parts("Kit_Utility_Pole", parts)


def build_wooden_bridge(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Extended timber pier linking directly from D2 northern walkway out over the frozen pond."""
    parts = [
        (_box((2.8, 9.2, 0.28), (0, 0, 0.52), 0.025), mats["wood"], False),
        (_box((2.9, 2.2, 0.24), (0, 5.2, 0.26), 0.02, rot_deg=(-14.0, 0, 0)), mats["wood"], False),
    ]
    for sx in (-1.30, 1.30):
        parts.append((_box((0.14, 9.4, 0.14), (sx, 0, 1.44), 0.015), mats["timber"], False))
        parts.append((_snow_pillow((0.18, 9.0, 0.14), (sx, 0, 1.50), seed=61), mats["snow"], True))
        for sy in (-4.4, -1.6, 1.4, 4.4):
            parts.append((_cyl(0.15, 0.14, 2.45, (sx, sy, 0.42), segs=8), mats["wood_dark"], False))
    parts.append((_cyl(0.10, 0.08, 1.35, (1.30, -4.4, 2.20), segs=8), mats["iron"], False))
    parts.append((_cyl(0.20, 0.24, 0.38, (1.30, -4.4, 2.92), segs=6), mats["glow_warm"], False))
    parts.append((_cyl(0.30, 0.05, 0.22, (1.30, -4.4, 3.20), segs=6), mats["iron"], False))
    return _merge_parts("Kit_Wooden_Bridge", parts)


def build_icicle_strip(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    rng = random.Random(71)
    parts = []
    for i in range(9):
        ix = -0.95 + i * 0.24 + rng.uniform(-0.03, 0.03)
        ilen = rng.uniform(0.24, 0.58)
        irad = rng.uniform(0.028, 0.048)
        parts.append((_cyl(0.005, irad, ilen, (ix, 0.0, -ilen * 0.5), segs=6), mats["ice"], True))
    return _merge_parts("Kit_Icicle_Strip", parts)


def build_full_kit(mats: dict[str, bpy.types.Material]) -> dict[str, bpy.types.Mesh]:
    out = {
        "townhouse_terracotta": build_townhouse_terracotta(mats, w=10.2, d=5.8, with_porch=True),
        "townhouse_terracotta_compact": build_townhouse_terracotta(mats, w=8.0, d=5.4, with_porch=False),
        "townhouse_slate": build_townhouse_slate(mats, w=8.4, d=5.6),
        "townhouse_corner_turret": build_townhouse_corner_turret(mats),
        "townhouse_bakery": build_townhouse_bakery(mats),
        "town_hall": build_town_hall(mats),
        "alpine_chalet": build_alpine_chalet(mats, "roof_terracotta", 0),
        "alpine_chalet_slate": build_alpine_chalet(mats, "roof_slate", 1),
        "municipal_garage": build_municipal_garage(mats),
        "cable_car_station": build_cable_car_station(mats),
        "observatory": build_observatory(mats),
        "coastal_lighthouse": build_coastal_lighthouse(mats),
        "lighthouse_cottage": build_lighthouse_cottage(mats),
        "square_fountain": build_square_fountain(mats),
        "festive_tree": build_festive_tree(mats),
        "market_stall_blue": build_market_stall(mats, "awning_blue"),
        "market_stall_red": build_market_stall(mats, "awning_red"),
        "street_lamp": build_street_lamp(mats),
        "park_bench": build_park_bench(mats),
        "parked_car_blue": build_parked_car_retro(mats, "car_blue"),
        "parked_car_red": build_parked_car_retro(mats, "car_red"),
        "pine_a": build_pine_tree(mats, "A"),
        "pine_b": build_pine_tree(mats, "B"),
        "pine_c": build_pine_tree(mats, "C"),
        "pine_d": build_pine_tree(mats, "D"),
        "winter_birch": build_winter_birch(mats),
        "rock_crag_lg": build_alpine_rock_crag(mats, 1.55),
        "rock_crag_md": build_alpine_rock_crag(mats, 0.95),
        "horizon_peak": build_horizon_peak(mats),
        "salt_pile": build_salt_pile(mats),
        "stone_wall_seg": build_stone_wall_seg(mats, 4.0),
        "wooden_fence_seg": build_wooden_fence_seg(mats, 3.2),
        "sculpted_snowbank": build_sculpted_snowbank(mats),
        "snow_bush": build_snow_bush(mats),
        "heating_hatch": build_heating_hatch(mats),
        "woodshed_stack": build_woodshed_stack(mats),
        "barrel_crate": build_barrel_crate_cluster(mats),
        "mailbox_post": build_mailbox_post(mats),
        "street_sign": build_street_sign(mats),
        "utility_pole": build_utility_pole(mats),
        "wooden_bridge": build_wooden_bridge(mats),
        "icicle_strip": build_icicle_strip(mats),
    }
    import hoyoverse_kit_v4_ext as ext
    out["pine_a"] = ext.build_organic_pine(mats, "A")
    out["pine_b"] = ext.build_organic_pine(mats, "B")
    out["pine_c"] = ext.build_organic_pine(mats, "C")
    out["pine_d"] = ext.build_organic_pine(mats, "D")
    out["winter_birch"] = ext.build_birch_golden(mats)
    out["rock_crag_lg"] = ext.build_organic_rock_crag(mats, 1.55)
    out["rock_crag_md"] = ext.build_organic_rock_crag(mats, 0.95)
    out["townhouse_l_wing"] = ext.build_townhouse_l_wing(mats)
    out["townhouse_clock_turret"] = ext.build_townhouse_clock_turret(mats)
    out["snow_plow_truck"] = ext.build_snow_plow_truck(mats)
    out["campfire_brazier"] = ext.build_campfire_brazier(mats)
    out["park_gazebo"] = ext.build_park_gazebo(mats)
    out["ski_rack_booth"] = ext.build_ski_rack_booth(mats)
    out["depot_props"] = ext.build_depot_props(mats)
    out["stone_terrace_wall"] = ext.build_stone_terrace_wall(mats, 6.0)
    out["noticeboard_kiosk"] = ext.build_noticeboard_kiosk(mats)
    return out
