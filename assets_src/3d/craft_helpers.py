"""Shared matte-clay / vinyl-toy procedural modeling helpers for Snow Cleaners (Blender 5.3.1).

Provides exact sRGB-to-linear color conversion, soft rounded BMesh primitives,
pillowy snow-cap sculpting, rigid-part pivoting, and backwards-compatible
helpers for all hero and environment asset build scripts.
"""
from __future__ import annotations

import math
from pathlib import Path
from typing import Sequence

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


# ---------------------------------------------------------------------------
# Color & Matte-Clay PBR Materials
# ---------------------------------------------------------------------------
def _srgb_channel_to_linear(c_u8: int) -> float:
    c = max(0.0, min(1.0, c_u8 / 255.0))
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def srgb(hex_str: str) -> tuple[float, float, float]:
    """Convert '#RRGGBB' (or 'RRGGBB' / '#RGB') sRGB hex to Blender linear RGB."""
    h = hex_str.strip().lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    if len(h) != 6:
        raise ValueError(f"Expected 6-digit hex color, got {hex_str!r}")
    r = _srgb_channel_to_linear(int(h[0:2], 16))
    g = _srgb_channel_to_linear(int(h[2:4], 16))
    b = _srgb_channel_to_linear(int(h[4:6], 16))
    return (r, g, b)


