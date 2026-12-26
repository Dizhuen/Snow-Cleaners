#!/usr/bin/env python3
"""Phase 2: Asset Zoo / Contact Sheet renderer (EEVEE) for all 18 Snow-Cleaners kit assets.

Renders each asset individually on a clean neutral studio cyclorama with auto-fitted
3/4 isometric framing, records exact triangle counts & bounding box dimensions, saves
phase2_asset_zoo.blend, and stitches 2 crisp 3x3 contact sheets:
  1. phase2_zoo_hero_nature.png (9 assets: Architecture, Landmarks, Vehicle, Nature)
  2. phase2_zoo_props.png       (9 assets: Fences, Lamps, Heating Hatch, Storytelling Props)
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import asset_kit  # noqa: E402

WORK_DIR = SCRIPT_DIR / "out" / "phase2_tiles"
OUT_DIR = Path("/working_dir/c_26ffec2936dcdb1e/artifacts/file_generation/ttl=63d/output")
WORK_DIR.mkdir(parents=True, exist_ok=True)
OUT_DIR.mkdir(parents=True, exist_ok=True)

GROUPS = [
    (
        "phase2_zoo_hero_nature.png",
        "PHASE 2 ASSET ZOO (1/2) — HERO ARCHITECTURE, VEHICLES & NATURE",
        [
            ("townhouse_main", "Townhouse (2-Story)"),
            ("alpine_chalet", "Alpine Chalet"),
            ("municipal_garage", "Municipal Garage"),
            ("market_stall", "Winter Market Stall"),
            ("lighthouse", "Mountain Lighthouse"),
            ("parked_car_retro", "Retro Hatchback Car"),
            ("pine_tree_snow", "Snowy Pine Tree"),
            ("snow_bush", "Snowy Bush"),
            ("sculpted_snowbank", "Sculpted Snowbank"),
        ],
    ),
    (
        "phase2_zoo_props.png",
        "PHASE 2 ASSET ZOO (2/2) — PERIMETER & STORYTELLING PROPS",
        [
            ("wooden_fence_seg", "Wooden Fence (2m)"),
            ("stone_wall_seg", "Stone Wall (2m)"),
            ("street_lamp", "Wrought-Iron Lamp"),
            ("heating_hatch", "Heating Hatch / Grate"),
            ("park_bench", "Winter Park Bench"),
            ("woodshed_stack", "Firewood Rack"),
            ("mailbox_post", "Snowy Mailbox"),
            ("street_sign", "Directional Signpost"),
            ("utility_pole", "Utility Wire Pole"),
        ],
    ),
]


def setup_studio_scene() -> tuple[bpy.types.Object, bpy.types.Object]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    # Neutral cool-studio world (matches Godot Mobile ambient without washing out snow)
    world = bpy.data.worlds.new("ZooStudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = asset_kit.srgb_to_linear("#BCCDE2")
    bg.inputs["Strength"].default_value = 0.78

    # Studio key sun + soft cool fill
    sun_d = bpy.data.lights.new("Studio_Key", type="SUN")
    sun_d.energy = 3.4
    sun_d.color = asset_kit.srgb_to_linear("#FFF6E6")[:3]
    sun_d.angle = math.radians(4.0)
    sun_o = bpy.data.objects.new("Studio_Key", sun_d)
    sun_o.rotation_euler = Euler((math.radians(48.0), math.radians(10.0), math.radians(-36.0)), "XYZ")
    scene.collection.objects.link(sun_o)

    fill_d = bpy.data.lights.new("Studio_Fill", type="SUN")
    fill_d.energy = 0.65
    fill_d.color = asset_kit.srgb_to_linear("#98BBE8")[:3]
    fill_d.use_shadow = False
    fill_o = bpy.data.objects.new("Studio_Fill", fill_d)
    fill_o.rotation_euler = Euler((math.radians(58.0), math.radians(-12.0), math.radians(145.0)), "XYZ")
    scene.collection.objects.link(fill_o)

    # Neutral matte studio floor disc
    floor_m = bpy.data.meshes.new("StudioFloor_m")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, radius=60.0, segments=32)
    bm.to_mesh(floor_m)
    bm.free()
    mat_floor = asset_kit.make_mat("Mat_StudioFloor", "#C6D3E3", roughness=0.92)
    floor_m.materials.append(mat_floor)
    floor_o = bpy.data.objects.new("StudioFloor", floor_m)
    floor_o.location = (0.0, 0.0, -0.002)
    scene.collection.objects.link(floor_o)

    # Studio camera
    cam_d = bpy.data.cameras.new("ZooCam")
    cam_d.lens_unit = "FOV"
    cam_d.sensor_fit = "VERTICAL"
    cam_d.angle_y = math.radians(32.0)
    cam_d.clip_start = 0.05
    cam_d.clip_end = 300.0
    cam_o = bpy.data.objects.new("ZooCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    # EEVEE settings (fast, crisp, mobile-accurate)
    scene.render.engine = "BLENDER_EEVEE"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 12
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = False
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.view_settings.exposure = -0.05
    scene.render.image_settings.file_format = "PNG"
    scene.render.resolution_x = 520
    scene.render.resolution_y = 390
    return cam_o, floor_o


def frame_camera_on_object(cam: bpy.types.Object, obj: bpy.types.Object, slug: str) -> tuple[int, tuple[float, float, float]]:
    obj.data.calc_loop_triangles()
    tris = len(obj.data.loop_triangles)

    bbox = [Vector(c) for c in obj.bound_box]
    bmin = Vector((min(v.x for v in bbox), min(v.y for v in bbox), min(v.z for v in bbox)))
    bmax = Vector((max(v.x for v in bbox), max(v.y for v in bbox), max(v.z for v in bbox)))
    dims = bmax - bmin
    center = (bmin + bmax) * 0.5
    radius = max(0.35, dims.length * 0.5)

    # Classic 3/4 isometric studio view (slightly steeper for flat heating hatch!)
    if slug == "heating_hatch":
        view_dir = Vector((0.45, -0.75, 0.95)).normalized()
    else:
        view_dir = Vector((0.62, -0.82, 0.50)).normalized()

    dist = (radius / math.sin(math.radians(16.0))) * 0.94
    cam.location = center + view_dir * dist
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    return tris, (round(dims.x, 2), round(dims.y, 2), round(dims.z, 2))


def main() -> None:
    cam, _ = setup_studio_scene()
    mats = asset_kit.create_palette()
    meshes = asset_kit.build_all_kit_assets(mats)
    scene = bpy.context.scene

    # Place all 18 assets in a neat lineup in the .blend for inspection, render each solo
    stats: dict[str, dict] = {}
    objs: dict[str, bpy.types.Object] = {}
    for slug, mesh in meshes.items():
        obj = bpy.data.objects.new(f"Asset_{slug}", mesh)
        scene.collection.objects.link(obj)
        obj.hide_render = True
        objs[slug] = obj

    for slug, obj in objs.items():
        obj.hide_render = False
        tris, dims = frame_camera_on_object(cam, obj, slug)
        tile_path = WORK_DIR / f"{slug}.png"
        scene.render.filepath = str(tile_path)
        bpy.ops.render.render(write_still=True)
        obj.hide_render = True
        stats[slug] = {"tris": tris, "dims": dims, "tile": str(tile_path)}
        print(f"ZOO_TILE {slug}: tris={tris} dims={dims}")

    # Unhide all in a clean grid before saving .blend
    for idx, (slug, obj) in enumerate(objs.items()):
        obj.hide_render = False
        obj.location = ((idx % 6) * 14.0, (idx // 6) * 14.0, 0.0)
    bpy.ops.wm.save_as_mainfile(filepath=str(SCRIPT_DIR / "out" / "phase2_asset_zoo.blend"))
    (WORK_DIR / "zoo_stats.json").write_text(json.dumps(stats, indent=2), encoding="utf-8")
    print("PHASE2_ZOO_DONE", len(stats))


if __name__ == "__main__":
    main()
