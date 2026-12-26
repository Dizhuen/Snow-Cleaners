#!/usr/bin/env python3
"""Phase 3: Full 224x224 m Stylized World Assembly & Environmental Storytelling.

Replaces every Phase 1 greybox proxy with the 18 stylized Phase 2 kit assets
(via Linked Duplicates for mobile efficiency) and adds rich environmental
storytelling:
  - Wind-blown snowdrifts along wall/fence junctions
  - Icicle clusters under roof eaves and porch awnings
  - Catenary sagging overhead power wires between utility poles
  - Cleared wheel ruts / tire tracks on driveways & alleys
  - Firewood racks (woodsheds), mailboxes, street signs, glowing heating hatches, bushes
  - Real imported gameplay hero GLBs (player, snowblower, helper bot, unload hearth)

Saves out/phase3_world.blend (reused directly in Phase 4 Lookdev & Phase 5 Export)
and renders 5 EEVEE previews:
  1. phase3_cam_d0_hub.png     (Game Cam: D0 Cozy Courtyard Hub)
  2. phase3_cam_d3_fair.png    (Game Cam: D3 Town Hall Square & Winter Fair)
  3. phase3_cam_d5_depot.png   (Game Cam: D5 Municipal Snow-Plow Depot)
  4. phase3_cam_d4_chalets.png (Game Cam: D4 Alpine Chalet Hillside)
  5. phase3_overview_iso.png   (Full 224x224 m Isometric Overview)
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import asset_kit  # noqa: E402

REPO_ROOT = Path("/working_dir/c_26ffec2936dcdb1e/Snow-Cleaners")
MODELS_DIR = REPO_ROOT / "godot" / "assets" / "models"
OUT_DIR = Path("/working_dir/c_26ffec2936dcdb1e/artifacts/file_generation/ttl=63d/output")
WORK_DIR = SCRIPT_DIR / "out"
OUT_DIR.mkdir(parents=True, exist_ok=True)
WORK_DIR.mkdir(parents=True, exist_ok=True)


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


def terrain_height(x: float, y: float) -> float:
    """Deterministic 224x224 m (+ 340x340 m alpine border) heightfield."""
    z = 0.0
    # D7 Observatory Ridge (North-West)
    if y > 54.0 and x < 24.0:
        ty = max(0.0, min(1.0, (y - 54.0) / 52.0))
        tx = max(0.0, min(1.0, (24.0 - x) / 48.0))
        z += 7.5 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))
    # D6 Cable Car Ridge (North-East)
    if y > 58.0 and x > 14.0:
        ty = max(0.0, min(1.0, (y - 58.0) / 54.0))
        tx = max(0.0, min(1.0, (x - 14.0) / 40.0))
        z += 6.0 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))
    # D4 Alpine Chalet Hillside (East)
    if x > 48.0 and -58.0 < y < 62.0:
        tx = max(0.0, min(1.0, (x - 48.0) / 46.0))
        z += 3.2 * (tx * tx * (3.0 - 2.0 * tx))
    # D2 Frozen Pond depression (West Park)
    dp = math.hypot((x + 38.0) / 13.0, (y - 6.0) / 17.0)
    if dp < 1.0:
        z -= 0.35 * (1.0 - dp * dp)
    elif -70.0 < x < -14.0 and -42.0 < y < 52.0:
        z += 0.32 * max(0.0, math.sin(x * 0.09) * math.cos(y * 0.08))
    # D8 Western Pine Forest
    if x < -68.0 and -48.0 < y < 58.0:
        tx = max(0.0, min(1.0, (-68.0 - x) / 36.0))
        z += 2.0 * tx + 0.55 * math.sin(x * 0.07) * math.cos(y * 0.09) * tx
    # Outer alpine framing rim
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


def build_icicle_cluster_mesh(mats: dict[str, bpy.types.Material]) -> bpy.types.Mesh:
    """Reusable stylized icicle strip (2.2 m wide) to hang beneath eaves & porch awnings."""
    rng = random.Random(71)
    parts = []
    for i in range(9):
        ix = -0.95 + i * 0.24 + rng.uniform(-0.03, 0.03)
        ilen = rng.uniform(0.22, 0.56)
        irad = rng.uniform(0.028, 0.048)
        parts.append((asset_kit._cyl(0.005, irad, ilen, (ix, 0.0, -ilen * 0.5), segs=6), mats["ice"], True))
    return asset_kit._merge_parts("Kit_Icicle_Strip", parts)


def build_catenary_wires(
    name: str,
    pole_pairs: list[tuple[tuple[float, float], tuple[float, float]]],
    mat_wire: bpy.types.Material,
    col: bpy.types.Collection,
    wire_height: float = 4.82,
    sag: float = 0.65,
) -> bpy.types.Object:
    """Build all sagging catenary power wires between utility pole pairs into one batched mesh."""
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    segs = 10
    radius = 0.032
    offsets = [-0.56, 0.56]  # Left & right insulator wires

    for p0_xy, p1_xy in pole_pairs:
        v0 = Vector((p0_xy[0], p0_xy[1], terrain_height(p0_xy[0], p0_xy[1]) + wire_height))
        v1 = Vector((p1_xy[0], p1_xy[1], terrain_height(p1_xy[0], p1_xy[1]) + wire_height))
        fwd = (v1 - v0)
        horiz = Vector((fwd.x, fwd.y, 0.0))
        if horiz.length < 0.1:
            continue
        perp = Vector((-horiz.y, horiz.x, 0.0)).normalized()

        for off in offsets:
            pts = []
            for s in range(segs + 1):
                t = s / segs
                p = v0.lerp(v1, t) + perp * off
                # Parabolic catenary sag
                p.z -= 4.0 * sag * t * (1.0 - t)
                pts.append(p)
            # Extrude thin 4-sided cable along polyline
            prev_ring = None
            for i, pt in enumerate(pts):
                d = (pts[min(i + 1, segs)] - pts[max(i - 1, 0)]).normalized()
                up = Vector((0, 0, 1))
                side = d.cross(up)
                if side.length < 0.01:
                    side = Vector((1, 0, 0))
                side.normalize()
                up2 = side.cross(d).normalized()
                ring = [
                    bm.verts.new(pt + side * radius),
                    bm.verts.new(pt + up2 * radius),
                    bm.verts.new(pt - side * radius),
                    bm.verts.new(pt - up2 * radius),
                ]
                if prev_ring is not None:
                    for k in range(4):
                        kn = (k + 1) % 4
                        bm.faces.new([prev_ring[k], prev_ring[kn], ring[kn], ring[k]])
                prev_ring = ring

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat_wire)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)
    return obj


def create_road_ribbon(
    name: str,
    p0: tuple[float, float],
    p1: tuple[float, float],
    width: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    segs: int = 12,
    z_lift: float = 0.015,
    with_tire_ruts: bool = False,
    mat_rut: bpy.types.Material | None = None,
) -> bpy.types.Object:
    v0 = Vector((p0[0], p0[1]))
    v1 = Vector((p1[0], p1[1]))
    d = (v1 - v0).normalized()
    perp = Vector((-d.y, d.x))

    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    prev_l = prev_r = None
    for i in range(segs + 1):
        t = i / segs
        c = v0.lerp(v1, t)
        pl = c - perp * (width * 0.5)
        pr = c + perp * (width * 0.5)
        vl = bm.verts.new((pl.x, pl.y, terrain_height(pl.x, pl.y) + z_lift))
        vr = bm.verts.new((pr.x, pr.y, terrain_height(pr.x, pr.y) + z_lift))
        if prev_l is not None:
            bm.faces.new([prev_l, prev_r, vr, vl])
        prev_l, prev_r = vl, vr
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    link_obj(obj, col)

    # Optional subtle dark wheel ruts / tire tracks on cleared snow paths!
    if with_tire_ruts and mat_rut is not None:
        for side_s in (-0.30, 0.30):
            create_road_ribbon(
                f"{name}_rut_{'L' if side_s < 0 else 'R'}",
                (p0[0] + perp.x * width * side_s, p0[1] + perp.y * width * side_s),
                (p1[0] + perp.x * width * side_s, p1[1] + perp.y * width * side_s),
                0.28,
                mat_rut,
                col,
                segs=segs,
                z_lift=z_lift + 0.008,
                with_tire_ruts=False,
            )
    return obj


def place_modular_fence_line(
    prefix: str,
    p0: tuple[float, float],
    p1: tuple[float, float],
    seg_mesh: bpy.types.Mesh,
    col: bpy.types.Collection,
    seg_len: float = 2.0,
) -> None:
    """Tile modular 2m fence/wall segments along a straight line cleanly grounded to terrain."""
    v0 = Vector((p0[0], p0[1]))
    v1 = Vector((p1[0], p1[1]))
    diff = v1 - v0
    dist = diff.length
    n = max(1, int(round(dist / seg_len)))
    angle = math.degrees(math.atan2(diff.y, diff.x))
    scale_x = (dist / n) / seg_len
    for i in range(n):
        t = (i + 0.5) / n
        c = v0.lerp(v1, t)
        place_inst(f"{prefix}_{i:02d}", seg_mesh, (c.x, c.y, terrain_height(c.x, c.y)), col, (0, 0, angle), (scale_x, 1.0, 1.0))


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


def build_world() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = asset_kit.create_palette()
    # Slightly darker wet tire-rut material
    mats["tire_rut"] = asset_kit.make_mat("Mat_TireRut", "#39414D", roughness=0.68)
    # Boost warm window/lantern & furnace emissions so they glow richly under AgX daylight
    for m_key, hex_c, strength in [
        ("glow_warm", "#FFC857", 4.2),
        ("glow_orange", "#FF7B24", 4.8),
    ]:
        if m_key in mats and mats[m_key].use_nodes:
            bsdf = mats[m_key].node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = asset_kit.srgb_to_linear(hex_c)
                if "Emission Color" in bsdf.inputs:
                    bsdf.inputs["Emission Color"].default_value = asset_kit.srgb_to_linear(hex_c)
                if "Emission Strength" in bsdf.inputs:
                    bsdf.inputs["Emission Strength"].default_value = strength

    kit = asset_kit.build_all_kit_assets(mats)
    # Additional specialized variants built from the same kit functions
    kit["townhouse_d0_north"] = asset_kit.build_townhouse_main(mats, w=11.2, d=5.2, h=6.4, with_porch=True, skip_left_win=True)
    kit["townhouse_d0_wing"] = asset_kit.build_townhouse_main(mats, w=5.2, d=7.6, h=6.1, with_porch=False, skip_left_win=False)
    kit["townhouse_wide"] = asset_kit.build_townhouse_main(mats, w=11.8, d=5.6, h=6.6, with_porch=False)
    kit["townhall_grand"] = asset_kit.build_townhouse_main(mats, w=17.5, d=7.8, h=8.8, with_porch=True)
    kit["icicle_strip"] = build_icicle_cluster_mesh(mats)

    col_terrain = get_col("01_Terrain_Roads")
    col_arch = get_col("02_Architecture_10Districts")
    col_props = get_col("03_Props_Fences_Vehicles")
    col_story = get_col("04_Environmental_Storytelling")
    col_nature = get_col("05_Nature_Drifts")
    col_heroes = get_col("06_Gameplay_Heroes")
    col_cam = get_col("07_Cameras_Lights")

    # 1. Terrain Heightfield (340 x 340 m)
    t_mesh = bpy.data.meshes.new("World_Terrain_340m")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=120, y_segments=120, size=170.0)
    for v in bm.verts:
        v.co.y += 16.0
        v.co.z = terrain_height(v.co.x, v.co.y)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(t_mesh)
    bm.free()
    t_mesh.materials.append(mats["snow"])
    for p in t_mesh.polygons:
        p.use_smooth = True
    link_obj(bpy.data.objects.new("World_Terrain", t_mesh), col_terrain)

    # 2. Road Network + Tire Ruts (kolei!)
    roads = [
        ("Road_D0_Track", (-0.9, -2.5), (3.8, -0.9), 2.0, mats["asphalt"], 6, True),
        ("Road_D0b_Alley", (10.0, -2.0), (54.0, -2.0), 4.6, mats["asphalt"], 10, True),
        ("Road_NS_Main_E", (10.5, -72.0), (10.5, 68.0), 5.4, mats["asphalt"], 22, True),
        ("Road_NS_West", (-12.5, -72.0), (-12.5, 58.0), 4.6, mats["asphalt"], 20, False),
        ("Road_D1_Upper", (-68.0, -14.0), (58.0, -14.0), 5.2, mats["cobble"], 20, False),
        ("Road_D1_Lower", (-76.0, -38.0), (62.0, -38.0), 5.0, mats["cobble"], 20, False),
        ("Road_D5_Arterial", (-88.0, -68.0), (54.0, -68.0), 6.2, mats["asphalt"], 22, True),
        ("Road_D3_Cross", (-14.0, 22.0), (56.0, 22.0), 5.2, mats["cobble"], 14, False),
        ("Road_D3_North", (-46.0, 52.0), (68.0, 52.0), 5.0, mats["asphalt"], 20, False),
        ("Road_D4_ChaletLane", (68.0, -52.0), (68.0, 62.0), 4.8, mats["asphalt"], 18, True),
        ("Road_D4_UpperLoop", (68.0, 32.0), (96.0, 32.0), 4.4, mats["asphalt"], 8, True),
        ("Road_D2_ParkN", (-64.0, 28.0), (-12.5, 28.0), 4.0, mats["asphalt"], 12, False),
        ("Road_D2_ParkW", (-62.0, -38.0), (-62.0, 48.0), 4.0, mats["asphalt"], 14, False),
        ("Road_D8_Trail", (-96.0, 6.0), (-62.0, 6.0), 3.8, mats["asphalt"], 10, True),
        ("Road_D6_CableWay", (42.0, 52.0), (66.0, 96.0), 5.0, mats["asphalt"], 14, True),
        ("Road_D7_Ascent1", (-22.0, 52.0), (-58.0, 82.0), 4.8, mats["asphalt"], 14, True),
        ("Road_D7_Ascent2", (-58.0, 82.0), (-78.0, 102.0), 4.6, mats["asphalt"], 10, True),
    ]
    for rname, p0, p1, rw, rmat, rsegs, ruts in roads:
        create_road_ribbon(rname, p0, p1, rw, rmat, col_terrain, segs=rsegs, with_tire_ruts=ruts, mat_rut=mats["tire_rut"])

    # Plazas & Aprons
    for pname, sz, loc, pmat in [
        ("Plaza_D3_Fair", (28.0, 22.0, 0.06), (24.0, 34.0, 0.0), mats["cobble"]),
        ("Apron_D5_Depot", (42.0, 18.0, 0.06), (-22.0, -68.0, 0.0), mats["asphalt"]),
        ("Plaza_D6_Gondola", (26.0, 18.0, 0.06), (66.0, 92.0, terrain_height(66.0, 92.0)), mats["cobble"]),
    ]:
        bm_p = asset_kit._box(sz, (0, 0, sz[2] * 0.5), 0.0)
        pm = asset_kit._merge_parts(pname + "_m", [(bm_p, pmat, False)])
        place_inst(pname, pm, loc, col_terrain)

    # Frozen Pond (D2) + Ice Puddles (D0 south curb)
    pond_m = bpy.data.meshes.new("D2_FrozenPond_m")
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

    # 3. ARCHITECTURE ACROSS ALL 10 DISTRICTS (Linked Duplicates!)
    # D0 Hub Courtyard (Reference Match!)
    place_inst("D0_Townhouse_North", kit["townhouse_d0_north"], (-2.2, 10.6, 0.0), col_arch)
    place_inst("D0_Townhouse_WestWing", kit["townhouse_d0_wing"], (-8.8, 6.2, 0.0), col_arch)
    # Icicles hanging from D0 townhouse eaves & porch!
    place_inst("D0_Icicles_Porch", kit["icicle_strip"], (-2.2, 6.82, 2.94), col_story)
    place_inst("D0_Icicles_Eave1", kit["icicle_strip"], (1.4, 7.80, 6.32), col_story)
    place_inst("D0_Icicles_Eave2", kit["icicle_strip"], (-8.8, 2.20, 6.02), col_story)

    # D0b Lantern Alley
    for i, (bx, by, rz) in enumerate([
        (22.0, 6.5, 0.0), (35.0, 6.5, 0.0), (48.0, 6.5, 0.0),
        (24.0, -9.0, 180.0), (38.0, -9.0, 180.0),
    ]):
        mesh_b = kit["townhouse_main"] if i % 2 == 0 else kit["townhouse_wide"]
        place_inst(f"D0b_House_{i}", mesh_b, (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))

    # D1 Old Cobblestone & Bakery Row
    for i, (bx, by, rz) in enumerate([
        (-4.0, -24.5, 0.0), (22.0, -24.5, 0.0), (36.0, -24.5, 0.0), (50.0, -24.5, 0.0),
        (-24.0, -25.0, 0.0), (-42.0, -25.0, 0.0),
        (-2.0, -47.0, 180.0), (24.0, -47.0, 180.0), (40.0, -47.0, 180.0),
    ]):
        mesh_b = kit["townhouse_main"] if i % 2 == 0 else kit["townhouse_wide"]
        place_inst(f"D1_Shop_{i}", mesh_b, (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))

    # D3 Town Hall Square & Winter Fair
    place_inst("D3_TownHall", kit["townhall_grand"], (24.0, 48.0, 0.0), col_arch)
    ct_parts = [
        (asset_kit._box((4.4, 4.4, 6.2), (0, 0, 3.1), 0.06), mats["cream"], False),
        (asset_kit._box((1.9, 0.2, 1.9), (0, -2.24, 4.4), 0.02), mats["glow_warm"], False),
        (asset_kit._cyl(3.4, 0.15, 3.6, (0, 0, 8.0), segs=4), mats["snow"], True),
    ]
    place_inst("D3_Clocktower", asset_kit._merge_parts("D3_Clocktower_m", ct_parts), (24.0, 48.0, 8.8), col_arch)
    for i, (bx, by, rz) in enumerate([
        (2.0, 44.0, 0.0), (45.0, 44.0, 0.0), (46.0, 30.0, -90.0), (-3.0, 29.0, 90.0),
    ]):
        place_inst(f"D3_House_{i}", kit["townhouse_wide"], (bx, by, terrain_height(bx, by)), col_arch, (0, 0, rz))
    # 7 Winter Market Stalls around Town Hall Square
    for i, (sx, sy, rz) in enumerate([
        (16.0, 38.5, -15.0), (24.0, 40.0, 0.0), (32.0, 38.5, 15.0),
        (15.2, 30.5, 90.0), (32.8, 30.5, -90.0),
        (18.5, 26.2, 180.0), (29.5, 26.2, 180.0),
    ]):
        place_inst(f"D3_Stall_{i}", kit["market_stall"], (sx, sy, 0.0), col_props, (0, 0, rz))
    # Giant festive Christmas Pine in Town Hall Square
    place_inst("D3_Festive_Tree", kit["pine_tree_snow"], (24.0, 33.0, 0.0), col_nature, scale=(1.55, 1.55, 1.75))

    # D4 Alpine Chalet Alley (11 Chalets on East Hillside with organic variation!)
    for i, (cx, cy, rz, sc) in enumerate([
        (82.5, 45.0, -55.0, 1.04), (80.5, 22.5, -48.0, 1.02), (83.5, 1.5, -62.0, 0.96),
        (79.0, -19.5, -52.0, 1.05), (84.0, -39.0, -65.0, 0.94),
        (97.0, 40.5, -75.0, 1.08), (100.5, 12.0, -58.0, 0.95), (95.5, -16.0, -68.0, 1.02),
        (56.0, 38.0, 35.0, 0.98), (56.0, 16.0, 42.0, 1.03), (56.0, -26.0, 30.0, 0.96),
    ]):
        tz = terrain_height(cx, cy) - 0.22
        place_inst(f"D4_Chalet_{i}", kit["alpine_chalet"], (cx, cy, tz), col_arch, (0, 0, rz), (sc, sc, sc))
        # Add firewood stack + mailbox beside key chalets!
        if i in (0, 1, 2, 3, 8, 9):
            wx = cx - 5.2 if cx > 70 else cx + 5.2
            place_inst(f"D4_Woodshed_{i}", kit["woodshed_stack"], (wx, cy + 3.4, terrain_height(wx, cy + 3.4)), col_story, (0, 0, rz))
            place_inst(f"D4_Mailbox_{i}", kit["mailbox_post"], (wx - 1.2 if cx > 70 else wx + 1.2, cy - 2.6, terrain_height(wx, cy - 2.6)), col_story, (0, 0, rz))

    # D5 Municipal Depot (3 Linked Municipal Garage Bays + Salt Dome + Dispatch House on NORTH side facing South!)
    for i, gx in enumerate([-32.0, -22.0, -12.0]):
        place_inst(f"D5_Depot_Bay_{i}", kit["municipal_garage"], (gx, -56.5, 0.0), col_arch, (0, 0, 0.0))
        place_inst(f"D5_Bay_Icicles_{i}", kit["icicle_strip"], (gx, -60.1, 4.35), col_story)
    dome_m = bpy.data.meshes.new("D5_SaltDome_m")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=6.0)
    for v in bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    bm.to_mesh(dome_m)
    bm.free()
    dome_m.materials.append(mats["cream"])
    for p in dome_m.polygons:
        p.use_smooth = True
    place_inst("D5_SaltDome", dome_m, (-48.0, -57.0, 0.0), col_arch)
    place_inst("D5_Dispatch_House", kit["townhouse_main"], (2.5, -56.5, 0.0), col_arch, (0, 0, 0.0))

    # D6 Cable Car Plaza & Gondola Station
    gondola_parts = [
        (asset_kit._box((16.0, 10.0, 5.8), (0, 0, 2.9), 0.06), mats["stone"], False),
        (asset_kit._box((14.5, 8.5, 3.6), (0, 0, 7.6), 0.05), mats["wood"], False),
        (asset_kit._snow_pillow((15.8, 9.8, 0.7), (0, 0, 9.4)), mats["snow"], True),
        (asset_kit._box((6.0, 0.3, 3.8), (0, -5.05, 2.4), 0.02), mats["glow_warm"], False),
    ]
    gx, gy = 68.0, 104.0
    place_inst("D6_Gondola_Station", asset_kit._merge_parts("D6_Gondola_m", gondola_parts), (gx, gy, terrain_height(gx, gy) - 0.5), col_arch)
    pylon_parts = [
        (asset_kit._box((0.9, 0.9, 9.5), (0, 0, 4.75), 0.04), mats["iron"], False),
        (asset_kit._box((5.2, 0.6, 0.6), (0, 0, 9.2), 0.03), mats["iron"], False),
        (asset_kit._box((1.5, 1.5, 1.8), (2.2, 0, 7.2), 0.08), mats["glow_orange"], False),
    ]
    proto_pylon = asset_kit._merge_parts("Proto_Pylon", pylon_parts)
    for i, (px, py) in enumerate([(56.0, 86.0), (46.0, 70.0), (82.0, 118.0)]):
        place_inst(f"D6_Pylon_{i}", proto_pylon, (px, py, terrain_height(px, py) - 0.3), col_props, (0, 0, 32.0))
    place_inst("D6_SkiLodge_W", kit["alpine_chalet"], (44.0, 92.0, terrain_height(44.0, 92.0) - 0.2), col_arch, (0, 0, -25.0))
    place_inst("D6_SkiLodge_E", kit["alpine_chalet"], (92.0, 88.0, terrain_height(92.0, 88.0) - 0.2), col_arch, (0, 0, -110.0))

    # D7 Observatory Ridge & Stylized Lighthouse
    obs_parts = [
        (asset_kit._cyl(6.5, 6.2, 5.2, (0, 0, 2.6), segs=16), mats["cream"], True),
        (asset_kit._box((2.4, 2.0, 2.6), (0, -6.2, 1.3), 0.04), mats["brick"], False),
    ]
    bm_d = bmesh.new()
    bmesh.ops.create_uvsphere(bm_d, u_segments=16, v_segments=10, radius=6.1)
    for v in bm_d.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    bmesh.ops.translate(bm_d, vec=(0, 0, 5.0), verts=bm_d.verts)
    obs_parts.append((bm_d, mats["car_blue"], True))
    ox, oy = -42.0, 96.0
    place_inst("D7_Observatory", asset_kit._merge_parts("D7_Obs_m", obs_parts), (ox, oy, terrain_height(ox, oy) - 0.5), col_arch)
    lx, ly = -82.0, 106.0
    place_inst("D7_Lighthouse", kit["lighthouse"], (lx, ly, terrain_height(lx, ly) - 0.5), col_arch)

    # D8 Western Pine Forest Ranger Cabin
    place_inst("D8_Ranger_Cabin", kit["alpine_chalet"], (-88.0, 18.0, terrain_height(-88.0, 18.0) - 0.15), col_arch, (0, 0, 75.0))
    place_inst("D8_Ranger_Woodshed", kit["woodshed_stack"], (-82.0, 21.0, terrain_height(-82.0, 21.0)), col_story, (0, 0, 75.0))

    # 4. MODULAR FENCES & STONE WALLS (Linked 2m Segments!)
    place_modular_fence_line("D0_West_StoneWall", (-9.4, -7.2), (-9.4, 2.2), kit["stone_wall_seg"], col_props)
    place_modular_fence_line("D0_East_WoodFence_N", (9.6, 1.0), (9.6, 7.8), kit["wooden_fence_seg"], col_props)
    place_modular_fence_line("D0_East_WoodFence_S", (9.6, -7.6), (9.6, -4.8), kit["wooden_fence_seg"], col_props)
    place_modular_fence_line("D0b_South_WoodFence", (14.5, -5.6), (48.0, -5.6), kit["wooden_fence_seg"], col_props)
    place_modular_fence_line("D4_Chalet_Fence1", (73.5, -4.0), (73.5, 16.0), kit["wooden_fence_seg"], col_props)
    curb_m = asset_kit._merge_parts("D0_SouthCurb_m", [(asset_kit._box((20.4, 0.45, 0.24), (0, 0, 0.12), 0.03), mats["stone"], False)])
    place_inst("D0_SouthCurb", curb_m, (0.0, -8.1, -0.04), col_props)

    # 5. ENVIRONMENTAL STORYTELLING PROPS (Heating Hatches, Woodsheds, Mailboxes, Signs, Bushes, Poles & Wires!)
    # Glowing Heating Hatches embedded cleanly in plazas & intersections
    hatch_pts = [
        (-2.8, 3.6),    # D0 courtyard near porch!
        (24.0, 28.0),   # D3 Town Hall Square
        (20.5, 29.0),   # D3 Fair southwest
        (-22.0, -64.5), # D5 Municipal Depot apron!
        (-10.0, -65.0), # D5 east bay
        (68.0, 12.0),   # D4 Chalet Lane
    ]
    for i, (hx, hy) in enumerate(hatch_pts):
        place_inst(f"HeatingHatch_{i:02d}", kit["heating_hatch"], (hx, hy, terrain_height(hx, hy) + 0.015), col_story)

    # D0 Storytelling Cluster (Woodshed next to hearth, Mailbox near east gate, Snowy Bushes, Street Sign!)
    place_inst("D0_Woodshed", kit["woodshed_stack"], (-8.2, -5.2, 0.0), col_story, (0, 0, 90.0))
    place_inst("D0_Mailbox", kit["mailbox_post"], (8.5, -4.6, 0.0), col_story, (0, 0, -35.0))
    place_inst("D0_StreetSign", kit["street_sign"], (8.2, 1.4, 0.0), col_story, (0, 0, -20.0))
    place_inst("D3_StreetSign", kit["street_sign"], (13.8, 25.0, 0.0), col_story, (0, 0, 15.0))
    place_inst("D5_StreetSign", kit["street_sign"], (-4.5, -64.0, 0.0), col_story, (0, 0, -10.0))
    place_inst("D4_StreetSign", kit["street_sign"], (64.5, 4.0, terrain_height(64.5, 4.0)), col_story, (0, 0, 25.0))

    # Snowy bushes softening porch corners & park edges
    for i, (bx, by, sc) in enumerate([
        (2.4, 7.2, 1.05), (-5.2, 7.2, 0.95), (8.6, 6.4, 1.1),
        (14.5, 42.0, 1.2), (33.5, 42.0, 1.15), (-18.0, 12.0, 1.3),
        (74.8, 22.0, 1.1), (74.8, 4.0, 1.0), (-38.0, -76.0, 1.2),
    ]):
        place_inst(f"Bush_{i:02d}", kit["snow_bush"], (bx, by, terrain_height(bx, by)), col_nature, (0, 0, i * 47.0), (sc, sc, sc))

    # Utility Poles + Sagging Catenary Wires!
    pole_lines = [
        # Line 1: D0 East Gate -> D0b Lantern Alley -> D4 Chalet Lane
        [(13.2, 1.2), (28.0, 1.2), (43.0, 1.2), (63.5, 1.2)],
        # Line 2: D4 Chalet Lane North-South
        [(63.5, -24.0), (63.5, 1.2), (63.5, 26.0), (63.5, 48.0)],
        # Line 3: D5 Municipal Depot Arterial
        [(-42.0, -72.5), (-22.0, -72.5), (-2.0, -72.5), (18.0, -72.5)],
        # Line 4: Main NS Avenue from D0 to D3 Town Hall
        [(13.2, 1.2), (13.2, 18.0), (13.2, 34.0)],
    ]
    placed_poles: set[tuple[float, float]] = set()
    wire_pairs: list[tuple[tuple[float, float], tuple[float, float]]] = []
    for line in pole_lines:
        for idx, pt in enumerate(line):
            if pt not in placed_poles:
                placed_poles.add(pt)
                ang = 0.0
                if idx + 1 < len(line):
                    dx, dy = line[idx + 1][0] - pt[0], line[idx + 1][1] - pt[1]
                    ang = math.degrees(math.atan2(dy, dx)) + 90.0
                place_inst(f"UtilityPole_{len(placed_poles):02d}", kit["utility_pole"], (pt[0], pt[1], terrain_height(pt[0], pt[1])), col_story, (0, 0, ang))
            if idx + 1 < len(line):
                wire_pairs.append((pt, line[idx + 1]))
    build_catenary_wires("Overhead_Power_Wires", wire_pairs, mats["iron"], col_story, wire_height=4.82, sag=0.62)

    # Streetlamps, Benches, Parked Cars
    lamp_pts = [
        (-6.2, 4.6), (7.8, -5.2), (18.0, -5.0), (34.0, -5.0),
        (-10.8, -6.5), (-15.0, 12.0), (-26.0, 16.0), (-50.0, 16.0),
        (16.0, 24.5), (32.0, 24.5), (16.0, 42.0), (32.0, 42.0),
        (-16.0, -17.0), (4.0, -17.0), (28.0, -17.0),
        (-34.0, -72.0), (-10.0, -72.0), (8.0, -72.0),
        (72.0, -12.0), (72.0, 14.0), (72.0, 36.0),
        (52.0, 72.0), (64.0, 86.0), (-36.0, 68.0), (-62.0, 86.0),
    ]
    for i, (lx, ly) in enumerate(lamp_pts):
        place_inst(f"Lamp_{i:02d}", kit["street_lamp"], (lx, ly, terrain_height(lx, ly)), col_props)

    bench_pts = [
        (-8.1, -1.6, 90.0), (-3.8, 5.2, 0.0),
        (-24.0, 6.0, 90.0), (-52.0, 6.0, -90.0), (-38.0, -11.0, 180.0),
        (20.0, 33.5, 90.0), (28.0, 33.5, -90.0),
        (72.5, 26.0, -90.0),
    ]
    for i, (bx, by, rz) in enumerate(bench_pts):
        place_inst(f"Bench_{i:02d}", kit["park_bench"], (bx, by, terrain_height(bx, by)), col_props, (0, 0, rz))

    car_pts = [
        (5.8, -2.6, -18.0), (26.0, -4.2, 90.0), (44.0, -4.2, 86.0),
        (-18.0, -16.2, 90.0), (18.0, -40.2, 88.0),
        (-31.0, -64.8, 18.0), (-14.0, -65.2, -14.0), (-24.0, -71.5, 86.0),
        (72.0, 8.0, 174.0), (72.0, -24.0, 6.0), (62.0, 86.0, 25.0),
    ]
    for i, (cx, cy, rz) in enumerate(car_pts):
        place_inst(f"Car_{i:02d}", kit["parked_car_retro"], (cx, cy, terrain_height(cx, cy)), col_props, (0, 0, rz))

    # Wind-blown Snowbanks nestled at wall/fence junctions
    drifts = [
        ((-5.2, 7.6), (1.1, 1.0, 0.9), 8.0),
        ((3.6, 7.5), (1.0, 0.9, 0.8), -12.0),
        ((-8.6, 1.2), (0.8, 1.1, 0.75), 90.0),
        ((8.7, 5.4), (0.8, 1.2, 0.85), 86.0),
        ((-7.6, -6.8), (1.0, 1.0, 0.75), -14.0),
        ((14.0, 44.0), (1.4, 1.2, 1.1), -8.0),
        ((34.0, 44.0), (1.4, 1.2, 1.1), 14.0),
        ((-38.0, -79.0), (1.8, 1.3, 1.2), 5.0),
        ((76.0, 16.0), (1.2, 1.1, 0.95), 84.0),
        ((-26.0, 18.0), (1.8, 1.4, 1.2), 20.0),
        ((-50.0, 18.0), (2.0, 1.5, 1.3), -15.0),
        # Road-end & wall-junction snowdrifts (D5, D4, D0 track edge)
        ((1.8, -0.2), (0.65, 0.55, 0.55), 16.0),
        ((-37.0, -60.5), (1.4, 1.1, 0.9), 8.0),
        ((-6.5, -60.2), (1.3, 1.0, 0.85), -10.0),
        ((-88.0, -68.0), (2.4, 1.6, 1.2), 90.0),
        ((54.0, -68.0), (2.2, 1.5, 1.1), 90.0),
        ((68.0, -52.5), (2.2, 1.4, 1.1), 0.0),
        ((76.2, 23.0), (1.1, 1.0, 0.85), -45.0),
        ((76.5, 2.5), (1.2, 1.0, 0.9), -60.0),
    ]
    for i, ((dx, dy), sc, rz) in enumerate(drifts):
        place_inst(f"Snowbank_{i:02d}", kit["sculpted_snowbank"], (dx, dy, terrain_height(dx, dy) - 0.04), col_nature, (0, 0, rz), sc)

    # 6. Instanced Stylized Winter Pine Forest (~170 varied pines!)
    rng = random.Random(2026)
    pine_coords: list[tuple[float, float, float]] = [(-10.8, 3.8, 0.82), (11.6, 7.6, 0.88)]
    for _ in range(38):
        px, py = rng.uniform(-64.0, -16.0), rng.uniform(-34.0, 48.0)
        if math.hypot((px + 38.0) / 15.5, (py - 6.0) / 19.5) < 1.0 or abs(py - 28.0) < 4.0 or abs(px + 62.0) < 4.0 or abs(py + 14.0) < 4.5:
            continue
        pine_coords.append((px, py, rng.uniform(0.85, 1.35)))
    for _ in range(48):
        px, py = rng.uniform(-108.0, -68.0), rng.uniform(-44.0, 56.0)
        if abs(py - 6.0) < 4.5 or math.hypot(px + 88.0, py - 18.0) < 10.0:
            continue
        pine_coords.append((px, py, rng.uniform(0.95, 1.65)))
    for _ in range(42):
        px, py = rng.uniform(-104.0, 108.0), rng.uniform(58.0, 122.0)
        if math.hypot(px + 42.0, py - 96.0) < 12.0 or math.hypot(px + 82.0, py - 106.0) < 10.0 or math.hypot(px - 68.0, py - 104.0) < 16.0:
            continue
        pine_coords.append((px, py, rng.uniform(1.0, 1.75)))
    for _ in range(40):
        side = rng.choice(["E", "SW"])
        if side == "E":
            px, py = rng.uniform(74.0, 114.0), rng.uniform(-60.0, 56.0)
            if abs(px - 82.0) < 7.5 or abs(px - 98.0) < 7.5:
                continue
        else:
            px, py = rng.uniform(-108.0, -56.0), rng.uniform(-92.0, -48.0)
            if abs(py + 68.0) < 6.0:
                continue
        pine_coords.append((px, py, rng.uniform(0.95, 1.55)))

    # Additional organic perimeter clusters framing the valley
    cluster_centers = [
        (-95.0, -25.0), (-92.0, 45.0), (-65.0, 92.0), (-15.0, 108.0),
        (25.0, 102.0), (95.0, 68.0), (108.0, 25.0), (105.0, -28.0),
        (78.0, -66.0), (-78.0, -82.0), (90.0, 28.0), (90.0, -4.0),
    ]
    for ccx, ccy in cluster_centers:
        for _ in range(6):
            px = ccx + rng.uniform(-9.0, 9.0)
            py = ccy + rng.uniform(-9.0, 9.0)
            pine_coords.append((px, py, rng.uniform(0.85, 1.60)))

    for i, (px, py, sc) in enumerate(pine_coords):
        tz = terrain_height(px, py) - 0.12
        tilt = (rng.uniform(-3.0, 3.0), rng.uniform(-3.0, 3.0), rng.uniform(0.0, 360.0))
        place_inst(f"Pine_{i:03d}", kit["pine_tree_snow"], (px, py, tz), col_nature, tilt, (sc, sc, sc * rng.uniform(0.92, 1.12)))

    # 7. Real Gameplay Hero GLBs in D0 Courtyard
    import_glb_at("player_cleaner", (0.25, -1.75, 0.0), -68.0, col_heroes)
    import_glb_at("snow_blower", (-0.65, -2.10, 0.0), -68.0, col_heroes)
    import_glb_at("helper_worker", (2.6, -4.3, 0.0), 120.0, col_heroes)
    import_glb_at("unload_station", (-6.2, -2.2, 0.0), -25.0, col_heroes)

    # 8. EEVEE Daylight Setup (Base Lighting — refined further in Phase 4 Lookdev!)
    world = bpy.data.worlds.new("WinterWorld_P3")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = asset_kit.srgb_to_linear("#9EC0EB")
    bg.inputs["Strength"].default_value = 0.85

    sun_d = bpy.data.lights.new("Sun_Key", type="SUN")
    sun_d.energy = 3.8
    sun_d.color = asset_kit.srgb_to_linear("#FFF5E4")[:3]
    sun_d.angle = math.radians(3.5)
    sun_o = bpy.data.objects.new("Sun_Key", sun_d)
    sun_o.rotation_euler = Euler((math.radians(46.0), math.radians(12.0), math.radians(-38.0)), "XYZ")
    link_obj(sun_o, col_cam)

    fill_d = bpy.data.lights.new("Sun_CoolFill", type="SUN")
    fill_d.energy = 0.55
    fill_d.color = asset_kit.srgb_to_linear("#8EB8F0")[:3]
    fill_d.use_shadow = False
    fill_o = bpy.data.objects.new("Sun_CoolFill", fill_d)
    fill_o.rotation_euler = Euler((math.radians(62.0), math.radians(-10.0), math.radians(140.0)), "XYZ")
    link_obj(fill_o, col_cam)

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

    # Save assembled world .blend for Phase 4 & Phase 5!
    blend_path = WORK_DIR / "phase3_world.blend"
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

    # 4 Game Camera 2.5D views across distinct areas of the 224x224 m world!
    # Exact Godot offset (0, -11.25, +15.5) at vFOV 28.0 deg (16:9 1280x720)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    game_shots = [
        ("phase3_cam_d0_hub.png", (0.0, -0.5)),
        ("phase3_cam_d3_fair.png", (23.0, 39.0)),
        ("phase3_cam_d5_depot.png", (-21.0, -61.5)),
        ("phase3_cam_d4_chalets.png", (78.0, 21.0)),
    ]
    for fname, (tx, ty) in game_shots:
        tz = terrain_height(tx, ty)
        cam = make_cam(f"Cam_{fname}", (tx, ty - 11.25, tz + 15.5), (tx, ty, tz), 28.0)
        scene.camera = cam
        scene.render.filepath = str(OUT_DIR / fname)
        bpy.ops.render.render(write_still=True)

    # 5th Render: Full 224x224 m Isometric Overview Plan
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    scene.camera = make_cam("Cam_Overview_P3", (145.0, -210.0, 175.0), (0.0, 12.0, 0.0), 36.0)
    scene.render.filepath = str(OUT_DIR / "phase3_overview_iso.png")
    bpy.ops.render.render(write_still=True)

    # Stats
    unique_tris = 0
    for m in bpy.data.meshes:
        m.calc_loop_triangles()
        unique_tris += len(m.loop_triangles)
    inst_tris = sum(len(o.data.loop_triangles) for o in bpy.data.objects if o.type == "MESH" and o.data)
    print(f"PHASE3_DONE unique_tris={unique_tris} instanced_tris={inst_tris} objects={len(bpy.data.objects)} blend={blend_path}")


if __name__ == "__main__":
    build_world()