def make_pbr_material(
    name: str,
    color: tuple[float, float, float],
    *,
    metallic: float = 0.0,
    roughness: float = 0.78,
    coat_weight: float = 0.0,
    coat_roughness: float = 0.25,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    specular_ior: float = 0.35,
) -> bpy.types.Material:
    """Create or update a matte-clay / vinyl-toy Principled BSDF material."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def assign_material(obj: bpy.types.Object, mat: bpy.types.Material) -> None:
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def set_smooth(obj: bpy.types.Object, auto_angle_deg: float | None = None) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = True


def set_flat(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = False


def finalize_bmesh(
    name: str,
    bm: bmesh.types.BMesh,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    smooth: bool = True,
    bevel_width: float = 0.0,
    bevel_segments: int = 2,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel_width > 0.0 and len(bm.edges) > 0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel_width,
            segments=bevel_segments,
            affect="EDGES",
            clamp_overlap=True,
        )
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    uv_layer = bm.loops.layers.uv.verify()
    raw_uvs = []
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x, co.y
            elif ax >= ay and ax >= az:
                u, v = co.y, co.z
            else:
                u, v = co.x, co.z
            raw_uvs.append((loop, u, v))
    if raw_uvs:
        min_u = min(item[1] for item in raw_uvs)
        max_u = max(item[1] for item in raw_uvs)
        min_v = min(item[2] for item in raw_uvs)
        max_v = max(item[2] for item in raw_uvs)
        span = max(max_u - min_u, max_v - min_v, 1e-4)
        for loop, u, v in raw_uvs:
            loop[uv_layer].uv = (
                0.05 + 0.90 * ((u - min_u) / span),
                0.05 + 0.90 * ((v - min_v) / span),
            )

    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    col.objects.link(obj)
    assign_material(obj, mat)
    if smooth:
        set_smooth(obj)
    else:
        set_flat(obj)
    return obj


# ---------------------------------------------------------------------------
# Soft Rounded Vinyl-Toy BMesh Primitives
# ---------------------------------------------------------------------------
def make_beveled_box(
    name: str,
    size: tuple[float, float, float],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    bevel: float = 0.018,
    segments: int = 3,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    taper_top: tuple[float, float] = (1.0, 1.0),
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    tx, ty = taper_top
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
        if v.co.z > 0.0:
            v.co.x *= tx
            v.co.y *= ty
    if bevel > 0.0:
        max_b = min(sx, sy, sz) * 0.44
        b_w = min(bevel, max_b)
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=b_w,
            segments=segments,
            affect="EDGES",
            clamp_overlap=True,
        )
    rot_m = Euler(rotation, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_beveled_cylinder(
    name: str,
    radius: float,
    depth: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    radius_top: float | None = None,
    segments: int = 20,
    bevel: float = 0.010,
    bevel_segments: int = 2,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    smooth: bool = True,
) -> bpy.types.Object:
    r2 = radius if radius_top is None else radius_top
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius,
        radius2=r2,
        depth=depth,
    )
    if bevel > 0.0:
        cap_edges = [
            e for e in bm.edges
            if len(e.link_faces) == 2
            and abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4
        ]
        if cap_edges:
            bmesh.ops.bevel(
                bm,
                geom=cap_edges,
                offset=min(bevel, depth * 0.38, min(radius, r2) * 0.45),
                segments=bevel_segments,
                affect="EDGES",
                clamp_overlap=True,
            )
    rot_m = Euler(rotation, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_swept_tube(
    name: str,
    points: Sequence[tuple[float, float, float]],
    radii: float | Sequence[float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 14,
    cap_ends: bool = True,
    closed_loop: bool = False,
    smooth: bool = True,
) -> bpy.types.Object:
    pts = [Vector(p) for p in points]
    n = len(pts)
    assert n >= 2
    if isinstance(radii, (int, float)):
        r_list = [float(radii)] * n
    else:
        raw_r = [float(r) for r in radii]
        if len(raw_r) == 0:
            raise ValueError("make_swept_tube requires at least one radius")
        elif len(raw_r) == 1:
            r_list = raw_r * n
        elif len(raw_r) == n:
            r_list = raw_r
        else:
            m = len(raw_r) - 1
            r_list = []
            for i in range(n):
                u = (i / (n - 1)) * m
                j = min(int(u), m - 1)
                frac = u - j
                r_list.append(raw_r[j] * (1.0 - frac) + raw_r[j + 1] * frac)
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []

    prev_normal: Vector | None = None
    for i, p in enumerate(pts):
        if closed_loop:
            t = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        elif i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        if t.length < 1e-6:
            t = Vector((0.0, 0.0, 1.0))

        if prev_normal is None:
            ref = Vector((1.0, 0.0, 0.0)) if abs(t.x) < 0.85 else Vector((0.0, 1.0, 0.0))
            n_vec = t.cross(ref).normalized()
        else:
            n_vec = prev_normal - t * prev_normal.dot(t)
            if n_vec.length < 1e-6:
                ref = Vector((1.0, 0.0, 0.0)) if abs(t.x) < 0.85 else Vector((0.0, 1.0, 0.0))
                n_vec = t.cross(ref)
            n_vec.normalize()
        b_vec = t.cross(n_vec).normalized()
        prev_normal = n_vec

        r = r_list[i]
        ring: list[bmesh.types.BMVert] = []
        for s in range(segments):
            ang = 2.0 * math.pi * s / segments
            offset = (n_vec * math.cos(ang) + b_vec * math.sin(ang)) * r
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    ring_count = n if closed_loop else n - 1
    for i in range(ring_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % n]
        for s in range(segments):
            s_next = (s + 1) % segments
            bm.faces.new((r0[s], r0[s_next], r1[s_next], r1[s]))

    if cap_ends and not closed_loop:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])

    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_lathe_profile(
    name: str,
    profile_rz: Sequence[tuple[float, float]],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    segments: int = 20,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale_xy: tuple[float, float] = (1.0, 1.0),
    cap_bottom: bool = True,
    cap_top: bool = True,
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    sx, sy = scale_xy
    for r, z in profile_rz:
        r_clamped = max(0.001, float(r))
        ring = []
        for s in range(segments):
            ang = 2.0 * math.pi * s / segments
            ring.append(
                bm.verts.new(
                    Vector((math.cos(ang) * r_clamped * sx, math.sin(ang) * r_clamped * sy, z))
                )
            )
        rings.append(ring)

    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for s in range(segments):
            sn = (s + 1) % segments
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_bottom:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top:
        bm.faces.new(rings[-1])

    rot_m = Euler(rotation, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_extruded_profile_x(
    name: str,
    profile_yz: Sequence[tuple[float, float]],
    width_x: float,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    center_x: float = 0.0,
    bevel: float = 0.0,
    bevel_segments: int = 2,
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    x0 = center_x - width_x * 0.5
    x1 = center_x + width_x * 0.5
    v_left = [bm.verts.new(Vector((x0, y, z))) for y, z in profile_yz]
    v_right = [bm.verts.new(Vector((x1, y, z))) for y, z in profile_yz]
    n = len(profile_yz)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((v_left[i], v_left[j], v_right[j], v_right[i]))
    bm.faces.new(list(reversed(v_left)))
    bm.faces.new(v_right)
    return finalize_bmesh(
        name, bm, col, mat, smooth=smooth, bevel_width=bevel, bevel_segments=bevel_segments
    )


def make_sphere_sculpt(
    name: str,
    radius: float,
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    segments: int = 20,
    ring_count: int = 12,
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=ring_count, radius=radius)
    sx, sy, sz = scale
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    rot_m = Euler(rotation, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


def make_snow_pillow(
    name: str,
    size: tuple[float, float, float],
    location: tuple[float, float, float],
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    *,
    overhang: float = 0.025,
    droop: float = 0.022,
    wave_amp: float = 0.012,
    wave_freq: float = 3.0,
    segments: int = 20,
    ring_count: int = 10,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    smooth: bool = True,
) -> bpy.types.Object:
    """Sculpt a plush pillowy snow cap with gentle overhanging scalloped edges.

    size = (width_x, depth_y, height_z). Bottom sits slightly tucked around
    location.z - height_z * 0.35 while edges gently bulge and droop outward.
    """
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=ring_count, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        ang = math.atan2(y, x)
        r_xy = math.hypot(x, y)
        # Soft pillow profile: rounded superellipsoid-like dome on top, flatter underside
        scallop = 1.0 + wave_amp * math.sin(ang * wave_freq + 0.6)
        radial_boost = 1.0 + (overhang / max(min(sx, sy) * 0.5, 0.05)) * (r_xy ** 1.4) * scallop
        nx = x * (sx * 0.5) * radial_boost
        ny = y * (sy * 0.5) * radial_boost
        if z >= 0.0:
            # Plush softly domed top
            nz = (z ** 0.72) * sz * 0.72
            nz += wave_amp * 0.35 * math.cos(ang * (wave_freq + 1.0)) * (r_xy ** 1.5)
        else:
            # Tucked underside with gentle edge droop
            nz = z * sz * 0.28 - droop * (r_xy ** 1.8) * (0.65 + 0.35 * math.sin(ang * wave_freq))
        v.co = Vector((nx, ny, nz))

    rot_m = Euler(rotation, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(location))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    return finalize_bmesh(name, bm, col, mat, smooth=smooth)


# ---------------------------------------------------------------------------
# Rigid-Part Pivoting & Export Helpers
# ---------------------------------------------------------------------------
def make_pivoted_part(
    parts_list: Sequence[bpy.types.Object],
    name: str,
    pivot_world: tuple[float, float, float],
    parent_obj: bpy.types.Object | None = None,
    parent_pivot: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    """Join parts into one mesh whose object origin sits at exact pivot_world."""
    obj = join_mesh_objects(parts_list, name)
    triangulate_ngons(obj)
    pv = Vector(pivot_world)
    for v in obj.data.vertices:
        v.co -= pv
    obj.data.update()
    if parent_obj is not None:
        obj.parent = parent_obj
        pp = Vector(parent_pivot)
        obj.location = (pv.x - pp.x, pv.y - pp.y, pv.z - pp.z)
    else:
        obj.location = (pv.x, pv.y, pv.z)
    return obj


def finalize_and_export(
    out_dir: str | Path,
    glb_name: str,
    *,
    save_blend: bool = True,
    export_apply: bool = True,
) -> Path:
    """Export the current scene as a Y-up GLB (and optionally asset.blend)."""
    out_path = Path(out_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    glb_path = out_path / glb_name
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        use_selection=True,
        export_apply=export_apply,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_yup=True,
    )
    if save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(out_path / "asset.blend"))
    return glb_path


# ---------------------------------------------------------------------------
# Armature + Multi-Clip NLA Animation Helpers (Backwards Compatibility)
# ---------------------------------------------------------------------------
def create_armature(
    name: str,
    bones_def: Sequence[tuple[str, tuple[float, float, float], tuple[float, float, float], str | None]],
    col: bpy.types.Collection,
) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new(name)
    arm_obj = bpy.data.objects.new(name, arm_data)
    col.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    created: dict[str, bpy.types.EditBone] = {}
    for b_name, head, tail, parent_name in bones_def:
        eb = edit_bones.new(b_name)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        created[b_name] = eb
    for b_name, _, _, parent_name in bones_def:
        if parent_name and parent_name in created:
            created[b_name].parent = created[parent_name]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def bind_meshes_to_bone(
    arm_obj: bpy.types.Object,
    bone_groups: dict[str, Sequence[bpy.types.Object]],
    merged_name: str,
) -> bpy.types.Object:
    all_objs: list[bpy.types.Object] = []
    for bone_name, objs in bone_groups.items():
        for obj in objs:
            vg = obj.vertex_groups.get(bone_name) or obj.vertex_groups.new(name=bone_name)
            vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
            all_objs.append(obj)

    merged = join_mesh_objects(all_objs, merged_name)
    merged.parent = arm_obj
    mod = merged.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return merged


def push_pose_action_to_nla(
    arm_obj: bpy.types.Object,
    clip_name: str,
    frame_end: int,
    keyframes: dict[str, list[tuple[int, tuple[float, float, float] | None, tuple[float, float, float] | None, tuple[float, float, float] | None]]],
) -> bpy.types.Action:
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    action = bpy.data.actions.new(name=clip_name)
    arm_obj.animation_data.action = action

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    for bone_name, keys in keyframes.items():
        pb = arm_obj.pose.bones.get(bone_name)
        if pb is None:
            continue
        pb.rotation_mode = "XYZ"
        for frame, loc, rot_deg, scl in keys:
            if loc is not None:
                pb.location = Vector(loc)
                pb.keyframe_insert(data_path="location", frame=frame)
            if rot_deg is not None:
                pb.rotation_euler = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ")
                pb.keyframe_insert(data_path="rotation_euler", frame=frame)
            if scl is not None:
                pb.scale = Vector(scl)
                pb.keyframe_insert(data_path="scale", frame=frame)

    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, 1, action)
    strip.frame_end = frame_end
    arm_obj.animation_data.action = None
    return action


def export_animated_glb(filepath: str | Path) -> None:
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_skins=True,
        export_def_bones=False,
        export_materials="EXPORT",
    )


def catmull_rom_sample(
    points: Sequence[tuple[float, float, float]],
    samples_per_seg: int = 4,
) -> list[tuple[float, float, float]]:
    pts = [Vector(p) for p in points]
    n = len(pts)
    if n < 2:
        return [tuple(p) for p in pts]
    out: list[tuple[float, float, float]] = []
    for i in range(n - 1):
        p0 = pts[max(0, i - 1)]
        p1 = pts[i]
        p2 = pts[i + 1]
        p3 = pts[min(n - 1, i + 2)]
        steps = samples_per_seg if i < n - 2 else samples_per_seg + 1
        for k in range(steps):
            t = k / samples_per_seg
            t2 = t * t
            t3 = t2 * t
            v = 0.5 * (
                (2.0 * p1)
                + (-p0 + p2) * t
                + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
            )
            out.append((v.x, v.y, v.z))
    return out


def triangulate_ngons(obj: bpy.types.Object) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
        bm.to_mesh(obj.data)
        obj.data.update()
    bm.free()


def join_mesh_objects(objs: Sequence[bpy.types.Object], name: str) -> bpy.types.Object:
    valid = [o for o in objs if o is not None and o.type == "MESH"]
    assert valid, "No mesh objects to join"
    bpy.ops.object.select_all(action="DESELECT")
    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    if len(valid) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    triangulate_ngons(joined)
    return joined


def ground_bottom_center(
    objs: Sequence[bpy.types.Object],
    center_xy: bool = True,
) -> tuple[float, float, float]:
    min_x = min_y = min_z = float("inf")
    max_x = max_y = float("-inf")
    for obj in objs:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            w = mw @ v.co
            if w.x < min_x:
                min_x = w.x
            if w.x > max_x:
                max_x = w.x
            if w.y < min_y:
                min_y = w.y
            if w.y > max_y:
                max_y = w.y
            if w.z < min_z:
                min_z = w.z
    dx = -0.5 * (min_x + max_x) if center_xy else 0.0
    dy = -0.5 * (min_y + max_y) if center_xy else 0.0
    dz = -min_z
    for obj in objs:
        obj.location.x += dx
        obj.location.y += dy
        obj.location.z += dz
    return (dx, dy, dz)
