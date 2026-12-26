"""Matte-clay / vinyl-toy hero player_cleaner for Snow Cleaners (Blender 5.3.1).

Faces -Y in Blender (= +Z forward in Godot). Grounded at Z=0, ZERO Skeleton3D.
Exact 8 rigid parts & Blender world pivots:
  Pelvis   (0.0,    0.0,   0.60)
    ├── Torso   (0.0,    0.0,   0.72)
    │     ├── Head     (0.0,    0.0,   1.20)
    │     ├── Arm_L    (-0.23,  0.0,   1.07)
    │     ├── Arm_R    (0.23,   0.0,   1.07)
    │     └── Backpack (0.0,    0.285, 0.93)
    ├── Leg_L   (-0.125, 0.0,   0.57)
    └── Leg_R   (0.125,  0.0,   0.57)
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ASSETS_3D = Path(__file__).resolve().parents[1]
if str(ASSETS_3D) not in sys.path:
    sys.path.insert(0, str(ASSETS_3D))

from craft_helpers import (  # type: ignore
    catmull_rom_sample,
    finalize_and_export,
    finalize_bmesh,
    make_beveled_cylinder,
    make_lathe_profile,
    make_pbr_material,
    make_pivoted_part,
    make_snow_pillow,
    make_sphere_sculpt,
    make_swept_tube,
    srgb,
)


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _make_torus_ring(
    name: str,
    major_r: float,
    minor_r: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    major_segs: int = 20,
    minor_segs: int = 10,
    scale_xy: tuple[float, float] = (1.0, 1.0),
    rotation_x: float = 0.0,
) -> bpy.types.Object:
    pts = []
    sx, sy = scale_xy
    cx, cy, cz = location
    cos_rx, sin_rx = math.cos(rotation_x), math.sin(rotation_x)
    for i in range(major_segs):
        a = 2.0 * math.pi * i / major_segs
        lx = math.cos(a) * major_r * sx
        ly = math.sin(a) * major_r * sy
        ry = ly * cos_rx
        rz = ly * sin_rx
        pts.append((cx + lx, cy + ry, cz + rz))
    return make_swept_tube(
        name, pts, minor_r, col, mat, segments=minor_segs, closed_loop=True, smooth=True
    )


def _make_ribbed_beanie_cuff(
    name: str,
    major_r: float,
    minor_r: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    ribs: int = 18,
    rib_amp: float = 0.0065,
    major_segs: int = 36,
    minor_segs: int = 6,
    scale_xy: tuple[float, float] = (1.0, 1.0),
    rotation_x: float = 0.0,
) -> bpy.types.Object:
    """Closed torus cuff with vertical sinusoidal knit fluting."""
    bm = bmesh.new()
    sx, sy = scale_xy
    cx, cy, cz = location
    cos_rx, sin_rx = math.cos(rotation_x), math.sin(rotation_x)
    rings: list[list[bmesh.types.BMVert]] = []
    for i in range(major_segs):
        theta = 2.0 * math.pi * i / major_segs
        flute = rib_amp * math.sin(ribs * theta)
        ring: list[bmesh.types.BMVert] = []
        ct, st = math.cos(theta), math.sin(theta)
        for j in range(minor_segs):
            phi = 2.0 * math.pi * j / minor_segs
            local_r = major_r + (minor_r + flute) * math.cos(phi)
            lx = ct * local_r * sx
            ly = st * local_r * sy
            lz = (minor_r + flute * 0.35) * math.sin(phi)
            ry = ly * cos_rx - lz * sin_rx
            rz = ly * sin_rx + lz * cos_rx
            ring.append(bm.verts.new(Vector((cx + lx, cy + ry, cz + rz))))
        rings.append(ring)
    for i in range(major_segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % major_segs]
        for j in range(minor_segs):
            jn = (j + 1) % minor_segs
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _make_scalloped_fur_cuff(
    name: str,
    major_r: float,
    minor_r: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    major_segs: int = 24,
    minor_segs: int = 6,
    scale_xy: tuple[float, float] = (1.02, 1.06),
) -> bpy.types.Object:
    """Fluffy beige fur cuff with mild organic scalloped modulation."""
    bm = bmesh.new()
    sx, sy = scale_xy
    cx, cy, cz = location
    rings: list[list[bmesh.types.BMVert]] = []
    for i in range(major_segs):
        theta = 2.0 * math.pi * i / major_segs
        wave = 1.0 + 0.14 * math.sin(8.0 * theta + 0.4) + 0.07 * math.cos(5.0 * theta - 0.8)
        z_bob = 0.0038 * math.sin(8.0 * theta)
        ct, st = math.cos(theta), math.sin(theta)
        ring: list[bmesh.types.BMVert] = []
        for j in range(minor_segs):
            phi = 2.0 * math.pi * j / minor_segs
            mr = minor_r * wave
            local_r = major_r + mr * math.cos(phi)
            lx = ct * local_r * sx
            ly = st * local_r * sy
            lz = mr * 0.96 * math.sin(phi) + z_bob
            ring.append(bm.verts.new(Vector((cx + lx, cy + ly, cz + lz))))
        rings.append(ring)
    for i in range(major_segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % major_segs]
        for j in range(minor_segs):
            jn = (j + 1) % minor_segs
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _make_woven_basket(
    name: str,
    profile_rz: list[tuple[float, float]],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 24,
    scale_xy: tuple[float, float] = (1.18, 0.80),
) -> bpy.types.Object:
    """Closed basket hull with subtle vertical stave and horizontal weave relief."""
    bm = bmesh.new()
    sx, sy = scale_xy
    cx, cy, cz = location
    rings: list[list[bmesh.types.BMVert]] = []
    n_rings = len(profile_rz)
    for ir, (r, z) in enumerate(profile_rz):
        weave_band = 1.0 + (0.012 if ir % 2 == 1 else -0.008)
        ring: list[bmesh.types.BMVert] = []
        for s in range(segments):
            ang = 2.0 * math.pi * s / segments
            stave = 1.0 + 0.024 * math.sin(12.0 * ang)
            rr = max(0.001, r * stave * weave_band)
            ring.append(bm.verts.new(Vector((cx + math.cos(ang) * rr * sx, cy + math.sin(ang) * rr * sy, cz + z))))
        rings.append(ring)
    for ir in range(n_rings - 1):
        r0, r1 = rings[ir], rings[ir + 1]
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_bmesh(name, bm, col, mat, smooth=True)


def _make_chubby_boot(
    name_prefix: str,
    sx: float,
    col: bpy.types.Collection,
    mat_boot: bpy.types.Material,
    mat_fur: bpy.types.Material,
) -> list[bpy.types.Object]:
    """Rounded matte-clay winter boot seated flush on Z=0 with scalloped beige fur cuff."""
    objs: list[bpy.types.Object] = []
    # Main rounded boot sole/foot hull (elongated forward along -Y)
    foot_prof = [
        (0.068, 0.000),
        (0.088, 0.014),
        (0.092, 0.044),
        (0.080, 0.084),
        (0.064, 0.125),
    ]
    objs.append(
        make_lathe_profile(
            f"{name_prefix}_BootFoot",
            foot_prof,
            (sx, -0.028, 0.0),
            col,
            mat_boot,
            segments=12,
            scale_xy=(0.94, 1.38),
        )
    )
    # Soft rounded toe bumper
    objs.append(
        make_sphere_sculpt(
            f"{name_prefix}_BootToe",
            0.072,
            (sx, -0.088, 0.052),
            col,
            mat_boot,
            scale=(1.08, 1.24, 0.72),
            segments=10,
            ring_count=6,
        )
    )
    # Ankle shaft
    objs.append(
        make_beveled_cylinder(
            f"{name_prefix}_BootShaft",
            0.064,
            0.135,
            (sx, -0.006, 0.145),
            col,
            mat_boot,
            radius_top=0.068,
            segments=12,
            bevel=0.014,
            bevel_segments=1,
        )
    )
    # Fluffy scalloped beige fur cuff ring around boot top
    objs.append(
        _make_scalloped_fur_cuff(
            f"{name_prefix}_FurCuff",
            0.072,
            0.028,
            (sx, -0.006, 0.212),
            col,
            mat_fur,
            major_segs=24,
            minor_segs=6,
            scale_xy=(1.02, 1.06),
        )
    )
    return objs


def build() -> None:
    _clear_scene()
    col = bpy.context.scene.collection

    # Exact matte-clay / vinyl-toy sRGB palette
    mat_jacket = make_pbr_material("Hero_MustardJacket", srgb("#F5B623"), roughness=0.76, coat_weight=0.0)
    mat_red = make_pbr_material("Hero_RedKnit", srgb("#D6453A"), roughness=0.82, coat_weight=0.0)
    mat_skin = make_pbr_material("Hero_PeachSkin", srgb("#F1C29B"), roughness=0.72, coat_weight=0.0)
    mat_eye = make_pbr_material("Hero_DotEye", srgb("#23262B"), roughness=0.45, coat_weight=0.0)
    mat_leg = make_pbr_material("Hero_CharcoalLeg", srgb("#363B42"), roughness=0.80, coat_weight=0.0)
    mat_boot = make_pbr_material("Hero_BrownBoot", srgb("#7C5438"), roughness=0.74, coat_weight=0.0)
    mat_fur = make_pbr_material("Hero_BeigeFur", srgb("#D8C3A5"), roughness=0.85, coat_weight=0.0)
    mat_pack = make_pbr_material("Hero_WovenPack", srgb("#B99164"), roughness=0.82, coat_weight=0.0)
    mat_strap = make_pbr_material("Hero_LeatherStrap", srgb("#6E4B2E"), roughness=0.72, coat_weight=0.0)
    mat_snow = make_pbr_material("Hero_Snowball", srgb("#F4F8FC"), roughness=0.84, coat_weight=0.0)

    # World pivots (preserved verbatim for Godot procedural animation)
    pelvis_pv = (0.0, 0.0, 0.60)
    torso_pv = (0.0, 0.0, 0.72)
    head_pv = (0.0, 0.0, 1.20)
    arm_l_pv = (-0.23, 0.0, 1.07)
    arm_r_pv = (0.23, 0.0, 1.07)
    leg_l_pv = (-0.125, 0.0, 0.57)
    leg_r_pv = (0.125, 0.0, 0.57)
    pack_pv = (0.0, 0.285, 0.93)

    # 1. Pelvis: rounded lower coat hem + dark hip plug
    pelvis_parts = [
        make_sphere_sculpt(
            "Pelvis_Core", 0.175, (0.0, 0.0, 0.61), col, mat_leg,
            scale=(1.02, 0.88, 0.55), segments=12, ring_count=6,
        ),
        make_sphere_sculpt(
            "Coat_BottomBaffle", 0.228, (0.0, 0.0, 0.665), col, mat_jacket,
            scale=(1.10, 0.96, 0.44), segments=16, ring_count=8,
        ),
    ]

    # 2. Torso: chubby mustard puffer jacket with 3 deep rounded horizontal baffles + soft collar
    def _strap_pts(side: float) -> list[tuple[float, float, float]]:
        # Verified radially outside all 4 puffer baffles (min_norm_d >= 1.10),
        # wrapping cleanly over the shoulder crest, down the chest, and through the
        # waist crease (z~0.84) into the upper & lower backpack basket walls.
        return catmull_rom_sample([
            (side * 0.145, 0.220, 1.075),
            (side * 0.148, 0.145, 1.152),
            (side * 0.148, 0.005, 1.168),
            (side * 0.145, -0.165, 1.115),
            (side * 0.142, -0.238, 0.995),
            (side * 0.145, -0.236, 0.885),
            (side * 0.185, -0.190, 0.842),
            (side * 0.228, -0.055, 0.840),
            (side * 0.220, 0.115, 0.838),
            (side * 0.130, 0.235, 0.815),
        ], samples_per_seg=2)

    torso_parts = [
        # Inner core prevents any gap between deep horizontal baffles
        make_beveled_cylinder(
            "Torso_Core", 0.182, 0.42, (0.0, 0.0, 0.90), col, mat_jacket,
            radius_top=0.160, segments=12, bevel=0.020, bevel_segments=1,
        ),
        # 3 plush horizontal puffer baffles (bottom, mid, chest)
        make_sphere_sculpt(
            "Jacket_Baffle_1", 0.236, (0.0, 0.0, 0.775), col, mat_jacket,
            scale=(1.12, 0.98, 0.42), segments=16, ring_count=8,
        ),
        make_sphere_sculpt(
            "Jacket_Baffle_2", 0.232, (0.0, 0.0, 0.915), col, mat_jacket,
            scale=(1.10, 0.96, 0.42), segments=16, ring_count=8,
        ),
        make_sphere_sculpt(
            "Jacket_Baffle_3", 0.214, (0.0, 0.0, 1.050), col, mat_jacket,
            scale=(1.08, 0.94, 0.42), segments=16, ring_count=8,
        ),
        # Softened rolled torus collar hugging enlarged head/neck
        _make_torus_ring(
            "Jacket_Collar", 0.152, 0.044, (0.0, -0.005, 1.150), col, mat_jacket,
            major_segs=16, minor_segs=8, scale_xy=(1.05, 1.0),
        ),
        # Leather backpack straps wrapping cleanly outside puffer baffles
        make_swept_tube(
            "ChestStrap_L", _strap_pts(-1.0), 0.015, col, mat_strap, segments=7,
        ),
        make_swept_tube(
            "ChestStrap_R", _strap_pts(1.0), 0.015, col, mat_strap, segments=7,
        ),
    ]

    # 3. Head: enlarged (~1.07x) rounded peach face, 2 dot eyes, red knit beanie + ribbed cuff + pom-pom
    head_parts = [
        make_sphere_sculpt(
            "Head_Skin", 0.184, (0.0, -0.005, 1.325), col, mat_skin,
            scale=(1.05, 1.01, 0.99), segments=18, ring_count=10,
        ),
        # ONLY 2 tiny dark dot eyes (forward is -Y)
        make_sphere_sculpt(
            "Eye_L", 0.018, (-0.060, -0.183, 1.322), col, mat_eye,
            scale=(1.0, 0.65, 1.15), segments=8, ring_count=5,
        ),
        make_sphere_sculpt(
            "Eye_R", 0.018, (0.060, -0.183, 1.322), col, mat_eye,
            scale=(1.0, 0.65, 1.15), segments=8, ring_count=5,
        ),
        # Red knit beanie dome tilted slightly back (scaled cleanly for enlarged head)
        make_sphere_sculpt(
            "Beanie_Dome", 0.192, (0.0, 0.012, 1.412), col, mat_red,
            scale=(1.05, 1.02, 0.88), segments=16, ring_count=8,
            rotation=(math.radians(-10.0), 0.0, 0.0),
        ),
        # Cozy ribbed knit beanie cuff (~18 vertical sinusoidal ribs)
        _make_ribbed_beanie_cuff(
            "Beanie_Cuff", 0.188, 0.045, (0.0, 0.005, 1.402), col, mat_red,
            ribs=18, rib_amp=0.0065, major_segs=36, minor_segs=6,
            scale_xy=(1.05, 1.02), rotation_x=math.radians(-10.0),
        ),
        # Fluffy red pom-pom
        make_sphere_sculpt(
            "Beanie_PomPom", 0.060, (0.0, 0.038, 1.588), col, mat_red,
            segments=10, ring_count=6,
        ),
    ]

    # 4. Arms: chunky puffer sleeves + rounded red mittens
    def _build_arm(side: float, tag: str) -> list[bpy.types.Object]:
        pts = catmull_rom_sample([
            (side * 0.22, 0.0, 1.06),
            (side * 0.275, -0.02, 0.945),
            (side * 0.285, -0.055, 0.815),
        ], samples_per_seg=2)
        return [
            make_sphere_sculpt(
                f"{tag}_Shoulder", 0.078, (side * 0.23, 0.0, 1.055), col, mat_jacket,
                scale=(1.0, 0.98, 1.02), segments=10, ring_count=6,
            ),
            make_swept_tube(
                f"{tag}_Sleeve", pts, [0.074, 0.072, 0.060], col, mat_jacket,
                segments=10, smooth=True,
            ),
            make_sphere_sculpt(
                f"{tag}_MittenCuff", 0.062, (side * 0.285, -0.055, 0.815), col, mat_red,
                scale=(1.0, 0.96, 0.56), segments=10, ring_count=5,
            ),
            make_sphere_sculpt(
                f"{tag}_Mitten", 0.062, (side * 0.288, -0.070, 0.742), col, mat_red,
                scale=(0.94, 0.98, 1.18), segments=10, ring_count=6,
            ),
            make_sphere_sculpt(
                f"{tag}_Thumb", 0.026, (side * 0.246, -0.095, 0.758), col, mat_red,
                scale=(0.95, 1.0, 1.25), segments=8, ring_count=5,
            ),
        ]

    arm_l_parts = _build_arm(-1.0, "Arm_L")
    arm_r_parts = _build_arm(1.0, "Arm_R")

    # 5. Legs: thin dark charcoal string-legs + chunky rounded brown boots with scalloped beige fur cuffs
    def _build_leg(side: float, tag: str) -> list[bpy.types.Object]:
        sx = side * 0.125
        objs = [
            make_beveled_cylinder(
                f"{tag}_StringLeg", 0.036, 0.365, (sx, 0.0, 0.395), col, mat_leg,
                radius_top=0.042, segments=10, bevel=0.008, bevel_segments=1,
            ),
        ]
        objs.extend(_make_chubby_boot(tag, sx, col, mat_boot, mat_fur))
        return objs

    leg_l_parts = _build_leg(-1.0, "Leg_L")
    leg_r_parts = _build_leg(1.0, "Leg_R")

    # 6. Backpack: woven stave/band basket with leather straps & 4 puffy snowballs peeking over rim
    pack_prof = [
        (0.115, 0.74),
        (0.132, 0.77),
        (0.146, 0.84),
        (0.155, 0.91),
        (0.163, 0.99),
        (0.170, 1.07),
        (0.178, 1.12),
    ]
    pack_parts = [
        _make_woven_basket(
            "Backpack_Basket", pack_prof, (0.0, 0.295, 0.0), col, mat_pack,
            segments=24, scale_xy=(1.18, 0.80),
        ),
        _make_torus_ring(
            "Backpack_Rim", 0.174, 0.022, (0.0, 0.295, 1.120), col, mat_strap,
            major_segs=16, minor_segs=6, scale_xy=(1.18, 0.80),
        ),
        # Decorative horizontal woven leather band
        _make_torus_ring(
            "Backpack_Band", 0.158, 0.015, (0.0, 0.295, 0.935), col, mat_strap,
            major_segs=16, minor_segs=6, scale_xy=(1.18, 0.80),
        ),
        # 4 puffy white snowballs peeking cheerfully over the rim
        make_sphere_sculpt(
            "Snowball_1", 0.088, (-0.082, 0.275, 1.155), col, mat_snow,
            scale=(1.04, 0.98, 0.92), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Snowball_2", 0.092, (0.078, 0.285, 1.162), col, mat_snow,
            scale=(1.02, 1.00, 0.95), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Snowball_3", 0.084, (0.004, 0.340, 1.195), col, mat_snow,
            scale=(1.05, 0.95, 0.90), segments=10, ring_count=6,
        ),
        make_sphere_sculpt(
            "Snowball_4", 0.076, (-0.012, 0.242, 1.198), col, mat_snow,
            scale=(1.00, 1.02, 0.88), segments=10, ring_count=6,
        ),
    ]

    # Build exact 8 rigid pivoted parts
    pelvis_obj = make_pivoted_part(pelvis_parts, "Pelvis", pelvis_pv)
    torso_obj = make_pivoted_part(torso_parts, "Torso", torso_pv, pelvis_obj, pelvis_pv)
    head_obj = make_pivoted_part(head_parts, "Head", head_pv, torso_obj, torso_pv)
    arm_l_obj = make_pivoted_part(arm_l_parts, "Arm_L", arm_l_pv, torso_obj, torso_pv)
    arm_r_obj = make_pivoted_part(arm_r_parts, "Arm_R", arm_r_pv, torso_obj, torso_pv)
    pack_obj = make_pivoted_part(pack_parts, "Backpack", pack_pv, torso_obj, torso_pv)
    leg_l_obj = make_pivoted_part(leg_l_parts, "Leg_L", leg_l_pv, pelvis_obj, pelvis_pv)
    leg_r_obj = make_pivoted_part(leg_r_parts, "Leg_R", leg_r_pv, pelvis_obj, pelvis_pv)

    # Guarantee exact grounding at Z=0
    bpy.context.view_layer.update()
    all_parts = [pelvis_obj, torso_obj, head_obj, arm_l_obj, arm_r_obj, pack_obj, leg_l_obj, leg_r_obj]
    min_z = min((o.matrix_world @ Vector(c)).z for o in all_parts for c in o.bound_box)
    pelvis_obj.location.z -= min_z
    bpy.context.view_layer.update()

    out_dir = Path(__file__).resolve().parent / "out"
    finalize_and_export(out_dir, "player_cleaner.glb", save_blend=True, export_apply=True)


if __name__ == "__main__":
    build()
